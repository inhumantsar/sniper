# Changelog

## [Unreleased]

## [0.4.1] - 2027-01-02

- Count only removals at the lowest price or across cleared cheaper levels as likely sales in the Supply trend. Ignore deeper cancellations and newly exposed levels.

## [0.4.0] - 2027-01-01

- Include supply trend, depth, sample count, and observed time span in debug logs for checks, purchases, and lures.

- Updated the Supply tooltip to highlight fast-growing supply.

- Moved the remaining purchase limit to the item tooltip so the Supply header and cells explain only the trend.
- Replaced Max Qty with a color-coded supply trend across the ten lowest price levels, independent of Max Price. Click the indicator to edit the purchase limit. The default three-minute window is adjustable in Debug.
- Show estimated supply change over the observed window after 10 samples per item, without a minimum wait. Limit declines to 100%.

## [0.3.2] - 2027-01-01

- Open Sniper anywhere with the minimap button or `/sniper`. Click the minimap button again to close it.
- Queue a lure during searches or throttling, then click to post when ready. The button is disabled when the item is missing from your bags.

## [0.3.1] - 2026-12-31

- Added opt-in **Debug → Enable logging** with a per-character ring of the last 1,000 qualifying checks, purchases, slippage rechecks, and Plant/Post Lure events, including Auction House timings.
- Added a hidden per-character **Debug → Check delay (ms)** field for normal scans. It defaults to 1,200 ms and remembers its value and visibility.
- Fixed blank purchase percentage, stack threshold, and Min Qty fields when opening Sniper settings.
- Replace the queued Plant/Post Lure flow with one click to list a single item at the displayed price. Busy clicks are never queued.
- Prioritize smaller-order rechecks immediately after slippage or 500 ms after a rejected confirmation. Recover from Auction House database errors with at most one replacement search instead of hanging for 12 seconds. Each purchase still requires **BUY**.
- Log Auction House readiness, deferred frames, and native throttle events while a recheck waits to start.
- Added offline diagnostics for saved transactions and retry timing, with guidance on identifying buying opportunities from other players’ lures.
- Added opt-in wallet observations around commodity confirmation and receipts to investigate differences between quotes and balance changes.
- Refresh displayed commodity offers sooner in Auto Scan when their next search is due, without adding searches or delaying BUY.

## [0.3.0] - 2026-12-30

- Open Sniper settings directly from the title-bar cog without leaving the Auction House. Once unlocked, the advanced quantity controls stay visible across characters.
- **Low** and **Medium** keep using their percentages for all matching quantities above their thresholds, even for large listings.
- Choose **Maximum**, **High**, **Medium**, or **Low** under **Settings → AddOns → Sniper → Aggression → Maximum Quantity** to leave some matching supply for competing buyers.
- Move **Min Qty** from the Auction House panel to **Aggression** settings. Orders and retries respect this minimum even when **Max Qty** is lower.
- Move **Snipe** to the left of the bid amount on individual auctions so it no longer covers **Bid**.

## [0.2.0] - 2026-12-30

- Add the current auction to your watchlist with **Snipe** below **Buy** or beside **Buyout**.
- Highlight the selected watch in gold so you can see which item **Remove** will affect.
- Leave **Max Price** blank to track an item's lowest buyout in **Auto Scan** without getting purchase offers.

## [0.1.1] - 2026-12-27

- Adopt GitHub Actions validation and automated release workflow (`release.yml`), version sync tooling (`VERSION`, `scripts/`), and changelog enforcement.

## [0.1.0] - 2026-12-27

- Initial WoW Forever Auction House watchlist and one-click/keybind deal-buying addon with slippage protection, `Max Qty` and `Min Qty` controls, Professions pricing and one-click **Snipe** import, and **Plant Lure** support.
- Player-focused CurseForge README, clearer in-game tooltips, and transparent 3D logo (`assets/logo.png`).
