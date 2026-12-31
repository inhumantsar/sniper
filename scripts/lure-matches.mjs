// Keep the two sources separate: debug checks include unclicked offers, while
// an attempt can only tell us about its own preview and any saved recheck.
const windowMs = 5000;
const values = table => Object.values(table ?? {});

function* savedObservations(attempts) {
  let previous, low, high;
  for (const a of attempts) {
    if (![a.uptime, a.time, a.itemID].every(Number.isFinite)) continue;
    const offset = a.time - a.uptime;
    if (!previous || a.uptime < previous.uptime || a.time < previous.time
        || Math.max(high, offset) - Math.min(low, offset) > 1.1) {
      yield { reset: true };
      low = high = offset;
    }
    low = Math.min(low, offset);
    high = Math.max(high, offset);
    previous = a;
    const click = Math.round(a.uptime * 1000);
    const base = { itemID: a.itemID, id: a.id, min: a.minQty ?? 1, max: a.maxPrice };
    if (a.kind === 'lure') {
      const receipts = values(a.events).filter(e => e?.event === 'AUCTION_HOUSE_AUCTION_CREATED');
      if (a.status === 'success' && a.submitted && receipts.length === 1 && Number.isFinite(receipts[0].ms)) {
        yield { ...base, post: a.price, time: click + receipts[0].ms };
      }
      continue;
    }
    const p = a.preview;
    if (p?.itemID === a.itemID && p.quantity >= base.min && p.ageMs >= 0 && p.searchMs >= 0) {
      const time = click - p.ageMs;
      yield { ...base, time, start: time - p.searchMs, order: p, match: true, click, status: a.status };
    }
    // No observation timestamp: the actual recheck must have happened later
    // than this failure. Bound the gap using the next BUY click, not its preview.
    if (['slippage', 'purchase_failed'].includes(a.reason) && a.recheck?.message === 'Supply below Min Qty.'
        && Number.isFinite(a.elapsedMs)) {
      yield { ...base, time: click + a.elapsedMs, order: a.recheck.order, below: true };
    }
  }
}

function* debugObservations(entries) {
  let previous = 0;
  for (const e of entries) {
    if (!Number.isFinite(e.timeMs) || !e.itemID) continue;
    if (e.timeMs < previous) yield { reset: true };
    previous = e.timeMs;
    const base = { itemID: e.itemID, time: e.timeMs };
    if (e.kind === 'result' && e.operation === 'lure' && e.status === 'success' && e.submitted) {
      yield { ...base, id: e.attemptID, post: e.price };
    } else if (e.kind === 'check' || e.kind === 'recheck') {
      // Local settings changes can produce checks without a fresh AH search.
      const search = values(e.calls).find(c => c?.api === 'SendSearchQuery');
      if (!Number.isFinite(search?.timeMs) || search.timeMs > e.timeMs || !e.order) continue;
      yield { ...base, order: e.order, min: e.minQty, max: e.maxPrice, start: search.timeMs,
        match: ['match', 'retry_reduced', 'supply_decreased'].includes(e.reason), below: e.reason === 'below_min_qty' };
    }
  }
}

function correlate(observations) {
  const result = { posts: 0, matches: [], belowMin: 0, growth: [] };
  const posts = new Map(), lows = new Map();
  for (const e of observations) {
    if (e.reset) { posts.clear(); lows.clear(); continue; }
    const { itemID, time, order } = e;
    if (e.post > 0) {
      posts.set(itemID, e);
      result.posts++;
      continue;
    }
    if (!order || order.auctionID || !(order.available > 0)) continue;
    const tiers = values(order.levels).filter(t => t?.unitPrice > 0 && t.quantity > 0);
    const first = tiers[0]; // S.Order supplies tiers in ascending price order.
    if (!first) continue;
    const post = posts.get(itemID);
    if (post && e.match && e.start > post.time && time - post.time <= windowMs) {
      result.matches.push({ itemID, postID: post.id, postPrice: post.post, matchPrice: first.unitPrice,
        gapMs: time - post.time, timeMs: time, buyID: e.id, buyStatus: e.status });
      posts.delete(itemID);
    }
    const low = lows.get(itemID);
    // Legacy timing is indirect, so require the lowest price to be unchanged.
    // For timestamped checks we can follow the same tier even under a new low.
    const tier = e.click == null ? tiers.find(t => t.unitPrice === low?.price) : first;
    if (low && e.start > low.time && (e.click ?? time) - low.time <= windowMs
        && e.min === low.min && e.max === low.max && tier?.unitPrice === low.price && tier.quantity > low.units) {
      result.growth.push({ itemID, price: low.price, from: low.units, toAtLeast: tier.quantity,
        gapMs: (e.click ?? time) - low.time, timeMs: time, matched: e.match,
        recheckOf: low.id, buyID: e.id, buyStatus: e.status });
      lows.delete(itemID);
    }
    // A capped baseline would make an unchanged tier look like growth.
    if (e.below && order.available < e.min && tiers.reduce((n, tier) => n + tier.quantity, 0) === order.available) {
      lows.set(itemID, { ...e, price: first.unitPrice, units: first.quantity });
      result.belowMin++;
    }
  }
  return result;
}

export function lureMatches(attempts, entries) {
  return { saved: correlate(savedObservations(attempts)), debug: correlate(debugObservations(entries)) };
}
