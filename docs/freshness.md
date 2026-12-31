# Stale offers and Auto Scan

In the observed sample, 1 of 22 purchase attempts with a preview at least 1 second old succeeded (4.5%), compared with 23 of 90 younger previews (25.6%). Most scans in the session used one or two watches. `preview.ageMs` is time since Sniper last observed the offer, not the age of the listing or proof that the server still had the supply. The older group is small; item, quantity, and failure reason may explain part of the difference. The sample does not establish a 1-second expiration rule.

## Targeted refresh

The scanner runs one query at a time, including pagination. It ordinarily waits for the configured check delay (default **1,200 ms**) after receiving results before sending the next request. To reveal **Check delay (ms)**, click the **Debug** heading five times in one settings session. The field stays visible for that character. Enter a whole number of milliseconds or leave it blank to restore the default. Even at zero, the scanner waits for Auction House readiness. BUY revalidates against the client cache immediately.

After an ordinary search completes, Auto Scan can overlap response time with the delay **only if the next slot already belongs to the displayed commodity**. It respects both the configured delay since the last search/page request and a minimum of 1 second since the displayed offer was observed. A purchase that finished while the search was in flight can push that start back. At the default delay, a single-watch scan can start its refresh up to 0.2 seconds earlier. With two watches, an older displayed commodity can regain more of the other search's response time when its regular turn comes around. Fast responses or throttling may leave little or no saving.

Ordinary refreshes do not reorder watches, add search slots, or change pagination or Manual Scan. Overlapping response time can increase throughput in eligible slots. The age threshold changes when a background search may start, not whether the player can buy.

**Smaller-order rechecks skip the configured check delay.** Slippage has no added delay. An explicit `COMMODITY_PURCHASE_FAILED` during confirmation starts a 500 ms cooldown, which overlaps any in-flight search. Both paths wait for Auction House readiness. Lure posting is disabled throughout the recheck. Further pages use normal scheduling. A database error can restart the search once (see [recheck diagnostics](diagnostics.md#why-did-a-recheck-wait)). A missing receipt does not trigger a retry, and a fresh **BUY** click is required to place a smaller order.

## Verify the effect before expanding it

- In Auto Scan, compare a single commodity watch with a two-watch list. Confirm the target refresh starts earlier only on its regular turn, with the configured request spacing and Auction House readiness still respected. Confirm BUY still works immediately, including during an in-flight refresh. Repeat with Manual Scan, pagination, a pending lure receipt, and a post-buy cooldown.
- Compare baseline and changed builds on the same watchlists. Group buy attempts by item and requested quantity; compare `preview.ageMs`, `preview.searchMs`, time from click to quote/bid response, and outcomes by reason. Separate cancellations and unknown receipts from server failures. Use debug `check` call timings to verify the refresh interval and watch for more throttle timeouts or drops. The debug log omits ordinary checks with no qualifying supply, so use controlled runs or client-side observation for full pass coverage.
- Keep the current request floor unless live traces show that scheduling, rather than quote latency or disappearing supply, is the bottleneck. Faster search cannot guarantee that an observed offer survives until the purchase reaches the server.
