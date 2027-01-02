# Purchase and Lure Diagnostics

Sniper records per-character purchase and lure diagnostics in `SniperDB.attempts` and confirmed orders in `SniperDB.history`.

To flush logs to disk, run `/reload` or log out, then open:

```text
_forever_/WTF/Account/<account>/<realm>/<character>/SavedVariables/Sniper.lua
```

When reporting a bug or failed purchase, share the relevant entry from `SniperDB.attempts` (and any linked retries) rather than the entire file.

For offline review, see the [diagnostics script](diagnostics-tool.md), [lure analysis](lure-analysis.md), and [offer freshness notes](freshness.md). Check the character and file modification time first. A crash can discard everything since the last save; `.bak` is an earlier snapshot, not a second set of attempts.

Treat suspected **competing lures as buying opportunities**. If another player posts the lure, you can buy the additional supply without putting up your own item or paying a posting deposit. See [how to interpret lure patterns](diagnostics-tool.md#five-second-lure-patterns).

## Optional debug log

Before reproducing an issue, open the cog or **Settings → AddOns → Sniper**, then check **Debug → Enable logging**. Logging is off by default. Unchecking it stops new debug entries without deleting the ones already saved. The existing attempt and purchase histories are independent of this setting.

`SniperDB.debugLog.entries` holds the last 1,000 entries per character. Before it fills, read from slot 1. Once full, start at `SniperDB.debugLog.next` (the oldest entry), read through slot 1000, then wrap to slot 1. Each `timeMs` is an estimated Unix timestamp in milliseconds: Sniper anchors the client's precise clock to whole-second server time at load. Use differences within a session for timing.

- `check` records each completed check with supply at or below **Max Price**, even when **Min Qty** prevents a match. It includes the market price, limits, and order snapshot. Settings changes can also trigger a local check.
- `buy` and `result` share an `attemptID`. Compare `preview`, `current`, and `quote` to see what changed. `quoteDelta` is the quoted total minus the requested total in copper; `maxTotal` is the ceiling for that quantity. The result includes the outcome, native events, API errors, and any failure cache.
- `settlement` shares the commodity BUY's `attemptID`. Compare `previewTotal`, `currentTotal` and `quoteTotal` with `confirmBefore`, `confirmAfter`, `unkeyedSuccess`, `keyedReceipt` and `moneyUpdates`. Each balance sample has `timeMs`, `money` and signed `delta` in copper relative to `confirmBefore` (a debit is negative). `confirmCallOK` means the API call returned without an exception, not that it succeeded. The log keeps up to eight `PLAYER_MONEY` samples through two seconds after the result, stopping earlier on another BUY or when logging is turned off. `moneyUpdatesDropped` counts overflow. A `competingEvent` flags possible interference, but even without that flag other activity can change the balance. Do not treat a wallet delta as a receipt.
- `plant`, `post`, and `result` with `operation = "lure"` share an `attemptID`. A single click records the target, price, and price source in `plant`, then the validated bag slot, item type, duration, and deposit in `post`. Validation failures can end without a `post` entry. The result includes native warnings and errors, posting time, and the auction ID when supplied. A successful listing is not a sale.
- `recheck` links to the failed purchase via `retryOf`. Compare `failedQty` with the new order and its retry cap. Empty, failed, and cancelled rechecks are logged too.
- `calls` lists outgoing Auction House requests, including each search page. `dispatchMs` measures the API call itself; `durationMs` includes the wait for a matching response, cancellation, error, or timeout. Native errors can belong to other activity and are context, not necessarily the cause.

### Supply indicator

`check` and `recheck` entries capture the current Supply window. `buy` and `plant` capture it at click time; related `post`, `settlement`, and `result` entries repeat that snapshot when available.

- `supplyTrend`: unrounded signed percentage change over the observed span, omitted until the indicator has a valid value. The fitted series starts at the oldest retained depth and applies additions and likely sales at the cheapest levels. Deeper removals are ignored, so the trend can differ from changes in raw depth.
- `supplyDepth`: latest available units or buyout listings across the ten lowest price levels, independent of Max Price. Omitted when there are no samples.
- `supplySamples`: number of samples still in the rolling window, including scans that did not qualify for a `check` entry.
- `supplySpan`: seconds between the oldest and newest retained samples, or zero with fewer than two samples.

### Why did a recheck wait?

Inspect `dispatch` on a debug `recheck` entry, not the API call’s `dispatchMs`. For both slippage and explicit confirmation failures, the timeline starts at `triggerTimeMs`, before any cancellation. `queuedTimeMs` marks when Sniper queued the retry. The first search starts at `calls[1].timeMs` if it was sent.

- `firstCheckTimeMs` and `firstCheckReady` record the first readiness check for this search. `addonWaitMs` includes cancellation, any in-flight query and the intentional `cooldownMs` (500 after a rejected confirmation, 0 after slippage). Those waits can overlap. If cancelled before checking, it measures time to cancellation instead.
- `ahUnavailableMs` estimates time from a negative first check until the first positive check (`readyTimeMs`) or the end of the wait (`endTimeMs`). `deferredFrames` counts update frames that ended with the recheck still waiting, including frames spent behind another query.
- `throttleReadyEventSupport` reports registration for the native system-ready and specific-search-ready events. `throttleReadyEvents` holds the first eight notifications and timestamps; `throttleReadyEventCount` counts all notifications during the wait. They can refer to other requests, so use them to corroborate readiness checks, not as proof of a cooldown.

For example, a first check that returns false immediately followed by a positive check 500 ms later points to AH throttling. A first check that occurs 500 ms late and returns true is expected after a rejected confirmation. Missing checks are not evidence that the AH was ready. See the [report example](diagnostics-tool.md#recheck-timing).

**Database errors:** `AUCTION_HOUSE_SHOW_ERROR` code 10 (`DatabaseError`) has no request ID. During a recheck, Sniper records the native event and message, then allows 500 ms for matching results. If none arrive, it restarts the search from page one once, subject to AH readiness. The interrupted call ends with `database_error_retry`; its duration includes the grace period. Use `events[].timeMs` for the actual error time. Both calls appear in the same `recheck` record.

If the AH stays busy for 1.5 s after the error, or the replacement also reports a database error without results during the grace period, the recheck ends with `database_error`. A silent replacement times out after 1.5 s (`search_timeout`); an initial search with no error or response retains the 12 s timeout.

## `SniperDB.attempts`

Each **BUY** activation on an offer creates one `kind = "buy"` entry. Each **Post Lure** activation creates one `kind = "lure"` entry, updated through the auction receipt. Scans and disabled-button presses do not create entries. Logging itself sends no requests.

- `id`, server `time`, `itemID`, `name`, `auto`, limits, and `money` describe the click. All prices and totals are integer copper.
- `preview` records the displayed offer, its `ageMs` since observation, and the search duration `searchMs`.
- Commodity snapshots include `aggression`, `stackSize` when available for a non-maximum preset, and `buyPercent` when matching supply exceeded the selected threshold. `available` is the qualifying supply before purchase limits.
- `refreshed` records a change that occurred during a mouse press.
- `current` and `market` record the cached order and lowest observed price at validation, including rejected supply.
- `quote` records the server's unit price and total alongside funds and limits at quote time.
- `events` preserves event names, stages, milliseconds from BUY, and the first two arguments (`a`, `b`), including native error codes, UI messages, and mismatched receipts. These can include other Auction House activity; they are context, not proof of the cause.
- `status`, final `stage`, `reason`, `message`, `apiError`, and `elapsedMs` summarize the outcome. A pending attempt becomes `success`, `failed`, `cancelled`, or `unknown`. A missing receipt or interrupted submission is **not** proof the transaction failed—check your mail or active auctions before retrying.
- `failureCache` is a best-effort snapshot of local listings at purchase failure, not a fresh server search.
- After slippage or an explicit `COMMODITY_PURCHASE_FAILED` during confirmation, `recheck` shows the follow-up search, and `retryOf` on the next retry points to the earlier attempt ID. See [four timed retry traces](retry-traces.md).
- Lures progress through `click`, `prepare`, and `post` in one click. `LURE_READY` and `POST_CLICK` no longer represent separate interactions. Older captures may include `queued`, `ready`, and `validate` stages. `price` is the listing price in copper, `priceSource` is `lurePrice` or `maxPrice`, and `market` is the last observed scan price if available. Validation records the item type (`commodity`), bag and slot, duration setting, deposit, and available funds (`depositMoney`). Check `POST_SUBMITTED`, any `POST_WARNING`, and the receipt before interpreting the outcome.

## `SniperDB.history`

`SniperDB.history` holds successful orders: `time`, `itemID`, optional `auctionID`, `quantity`, `total`, and `levels` (each with `unitPrice` and `quantity`). All amounts are integer copper.

- For commodity orders, history and session averages use the accepted quote, not an independently verified wallet debit. The average is rounded to the nearest copper.
- For multi-unit purchases, `levels` describes the observed tiers at quote request, not an itemized receipt. If the quoted total differs, `levels` is left empty rather than recording a breakdown that no longer adds up.
