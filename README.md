<p align="center">
  <img src="assets/logo.png" alt="Sniper logo" width="160">
</p>

<h1 align="center">Sniper</h1>

<p align="center"><strong>Catch cheap Auction House listings fast—and never overpay when prices spike.</strong></p>

**Version:** 0.1.1

Sniper is an Auction House watchlist and deal-finder for **WoW Forever**. Tell it which items you want, the most you're willing to pay, and how many you need. Sniper continuously watches the market and lights up a single **BUY** button (or keybind) the moment a deal appears.

- **Works standalone or alongside Auctionator** (Auctionator adds live Auction & Vendor prices to your Professions window).
- **100% manual buying:** Sniper scans and alerts you, but **never buys anything on its own**—every purchase requires your click or keybind.

---

## Why Use Sniper?

- **Continuous Auto-Scanning:** Cycles through your watchlist while you browse or wait at the Auction House, updating the current lowest **Price** on every pass.
- **One-Click or Keybound Buying:** When a deal hits your target price, Sniper shows the item, quantity, unit price, and total—just click **BUY** or press your keybind.
- **Built-In Slippage Protection:** On commodities, someone else can buy the cheap stack a split second before you. If the live price jumps above your **Max Price**, Sniper cancels instead of overpaying, rechecks the market, and offers a smaller retry quantity that still fits your budget.
- **Budget & Volume Controls:** Set **Max Total Quantity** to stop once you have enough, **Min Purchase Qty** to filter small listings, and **Max Purchase Qty** to cap each order.
- **Profession Recipe Integration:** See **Auction** and **Vendor** unit prices right on your crafting recipes, and click **Snipe** to load an entire recipe's materials into your watchlist in one click.
- **Session Tracking:** See what you've bought so far this session and your average unit price (e.g., `5 @ 4s 20c`) right on each row.

---

## Installation

- **CurseForge App (recommended):** Search for **Sniper** and click **Install**.
- **Manual install:** Extract the `Sniper/` folder into `_forever_/Interface/AddOns/` so that `Sniper.toc` is at `_forever_/Interface/AddOns/Sniper/Sniper.toc`, then restart the game and enable **Sniper** on the AddOns list.

---

## Quick Start

Open the Auction House and the Sniper panel appears automatically. Drag the title bar to move it anywhere you like. Closing the panel stops scanning; reopen the Auction House to bring it back.

1. **Add items to watch:** Type at least three characters of an item name and choose a suggestion from live Auction House listings. Use the mouse, or press **↑**/**↓** and **Enter**. Name searches share the Auction House browse results. You can also enter an item ID, Shift-click an item link, or drag and drop an item onto the list.
2. **Set your price and limit:**
   - **Max Price** sets the most you'll pay per item. Enter a price such as `4g 50s`, `4.5g`, `4g50s50c`, or `30c`. Leave it blank to track an item's lowest price with **Auto Scan**. Set a price to get BUY offers or include the item in **Manual Scan**.
   - **Max Total Quantity** is how many you still want to buy. Leave it blank for unlimited, or enter `0` to pause the watch.
   - Press **Enter** to save, **Tab** to jump to the next field, or **Escape** to cancel. Check the box on the left to enable the watch.
3. **Start scanning:** Click **Manual Scan** for a single pass, or **Auto Scan** to keep scanning continuously (the button changes to **Stop** while running).
4. **Grab the deal:** When a listing meets your rules, the **BUY** button lights up with the item, quantity, average unit price, and total cost. Click **BUY**—or bind **Sniper → Buy current match** in WoW's **Key Bindings** menu for faster sniping.

Click a row to select it and highlight it in gold. Click **Remove** to remove the selected watch. The checkbox controls whether the item is scanned, and purchase history stays saved.

When viewing a commodity in the Auction House, click **Snipe** directly below **Buy** to add it as an enabled watch. On individual auctions, **Snipe** is beside **Buyout**. Existing watches keep their settings. Set a **Max Price** in Sniper to get BUY offers.

---

## How Sniper Protects Your Gold

### Slippage Protection (Commodities)
Commodity prices move fast. When you click **BUY**, WoW locks in a quote for the current available quantity at or below your **Max Price**:
- If the quote still fits your **Max Price** and your available gold, Sniper completes the purchase.
- If the price jumped above your **Max Price**, Sniper **cancels automatically**—you never overpay.
- For multi-unit orders, Sniper immediately rechecks the item before moving on and offers a **Retry** for the remaining cheap units (or half the rejected amount if listings haven't updated yet). Just review the new amount and press **BUY** again.
- Only completed purchases reduce your remaining **Max Total Quantity**.

### Purchase Quantity Limits

**Min Purchase Qty** filters deals by how many units are available at or below your **Max Price**, excluding your own listings. The lowest **Price** still updates when supply falls below the minimum.

**Max Purchase Qty** caps the units in each BUY order. **Max Total Quantity** caps how many more you can buy of that item across all orders. For example, with 10 units available, a minimum of 5, a per-purchase cap of 4, and 3 left on the watch, Sniper offers 3.

The minimum and per-purchase maximum apply to all watches. Leave either field blank or enter `0` to clear that setting.

### Individual Items (Gear, Recipes, etc.)
For non-commodity items, each **BUY** click buys one full auction at its buyout price—never a partial bid or a different listing. Watches match by base item, making Sniper best suited for trade goods, consumables, and standard items rather than specific random-enchant suffixes or item-level variants.

---

## Crafting & Professions

Sniper integrates directly with your Professions window to help you craft for less:

- **Live Auction & Vendor Prices** *(requires Auctionator)*: Open any recipe to see **Auction** unit prices under each material, plus **Vendor** prices whenever Auctionator knows a merchant sells it—so you never overpay on the Auction House for a cheap vendor mat. *(Visit a merchant who stocks the material once to populate Auctionator's vendor cache.)*
  - While the Auction House is open, Sniper's scans refresh those auction prices live. Away from the Auction House, Sniper displays Auctionator's last known price.
- **One-Click Recipe Sniping:** With the Auction House open, click **Snipe** beside the materials list to load every material for that recipe straight into Sniper, one row per item. *(Works even without Auctionator.)*
  - Clicking **Snipe** replaces your saved watchlist and stops the active scan. Your purchase history and session totals are kept. Imported rows start checked for **Auto Scan**. Set **Max Price** on each item you want BUY offers for.

---

## Planting a Lure (Advanced AH Tactic)

In Auction House trading, **planting a lure** means posting a single cheap item to bait undercutters or automated posting addons into listing their stock cheaply so you can buy it up.

> **Warning:** Planting a lure posts a **real item from your bags** onto the Auction House at a low price. Another player can buy it before you cancel or snipe anything—only use this with items you're willing to sell at that price.

1. Set **Lure Price** if you want a custom listing price for lures (e.g. `4g 50s`), or leave it blank to use the item's **Max Price**. *(Setting **Lure Price** never changes your buying **Max Price**.)*
2. Click **Plant Lure** to queue **1** item from your bags for the row currently **highlighted by the scanner** (not necessarily the row you clicked or the item shown on the **BUY** button).
3. As soon as the current scan finishes, Sniper checks your bags and deposit, pauses scanning, and turns the button into **Post Lure** with the exact item and price displayed.
4. **Left-click Post Lure** to post the auction (using your normal Auction House duration and deposit), or **right-click Post Lure** to cancel and resume scanning. If you don't click within 30 seconds—or if you press **Stop**, change **Lure Price**, or close the Auction House—the lure cancels automatically.

---

## Good to Know

- **Saved per character:** Your watchlist, purchase quantity settings, and purchase history are saved per character. The **Bought** column tracks your current session and resets on `/reload` or login.
- **Avoid overlapping purchases:** Don't buy items through the stock Auction House UI or another AH addon at the exact same moment Sniper is completing a purchase.
- **If a purchase times out:** Check your mailbox and remaining **Max Total Quantity** before retrying so you don't accidentally double-buy.
- **Queueing matches:** If multiple watched items hit your target price, extra matches queue behind the current **BUY** prompt and stay refreshed while **Auto Scan** runs.

---

## Troubleshooting & Development

- **Reporting a purchase or lure issue?** Sniper logs detailed attempt diagnostics in SavedVariables—see [docs/diagnostics.md](docs/diagnostics.md) for what to share.
- **Contributing or running tests?** See [docs/development.md](docs/development.md).
