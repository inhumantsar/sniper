# Slippage → successful purchase: four traces

These are recorded commodity retries, not simulated timings. All prices are in copper, with a ceiling of **400 per unit**. Times are relative to the first BUY; `–` means the local work is grouped into the adjacent event, not a measured zero. Each retry needs a second player action.

The click gap is `round(1000 × (retry.uptime − original.uptime))`. The estimated scheduling wait is that gap minus the first attempt's `elapsedMs` and the retry preview's `searchMs` and `ageMs`. This reconstruction assumes the recheck is the preview actually clicked, with no intervening refresh. Quote and receipt offsets come from `events[].ms`. They include server and client processing, not just the time spent inside an API function. The recorded purchase total is the accepted quote, not an independent measurement of gold deducted.

## More supply, smaller order: Mageweave #707 → #708

| Total time | Step time | Description |
| ---: | ---: | --- |
| 0 ms | – | BUY. `S.Order` finds 20 qualifying units. The 80% rule selects 16 at 400. |
| 0 ms | – | `StartCommoditiesPurchase` requests a quote for 16. |
| 186 ms | 186 ms | `COMMODITY_PRICE_UPDATED`: 7,150 exceeds the 6,400 ceiling. |
| 186 ms | – | `S.ApplyQuote` rejects it. `finish` snapshots the cache, calls `CancelCommoditiesPurchase` and queues a recheck. |
| 1,394 ms | ~1,208 ms | `S.Tick` finds the AH ready and calls `SendSearchQuery`. |
| 1,538 ms | 144 ms | Results: 65 qualify. Supply still covers 16, so cap the retry at half the failed order: 8. |
| 2,224 ms | 686 ms | Second BUY. Revalidate and request 8. |
| 2,396 ms | 172 ms | Quote: 3,200, exactly the ceiling. |
| 2,396 ms | – | `ConfirmCommoditiesPurchase` submits the order. |
| 3,664 ms | 1,268 ms | `COMMODITY_PURCHASE_SUCCEEDED`. `S.Record` adds 8 Mageweave. |

## Supply drops and the quote rises again: Mageweave #715 → #716

| Total time | Step time | Description |
| ---: | ---: | --- |
| 0 ms | – | BUY. Of 79 qualifying units, 80% rounded up is 64. Request the quote; preview 17,280. |
| 153 ms | 153 ms | Quote: 26,409 exceeds the 25,600 ceiling. |
| 153 ms | – | Cancel and queue a fresh search. |
| 1,355 ms | ~1,202 ms | Send the recheck. |
| 1,640 ms | 285 ms | Only 13 qualify. Supply is below 64, so use 80% rounded up to 11, without halving again. |
| 1,945 ms | 305 ms | Second BUY. Revalidate and request 11; preview 2,970. |
| 2,277 ms | 332 ms | Quote rises to 3,686, still below the 4,400 ceiling. |
| 2,277 ms | – | Confirm the changed quote. |
| 3,483 ms | 1,206 ms | Purchase succeeds. Record 11 Mageweave. |

## Two receipt events: Runecloth #762 → #763

| Total time | Step time | Description |
| ---: | ---: | --- |
| 0 ms | – | BUY. Request 7 of 9 qualifying units; preview 707. |
| 173 ms | 173 ms | Quote: 3,059 exceeds the 2,800 ceiling. |
| 173 ms | – | Cancel and queue the recheck. |
| 1,375 ms | ~1,202 ms | Send the fresh search. |
| 1,573 ms | 198 ms | Now 47 qualify. Halve 7 and round down to 3. |
| 2,018 ms | 445 ms | Second BUY. Revalidate and request 3. |
| 2,228 ms | 210 ms | Quote: 303, matching the preview. Confirm immediately. |
| 3,479 ms | 1,251 ms | `AUCTION_HOUSE_PURCHASE_COMPLETED` arrives. This generic event does not finalize a commodity order. |
| 3,502 ms | 23 ms | `COMMODITY_PURCHASE_SUCCEEDED` arrives. Record 3 Runecloth. |

## Slow initial quote: Runecloth #786 → #787

| Total time | Step time | Description |
| ---: | ---: | --- |
| 0 ms | – | BUY. The preview is already 1,475 ms old. Request 14 of 20 units; preview 1,414. |
| 658 ms | 658 ms | Quote: 7,019 exceeds the 5,600 ceiling. |
| 658 ms | – | Cancel and queue the recheck. |
| 1,865 ms | ~1,207 ms | Send the fresh search. |
| 2,132 ms | 267 ms | Only 4 qualify. Applying 70% and rounding up gives 3. |
| 2,476 ms | 344 ms | Second BUY. Revalidate and request 3. |
| 2,882 ms | 406 ms | Quote: 303, matching the preview. Confirm immediately. |
| 4,160 ms | 1,278 ms | `COMMODITY_PURCHASE_SUCCEEDED` arrives. Record 3 Runecloth. |

Across all seven successful retry chains in this historical sample, the estimated wait before the fresh search was **1,200–1,208 ms**, separate from the time the AH took to answer. Sniper now skips that scan interval, with no added delay for slippage and a 500 ms cooldown for explicit confirmation failures.

In a later capture, the seven slippage rechecks still took **503–513 ms** to start. That gap alone doesn’t tell us whether the AH was busy. In a new capture, subtract the failed `result.timeMs` from the linked `recheck.calls[1].timeMs` and compare the gap to the [readiness observations](diagnostics.md#optional-debug-log). The search’s `durationMs` starts *after* that gap.
