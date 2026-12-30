# Purchase and Lure Diagnostics

Sniper records per-character purchase and lure diagnostics in `SniperDB.attempts` and confirmed orders in `SniperDB.history`.

To flush logs to disk, run `/reload` or log out, then open:

```text
_forever_/WTF/Account/<account>/<realm>/<character>/SavedVariables/Sniper.lua
```

When reporting a bug or failed purchase, share the relevant entry from `SniperDB.attempts` (and any linked retries) rather than the entire file.

## `SniperDB.attempts`

Each **BUY** activation on an offer creates one `kind = "buy"` entry. Each **Plant Lure** attempt creates one `kind = "lure"` entry, updated through **Post Lure** and the auction receipt. Scans and disabled-button presses do not create entries. Logging itself sends no requests.

- `id`, server `time`, `itemID`, `name`, `auto`, limits, and `money` describe the click. All prices and totals are integer copper.
- `preview` records the displayed offer, its `ageMs` since observation, and the search duration `searchMs`.
- Commodity snapshots include `aggression`, `stackSize` when available for a non-maximum preset, and `buyPercent` when matching supply exceeded the selected threshold. `available` is the qualifying supply before purchase limits.
- `refreshed` records a change that occurred during a mouse press.
- `current` and `market` record the cached order and lowest observed price at validation, including rejected supply.
- `quote` records the server's unit price and total alongside funds and limits at quote time.
- `events` preserves event names, stages, milliseconds from BUY, and the first two arguments (`a`, `b`), including native error codes, UI messages, and mismatched receipts. These can include other Auction House activity; they are context, not proof of the cause.
- `status`, final `stage`, `reason`, `message`, `apiError`, and `elapsedMs` summarize the outcome. A pending attempt becomes `success`, `failed`, `cancelled`, or `unknown`. A missing receipt or interrupted submission is **not** proof the transaction failed—check your mail or active auctions before retrying.
- `failureCache` is a best-effort snapshot of local listings at purchase failure, not a fresh server search.
- After slippage, `recheck` shows the follow-up search, and `retryOf` on the next retry points to the earlier attempt ID.
- Lures progress through `click`, `queued`, `prepare`, `ready`, `validate`, and `post`. `price` is the listing price in copper, `priceSource` is `lurePrice` or `maxPrice`, and `market` is the last observed scan price if available. Validation records the item type (`commodity`), bag and slot, duration setting, deposit, and available funds (`depositMoney`). Timed events show readiness, the posting click, the API request, any native warning, and the receipt. `auctionID` identifies the created auction when supplied; a successful posting does not imply a sale.

## `SniperDB.history`

`SniperDB.history` holds successful orders: `time`, `itemID`, optional `auctionID`, `quantity`, `total`, and `levels` (each with `unitPrice` and `quantity`). All amounts are integer copper.

- Session averages use the confirmed total spent divided by units bought, rounded to the nearest copper.
- For multi-unit purchases, `levels` describes the observed tiers at quote request, not an itemized receipt. If the quoted total differs, `levels` is left empty rather than recording a breakdown that no longer adds up.
