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

- Check panel fit and scrolling at your UI scale.
- Switch between profession recipes with long names and two columns of materials, check prices with the Auction House closed, then open the Auction House and test **Snipe** with a disposable watchlist.
- Test an inexpensive commodity with a small **Max Purchase Qty** and a separate **Max Total Quantity**, then test an individual item buyout. Verify the key binding and compare the receipt against mail. Reopen the Auction House and `/reload` to verify SavedVariables persistence. Use a low price limit for testing.
- Enable a watch with **Max Price** blank and check that **Auto Scan** updates **Price**. Click its row and toggle its checkbox to verify the gold selection stays independent of scan eligibility.
- Type part of an item name in Sniper and choose a suggestion by mouse and by keyboard. Open a commodity listing and an individual auction to check the stock **Snipe** anchors and verify that each adds the displayed item. Close and reopen the Auction House to check for duplicate buttons.
- For **Plant Lure**, choose an inexpensive item you are willing to sell. Verify the ready prompt shows **Max Price** when **Lure Price** is blank and the custom price when set. Right-click **Post Lure** to resume scanning without posting. On a second attempt, left-click **Post Lure** once and verify the listing in your auctions. If no receipt arrives, check your auctions and mail before trying again.

## API references

- [Forever auction API (`C_AuctionHouse`)](https://github.com/Atraeau/WoW-Addons/blob/main/docs/api/Auction-Mail-Trade/C_AuctionHouse.md)
- [Forever stock Auction House UI](https://github.com/Ketho/wow-ui-source-forever/tree/forever/Interface/AddOns/Blizzard_AuctionHouseUI)
