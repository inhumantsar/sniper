# Changelog

## [Unreleased]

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
