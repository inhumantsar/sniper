# Development

Sniper targets **WoW Forever** (interface `16001`, Lua 5.1).

## Environment and tests

Install Nix with flakes and direnv, then run `direnv allow` in the repository root. The pinned shell supplies Lua 5.1 and archive tools.

Run syntax checks, unit tests, and packaging from the project root:

```sh
node --test scripts/*.test.mjs
node scripts/check-version.mjs
luac -p Sniper/*.lua tests/*.lua
lua tests/run.lua
actionlint
shellcheck scripts/check-changelog.sh .githooks/pre-commit
```

To enable the optional staged-changelog pre-commit hook locally:

```sh
git config --local core.hooksPath .githooks
```

To cut a release on `main` (creates commit `[release] VERSION` and annotated tag `vVERSION` locally without pushing):

```sh
node scripts/release.mjs <prod|dev> [patch|minor|major]
```

The test suite loads the manifest and key binding against mocked Forever frames, timers, recipes, and auction APIs.

## In-game verification

- Check panel fit and scrolling at your UI scale. Select a row during a scan and verify the gold band follows that item as you scroll, independently of the scan highlight.
- Check **Snipe** below the commodity **Buy** button and to the left of the bid amount on individual items. Verify that the coin fields, **Bid**, and **Buyout** are unobstructed. Switch listings, close Sniper, then use the shortcut to reopen it. Check that a repeat click preserves the watch and reopening the Auction House doesn't duplicate buttons.
- Import a recipe, leave **Max Price** blank, and check that only **Auto Scan** updates prices. Verify that **BUY** and **Post Lure** stay disabled for these rows even with a custom **Lure Price**.
- Switch between profession recipes with long names and two columns of materials, check prices with the Auction House closed, then open the Auction House and test **Snipe** with a disposable watchlist.
- Test an inexpensive commodity with a small **Max Qty** cap and an individual item buyout. Verify the key binding and compare the receipt against mail, then reopen the Auction House and `/reload` to verify SavedVariables persistence. Do not use a high price limit for testing.
- Click the title-bar cog during a scan. Check that the settings window can be dragged, closes with **Escape** or **×**, and shares changes with **Settings → AddOns → Sniper → Aggression** without stopping the scan.
- Click **Maximum Quantity** five times to unlock the developer controls. Enter a whole percentage (1–100) and a non-negative stack threshold (decimals allowed). Press **Enter** to save or **Escape** to revert. Verify that Maximum is greyed out and edits stay separate per preset and character. Both windows should keep the editor visible after `/reload` or switching characters.
- Set Low or Medium to a threshold of 4 stacks. Verify that 4 stacks use the maximum, while 5 and 10 stacks both use the configured percentage.
- Compare the preview and actual **BUY** quantity for stack sizes 5 and 20, including supply just above each threshold. Check that the price tiers start with the cheapest units, and that a **Max Qty** below **Min Qty** prevents an order.
- Test **Post Lure** with an inexpensive item you are willing to sell. Check the button and tooltip with **Lure Price** blank (uses **Max Price**) and with an override. A busy click must not list anything later. Hold the mouse down across a scanner change and verify release does not sell the next item. A fresh left click should list exactly one item, subject to any native warning. Verify warning cancellation, posting receipt, and scan resumption. If no receipt arrives, check your auctions and mail before trying again.

## API references

- [Forever auction API (`C_AuctionHouse`)](https://github.com/Atraeau/WoW-Addons/blob/main/docs/api/Auction-Mail-Trade/C_AuctionHouse.md)
- [Forever stock Auction House UI](https://github.com/Ketho/wow-ui-source-forever/tree/forever/Interface/AddOns/Blizzard_AuctionHouseUI)
