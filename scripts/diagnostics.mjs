#!/usr/bin/env node
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { parseArgs } from 'node:util';
import { lureMatches } from './lure-matches.mjs';

const DEBUG_CAPACITY = 1000;
const RECENT = 10;
const record = () => Object.create(null);

// Parse the data-only Lua subset emitted by SavedVariables, not Lua expressions.
// Tables are null-prototype records with Lua's original 1-based numeric keys.
export function parseSavedVariables(source) {
  let offset = source.charCodeAt(0) === 0xfeff ? 1 : 0;
  const globals = record();

  function fail(message) {
    const lines = source.slice(0, offset).split(/\r\n|\r|\n/);
    throw new SyntaxError(`${message} at line ${lines.length}, column ${lines.at(-1).length + 1}`);
  }

  function match(pattern) {
    pattern.lastIndex = offset;
    const found = pattern.exec(source);
    if (found) offset = pattern.lastIndex;
    return found;
  }

  function longString() {
    const opener = match(/\[(=*)\[/y);
    if (!opener) return;
    const closer = `]${opener[1]}]`;
    const end = source.indexOf(closer, offset);
    if (end === -1) fail('Unterminated long string or comment');
    const text = source.slice(offset, end).replace(/\r\n|\n\r|\r/g, '\n').replace(/^\n/, '');
    offset = end + closer.length;
    return text;
  }

  function skip() {
    while (true) {
      match(/[ \t\v\f\r\n]+/y);
      if (!source.startsWith('--', offset)) return;
      offset += 2;
      if (longString() === undefined) match(/[^\r\n]*/y);
    }
  }

  function take(token) {
    skip();
    if (!source.startsWith(token, offset)) return false;
    offset += token.length;
    return true;
  }

  function expect(token) {
    if (!take(token)) fail(`Expected '${token}'`);
  }

  function identifier() {
    return match(/[a-zA-Z_][a-zA-Z_0-9]*/y)?.[0];
  }

  function quotedString() {
    const quote = source[offset++];
    const escapes = { a: '\x07', b: '\b', f: '\f', n: '\n', r: '\r', t: '\t', v: '\v', '\\': '\\', "'": "'", '"': '"' };
    const chunks = [];
    let start = offset;
    while (offset < source.length) {
      const char = source[offset++];
      if (char === quote) {
        const tail = source.slice(start, offset - 1);
        if (!chunks.length) return tail;
        chunks.push(Buffer.from(tail));
        return Buffer.concat(chunks).toString('utf8');
      }
      if (char === '\n' || char === '\r') fail('Unescaped newline in quoted string');
      if (char !== '\\') continue;
      chunks.push(Buffer.from(source.slice(start, offset - 1)));
      const escape = source[offset++];
      if (Object.hasOwn(escapes, escape)) {
        chunks.push(Buffer.from(escapes[escape]));
      } else if (escape >= '0' && escape <= '9') {
        offset--;
        const byte = Number(match(/\d{1,3}/y)[0]);
        if (byte > 255) fail('Invalid decimal byte escape');
        chunks.push(Buffer.from([byte]));
      } else if (escape === '\r' || escape === '\n') {
        const next = escape === '\r' ? '\n' : '\r';
        if (source[offset] === next) offset++;
        chunks.push(Buffer.from('\n'));
      } else {
        fail('Unsupported quoted string escape');
      }
      start = offset;
    }
    fail('Unterminated quoted string');
  }

  function set(target, key, data) {
    if (Object.hasOwn(target, key)) fail('Duplicate assignment or table key');
    target[key] = data;
  }

  function table(depth) {
    const data = record();
    let index = 1;
    while (!take('}')) {
      let key;
      if (match(/\[(?!=*\[)/y)) {
        key = value(depth);
        if (typeof key !== 'string' && typeof key !== 'number') fail('Expected a string or numeric table key');
        expect(']');
        expect('=');
      } else {
        const start = offset;
        const name = identifier();
        if (name && take('=')) key = name;
        else offset = start;
      }
      set(data, key ?? index++, value(depth));
      if (!take(',') && !take(';')) {
        expect('}');
        break;
      }
    }
    return data;
  }

  function value(depth = 0) {
    skip();
    if (depth > 100) fail('SavedVariables nesting exceeds 100 levels');
    if (take('{')) return table(depth + 1);
    if (source[offset] === '"' || source[offset] === "'") return quotedString();
    const text = longString();
    if (text !== undefined) return text;
    const number = match(/-?(?:0[xX][a-fA-F0-9]+|(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?)/y)?.[0];
    if (number !== undefined) {
      const result = number.startsWith('-') ? -Number(number.slice(1)) : Number(number);
      if (!Number.isFinite(result)) fail('Expected a finite number');
      return result;
    }
    switch (identifier()) {
      case 'true': return true;
      case 'false': return false;
      case 'nil': return null;
      default: fail('Expected a SavedVariables literal');
    }
  }

  skip();
  while (offset < source.length) {
    const name = identifier();
    if (!name) fail('Expected a global assignment');
    expect('=');
    set(globals, name, value());
    take(';');
    skip();
  }
  return globals;
}

// `next` is both the next write slot and the oldest slot when full. Walking a
// whole turn also works before it fills: the unused slots are simply skipped.
export function chronologicalRing(debugLog) {
  const next = debugLog?.next;
  const first = Number.isInteger(next) && next >= 1 && next <= DEBUG_CAPACITY ? next : 1;
  const entries = [];
  for (let i = 0; i < DEBUG_CAPACITY; i++) {
    const entry = debugLog?.entries?.[(first - 1 + i) % DEBUG_CAPACITY + 1];
    if (entry && typeof entry === 'object') entries.push(entry);
  }
  return entries;
}

function tableRecords(table) {
  if (!table || typeof table !== 'object') return [];
  return Object.keys(table)
    .filter(key => /^[1-9]\d*$/.test(key))
    .sort((a, b) => Number(a) - Number(b))
    .map(key => table[key])
    .filter(value => value && typeof value === 'object');
}

function countBy(values, field) {
  const counts = record();
  for (const value of values) {
    const key = typeof value?.[field] === 'string' ? value[field] : '(missing)';
    counts[key] = (counts[key] ?? 0) + 1;
  }
  return counts;
}

function timing(values) {
  const sorted = values.filter(Number.isFinite).sort((a, b) => a - b);
  const count = sorted.length;
  if (!count) return { count };
  const median = (sorted[Math.floor((count - 1) / 2)] + sorted[Math.floor(count / 2)]) / 2;
  return { count, min: sorted[0], median, max: sorted.at(-1) };
}

function orderChanges(before, after) {
  const changes = {};
  for (const field of ['itemID', 'auctionID', 'available', 'quantity', 'total']) {
    const a = before?.[field], b = after?.[field];
    if (Number.isFinite(a) && Number.isFinite(b) && a !== b) changes[field] = [a, b];
  }
  return Object.keys(changes).length ? changes : undefined;
}

function priceComparison(attempt) {
  const { id: attemptID, preview, refreshed, current, quote, failureCache } = attempt;
  const clickRefresh = orderChanges(preview, refreshed);
  const validation = orderChanges(preview, current);
  const cachedOrder = orderChanges(current, failureCache?.order);
  const cachedMarket = Number.isFinite(attempt.market) && Number.isFinite(failureCache?.market)
    && attempt.market !== failureCache.market ? [attempt.market, failureCache.market] : undefined;
  const quoteDelta = Number.isFinite(quote?.total) && Number.isFinite(current?.total)
    ? quote.total - current.total : undefined;
  const maxTotal = Number.isFinite(quote?.maxPrice) && Number.isFinite(current?.quantity) && current.quantity > 0
    ? quote.maxPrice * current.quantity : undefined;
  const overUnitCap = Number.isFinite(quote?.unitPrice) && Number.isFinite(quote?.maxPrice) && quote.unitPrice > quote.maxPrice;
  const overTotalCap = Number.isFinite(quote?.total) && maxTotal !== undefined && quote.total > maxTotal;
  return { attemptID, clickRefresh, validation, cachedOrder, cachedMarket, quoteDelta, maxTotal, overUnitCap, overTotalCap };
}

function summarize(db) {
  const attempts = tableRecords(db.attempts).map(attempt => ({ ...attempt, kind: attempt.kind ?? 'buy' }));
  const buys = attempts.filter(attempt => attempt.kind === 'buy');
  const lures = attempts.filter(attempt => attempt.kind === 'lure');
  const prices = buys.map(priceComparison);
  const entries = chronologicalRing(db.debugLog);
  const calls = new Map();
  for (const entry of entries) {
    for (const call of tableRecords(entry.calls)) {
      if (typeof call.api !== 'string') continue;
      if (!calls.has(call.api)) calls.set(call.api, []);
      calls.get(call.api).push(call);
    }
  }
  return {
    counts: { attempts: attempts.length, buys: buys.length, lures: lures.length, history: tableRecords(db.history).length },
    outcomes: { buy: countBy(buys, 'status'), lure: countBy(lures, 'status') },
    reasons: countBy(attempts.filter(attempt => attempt.reason != null), 'reason'),
    pricing: {
      comparedQuotes: prices.filter(price => price.quoteDelta !== undefined).length,
      changedQuotes: prices.filter(price => price.quoteDelta).length,
      overCapQuotes: prices.filter(price => price.overUnitCap || price.overTotalCap).length,
      clues: prices.filter(price => price.clickRefresh || price.validation || price.cachedOrder || price.cachedMarket
        || price.quoteDelta || price.overUnitCap || price.overTotalCap),
    },
    timingMs: {
      buyElapsed: timing(buys.map(attempt => attempt.elapsedMs)),
      lureElapsed: timing(lures.map(attempt => attempt.elapsedMs)),
      previewAge: timing(buys.map(attempt => attempt.preview?.ageMs)),
      previewSearch: timing(buys.map(attempt => attempt.preview?.searchMs)),
      calls: Object.fromEntries([...calls].sort(([a], [b]) => a.localeCompare(b)).map(([api, requests]) => [api, {
        dispatch: timing(requests.map(call => call.dispatchMs)),
        duration: timing(requests.map(call => call.durationMs)),
      }])),
    },
    retries: {
      linkedAttempts: buys.filter(attempt => attempt.retryOf != null).length,
      savedRechecks: buys.filter(attempt => attempt.recheck != null).length,
      debugRechecks: entries.filter(entry => entry.kind === 'recheck').length,
    },
    lures: { priceSources: countBy(lures, 'priceSource') },
    lureMatches: lureMatches(attempts, entries),
    attempts,
    debug: { next: db.debugLog?.next ?? null, byKind: countBy(entries, 'kind'), entries },
  };
}

function textSummary(report) {
  const { counts, outcomes, reasons, pricing, timingMs, retries, lures, attempts, debug } = report;
  const show = value => JSON.stringify(value);
  const sample = ({ count, min, median, max }) => count ? `${min}/${median}/${max} ms (n=${count})` : 'no samples';
  const lines = [
    `Attempts: ${counts.attempts} (${counts.buys} buy, ${counts.lures} lure); confirmed history orders: ${counts.history}`,
    `  Buy outcomes: ${show(outcomes.buy)}; lure outcomes: ${show(outcomes.lure)}`,
    `  Saved reasons: ${show(reasons)}`,
    `Pricing (copper): ${pricing.changedQuotes}/${pricing.comparedQuotes} compared quotes changed total; ${pricing.overCapQuotes} exceeded a recorded cap.`,
    `  Latest ${Math.min(RECENT, pricing.clues.length)} of ${pricing.clues.length} clues (changes are before → after, not proof of cause):`,
    ...pricing.clues.slice(-RECENT).map(({ attemptID, ...clue }) => `  ${show(attemptID ?? '?')}: ${show(clue)}`),
    'Timing (min/median/max):',
    ...['buyElapsed', 'lureElapsed', 'previewAge', 'previewSearch'].map(field => `  ${field}: ${sample(timingMs[field])}`),
    ...Object.entries(timingMs.calls).map(([api, { dispatch, duration }]) => `  ${show(api)}: dispatch ${sample(dispatch)}; duration ${sample(duration)}`),
    `Retries: ${retries.linkedAttempts} linked attempts, ${retries.savedRechecks} saved rechecks, ${retries.debugRechecks} debug rechecks.`,
    `Lure price sources: ${show(lures.priceSources)} (successful posting does not imply a sale).`,
    ...Object.entries(report.lureMatches).map(([source, { posts, matches, belowMin, growth }]) =>
      posts || belowMin
        ? `Within 5s (${source}): ${matches.length} matches after ${posts} posts; ${growth.length} same-price increases after ${belowMin} below-minimum checks. Correlation only.`
        : `Within 5s (${source}): no eligible lure or below-minimum observations.`),
    `Latest ${Math.min(RECENT, attempts.length)} attempts (oldest first):`,
    ...attempts.slice(-RECENT).map(({ id, itemID, kind, status, stage, reason, elapsedMs, retryOf, recheck, price, priceSource, auctionID }) =>
      `  ${show({ id, itemID, kind, status, stage, reason, elapsedMs, retryOf, recheck, price, priceSource, auctionID })}`),
    `Debug ring: ${debug.entries.length} entries; kinds: ${show(debug.byKind)}`,
    `Latest ${Math.min(RECENT, debug.entries.length)} debug entries (oldest first):`,
    ...debug.entries.slice(-RECENT).map(({ timeMs, kind, operation, itemID, attemptID, retryOf, stage, status, reason }) =>
      `  ${show({ timeMs, kind, operation, itemID, attemptID, retryOf, stage, status, reason })}`),
  ];
  return lines.join('\n');
}

function main(args) {
  const usage = 'Usage: node scripts/diagnostics.mjs [--json] <path-to-Sniper.lua-or-backup>';
  try {
    const { values, positionals } = parseArgs({
      args, options: { json: { type: 'boolean' }, help: { type: 'boolean', short: 'h' } }, allowPositionals: true,
    });
    if (values.help) return console.log(usage);
    if (positionals.length !== 1) throw new Error(usage);
    const { SniperDB } = parseSavedVariables(readFileSync(positionals[0], 'utf8'));
    if (!SniperDB || typeof SniperDB !== 'object') throw new Error('No SniperDB table found');
    const report = summarize(SniperDB);
    console.log(values.json ? JSON.stringify(report, null, 2) : textSummary(report));
  } catch (error) {
    console.error(`Diagnostics failed: ${error.message}`);
    process.exitCode = 1;
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) main(process.argv.slice(2));
