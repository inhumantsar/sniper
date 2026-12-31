import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { chronologicalRing, parseSavedVariables } from './diagnostics.mjs';

const script = fileURLToPath(new URL('./diagnostics.mjs', import.meta.url));
const run = (...args) => spawnSync(process.execPath, [script, ...args], { encoding: 'utf8' });

function save(t, content) {
  const directory = mkdtempSync(join(tmpdir(), 'sniper diagnostics '));
  t.after(() => rmSync(directory, { recursive: true, force: true }));
  const path = join(directory, 'Sniper.lua.bak');
  writeFileSync(path, content);
  return path;
}

test('parseSavedVariables reads implicit slots and keyed literals without prototype inheritance', () => {
  const data = parseSavedVariables('\uFEFF' + String.raw`--[=[ ignored { } ]=]
    SniperDB = {
      ["attempts"] = {
        {['itemID'] = 42, status = 'success', enabled = true, limit = nil, money = 12e3},
        [7] = { status = "line\n\"bag\" \\ caf\195\169", enabled = false, price = -0x10 },
        { status = [=[
long -- string
]=], elapsedMs = -.5 }; -- trailing separators are valid
      },
      ["__proto__"] = { leaked = true },
    };
    SniperOther = false`);
  assert.equal(Object.getPrototypeOf(data), null);
  assert.equal(Object.getPrototypeOf(data.SniperDB), null);
  assert.equal(Object.getPrototypeOf(data.SniperDB.attempts), null);
  assert.equal(data.SniperDB.__proto__.leaked, true);
  assert.equal({}.leaked, undefined);
  const attempts = data.SniperDB.attempts;
  assert.deepEqual(Object.keys(attempts), ['1', '2', '7']);
  assert.deepEqual({ ...attempts[1] }, { itemID: 42, status: 'success', enabled: true, limit: null, money: 12000 });
  assert.deepEqual({ ...attempts[2] }, { status: 'long -- string\n', elapsedMs: -0.5 });
  assert.deepEqual({ ...attempts[7] }, { status: 'line\n"bag" \\ café', enabled: false, price: -16 });
  assert.equal(data.SniperOther, false);
  assert.equal(parseSavedVariables('x = {[=[implicit]=]}').x[1], 'implicit');
});

test('parseSavedVariables rejects executable expressions and malformed or unsupported data', () => {
  for (const source of [
    'SniperDB = os.execute("something")',
    'SniperDB = {}\nos.execute("something")',
    'SniperDB = { [lookup()] = true }',
    'SniperDB = { 1 + 2 }',
    'SniperDB = { function() end }',
    'SniperDB = { "unterminated }',
    'SniperDB = { a = 1 b = 2 }',
    'SniperDB = { 1, ["1"] = 2 }',
    'SniperDB = { 1e999 }',
    'SniperDB = --[=[ unterminated',
    `SniperDB = ${'{'.repeat(102)}${'}'.repeat(102)}`,
  ]) {
    assert.throws(() => parseSavedVariables(source), { name: 'SyntaxError', message: /at line \d+, column \d+$/ });
  }
  assert.throws(() => parseSavedVariables('SniperDB = {}\nreturn {}'), /line 2, column 8/);
});

test('chronologicalRing returns available slots starting at next, not sorted by timestamp', () => {
  assert.deepEqual(chronologicalRing(), []);
  const partial = { 1: { timeMs: 12 }, 3: { timeMs: 7 } };
  assert.deepEqual(chronologicalRing({ next: 4, entries: partial }), [partial[1], partial[3]]);
  assert.deepEqual(chronologicalRing({ next: 1001, entries: partial }), [partial[1], partial[3]]);
  const full = Object.fromEntries(Array.from({ length: 1000 }, (_, i) => [i + 1, { timeMs: i }]));
  assert.deepEqual(chronologicalRing({ next: 999, entries: full }), [full[999], full[1000], ...Object.values(full).slice(0, 998)]);
  assert.deepEqual(chronologicalRing({ next: 1, entries: full }), Object.values(full));
});

const fixture = `SniperDB = {
  attempts = {
    [3] = { id = 3, kind = "lure", status = "success", price = 50, priceSource = "maxPrice", elapsedMs = 1500 },
    [1] = { id = 1, status = "failed", reason = "slippage", elapsedMs = 120,
      preview = { quantity = 4, total = 36, ageMs = 50, searchMs = 12 },
      refreshed = { quantity = 3, total = 27 },
      current = { quantity = 3, total = 30 },
      quote = { unitPrice = 10, total = 31, maxPrice = 10 }, market = 9,
      failureCache = { market = 12, order = { quantity = 1, total = 7 } },
      recheck = { order = { quantity = 2, retryCap = 2, reducedFrom = 3 } },
    },
    [2] = { id = 2, kind = "buy", status = "success", retryOf = 1, elapsedMs = 200,
      preview = { quantity = 2, total = 18 }, current = { quantity = 2, total = 18 },
      quote = { unitPrice = 9, total = 18, maxPrice = 10 },
    },
  },
  history = { { itemID = 27, total = 18 } },
  debugLog = { next = 999, entries = {
    [1] = { kind = "plant", timeMs = 300, attemptID = 3 },
    [1000] = { kind = "recheck", timeMs = 100, retryOf = 1 },
    [999] = { kind = "result", timeMs = 200, attemptID = 1, calls = {
      { api = "StartCommoditiesPurchase", dispatchMs = 0, durationMs = 30 },
      { api = "StartCommoditiesPurchase", dispatchMs = 4 },
    } },
  } },
}`;

test('diagnostics --json summarizes diagnostics and retains ordered records for analysis', t => {
  const path = save(t, fixture);
  const result = run('--json', path);
  assert.equal(result.status, 0, result.stderr);
  const report = JSON.parse(result.stdout);
  assert.deepEqual(report.counts, { attempts: 3, buys: 2, lures: 1, history: 1 });
  assert.deepEqual(report.outcomes, { buy: { failed: 1, success: 1 }, lure: { success: 1 } });
  assert.deepEqual(report.reasons, { slippage: 1 });
  assert.deepEqual(report.pricing, {
    comparedQuotes: 2, changedQuotes: 1, overCapQuotes: 1, clues: [{
      attemptID: 1, clickRefresh: { quantity: [4, 3], total: [36, 27] },
      validation: { quantity: [4, 3], total: [36, 30] },
      cachedOrder: { quantity: [3, 1], total: [30, 7] }, cachedMarket: [9, 12],
      quoteDelta: 1, maxTotal: 30, overUnitCap: false, overTotalCap: true,
    }],
  });
  assert.deepEqual(report.timingMs.buyElapsed, { count: 2, min: 120, median: 160, max: 200 });
  assert.deepEqual(report.timingMs.previewSearch, { count: 1, min: 12, median: 12, max: 12 });
  assert.deepEqual(report.timingMs.calls.StartCommoditiesPurchase, {
    dispatch: { count: 2, min: 0, median: 2, max: 4 }, duration: { count: 1, min: 30, median: 30, max: 30 },
  });
  assert.deepEqual(report.retries, { linkedAttempts: 1, savedRechecks: 1, debugRechecks: 1 });
  assert.deepEqual(report.lures, { priceSources: { maxPrice: 1 } });
  assert.deepEqual(report.attempts.map(attempt => [attempt.id, attempt.kind]), [[1, 'buy'], [2, 'buy'], [3, 'lure']]);
  assert.equal(report.attempts[0].recheck.order.retryCap, 2);
  assert.deepEqual(report.debug.entries.map(entry => entry.timeMs), [200, 100, 300]);
  assert.equal(readFileSync(path, 'utf8'), fixture);
});

test('diagnostics text shows recent ring entries in logical order', t => {
  const result = run(save(t, fixture));
  assert.equal(result.status, 0, result.stderr);
  assert.match(result.stdout, /Pricing \(copper\): 1\/2 compared quotes changed total/);
  assert.match(result.stdout, /Debug ring: 3 entries/);
  assert.deepEqual([...result.stdout.matchAll(/"timeMs":(\d+)/g)].map(match => Number(match[1])), [200, 100, 300]);
});

test('diagnostics handles missing logs and reports invalid inputs on stderr', t => {
  const result = run('--json', save(t, 'SniperDB = {}'));
  assert.equal(result.status, 0, result.stderr);
  const report = JSON.parse(result.stdout);
  assert.deepEqual(report.debug, { next: null, byKind: {}, entries: [] });
  assert.deepEqual(report.attempts, []);
  for (const [args, message] of [
    [[], /Usage:/],
    [[save(t, 'Other = {}')], /No SniperDB table/],
    [[save(t, 'SniperDB = dofile("another.lua")')], /SavedVariables literal at line 1/],
  ]) {
    const failure = run(...args);
    assert.equal(failure.status, 1);
    assert.equal(failure.stdout, '');
    assert.match(failure.stderr, message);
  }
});
