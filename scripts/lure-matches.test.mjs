import assert from 'node:assert/strict';
import { test } from 'node:test';
import { lureMatches } from './lure-matches.mjs';

const post = { itemID: 1, operation: 'lure', kind: 'result', status: 'success', submitted: true,
  attemptID: 10, timeMs: 1000, price: 99 };
function check(timeMs, quantity, unitPrice = 100) {
  return { itemID: 1, kind: 'check', reason: quantity < 3 ? 'below_min_qty' : 'match',
    timeMs, minQty: 3, maxPrice: 200, calls: { 1: { api: 'SendSearchQuery', timeMs: timeMs - 100 } },
    order: { available: quantity, quantity, levels: { 1: { unitPrice, quantity } } } };
}

test('only the latest successful post gets the first fresh same-item match through 5 seconds', () => {
  const { debug } = lureMatches([], [post, { ...post, timeMs: 1500, attemptID: 11 },
    { ...post, status: 'failed', timeMs: 1510 }, check(1550, 5), { ...check(2000, 3), itemID: 2 },
    { ...check(3000, 3), calls: undefined }, check(6500, 6), check(6600, 4)]);
  assert.equal(debug.posts, 2);
  assert.equal(debug.matches.length, 1);
  const match = debug.matches[0];
  assert.deepEqual([match.postID, match.gapMs, match.postPrice, match.matchPrice], [11, 5000, 99, 100]);
  assert.equal(lureMatches([], [post, check(6001, 4)]).debug.matches.length, 0);
});

test('compare quantities at the original tier, not total supply or a settings refresh', () => {
  const later = check(6000, 3, 80);
  later.order.levels[2] = { unitPrice: 100, quantity: 4 };
  later.order.available = later.order.quantity = 7;
  const { debug } = lureMatches([], [check(1000, 1), check(2000, 5, 90),
    { ...check(3000, 7), calls: undefined }, { ...check(4000, 3), maxPrice: 201 }, later]);
  assert.equal(debug.growth.length, 1);
  const hit = debug.growth[0];
  assert.deepEqual([hit.from, hit.toAtLeast, hit.price, hit.gapMs], [1, 4, 100, 5000]);
  const capped = check(1000, 1);
  capped.order.available = 2;
  assert.equal(lureMatches([], [capped, check(1200, 5)]).debug.belowMin, 0);
  assert.equal(lureMatches([], [check(1000, 1), check(2000, 2)]).debug.growth[0].matched, false);
  assert.equal(lureMatches([], [check(1000, 1), check(6001, 4)]).debug.growth.length, 0);
});

test('saved attempts use receipt-to-preview time and a conservative failure-to-click bound', () => {
  const lure = { ...post, id: 10, kind: 'lure', uptime: 9, time: 109,
    events: { 1: { event: 'AUCTION_HOUSE_AUCTION_CREATED', ms: 500 } } };
  const failed = { id: 11, itemID: 1, uptime: 10, time: 110, minQty: 3, maxPrice: 200,
    reason: 'slippage', elapsedMs: 200, recheck: { message: 'Supply below Min Qty.', order: check(0, 1).order } };
  const buy = { id: 12, itemID: 1, uptime: 15.2, time: 115, minQty: 3, maxPrice: 200,
    preview: { ...check(0, 5).order, itemID: 1, searchMs: 200, ageMs: 800 } };
  const { saved } = lureMatches([lure, failed, buy], []);
  assert.equal(saved.matches[0].gapMs, 4900);
  assert.equal(saved.growth[0].gapMs, 5000);
  assert.equal(lureMatches([failed, { ...buy, uptime: 15.201 }], []).saved.growth.length, 0);
  assert.equal(lureMatches([lure, { ...buy, time: 500 }], []).saved.matches.length, 0);
});
