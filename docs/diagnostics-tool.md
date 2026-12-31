# Read-only SavedVariables diagnostics

From the repository root, pass the character's `SavedVariables/Sniper.lua` (or its `.bak` file) to Node.js. The script has no third-party dependencies and does not execute Lua or write to the game files. Use `/reload` or log out first if you need the latest in-game records on disk.

```sh
node scripts/diagnostics.mjs '/path/to/SavedVariables/Sniper.lua'
node scripts/diagnostics.mjs --json '/path/to/SavedVariables/Sniper.lua.bak'
```

The text report shows attempt counts, buy and lure outcomes, failure reasons, pricing changes, timing ranges, retry counts, lure price sources, and a debug-ring overview. It shows up to ten recent attempts, pricing clues, and debug entries in each section, oldest first within the sample. The confirmed history count is separate from the attempt count; a successful lure posting does not imply a sale.

- **Pricing:** all prices and totals are copper. Snapshot changes are `[before, after]`: `clickRefresh` compares preview to the mouse-press refresh, `validation` compares preview to the validated order, and the cached changes compare validation to the local cache at failure. `quoteDelta` is the quoted total minus the current order's total; `maxTotal` is the quantity times the quote-time per-unit limit. A changed quote can be within limits. Missing snapshots are not treated as zero, and cache changes are clues, not proof of the failure's cause.
- **Timing and retries:** timings are in milliseconds and omit missing observations. `dispatch` measures the API call itself; `duration` includes the wait for a response or other completion. The original attempt can have `recheck` data even if no subsequent click with `retryOf` was saved.
- **Debug ring:** entries follow the saved slot order, not a timestamp sort. If there are no entries, optional logging may not have been enabled when the file was saved. See [Purchase and Lure Diagnostics](diagnostics.md) for what is recorded and how to enable logging.

## Recheck timing

To isolate the wait **before** the first search from its response time, use the JSON report (example with `jq`):

```sh
node scripts/diagnostics.mjs --json '/path/to/SavedVariables/Sniper.lua' |
  jq '.debug.entries[] | select(.kind == "recheck" and .dispatch) |
      {retryOf, reason, dispatch, calls, events}'
```

Compare `dispatch.addonWaitMs` (including any intentional `cooldownMs`) with `dispatch.ahUnavailableMs` and `calls["1"].durationMs`. For `database_error_retry`, inspect the timestamped `events` and the replacement search in `calls`. A cancelled or timed-out wait may have no search. Older captures lack `dispatch` and are skipped here. See [how to interpret readiness observations](diagnostics.md#why-did-a-recheck-wait).

## Five-second lure patterns

`lureMatches.saved` reconstructs clicked previews and conservative recheck intervals from attempts, as in the [case study](lure-analysis.md). `lureMatches.debug` uses fresh `SendSearchQuery` checks, including unclicked matches. Do not add their counts: their coverage overlaps. In the JSON examples, `timeMs` is the follow-up observation in client uptime milliseconds for saved attempts and estimated epoch milliseconds for debug entries.

- `matches` links the latest confirmed same-item post to the first qualifying match from a search started afterward. Compare `postPrice` to `matchPrice`; a match need not be at the lure price.
- `growth` compares the latest fully observed below-Min Qty baseline with later checks of the same item under the same limits. It follows the baseline's lowest price, not total supply. For debug checks this tier can grow even if a cheaper listing appears or the new quantity is still below Min Qty (`matched: false`). For saved attempts the lowest price must remain unchanged and `gapMs` is an upper bound. `toAtLeast` may be capped by the requested order size. A missing tier cannot establish growth. Neither pattern proves seller intent.

When reviewing a capture, distinguish matches after **your own confirmed posts** from **possible competing-lure opportunities**. For the latter, look for rapid growth at the same price without a nearby post of your own. Report the quantity change, elapsed time, and BUY outcome separately: a missed purchase is still evidence of an opportunity. If the source is unclear, leave it unattributed.

The `growth` detector only starts **below** Min Qty. With Min Qty set to 2, a rise from 2 to 36 units at the same price is worth noting manually even though the report won’t flag it.

## Programmatic use

`--json` writes a single JSON object to stdout. Use `attempts` (in saved slot order) and `debug.entries` (oldest first) for full saved attempt and debug records, `pricing.clues` for derived comparisons keyed by `attemptID`, and `timingMs`, `retries`, and `lures` for aggregates. Nested Lua tables in the records, including `events`, `calls` and `levels`, keep their 1-based keys rather than becoming zero-based arrays. JSON can include item names, times and native messages; review or redact relevant excerpts before sharing, and don't commit output dumps.

The module also exports these functions; importing it does not run the CLI:

- `parseSavedVariables(source: string)`: Returns a null-prototype object keyed by global assignment (for example, `result.SniperDB.attempts[1]`). Lua tables are also null-prototype objects; `nil` maps to `null`. This is a literal-data parser, not a Lua interpreter. Unsupported or malformed input throws a `SyntaxError` with its line and column; keys that would collide in a JavaScript object are rejected rather than overwritten.
- `chronologicalRing(debugLog)`: Takes `result.SniperDB.debugLog` (`{ next, entries }` with 1-based slots, or `null`/`undefined`) and returns saved entry records in a new array, oldest first. Missing slots are skipped; an invalid or missing cursor falls back to slot order starting at 1.
