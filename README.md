<p align="center">
  <img src="assets/logo.png" alt="Sniper logo" width="160">
</p>

<h1 align="center">Sniper</h1>

<p align="center"><strong>Catch cheap Auction House listings fast—and never overpay when prices spike.</strong></p>

**Version:** 0.4.1

Sniper is an Auction House watchlist and deal-finder for **WoW Forever**. Tell it which items you want, the most you're willing to pay, and how many you need. Sniper continuously watches the market and lights up a single **BUY** button (or keybind) the moment a deal appears.

- **Works standalone or alongside Auctionator** (Auctionator adds live Auction & Vendor prices to your Professions window).
- **100% manual buying:** Sniper scans and alerts you, but **never buys anything on its own**—every purchase requires your click or keybind.

---

## Why Use Sniper?

- **Continuous Auto-Scanning:** Cycles through your watchlist while you browse or wait at the Auction House, updating the current lowest **Price** on every pass.
- **One-Click or Keybound Buying:** When a deal hits your target price, Sniper shows the item, quantity, unit price, and total—just click **BUY** or press your keybind.
- **Built-In Slippage Protection:** On commodities, someone else can buy the cheap stack a split second before you. If the live price jumps above your **Max Price**, Sniper cancels instead of overpaying, rechecks the market, and offers a smaller retry quantity that still fits your budget.
- **Budget & Volume Controls:** Set a **Max Qty** so Sniper stops once you have enough, and a **Min Qty** filter to ignore annoying 1-item bait listings.
- **Profession Recipe Integration:** See **Auction** and **Vendor** unit prices right on your crafting recipes, and click **Snipe** to load an entire recipe's materials into your watchlist in one click.
- **Session Tracking:** See what you've bought so far this session and your average unit price (e.g., `5 @ 4s 20c`) right on each row.

---

## Installation

- **CurseForge App (recommended):** Search for **Sniper** and click **Install**.
- **Manual install:** Extract the `Sniper/` folder into `_forever_/Interface/AddOns/` so that `Sniper.toc` is at `_forever_/Interface/AddOns/Sniper/Sniper.toc`, then restart the game and enable **Sniper** on the AddOns list.

---

## Quick Start

Open the Auction House and Sniper appears automatically. You can also **click the Sniper minimap button** to open or close the panel, or type **`/sniper`** to open it or bring it to the front.

You can edit your watchlist and settings anywhere. Scanning, buying, and posting lures require the Auction House. Drag the title bar to move the panel. Closing it stops scanning.

1. **Add items to watch:** Drag and drop an item onto the list, or click the input box and Shift-click an item link (or type its item ID) and press **Enter**.
2. **Set your price and limit:**
   - **Max Price:** The most you'll pay per item. Try `4g 50s`, `4.5g`, or `30c`. Just checking prices? Leave it blank and check the row. **Auto Scan** will update **Price** without offering to buy. Set a price before using **BUY** or **Post Lure**.
   - **Max Qty:** How many you still want to buy. Leave it blank for unlimited, or set `0` to pause without removing the row.
   - Click the **Supply** cell (even when blank) or press **Tab** from **Max Price** to edit **Max Qty**. Hover over the item name to see the remaining limit.
   - Press **Enter** to save, **Tab** to jump to the next field, or **Escape** to cancel. Check the box on the left to enable the watch.
3. **Start scanning:** **Manual Scan** checks watches with a **Max Price** once. **Auto Scan** keeps checking all enabled watches, including price-only rows, until you click **Stop**.
4. **Grab the deal:** When a listing meets your rules, the **BUY** button lights up with the item, quantity, average unit price, and total cost. Click **BUY**—or bind **Sniper → Buy current match** in WoW's **Key Bindings** menu for faster sniping.

> **Tip:** Click a row to select it. The gold band marks the item **Remove** will take off your list, not the item being scanned. The checkbox controls scanning. Removing a watch keeps its purchase history.

Already viewing an auction? Click **Snipe** below **Buy** for commodities or to the left of the bid amount for individual items. This adds a checked watch without buying anything. Set **Max Price** to get offers. If you already watch the item, Sniper selects it and keeps your settings.

### Reading supply

**Supply** tracks available units across the **10 lowest distinct price levels**, regardless of Max Price. Listings at the same price count together. Sniper excludes your own supply and uses all available levels if there are fewer than ten. For individual items it counts buyout listings. Changing your purchase limits doesn't reset the trend.

Sniper counts removals as likely sales only when the cheapest levels disappear or the quantity at the lowest price falls. If 10 units at 1s and 12 at 1s 10c disappear and the new lowest price is 1s 12c, it counts 22 units removed. If 1s remains unchanged, removals at higher prices don't count. Additions count across the tracked prices, but deeper listings that merely move into the cheapest ten don't count as new supply.

Sniper fits a straight line through scans in the last **3 minutes** and compares its starting and ending supply over the time actually observed. For example, `-37%` means estimated supply fell 37% over that period. Declines stop at `-100%`. Changes within ±2% are grey. Growth is green and decline is red, with brighter colors at 5% and 15%. The cell stays blank until the item has 10 samples in the rolling window. If the fitted starting supply is zero or negative, no percentage is shown unless all samples are zero (`0%`).

To change the window, click the **Debug** heading five times in settings and enter whole minutes in **Supply window (min)**. Leave it blank to restore 3 minutes.

---

## How Sniper Protects Your Gold

### Slippage Protection (Commodities)
When you click **BUY**, Sniper checks current listings and requests a quote from the Auction House.
- If the quote fits your **Max Price** and available gold, Sniper confirms the order. The server can still reject it.
- If the quote exceeds **Max Price**, Sniper cancels it automatically.
- If a smaller order could still meet **Min Qty**, Sniper prioritizes a fresh search immediately after slippage or 500 ms after an explicit confirmation rejection. It waits for Auction House readiness and any in-flight search. A database error can trigger one more **search**, never an automatic purchase. Review the **Retry** amount and press **BUY** again. A missing receipt is not a rejection; check your mail before trying again.
- Only completed purchases reduce your remaining **Max Qty**.

### Choosing how much to buy

If another buyer gets a few units first, there might not be enough left at your price. To request a smaller order, click the **cog** in Sniper’s title bar and choose **Aggression → Maximum Quantity**. You can also open the same settings under **Settings → AddOns → Sniper**.

| Maximum Quantity | When it applies | How much Sniper requests |
| --- | --- | --- |
| **Maximum** (default) | Always | All matching units, up to **Max Qty** |
| **High** | More than 3 stacks | 90% of the maximum |
| **Medium** | More than 1 stack | 70% of the maximum |
| **Low** | More than half a stack | 50% of the maximum |

At or below the selected threshold, Sniper requests the maximum. Above it, the percentage applies no matter how many stacks match. Sniper counts units at or below **Max Price**, excluding your own listings, and uses the item's actual stack size. For example, with **Low** and no **Max Qty**, Sniper requests 31 of 61 matching Silk Cloth (50% rounded up).

Under **Aggression**, set **Min Qty** above `1` to skip small orders and potential lures. This minimum applies to every watch. Sniper rounds up to that minimum when possible. If there aren't enough matching units, or **Max Qty** or a retry cap is lower than **Min Qty**, Sniper still updates **Price** but skips the order. Leave **Min Qty** blank or enter `0` to accept any quantity.

### Individual Items (Gear, Recipes, etc.)
For non-commodity items, each **BUY** click buys one full auction at its buyout price—never a partial bid or a different listing. Watches match by base item, making Sniper best suited for trade goods, consumables, and standard items rather than specific random-enchant suffixes or item-level variants.

---

## Crafting & Professions

Sniper integrates directly with your Professions window to help you craft for less:

- **Live Auction & Vendor Prices** *(requires Auctionator)*: Open any recipe to see **Auction** unit prices under each material, plus **Vendor** prices whenever Auctionator knows a merchant sells it—so you never overpay on the Auction House for a cheap vendor mat. *(Visit a merchant who stocks the material once to populate Auctionator's vendor cache.)*
  - While the Auction House is open, Sniper's scans refresh those auction prices live. Away from the Auction House, Sniper displays Auctionator's last known price.
- **One-Click Recipe Sniping:** With the Auction House open, click **Snipe** beside the materials list to load every material for that recipe straight into Sniper, one row per item. *(Works even without Auctionator.)*
  - **Heads up:** Clicking **Snipe** replaces your saved watchlist and stops the active scan. Your purchase history and session totals are kept. The materials start checked, so you can run **Auto Scan** right away to compare prices. Enter a **Max Price** for each material you want to buy.

---

## Planting a Lure (Advanced AH Tactic)

In Auction House trading, **planting a lure** means posting a single cheap item to bait undercutters or automated posting addons into listing their stock cheaply so you can buy it up.

> **Warning:** Planting a lure posts a **real item from your bags** onto the Auction House at a low price. Another player can buy it before you cancel or snipe anything—only use this with items you're willing to sell at that price.

1. Set **Lure Price** if you want a custom listing price for lures (e.g. `4g 50s`), or leave it blank to use the item's **Max Price**. *(Setting **Lure Price** never changes your buying **Max Price**.)*
2. Check the item and price on the button (for example, **Post 1x @ 1s 95c: Runecloth**). It follows the **scanner highlight**, not necessarily the selected watch or the **BUY** offer. Hover for the full name, price source, duration, and deposit.
3. If the button says **Queue**, click to reserve the highlighted item and price during a search or throttle. Sniper finishes the current search, then holds off on new searches. **Queuing never lists an item.** Right-click to cancel, or let the reservation expire 15 seconds after queuing.
4. When the button says **Post**, check the item and price again. **One left-click lists one item immediately**, whether you queued it or not. If the Auction House shows its own warning, review it before accepting.

The button is disabled if you have none of the item in your bags, during purchases and rechecks, or while another transaction is in progress. If a posting receipt is missing, check your auctions before retrying.

---

## Good to Know

- **Saved per character:** Your watchlist, remaining **Max Qty** limits, and purchase history are saved per character. The **Bought** column tracks your current session and resets on `/reload` or login (not when closing the Auction House).
- **Avoid overlapping purchases:** Don't buy items through the stock Auction House UI or another AH addon at the exact same moment Sniper is completing a purchase.
- **If a purchase times out:** Check your mailbox and remaining **Max Qty** before retrying so you don't accidentally double-buy.
- **Queueing matches:** If multiple watched items hit your target price, extra matches queue behind the current **BUY** prompt and stay refreshed while **Auto Scan** runs.

---

## Troubleshooting & Development

- **Reporting a purchase or lure issue?** See [diagnostics](docs/diagnostics.md) for what to share. For extra scan, purchase, and lure details, turn on **Debug → Enable logging** in Sniper settings before reproducing the issue.
- **Contributing or running tests?** See [docs/development.md](docs/development.md).
