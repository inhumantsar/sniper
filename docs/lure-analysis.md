# What followed a lure?

In one character’s saved history, **33 of 119 confirmed lure posts** were followed within five seconds by a same-item match reconstructed from a BUY preview. Separately, **seven of 19 saved below-Min Qty rechecks** were followed within five seconds by a BUY preview with more units at the same lowest price. These are observed sequences, not evidence that a lure caused a listing or that another seller intended to bait buyers.

## Data and timing

The primary SavedVariables file had 829 attempts: 130 lure attempts and 699 BUY attempts. Of the lure attempts, 119 successfully posted one commodity unit, eight failed, and three were cancelled. The `.bak` file’s 695 attempts were an exact prefix of the primary file’s attempts, so they were not counted twice. Neither file contained `debugLog`. The analysis used no `history` records: they show completed purchases, not when a match first appeared or whether a lure sold.

To reproduce, parse `SniperDB` as literal Lua table data **without executing the file**. Process `attempts` by increasing `id`. Use `uptime` and the saved millisecond offsets for relative timing. `time` is whole-second server time at the click, not the post or the scan timestamp. To avoid comparing across a likely clock reset, start a new clock segment if `time` or `uptime` goes backwards, or if adding a row makes the segment’s range of `time - uptime` wider than 1.1 seconds. Compare only within a segment. This is a conservative clock check, not a logged session identifier.

The relevant field writers are in [Attempts.lua](../Sniper/Attempts.lua), [Lure.lua](../Sniper/Lure.lua), [Scanner.lua](../Sniper/Scanner.lua), and [Model.lua](../Sniper/Model.lua). For the legacy `attempt.recheck` writer, see `searchResult` in `git show 2ff82ea:Sniper/Scanner.lua`.

## Confirmed post → same-item match

1. Take a `kind = "lure"`, `status = "success"`, `submitted = true` attempt with exactly one `AUCTION_HOUSE_AUCTION_CREATED` event. The anchor is `uptime + event.ms / 1000`, not Plant or Post click time.
2. For a later BUY attempt with the same `itemID`, use a `preview` of that item whose order met the BUY attempt’s Min Qty (default 1 if absent). Require `preview.ageMs` and `preview.searchMs`. Estimate when the offer was seen as `buy.uptime - preview.ageMs / 1000`, and subtract `preview.searchMs / 1000` again to estimate its search start.
3. Assign each preview to the latest same-item receipt strictly before the estimated observation, and require the search to have started strictly after that receipt. Keep the earliest qualifying preview per receipt. Count gaps of at most five seconds, and repeat with 30 seconds to show how much the result depends on the window. Compare the lowest recorded `preview.levels` price with the lure price; do not require equality for a same-item match.

| Receipt-to-preview window | Lures with a match | Linked BUY succeeded | Lowest preview price: below / equal / above lure |
| --- | ---: | ---: | ---: |
| 5 seconds | 33 / 119 (27.7%) | 8 / 33 | 4 / 27 / 2 |
| 30 seconds | 59 / 119 (49.6%) | 14 / 59 | 14 / 41 / 4 |

The five-second matches appeared 0.72–4.99 seconds after the receipt (median 3.56 seconds). Thirty of their BUY clicks also fell within five seconds; the other three are inside the window only by reconstructed preview age. Of the 25 linked BUYs that did not succeed, 12 failed for slippage, 11 returned `purchase_failed`, one had insufficient funds, and one had no qualifying supply at validation. The lure attempts’ saved Plant-time market price was above the lure price in all 33 cases, but this was the last cached price at Plant, not a fresh control observation just before posting.

Two anonymized examples:

- **Item A:** a one-unit post was confirmed. About 2.12 seconds later, the preview showed 20 units at the lure price; BUY succeeded.
- **Item B:** about 0.72 seconds after confirmation, the preview showed 11 units at a price *above* the lure price, but within the watch’s Max Price. BUY then failed for slippage. This was a same-item match, not an observed undercut.

The scanner excludes its own listings from qualifying supply, so the matching units are not simply our posted unit counted as a match. A receipt confirms a listing, not a sale. A BUY preview records availability as seen by the client, not when those units were listed or why. This proxy misses matches that nobody clicked, and preview age can retain the original observation time when settings rebuild a cached offer. The ratios above describe this saved history, not the probability of getting a match after planting a lure.

## Below Min Qty → more units at the same price

The file held 227 legacy post-slippage rechecks. Nineteen explicitly said `Supply below Min Qty.` with positive `order.available` below the failed BUY’s recorded `minQty`. All 19 saw one unit (18 with Min Qty 2, one with Min Qty 22). No logged BUY validation or failure-cache snapshot in this file showed positive availability below its attempt’s Min Qty. `available` matters here: a small requested `quantity` can be due to a retry cap or a quantity rule, not scarce supply.

The rejected rechecks lack an observation timestamp, so use an interval, not a guessed time:

1. Use the failed slippage BUY’s end, `uptime + elapsedMs / 1000`, as the earliest the recheck could have completed. Require the rejected recheck’s `levels` to sum to its `available`, with a tier at its lowest `market` price. This makes the starting quantity at that exact price known.
2. Find a later same-item BUY preview in the same clock segment with the same recorded Max Price and Min Qty, and a matching order of at least Min Qty. Require its original search to have started after the failed BUY ended. The failed BUY removed the old offer, and the scanner uses one search slot: a saved rejected recheck for that item completes before a subsequent matching search of the same item. Do not use a cached failure snapshot as a fresh search.
3. Require the later BUY’s **click** to be within five seconds of the failed BUY’s end. That bounds the full interval even if the preview retained an older observation time. Keep the first qualifying follow-up by BUY attempt ID per rejected recheck whose lowest price is unchanged and whose `levels` quantity at that exact price exceeds the baseline. Later levels may be capped, so treat their quantities as lower bounds on supply.

**Seven of 19** met these criteria. Nine had a comparable BUY preview in the bounded window: seven showed same-price growth and two did not. In one of the two, the original price tier still held one unit while two cheaper units appeared. The other ten had no comparable preview in the window, which does not establish that supply stayed low. For the seven positive cases, the upper bounds on the gaps were 3.15–4.81 seconds, and two linked BUYs succeeded. No same-item lure receipt was recorded from five seconds before the failed BUY’s end through the follow-up click for those seven cases.

| Anonymized case | Observed units at the unchanged price | Gap (upper bound) | Follow-up BUY |
| --- | ---: | ---: | --- |
| Item A | 1 → 9 | 3.15 s | Succeeded |
| Item B | 1 → 51 | 3.85 s | Failed for slippage |
| Item C | 1 → at least 12 | 4.81 s | Succeeded; preview showed 16 qualifying units but requested 12 |

A one-unit listing followed by a larger quantity can be consistent with another player’s lure. Ordinary sellers using the same price, repricing, or an updated client view could produce the same pattern. The saved commodity tiers aggregate supply and do not identify sellers. The rechecks were triggered by slippage, not systematic sampling, so seven of 19 is not an estimate of how often other players plant lures.

For a future capture, enable the [debug log](diagnostics.md#optional-debug-log). Use the receipt/result and timestamped `check`/`recheck` entries within one session; include qualifying checks whether or not BUY was clicked. Keep the bounded ring’s coverage in mind. A more complete timeline can strengthen the ordering, but still cannot establish seller intent or measure a causal effect without comparable observations when no lure was posted.
