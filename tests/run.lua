local client, S = dofile("tests/client.lua")
local event, wait, find = client.event, client.wait, client.find
local checks = 0
local function eq(actual, expected)
    checks = checks + 1
    if actual ~= expected then error(("expected %s, got %s"):format(tostring(expected), tostring(actual)), 2) end
end
for input, amount in pairs({ ["4.5g"] = 45000, ["4.505g"] = 45050, ["4g50s50c"] = 45050,
    [" 4g 50s 50c "] = 45050, ["4.5s"] = 450, ["0.0001g"] = 1, ["0g 50s 0c"] = 5000,
    ["9999999g99s99c"] = 99999999999 }) do
    eq(S.Price(input), amount)
    eq(S.Price(S.Money(amount)), amount)
end
for _, input in ipairs({ "-1g", "50", "0.001s", "1.5g 5s", "5c1s", "1c1c", "1g!", "0c", "10000000g" }) do
    local _, err = S.Price(input)
    assert(err, input)
end
eq(S.Quantity(" 0 "), 0)
eq(S.Quantity(""), nil)
eq(S.Quantity("1.5"), nil)
eq(S.Money(5000, true), "50|TInterface\\MoneyFrame\\UI-SilverIcon:12:12:1:0|t")
eq(S.Average(5, 2), 3)
eq(S.Average(4, 3), 1)
local buy, manual, auto = SniperBuyButton, find("Button", "Manual Scan"), find("Button", "Auto Scan")
local input, rows, history = find("EditBox", nil, 11), SniperDB.items, SniperDB.history
local attempts = SniperDB.attempts
local function lastAttempt(status, reason)
    local attempt = attempts[#attempts]
    eq(attempt.status, status); eq(attempt.reason, reason)
    return attempt
end
eq(#attempts, 0)
eq(SniperFrame.toplevel, true)
eq(SniperFrame:GetFrameStrata(), AuctionHouseFrame:GetFrameStrata())
local group, content = input.parent, buy.parent
local tl, br = content.points.TOPLEFT, content.points.BOTTOMRIGHT
eq(tl.relative, SniperFrame.InsetBg); eq(br.relative, SniperFrame.InsetBg)
eq(tl.x, -tl.y); eq(tl.x, -br.x); eq(tl.x, br.y)
eq(group.parent, content); eq(auto.parent, content); eq(manual.parent, content)
eq(group.points.TOPLEFT.y, 0); eq(group.points.TOPLEFT.x, 0)
eq(buy.points.TOPLEFT.x, 0); eq(auto.points.TOPLEFT.x, 0)
eq(group.width, buy.width); eq(manual.points.TOPLEFT.x + manual.width, buy.width)
eq(SniperFrame.width - 4 - 6 - 2 * tl.x, buy.width)
eq(SniperFrame.height - 24 - 4 - 2 * tl.x, -auto.points.TOPLEFT.y + auto.height)
eq(buy.height, 64); eq(buy.Text.fontSize, 16)
-- Use nine-sliced state textures instead of stretching the stock strips vertically.
for _, strip in ipairs({ buy.Left, buy.Middle, buy.Right }) do eq(strip:IsShown(), false) end
local up, down = buy:GetNormalTexture(), buy:GetPushedTexture()
local disabled, hover = buy:GetDisabledTexture(), buy:GetHighlightTexture()
eq(up.texture, "Interface\\Buttons\\UI-Panel-Button-Up")
eq(down.texture, "Interface\\Buttons\\UI-Panel-Button-Down")
eq(disabled.texture, up.texture); eq(disabled.desaturated, true)
for _, texture in ipairs({ up, down, disabled, hover }) do
    eq(texture.sliceMode, Enum.UITextureSliceMode.Stretched)
    eq(table.concat(texture.margins, ","), "12,6,12,6")
    eq(texture.coords[2] * 128, 80); eq(texture.coords[4] * 32, 22)
end
local glow
for _, f in ipairs(client.frames) do
    if f.parent == buy and f.texture == "Interface\\Buttons\\UI-ActionButton-Border" then glow = f end
end
eq(glow.sliceMode, Enum.UITextureSliceMode.Stretched)
eq(table.concat(glow.margins, ","), "14,14,14,14")
local function submit(box, text, action)
    box:SetFocus(); box:SetText(text); box:fire(action or "OnEnterPressed")
end
local function add(id, price, limit)
    submit(input, tostring(id))
    local i = #rows
    eq(rows[i].enabled, false)
    eq(rows[i].limit, nil)
    eq(rows[i].price, nil)
    submit(GetCurrentKeyBoardFocus(), price, "OnTabPressed")
    submit(GetCurrentKeyBoardFocus(), limit or "")
    find("CheckButton", nil, i):Click()
end
local function tier(id, qty, price, owned)
    return { itemID = id, quantity = qty, unitPrice = price, numOwnerItems = owned or 0 }
end
local function status(expected)
    eq(S.scan.status, expected)
    eq(buy:IsEnabled(), expected == "Match Found")
    eq(buy:GetText(), "BUY")
    eq(auto:GetText(), (S.scan.auto or S.scan.recheck) and "Stop" or "Auto Scan")
    eq(buy.disabledMotion, true)
    eq(glow:IsShown(), buy:IsEnabled())
end
status("Stopped")
add(11, "5s", "6")
add(12, "1g")
add(13, "25c", "0")
local function bought(i) return find("CheckButton", nil, i).parent.bought:GetText() end
local function market(i) return find("CheckButton", nil, i).parent.market:GetText() end
local function scanning(index)
    for i = 1, 5 do
        local cell = find("CheckButton", nil, i).parent
        eq(cell.scanning:IsShown(), i == index)
    end
end
eq(market(1), "")
eq(bought(1), "0")
submit(find("EditBox"), "2g", "OnEscapePressed")
submit(find("EditBox"), "bad")
eq(rows[1].price, 500)
local key = C_AuctionHouse.MakeItemKey(12)
client.items[12] = {
    { itemKey = key, auctionID = 8, buyoutAmount = 3, containsAccountItem = true },
    { itemKey = key, auctionID = 9, buyoutAmount = 10000, quantity = 4 },
    { itemKey = key, auctionID = 10, minBid = 4 },
}
client.commodities[11] = { tier(11, 4, 400, 1), tier(11, 2, 450) }
local second = find("CheckButton", nil, 2).parent
second:Click(); scanning(); eq(second:GetHighlightTexture(), nil)
local first = find("CheckButton").parent
eq(second.selection:IsShown(), true); eq(first.selection:IsShown(), false)
first.check:Click(); eq(first.selection:IsShown(), false); eq(second.selection:IsShown(), true)
first.check:Click(); eq(first.check:GetChecked(), true)
manual:Click(); status("Watching"); scanning(1)
eq(second.selection:IsShown(), true); eq(first.selection:IsShown(), false)
second:Click(); scanning(1)
wait(1.19); eq(#client.sent, 0); scanning(1)
client.throttled = true; wait(0.02); eq(#client.sent, 0)
client.throttled = false; wait(0.01); eq(client.sent[1], 11)
event("COMMODITY_SEARCH_RESULTS_UPDATED", 12); status("Watching")
client.partial = true; event("COMMODITY_SEARCH_RESULTS_UPDATED", 11)
wait(1.21); eq(client.more, 11); eq(market(1), ""); scanning(1)
client.commodities[11][3] = tier(11, 8, 501)
client.partial = false; event("COMMODITY_SEARCH_RESULTS_ADDED", 11)
scanning(2); eq(#client.sent, 1)
status("Match Found")
local found
for _, f in ipairs(client.frames) do
    if f.parent == content and f.text and f.text:match("^Found ") then found = f end
end
eq(found.points.TOPLEFT.x, 0); eq(found.width, group.width)
eq(found.points.TOPLEFT.y, -group.height)
eq(found.points.TOPLEFT.y - found.height, buy.points.TOPLEFT.y)
eq(found.wordWrap, true); eq(found:GetText():find("\n", 1, true), nil)
local errorLabel
local function purchaseError(message)
    errorLabel = errorLabel or find("Texture", message)
    eq(errorLabel:GetText(), message); eq(errorLabel.parent, content)
    eq(table.concat(errorLabel.color, ","), "1,0.2,0.2")
    eq(errorLabel.alpha, 1)
    local text = found:GetText()
    eq(text:find("^Found ") ~= nil or text:find("^Retry ") ~= nil, buy:IsEnabled())
end
local item = S.scan.match.row
eq(found:GetText(), "Found |T" .. item.icon .. ":18:18:0:0|t |cffffd100" .. item.name .. "|r   5 @ "
    .. S.Money(420, true) .. "   (" .. S.Money(2100, true) .. " total)")
eq(S.scan.match.quantity, 5); eq(S.scan.match.total, 2100)
eq(S.Average(S.scan.match.total, 5), 420)
eq(market(1), "4s"); eq(market(2), "")
wait(1.21); eq(client.sent[2], 12)
event("ITEM_SEARCH_RESULTS_UPDATED", key)
scanning() -- manual pass complete, even though matches remain
eq(market(2), "1g"); eq(market(1), "4s")
wait(5); eq(#client.sent, 2); eq(#client.quotes, 0); eq(#client.bids, 0)
eq(S.scan.match.row.id, 11)
input:SetFocus(); client.key(); eq(#client.quotes, 0); input:ClearFocus()
client.key(); buy:Click(); status("Buying")
eq(#client.quotes, 1); eq(client.quotes[1][2], 5)
event("COMMODITY_PRICE_UPDATED", 420, 2100)
eq(#client.confirms, 1); eq(#history, 0)
eq(#attempts, 1); eq(lastAttempt("pending").stage, "confirm")
event("COMMODITY_PURCHASED", 11, 5); event("COMMODITY_PURCHASE_SUCCEEDED")
eq(#history, 1); eq(history[1].levels[1].quantity, 3); eq(history[1].levels[2].unitPrice, 450)
eq(#attempts, 1); eq(lastAttempt("success").itemID, 11)
eq(attempts[1].maxQty, 6); eq(attempts[1].preview.ageMs, 6210)
eq(attempts[1].current.levels[2].unitPrice, 450); eq(attempts[1].quote.total, 2100)
eq(attempts[1].events[2].event, "COMMODITY_PURCHASED")
eq(S.session[11].spent, 2100); eq(rows[1].limit, 1)
eq(bought(1), "5 @ 4s 20c")
status("Match Found"); buy:Click(); status("Buying")
eq(client.bids[1][1], 9); eq(client.bids[1][2], 10000)
event("AUCTION_HOUSE_PURCHASE_COMPLETED", 8); eq(#history, 1)
event("AUCTION_HOUSE_PURCHASE_COMPLETED", 9); eq(#history, 2); eq(rows[2].limit, nil)
eq(#attempts, 2); eq(lastAttempt("success").stage, "bid"); eq(attempts[2].current.auctionID, 9)
eq(attempts[2].events[1].a, 8); eq(attempts[2].events[2].a, 9)
eq(bought(2), "1 @ 1g")
status("Stopped"); wait(8); eq(#client.sent, 2)
eq(found:GetText(), "")
find("CheckButton", nil, 2):Click()
local function nextOffer()
    wait(1.21); eq(client.sent[#client.sent], 11)
    event("COMMODITY_SEARCH_RESULTS_UPDATED", 11); status("Match Found")
end
auto:Click(); nextOffer(); eq(S.scan.match.quantity, 1)
nextOffer(); eq(#client.sent, 4)
-- Price tracks each pass independently of the cap, and ignores fully owned tiers.
local original = client.commodities[11]
client.commodities[11] = { tier(11, 3, 700), tier(11, 1, 5, 1), tier(11, 2, 550) }
wait(1.21); event("COMMODITY_SEARCH_RESULTS_UPDATED", 11); status("Watching")
eq(market(1), "5s 50c")
client.commodities[11] = {}
wait(1.21); event("COMMODITY_SEARCH_RESULTS_UPDATED", 11); status("Watching")
eq(market(1), "")
client.commodities[11] = original
nextOffer(); eq(market(1), "4s")
scanning(1); buy:Click(); scanning()
event("COMMODITY_PRICE_UPDATED", 501, 501); scanning(1)
eq(client.cancels, 1); eq(#client.confirms, 1); eq(#history, 2)
purchaseError("Slippage! New price 5s 1c exceeds 5s")
nextOffer(); buy:Click(); event("COMMODITY_PRICE_UNAVAILABLE"); eq(#history, 2)
purchaseError("Quote unavailable.")
eq(lastAttempt("failed", "quote_unavailable").stage, "quote")
nextOffer(); buy:Click(); C_AuctionHouse.StartCommoditiesPurchase(88, 1)
purchaseError("Another purchase replaced the quote.")
eq(lastAttempt("cancelled", "quote_replaced").events[1].a, 88)
event("COMMODITY_PRICE_UPDATED", 400, 400); eq(#client.confirms, 1)
nextOffer(); client.commodities[11] = { tier(11, 100, 500) }
local quotes = #client.quotes
buy:Click(); status("Buying"); eq(#client.quotes, quotes + 1); quotes = #client.quotes
eq(client.quotes[quotes][2], 1); eq(S.scan.pending.order.total, 500)
event("COMMODITY_PRICE_UNAVAILABLE"); status("Watching")
nextOffer(); eq(S.scan.match.total, 500)
eq(errorLabel:GetText(), "")
submit(find("EditBox"), "4s"); status("Watching"); client.key(); eq(#client.quotes, quotes)
submit(find("EditBox"), "5s"); nextOffer(); buy:Click(); event("COMMODITY_PRICE_UPDATED", 500, 500)
event("COMMODITY_PURCHASE_FAILED"); eq(rows[1].limit, 1)
purchaseError("Purchase failed.")
eq(lastAttempt("failed", "purchase_failed").stage, "confirm")
nextOffer(); buy:Click(); event("COMMODITY_PRICE_UPDATED", 500, 500)
event("AUCTION_HOUSE_CLOSED"); eq(S.panel:IsVisible(), false)
event("COMMODITY_PURCHASE_SUCCEEDED"); eq(rows[1].limit, 0); eq(#history, 3)
eq(S.session[11].bought, 6); eq(S.Average(S.session[11].spent, 6), 433)
eq(bought(1), "6 @ 4s 33c")
AuctionHouseFrame:SetFrameStrata("MEDIUM")
event("AUCTION_HOUSE_SHOW"); wait(0); status("Stopped")
eq(SniperFrame:GetFrameStrata(), "MEDIUM")
manual:Click(); status("Stopped")
submit(input, "|Hitem:11:0|h[Test]|h"); eq(#rows, 3)
client.cursor = 14; input:fire("OnReceiveDrag"); eq(client.cursor, nil); eq(#rows, 4)
client.uncached = 15; submit(input, "15"); eq(#rows, 4)
client.uncached = nil; event("ITEM_DATA_LOAD_RESULT", 15, true); eq(#rows, 5)
local function checkTable(scrolling)
    local header = find("Texture", "Bought")
    local inset = header.parent.points.TOPLEFT.x
    local width = group.width - 2 * inset - (scrolling and 16 or 0)
    eq(find("Slider"):IsShown(), scrolling)
    eq(header.points.TOPLEFT.x + header.width, width)
    for i = 1, 5 do
        local row = find("CheckButton", nil, i).parent
        eq(row.width, width)
        eq(row.bought.points.TOPLEFT.x + row.bought.width, width)
        eq(row.price.insets[2], 6); eq(row.limit.insets[2], 6)
        eq(row.price.width, 65); eq(row.price.height, 22)
        eq(row.market.points.TOPLEFT.x, find("Texture", "Price").points.TOPLEFT.x)
        eq(row.limit.points.TOPLEFT.x + row.limit.width < row.market.points.TOPLEFT.x, true)
        eq(row.market.points.TOPLEFT.x + row.market.width < row.bought.points.TOPLEFT.x, true)
    end
end
checkTable(false)
submit(input, "16"); checkTable(true)
find("Button", "Remove"):Click(); eq(#rows, 5); checkTable(false)
for i = 16, 30 do submit(input, tostring(i)) end
eq(#rows, 20); eq(find("Slider").value, 15)
find("Button", "Remove"):Click(); eq(#rows, 19); eq(find("Slider").value, 14)
input:SetFocus(); ChatFrameUtil.InsertLink("|Hitem:11|h[Duplicate]|h"); find("Button", "Add"):Click()
eq(find("Slider").value, 0); eq(#rows, 19)
submit(find("EditBox", nil, 2), "")
manual:Click(); wait(1.21); wait(13); status("Stopped")
auto:Click(); eq(auto:GetText(), "Stop")
nextOffer(); auto:Click(); status("Stopped"); eq(auto:GetText(), "Auto Scan")
local sent = #client.sent; wait(20); eq(#client.sent, sent)
-- Edits must invalidate the actual offer, not only its display.
manual:Click(); nextOffer()
submit(find("EditBox"), ""); status("Stopped")
eq(rows[1].enabled, true); eq(find("CheckButton"):GetChecked(), true)
local edit = find("EditBox")
submit(edit, "5s")
eq(rows[1].price, 500); eq(rows[1].enabled, true)
submit(find("EditBox", nil, 2), "4")
client.commodities[11] = { tier(11, 3, 400), tier(11, 2, 450) }
manual:Click(); nextOffer()
eq(S.scan.match.quantity, 4); eq(S.scan.match.total, 1650)
eq(S.scan.match.levels[2].quantity, 1); eq(S.Average(1650, 4), 413)
client.money = 1649; buy:Click(); status("Match Found")
purchaseError("Not enough money.")
eq(lastAttempt("failed", "insufficient_funds").money, 1649)
wait(1); S.Render(); eq(errorLabel.alpha, 1)
wait(2); S.Render(); eq(errorLabel.alpha, 0.5)
buy:Click(); purchaseError("Not enough money.")
client.money = 1650; buy:Click(); status("Buying")
eq(errorLabel:GetText(), "")
eq(input:IsEnabled(), false); eq(find("Button", "Add"):IsEnabled(), false)
-- A different breakdown at the same acceptable total still qualifies.
local confirmed = #client.confirms
client.commodities[11] = { tier(11, 2, 400), tier(11, 2, 425) }
event("COMMODITY_PRICE_UPDATED", 413, 1650)
eq(#client.confirms, confirmed + 1); eq(#history, 3); eq(rows[1].limit, 4)
confirmed = #client.confirms
event("COMMODITY_PURCHASE_FAILED")
eq(input:IsEnabled(), true); eq(find("Button", "Add"):IsEnabled(), true)
manual:Click(); nextOffer(); buy:Click(); event("AUCTION_HOUSE_CLOSED")
eq(lastAttempt("cancelled", "auction_closed").stage, "quote")
event("COMMODITY_PRICE_UPDATED", 413, 1650); eq(#client.confirms, confirmed)
event("AUCTION_HOUSE_SHOW"); wait(0); status("Stopped")
manual:Click(); nextOffer(); buy:Click(); wait(13); status("Stopped")
purchaseError("Quote expired.")
eq(lastAttempt("failed", "quote_timeout").elapsedMs, 13000)
wait(2); eq(errorLabel.alpha, 1); eq(errorLabel:GetText(), "Quote expired.")
wait(1); eq(errorLabel.alpha, 0.5)
wait(1); eq(errorLabel.alpha, 0); eq(errorLabel:GetText(), "")
S.Render(); eq(errorLabel:GetText(), "")
event("COMMODITY_PURCHASE_SUCCEEDED"); eq(#history, 3)
client.throttled = true; manual:Click(); wait(14); status("Stopped"); client.throttled = false
-- Once another commodity order starts, wait for an item-specific receipt.
manual:Click(); nextOffer(); buy:Click(); event("COMMODITY_PRICE_UPDATED", 413, 1650)
C_AuctionHouse.StartCommoditiesPurchase(99, 2)
event("COMMODITY_PURCHASED", 99, 2); event("COMMODITY_PURCHASE_SUCCEEDED")
status("Buying"); eq(#history, 3)
event("COMMODITY_PURCHASED", 11, 4); status("Stopped"); eq(#history, 4); eq(rows[1].limit, 0)
eq(lastAttempt("success").events[2].event, "OTHER_QUOTE")
eq(attempts[#attempts].events[3].a, 99); eq(attempts[#attempts].events[5].a, 11)
-- Above-limit gear still has a market price. A failed refresh must not leave it stale.
find("CheckButton", nil, 2):Click()
client.items[12][2].buyoutAmount = 12000
auto:Click(); wait(1.21); event("ITEM_SEARCH_RESULTS_UPDATED", key)
eq(market(2), "1g 20s"); status("Watching")
wait(1.21); event("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED"); eq(market(2), "")
auto:Click()
-- Native errors appear in red without hiding the next actionable offer.
client.money = 10000; client.items[12][2].buyoutAmount = 10000
submit(find("EditBox", nil, 2), "1")
manual:Click(); nextOffer(); wait(1.21); event("ITEM_SEARCH_RESULTS_UPDATED", key)
buy:Click(); status("Buying")
AuctionHouseUtil = { GetErrorText = function(code) if code == 42 then return "Item not found." end end }
event("AUCTION_HOUSE_SHOW_ERROR", 42)
purchaseError("Item not found."); eq(S.scan.match.row.id, 12)
eq(lastAttempt("failed", "auction_error").message, "Item not found.")
eq(attempts[#attempts].events[1].a, 42)
eq(found:GetText():find("Item 12", 1, true) ~= nil, true)
local offerText = found:GetText()
wait(2); eq(errorLabel.alpha, 1); eq(found:GetText(), offerText)
wait(1); eq(errorLabel.alpha, 0.5); eq(found:GetText(), offerText)
wait(1); eq(errorLabel:GetText(), ""); eq(found:GetText(), offerText)
eq(found.points.TOPLEFT.y - found.height, buy.points.TOPLEFT.y)
buy:Click(); status("Buying"); event("AUCTION_HOUSE_SHOW_ERROR", 99)
purchaseError("Auction House purchase failed.")
eq(lastAttempt("failed", "auction_error").events[1].a, 99)
manual:Click(); eq(found:GetText(), ""); eq(errorLabel:GetText(), "")
-- Three eligible rows: highlight before every delay, including auto wraparound.
S.Stop()
submit(find("EditBox", nil, 6), "1")
local function threeRows(button, after)
    button:Click()
    for i, id in ipairs({ 11, 12, 13 }) do
        local sent = #client.sent
        scanning(i); wait(1.19); eq(#client.sent, sent)
        wait(0.02); eq(client.sent[sent + 1], id); scanning(i)
        if id == 12 then event("ITEM_SEARCH_RESULTS_UPDATED", key)
        else event("COMMODITY_SEARCH_RESULTS_UPDATED", id) end
    end
    scanning(after)
end
threeRows(manual, nil)
threeRows(auto, 1)
-- Disabling a scheduled row skips it immediately, without waiting on it.
find("CheckButton", nil, 2):Click(); scanning(1)
find("CheckButton", nil, 1):Click(); scanning(3)
auto:Click(); scanning()
-- Lure and purchase controls fit above the scan buttons.
local lure = find("Button", "Plant Lure")
local lurePrice, minimum, maximumPurchase = find("EditBox", nil, 12), find("EditBox", nil, 13), find("EditBox", nil, 14)
local priceLabel, minLabel = find("Texture", "Lure Price"), find("Texture", "Min Purchase Qty")
local maxLabel = find("Texture", "Max Purchase Qty")
eq(lure.points.TOPLEFT.x, auto.points.TOPLEFT.x)
eq(priceLabel.points.TOPLEFT.y, buy.points.TOPLEFT.y - buy.height - 8)
eq(maximumPurchase.points.TOPLEFT.y - maximumPurchase.height - 8, auto.points.TOPLEFT.y)
eq(priceLabel.points.TOPLEFT.x, lure.width + 8)
eq(lurePrice.points.TOPLEFT.y, minimum.points.TOPLEFT.y)
eq(minimum.points.TOPLEFT.y, maximumPurchase.points.TOPLEFT.y)
eq(priceLabel.points.TOPLEFT.x + priceLabel.width + 8, minLabel.points.TOPLEFT.x)
eq(minLabel.points.TOPLEFT.x + minLabel.width + 8, maxLabel.points.TOPLEFT.x)
eq(maxLabel.points.TOPLEFT.x + maxLabel.width, group.width)
eq(lure:IsEnabled(), false); eq(minimum:GetText(), ""); eq(SniperDB.minQty, nil)
eq(lurePrice:GetText(), ""); eq(SniperDB.lurePrice, nil)
submit(lurePrice, "4.5s"); eq(SniperDB.lurePrice, 450); eq(lurePrice:GetText(), "4s 50c")
for _, invalid in ipairs({ "0", "0g", "0.00s", "bad" }) do
    submit(lurePrice, invalid); eq(SniperDB.lurePrice, 450); eq(lurePrice:GetText(), "4s 50c")
end
submit(lurePrice, "1g", "OnEscapePressed"); eq(SniperDB.lurePrice, 450)
submit(lurePrice, ""); eq(SniperDB.lurePrice, nil); eq(lurePrice:GetText(), "")
-- Eligible supply across tiers excludes owned items and prices above the cap.
find("CheckButton", nil, 1):Click(); find("CheckButton", nil, 2):Click()
client.commodities[11] = { tier(11, 3, 400, 1), tier(11, 2, 500), tier(11, 9, 501) }
submit(minimum, "5"); eq(SniperDB.minQty, 5)
submit(minimum, "2.5"); eq(minimum:GetText(), "5")
submit(minimum, "3", "OnEscapePressed"); eq(SniperDB.minQty, 5)
manual:Click(); eq(lure:IsEnabled(), true); wait(1.21); event("COMMODITY_SEARCH_RESULTS_UPDATED", 11)
eq(market(1), "4s"); eq(buy:IsEnabled(), false)
wait(1.21); event("ITEM_SEARCH_RESULTS_UPDATED", key); eq(buy:IsEnabled(), false)
S.Stop(); submit(minimum, "4"); manual:Click(); nextOffer()
eq(S.scan.match.available, 4); eq(S.scan.match.quantity, 1)
submit(minimum, "5"); eq(buy:IsEnabled(), false)
submit(minimum, "0"); eq(SniperDB.minQty, nil); eq(minimum:GetText(), "")
submit(minimum, "3"); submit(minimum, ""); eq(SniperDB.minQty, nil)
-- Revalidate Min Qty on BUY even when the capped order itself is unchanged.
S.Stop(); submit(minimum, "4"); manual:Click(); nextOffer()
client.commodities[11][2].quantity = 1
local quoteCount = #client.quotes
buy:Click(); eq(#client.quotes, quoteCount); eq(buy:IsEnabled(), false)
eq(lastAttempt("failed", "below_min_qty").minQty, 4); eq(attempts[#attempts].current.available, 3)
S.Stop(); submit(minimum, "")

local function queueLure()
    local posts, reads = #client.posts, client.bagReads
    lure:fire("OnMouseDown"); lure:Click()
    eq(#client.posts, posts); eq(client.bagReads, reads)
end
local function confirmLure()
    eq(lure:GetText(), "Post Lure"); eq(lure:IsEnabled(), true)
    eq(buy:IsEnabled(), false)
    lure:fire("OnMouseDown"); lure:Click()
    eq(S.scan.readyLure, nil)
end
local function plant()
    queueLure()
    if S.scan.queuedLure then
        eq(lure:GetText(), "Lure Queued"); eq(lure:IsEnabled(), false)
        local sent = #client.sent
        local posts = #client.posts
        wait(1.21); eq(#client.sent, sent); eq(#client.posts, posts)
        if S.scan.readyLure then confirmLure() end
    end
end
local commodity = { itemID = 11, kind = 2, guid = "stack", hyperlink = "Cloth", isLocked = true }
local gear = { itemID = 12, kind = 1, guid = "gear", hyperlink = "Hat" }
client.bag = { { itemID = 11, isBound = true }, commodity, gear }
manual:Click(); eq(lure:IsEnabled(), true)
lure:fire("OnEnter"); event("BAG_UPDATE", 2); event("BAG_UPDATE_DELAYED"); event("ITEM_LOCK_CHANGED")
S.Render(); lure:fire("OnLeave"); eq(client.bagReads, nil)
-- Even a click that only clears focus or lacks a recorded press explains itself.
input:SetFocus(); plant(); purchaseError("Text field was active. Nothing posted.")
eq(GetCurrentKeyBoardFocus(), nil); eq(client.bagReads, nil)
lure:Click(); purchaseError("Could not verify lure target. Nothing posted.")
queueLure(); eq(client.bagReads, nil); eq(lure:GetText(), "Lure Queued")
eq(lastAttempt("pending").stage, "queued"); eq(attempts[#attempts].kind, "lure")
queueLure(); wait(1.19); eq(client.bagReads, nil); eq(#client.posts, 0)
wait(0.02); eq(S.scan.queuedLure, nil)
purchaseError("Item 11 found. Stack is locked."); eq(#client.posts, 0)
eq(client.bagReads, 5)
eq(lastAttempt("failed", "item_locked").stage, "prepare")
commodity.isLocked = false; event("ITEM_LOCK_CHANGED"); eq(lure:IsEnabled(), true)
client.deposit = client.money + 1; plant(); eq(#client.posts, 0); client.deposit = 25
purchaseError("Not enough money for the deposit.")
eq(lastAttempt("failed", "insufficient_funds").deposit, client.money + 1)
client.throttled = true; plant(); eq(#client.posts, 0); eq(lure:GetText(), "Lure Queued")
wait(12); eq(#client.posts, 0); eq(S.scan.queuedLure, nil); client.throttled = false
purchaseError("Auction House busy.")
eq(lastAttempt("failed", "queue_timeout").stage, "queued")
lure:fire("OnMouseDown"); commodity.guid = "replacement"; event("BAG_UPDATE", 2)
lure:Click(); eq(#client.posts, 0); purchaseError("Bags changed. Nothing posted.")
lure:fire("OnMouseDown"); submit(find("EditBox"), "5s 1c"); lure:Click(); eq(#client.posts, 0)
purchaseError("Lure target changed. Nothing posted.")
lure:fire("OnEnter"); eq(client.tooltip, "Plant 1x Item 11 @ 5s 1c")
eq(client.tooltipLines[1]:find("Sells 1 item from your bags at a low price to bait undercutters", 1, true) ~= nil, true)
lure:fire("OnLeave")
client.silverOnly = true; S.Render(); eq(lure:IsEnabled(), false)
submit(lurePrice, "6s"); eq(lure:IsEnabled(), true); eq(rows[1].price, 501)
queueLure(); eq(S.scan.queuedLure.price, 600)
submit(lurePrice, "4s 1c"); eq(S.scan.queuedLure, nil); eq(lure:IsEnabled(), false)
eq(lastAttempt("cancelled", "price_changed").price, 600)
client.silverOnly = false; S.Render()
queueLure(); wait(1.21); wait(0.1); eq(S.scan.readyLure.price, 401)
submit(lurePrice, "4s"); eq(S.scan.readyLure, nil); eq(#client.posts, 0)
eq(lastAttempt("cancelled", "price_changed").stage, "ready")
local beforeLure = #attempts
purchaseError("Lure price changed. Nothing posted.")
lure:fire("OnEnter"); eq(client.tooltip, "Plant 1x Item 11 @ 4s"); lure:fire("OnLeave")
plant(); eq(errorLabel:GetText(), "")
local posted = client.posts[1]
eq(posted.kind, "commodity"); eq(posted.item, commodity); eq(posted.price, 400)
eq(posted.quantity, 1); eq(posted.duration, 2); eq(lure:IsEnabled(), false)
eq(lure:GetText(), "Posting..."); eq(minimum:IsEnabled(), false); eq(lurePrice:IsEnabled(), false); eq(buy:IsEnabled(), false)
eq(maximumPurchase:IsEnabled(), false)
eq(lastAttempt("pending").stage, "post"); eq(#attempts, beforeLure + 1)
event("UI_ERROR_MESSAGE", 22, "Context only")
plant(); eq(#client.posts, 1); event("AUCTION_HOUSE_AUCTION_CREATED", 123)
eq(client.notice, "Sniper: Planted 1x Item 11 @ 4s."); eq(errorLabel:GetText(), "")
do
    local a = lastAttempt("success")
    eq(#attempts, beforeLure + 1); eq(a.kind, "lure"); eq(a.itemID, 11); eq(a.auctionID, 123)
    eq(a.priceSource, "lurePrice"); eq(a.price, 400); eq(a.maxPrice, 501); eq(a.quantity, 1)
    eq(a.duration, 2); eq(a.deposit, 25); eq(a.depositMoney, client.money)
    eq(a.commodity, true); eq(a.bag, 2); eq(a.slot, 2); eq(a.location, nil); eq(a.seller, nil)
    eq(a.events[1].event, "LURE_READY"); eq(a.events[1].ms, 1210)
    eq(a.events[2].event, "POST_CLICK"); eq(a.events[3].event, "POST_SUBMITTED")
    eq(a.events[4].b, "Context only"); eq(a.events[5].event, "AUCTION_HOUSE_AUCTION_CREATED")
end
eq(#history, 4); eq(rows[1].limit, 1); eq(lure:IsEnabled(), true)
-- Do not post a different item if the scan advances mid-click.
lure:fire("OnMouseDown"); nextOffer(); scanning(2); lure:Click(); eq(#client.posts, 1)
purchaseError("Lure target changed. Nothing posted.")
client.bag[4] = { itemID = 12, kind = 1, guid = "other", hyperlink = "Different hat" }
event("BAG_UPDATE_DELAYED"); eq(lure:IsEnabled(), true); plant(); eq(#client.posts, 1)
purchaseError("Multiple variants of Item 12 in bags. List manually.")
client.bag[4] = nil; event("BAG_UPDATE_DELAYED"); plant()
posted = client.posts[2]
eq(posted.kind, "item"); eq(posted.item, gear); eq(posted.bid, nil); eq(posted.price, 400)
eq(posted.quantity, 1); eq(buy:IsEnabled(), false); client.key(); eq(#client.quotes, quoteCount)
event("AUCTION_HOUSE_POST_ERROR"); eq(lure:IsEnabled(), true); eq(buy:IsEnabled(), true)
purchaseError("Could not post lure.")
eq(lastAttempt("failed", "post_error").commodity, false); eq(attempts[#attempts].itemID, 12)
local matchText = found:GetText()
local resumed = #client.sent
wait(2); eq(errorLabel.alpha, 1); eq(#client.sent, resumed + 1); eq(client.sent[#client.sent], 12)
wait(1); eq(errorLabel.alpha, 0.5)
wait(1); eq(errorLabel:GetText(), ""); eq(found:GetText(), matchText)
-- Clear the shared override to use the highlighted row's own Max Price again.
submit(lurePrice, ""); eq(SniperDB.lurePrice, nil); eq(rows[2].price, 10000)
-- A completed search changes the highlight but not the already queued item.
queueLure(); wait(1.21); eq(#client.posts, 2)
event("ITEM_SEARCH_RESULTS_UPDATED", key); scanning(3)
client.warning = true; wait(1.21); eq(#client.posts, 2)
eq(found:GetText():find("Ready: 1x Item 12 @ " .. S.Money(10000, true), 1, true) ~= nil, true)
eq(found:GetText():find("right-click to cancel", 1, true) ~= nil, true)
lure:fire("OnEnter"); eq(client.tooltip, "Post 1x Item 12 @ 1g"); lure:fire("OnLeave")
confirmLure(); eq(#client.posts, 3)
eq(client.posts[3].item, gear); eq(#client.sent, resumed + 1)
-- Native warnings wait for a real confirmation; cancellation releases the sale lock.
local seller = AuctionHouseFrame.ItemSellFrame
eq(seller.pendingPost[5], 10000); eq(lure:IsEnabled(), false)
client.warning = false; wait(0); eq(seller.pendingPost, nil); eq(lure:IsEnabled(), true)
purchaseError("Lure cancelled.")
eq(lastAttempt("cancelled", "warning_cancelled").events[4].event, "POST_WARNING")
eq(attempts[#attempts].priceSource, "maxPrice"); eq(attempts[#attempts].price, 10000)
S.Stop(); manual:Click(); nextOffer(); scanning(2)
client.warning = true; plant(); client.bag[3] = nil; wait(0)
eq(seller.pendingPost, nil); eq(client.warning, false); eq(lure:IsEnabled(), true)
purchaseError("Bag item changed. Lure cancelled.")
eq(lastAttempt("cancelled", "bag_item_changed").stage, "post")
plant(); eq(#client.posts, 4); purchaseError("Item 12 (#12) not found in carried bags.")
client.bag[3] = gear; event("BAG_UPDATE_DELAYED")
plant(); wait(13); eq(S.scan.post, nil); eq(#client.posts, 5)
purchaseError("No posting receipt. Check your auctions.")
eq(lastAttempt("unknown", "receipt_timeout").submitted, true)
-- A receipt can arrive synchronously inside the posting call.
client.postEvent = "AUCTION_HOUSE_AUCTION_CREATED"; plant(); client.postEvent = nil
eq(S.scan.post, nil); eq(#client.posts, 6); eq(#history, 4); eq(errorLabel:GetText(), "")
eq(lastAttempt("success").auctionID, 123); eq(attempts[#attempts].kind, "lure")
S.Stop(); eq(lure:IsEnabled(), false)
-- 200 Mageweave Cloth in ten full stacks. No loose unit or manual split required.
SniperDB.items = { { id = 4338, name = "Mageweave Cloth", enabled = true, price = 2200 } }
client.bag, client.bagIndex = {}, 4
for i = 1, 10 do
    client.bag[i] = { itemID = 4338, stackCount = 20, guid = "cloth" .. i,
        kind = Enum.ItemCommodityStatus.Commodity, hyperlink = "Mageweave Cloth" }
end
manual:Click(); eq(lure:IsEnabled(), true)
-- The live item locations can be readable before the container details are ready.
client.coldContainer = true; event("BAG_UPDATE_DELAYED"); eq(lure:IsEnabled(), true)
client.bag[1].isLocked = true; client.bag[2].isBound = true; client.bag[3].invalid = true
client.bag[4].guid = nil; event("BAG_UPDATE_DELAYED")
lure:fire("OnEnter"); eq(client.tooltip, "Plant 1x Mageweave Cloth @ 22s")
plant(); eq(#client.posts, 7); eq(client.posts[7].item, client.bag[5])
eq(client.posts[7].quantity, 1); eq(client.posts[7].price, 2200); eq(client.posts[7].kind, "commodity")
event("AUCTION_HOUSE_AUCTION_CREATED", 124)
-- The AH item key can already confirm a commodity while the bag status is unknown.
client.coldContainer = false
for _, stack in ipairs(client.bag) do stack.kind = Enum.ItemCommodityStatus.Unknown end
client.missingKey = 4338; plant(); eq(#client.posts, 7)
purchaseError("Mageweave Cloth found. Item data is not ready.")
client.missingKey = nil; event("ITEM_KEY_ITEM_INFO_RECEIVED", 4338); eq(#client.posts, 7)
plant(); eq(#client.posts, 8); eq(client.posts[8].kind, "commodity")
event("AUCTION_HOUSE_AUCTION_CREATED", 125)
for _, stack in ipairs(client.bag) do stack.invalid = true end
plant(); eq(#client.posts, 8); purchaseError("Mageweave Cloth found. Auction House rejected the item.")
client.bag = {}; plant(); eq(#client.posts, 8); purchaseError("Mageweave Cloth (#4338) not found in carried bags.")
lure:fire("OnLeave"); S.Stop()
-- Partial pages: stop immediately above the cap, but not at the cap.
local function partialScan(id, results)
    S.Stop()
    SniperDB.items = { { id = id, name = "Item " .. id, icon = 1, enabled = true, price = 500 } }
    client.partial, client.more = true, nil
    if id == 12 then client.items[id] = results else client.commodities[id] = results end
    manual:Click(); wait(1.21)
    if id == 12 then event("ITEM_SEARCH_RESULTS_UPDATED", key)
    else event("COMMODITY_SEARCH_RESULTS_UPDATED", id) end
end
local reads = client.bagReads
partialScan(11, { tier(11, 3, 500), tier(11, 6, 501) })
eq(S.scan.query, nil); eq(S.scan.match.quantity, 3); eq(S.scan.match.total, 1500)
wait(1.21); eq(client.more, nil); eq(client.bagReads, reads)
local confirms = #client.confirms
buy:Click(); event("COMMODITY_PRICE_UPDATED", 500, 1500)
eq(#client.confirms, confirms + 1); eq(client.confirms[confirms + 1][2], 3)
event("COMMODITY_PURCHASE_SUCCEEDED"); eq(client.bagReads, reads)
SniperDB.minQty = 4
partialScan(11, { tier(11, 3, 500), tier(11, 6, 501) })
eq(S.scan.query, nil); eq(buy:IsEnabled(), false); eq(S.scan.prices[11], 500)
SniperDB.minQty = nil
partialScan(11, { tier(11, 4, 501) })
eq(S.scan.query, nil); eq(buy:IsEnabled(), false); eq(S.scan.prices[11], 501)
partialScan(11, { tier(11, 1, 500) }); wait(1.21); eq(client.more, 11)
client.commodities[11][2] = tier(11, 3, 500)
client.commodities[11][3] = tier(11, 1, 510)
event("COMMODITY_SEARCH_RESULTS_ADDED", 11)
eq(S.scan.query, nil); eq(S.scan.match.quantity, 4); eq(S.scan.match.total, 2000)
partialScan(11, {}); wait(1.21); eq(client.more, 11)
local cheap = { itemKey = key, auctionID = 1, buyoutAmount = 500 }
local costly = { itemKey = key, auctionID = 2, buyoutAmount = 501 }
partialScan(12, { cheap, costly, { itemKey = key, auctionID = 3, minBid = 1 } })
eq(S.scan.query, nil); eq(S.scan.match.auctionID, 1); wait(1.21); eq(client.more, nil)
partialScan(12, { cheap }); wait(1.21); eq(client.more, 12)
client.missingKey = 12 -- The initial query couldn't request a buyout sort.
partialScan(12, { costly }); wait(1.21); eq(client.more, 12)
eq(client.bagReads, reads)
S.Stop(); client.partial, client.missingKey = false, nil
-- The preview can grow or shrink, but the remaining cap and Min Qty still apply.
local watch = { id = 4338, icon = 1, name = "Mageweave Cloth", enabled = true, price = 500, limit = 5 }
SniperDB.items = { watch }
local function cloth(qty, price)
    client.commodities[4338] = { tier(4338, qty, price) }
end
local function preview(qty, price)
    cloth(qty, price); manual:Click(); wait(1.21); event("COMMODITY_SEARCH_RESULTS_UPDATED", 4338)
    status("Match Found")
end
-- Diagnostics must not turn a failed or unacknowledged submission into a receipt.
do
    local start, receipts = #attempts, #history
    preview(3, 400); cloth(0, 400); buy:Click()
    eq(lastAttempt("failed", "no_supply").stage, "click")
    preview(3, 400); buy:Click(); wait(0.125); event("COMMODITY_PRICE_UPDATED", 420, 1260)
    cloth(1, 700); wait(0.05); event("UI_ERROR_MESSAGE", 22, "Auction not found")
    event("COMMODITY_PURCHASE_FAILED")
    local failed = lastAttempt("failed", "purchase_failed")
    eq(failed.events[1].ms, 125); eq(failed.events[2].b, "Auction not found")
    eq(failed.events[3].event, "COMMODITY_PURCHASE_FAILED"); eq(failed.elapsedMs, 175)
    eq(failed.current.total, 1200); eq(failed.quote.total, 1260)
    eq(failed.failureCache.market, 700); eq(failed.failureCache.order.available, 0)
    preview(3, 400); buy:Click(); event("COMMODITY_PRICE_UPDATED", 400, 1200)
    event("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED"); wait(13)
    eq(lastAttempt("unknown", "receipt_timeout").stage, "confirm")
    event("COMMODITY_PURCHASED", 4338, 3); eq(#attempts, start + 3)
    local ah = C_AuctionHouse
    local request, confirm = ah.StartCommoditiesPurchase, ah.ConfirmCommoditiesPurchase
    ah.StartCommoditiesPurchase = function() error("request rejected", 0) end
    preview(3, 400); buy:Click(); eq(lastAttempt("failed", "start_error").apiError, "request rejected")
    ah.StartCommoditiesPurchase = request
    ah.ConfirmCommoditiesPurchase = function() error("confirmation rejected", 0) end
    preview(3, 400); buy:Click(); event("COMMODITY_PRICE_UPDATED", 400, 1200)
    eq(lastAttempt("failed", "confirm_error").apiError, "confirmation rejected")
    ah.ConfirmCommoditiesPurchase = confirm
    preview(3, 400); buy:Click(); S.Stop(); eq(lastAttempt("cancelled", "stopped").stage, "quote")
    eq(#attempts, start + 6); eq(#history, receipts); eq(watch.limit, 5)
end
preview(4, 400); cloth(2, 470); buy:Click()
eq(client.quotes[#client.quotes][2], 2); eq(S.scan.pending.order.total, 940)
-- The server quote is authoritative even if cached listings change again.
cloth(20, 450); event("COMMODITY_PRICE_UPDATED", 500, 1000)
eq(client.confirms[#client.confirms][2], 2); eq(S.scan.pending.order.total, 1000)
eq(watch.limit, 5); event("COMMODITY_PURCHASED", 4338, 2)
eq(watch.limit, 3); eq(history[#history].quantity, 2); eq(history[#history].total, 1000)
eq(#history[#history].levels, 0); eq(S.session[4338].spent, 1000)
do
    local a = lastAttempt("success")
    eq(a.preview.quantity, 4); eq(a.preview.total, 1600); eq(a.current.quantity, 2)
    eq(a.current.total, 940); eq(a.current.levels[1].unitPrice, 470); eq(a.quote.total, 1000)
    eq(a.maxQty, 5); eq(a.current.row, nil); eq(a.preview.key, nil)
end
preview(1, 450); cloth(20, 420); client.key()
eq(client.quotes[#client.quotes][2], 3)
event("COMMODITY_PRICE_UPDATED", 390, 1170); eq(client.confirms[#client.confirms][2], 3)
event("COMMODITY_PURCHASE_SUCCEEDED"); eq(watch.limit, 0); eq(S.session[4338].spent, 2170)
eq(S.session[4338].bought, 5); eq(history[#history].total, 1170)
-- Neither a rounded-down unit price nor a changed limit may bypass a cap.
watch.limit = 3
local before = #client.confirms
preview(3, 400); buy:Click(); event("COMMODITY_PRICE_UPDATED", 500, 1501)
purchaseError("Slippage! New price 5s 1c exceeds 5s")
eq(lastAttempt("failed", "slippage").quote.total, 1501); eq(attempts[#attempts].quote.unitPrice, 500)
eq(buy:IsEnabled(), false); eq(auto:GetText(), "Stop"); auto:Click(); status("Stopped")
preview(3, 400); buy:Click(); event("COMMODITY_PRICE_UPDATED", 501, 1500)
purchaseError("Slippage! New price 5s 1c exceeds 5s")
eq(S.ActiveRow(), watch); S.Stop()
preview(3, 400); buy:Click(); watch.limit = 2; event("COMMODITY_PRICE_UPDATED", 400, 1200)
purchaseError("Order no longer within limits.")
eq(lastAttempt("failed", "limits_changed").maxQty, 3); eq(attempts[#attempts].quote.maxQty, 2)
preview(2, 400); buy:Click(); client.money = 850; event("COMMODITY_PRICE_UPDATED", 450, 900)
purchaseError("Not enough money."); client.money = 10000
eq(lastAttempt("failed", "insufficient_funds").quote.money, 850)
eq(#client.confirms, before); eq(watch.limit, 2); eq(S.session[4338].bought, 5)
preview(1, 450); cloth(2, 501); local prior = #client.quotes
buy:Click(); eq(#client.quotes, prior); purchaseError("Listing changed.")
eq(lastAttempt("failed", "above_max_price").market, 501); eq(attempts[#attempts].current.available, 0)
-- A slipped manual order gets a fresh search, never a second automatic quote.
do
    watch.limit, client.money = 100, 100000
    local receipts, cancels = #history, client.cancels
    preview(100, 400); buy:Click(); event("COMMODITY_PRICE_UPDATED", 600, 60000)
    eq(client.cancels, cancels + 1); eq(watch.limit, 100); eq(#history, receipts)
    eq(S.ActiveRow(), watch); eq(buy:IsEnabled(), false); eq(buy:GetText(), "BUY")
    eq(found:GetText():find("Rechecking.+Mageweave Cloth") ~= nil, true)
    local n = #client.sent
    client.key(); buy:Click(); wait(1.19); eq(#client.sent, n)
    wait(0.02); eq(client.sent[n + 1], 4338)
    client.commodities[4338] = { tier(4338, 10, 400), tier(4338, 10, 450), tier(4338, 80, 700) }
    event("COMMODITY_SEARCH_RESULTS_UPDATED", 4338)
    eq(#client.quotes, prior + 1); eq(#client.confirms, before); eq(S.scan.match.quantity, 20)
    eq(S.scan.match.total, 8500); eq(found:GetText():find("^Retry .+20 @ ") ~= nil, true)
    eq(buy:IsEnabled(), true); eq(buy:GetText(), "BUY")
    cloth(150, 400); client.key(); eq(client.quotes[#client.quotes][2], 20)
    event("COMMODITY_PRICE_UPDATED", 400, 8000); eq(client.confirms[#client.confirms][2], 20)
    eq(watch.limit, 100); event("COMMODITY_PURCHASED", 4338, 20)
    eq(watch.limit, 80); eq(#history, receipts + 1); eq(history[#history].quantity, 20)
    eq(history[#history].total, 8000); status("Stopped")
    eq(lastAttempt("success").retryOf, #attempts - 1); eq(attempts[#attempts].current.retryCap, 20)
    eq(attempts[#attempts - 1].recheck.order.available, 20)
    local function slip()
        buy:Click()
        event("COMMODITY_PRICE_UPDATED", 600, S.scan.pending.order.quantity * 600)
    end
    local function refresh(qty)
        wait(1.21); eq(S.scan.query.row, watch); cloth(qty, 400)
        event("COMMODITY_SEARCH_RESULTS_UPDATED", 4338)
    end
    -- Rebuild the reduced total from the cheapest tiers, not the rejected average.
    preview(10, 400); slip(); wait(1.21)
    client.commodities[4338] = { tier(4338, 8, 480), tier(4338, 2, 300) }
    event("COMMODITY_SEARCH_RESULTS_UPDATED", 4338)
    eq(S.scan.match.total, 2040); eq(S.scan.match.levels[2].quantity, 3)
    cloth(3, 450); buy:Click(); eq(client.quotes[#client.quotes][2], 3)
    eq(S.scan.pending.order.total, 1350); event("COMMODITY_PRICE_UNAVAILABLE"); status("Stopped")
    -- Listings can lag behind the quote. Repeated retries strictly decrease,
    -- even if an automatic pass or a click sees more supply than before.
    watch.limit = nil; S.SetMinimum(5); S.Start(true); refresh(9); slip()
    status("Watching"); refresh(10); status("Match Found")
    eq(S.scan.match.quantity, 4); eq(S.scan.match.total, 1600)
    eq(found:GetText():find("reduced from 9") ~= nil, true)
    refresh(20); eq(S.scan.match.quantity, 4); eq(S.scan.match.available, 20)
    slip(); eq(client.quotes[#client.quotes][2], 4); refresh(20)
    eq(S.scan.match.quantity, 2); slip(); refresh(20); eq(S.scan.match.quantity, 1)
    slip(); eq(S.scan.recheck, nil); eq(#history, receipts + 1); S.Stop()
    preview(10, 400); slip(); refresh(4); status("Stopped"); purchaseError("Supply below Min Purchase Qty.")
    S.SetMinimum(nil); preview(10, 400); slip(); refresh(0); status("Stopped")
    purchaseError("No qualifying supply left.")
    preview(10, 400); slip(); refresh(5); S.SetMinimum(6); status("Stopped"); S.SetMinimum(nil)
    preview(10, 400); slip(); wait(1.21); wait(12); status("Stopped")
    purchaseError("Search timed out for Mageweave Cloth.")
    preview(10, 400); slip(); wait(1.21); event("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED")
    status("Stopped"); purchaseError("Recheck interrupted.")
    -- Ignore stale quotes and unrelated results; wait for all eligible tiers.
    preview(10, 400); slip(); wait(1.21)
    event("COMMODITY_PRICE_UPDATED", 400, 4000); event("COMMODITY_SEARCH_RESULTS_UPDATED", 11)
    event("ITEM_SEARCH_RESULTS_UPDATED", C_AuctionHouse.MakeItemKey(4338))
    eq(buy:IsEnabled(), false); eq(S.scan.query.waiting, true)
    client.partial, client.more = true, nil; cloth(3, 400)
    event("COMMODITY_SEARCH_RESULTS_UPDATED", 4338); eq(buy:IsEnabled(), false)
    wait(1.21); eq(client.more, 4338)
    client.commodities[4338][2] = tier(4338, 5, 450, 2)
    client.commodities[4338][3] = tier(4338, 10, 550)
    event("COMMODITY_SEARCH_RESULTS_ADDED", 4338); client.partial = false
    eq(S.scan.match.quantity, 6); eq(S.scan.match.total, 2550); eq(S.scan.match.available, 6)
    client.money = 2000; buy:Click(); purchaseError("Not enough money.")
    client.money = 100000; cloth(10, 400); buy:Click(); eq(client.quotes[#client.quotes][2], 6)
    event("COMMODITY_PRICE_UNAVAILABLE"); status("Stopped")
    preview(10, 400); slip(); S.Changed(watch); status("Stopped")
    preview(10, 400); slip(); wait(1.21); C_AuctionHouse.StartCommoditiesPurchase(88, 1)
    event("COMMODITY_SEARCH_RESULTS_UPDATED", 4338); status("Stopped")
    -- Hold queued matches behind the retry while another row finishes a page.
    local other = { id = 11, icon = 1, name = "Other", enabled = true, price = 500 }
    SniperDB.items[2] = other
    preview(10, 400); wait(1.21); eq(S.scan.query.row, other); slip()
    client.commodities[11] = { tier(11, 2, 400) }
    event("COMMODITY_SEARCH_RESULTS_UPDATED", 11); eq(S.scan.offers[1].row, other)
    status("Watching"); eq(S.scan.match, nil); client.key(); eq(S.scan.pending, nil)
    refresh(8); eq(S.scan.match.row, watch); eq(S.scan.match.quantity, 8)
    eq(S.scan.offers[2].row, other); slip(); refresh(0); eq(S.scan.match.row, other)
    -- A queued retry cancelled by an edit must not disturb a different query.
    preview(10, 400); wait(1.21); slip(); watch.enabled = false; S.Changed(watch)
    eq(S.scan.recheck, nil); eq(S.scan.query.row, other)
    event("COMMODITY_SEARCH_RESULTS_UPDATED", 11); eq(S.scan.match.row, other)
    eq(S.scan.pass, nil); watch.enabled = true
    eq(#client.confirms, before + 1); eq(#history, receipts + 1)
    SniperDB.items[2] = nil; S.Stop()
    preview(10, 400); slip(); event("AUCTION_HOUSE_CLOSED"); eq(S.scan.recheck, nil)
    event("AUCTION_HOUSE_SHOW"); wait(0); status("Stopped")
    watch.limit, client.money, prior = 2, 10000, #client.quotes
end
-- A scan may refresh this same watch while the mouse button is down.
cloth(1, 400); auto:Click(); wait(1.21); event("COMMODITY_SEARCH_RESULTS_UPDATED", 4338)
buy:fire("OnMouseDown"); cloth(3, 490); wait(1.21); event("COMMODITY_SEARCH_RESULTS_UPDATED", 4338)
buy:Click(); eq(#client.quotes, prior + 1); eq(client.quotes[#client.quotes][2], 2)
eq(lastAttempt("pending").preview.quantity, 1); eq(attempts[#attempts].refreshed.quantity, 2)
event("COMMODITY_PRICE_UNAVAILABLE"); S.Stop()
-- Never transfer an in-progress click to another watch, or a buyout to another auction.
SniperDB.items[2] = { id = 12, name = "Hat", icon = 2, enabled = true, price = 500, limit = 1 }
client.items[12] = { { itemKey = key, auctionID = 123, buyoutAmount = 450 } }
preview(1, 400); buy:fire("OnMouseDown"); wait(1.21); event("ITEM_SEARCH_RESULTS_UPDATED", key)
watch.enabled = false; S.Changed(watch); eq(S.scan.match.row.id, 12)
local bidCount = #client.bids
buy:Click(); eq(#client.bids, bidCount)
eq(lastAttempt("cancelled", "target_changed").refreshed.itemID, 12)
client.items[12][1].auctionID = 124; buy:Click(); eq(#client.bids, bidCount)
eq(lastAttempt("failed", "auction_changed").preview.auctionID, 123); eq(attempts[#attempts].current.auctionID, 124)
manual:Click(); wait(1.21); event("ITEM_SEARCH_RESULTS_UPDATED", key)
client.items[12][1].buyoutAmount = 500; buy:Click(); eq(#client.bids, bidCount + 1)
eq(client.bids[#client.bids][1], 124); eq(client.bids[#client.bids][2], 500)
event("AUCTION_HOUSE_PURCHASE_COMPLETED", 124); eq(SniperDB.items[2].limit, 0)
-- A rescan of the same match must not cut short a lure error.
watch.enabled, watch.limit = true, 5
SniperDB.items = { watch }; cloth(2, 400)
auto:Click(); wait(1.21); event("COMMODITY_SEARCH_RESULTS_UPDATED", 4338)
plant(); purchaseError("Mageweave Cloth (#4338) not found in carried bags.")
wait(1.21); event("COMMODITY_SEARCH_RESULTS_UPDATED", 4338)
purchaseError("Mageweave Cloth (#4338) not found in carried bags.")
cloth(3, 400); wait(1.21); event("COMMODITY_SEARCH_RESULTS_UPDATED", 4338)
eq(errorLabel:GetText(), ""); eq(S.scan.match.quantity, 3)
client.bag = { { itemID = 4338, kind = 2, guid = "cloth", hyperlink = "Mageweave Cloth" } }
plant(); event("AUCTION_HOUSE_SHOW_ERROR", 42); purchaseError("Item not found.")
eq(lastAttempt("failed", "post_error").events[4].a, 42); eq(attempts[#attempts].message, "Item not found.")
plant(); event("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED"); purchaseError("Posting interrupted. Check your auctions.")
eq(lastAttempt("unknown", "message_dropped").stage, "post")
do
    local post = C_AuctionHouse.PostCommodity
    C_AuctionHouse.PostCommodity = function() error("listing rejected", 0) end
    plant(); eq(lastAttempt("failed", "post_api_error").apiError, "listing rejected")
    C_AuctionHouse.PostCommodity = post
end
-- Stopping or editing a queued price cannot result in a delayed or repriced sale.
local count = #client.posts
-- A queued click cannot leak into confirmation; the paused slot cannot buy or scan.
local beforePause, beforeQuotes = #client.sent, #client.quotes
queueLure(); lure:fire("OnMouseDown"); wait(1.21); lure:Click()
eq(lure:GetText(), "Post Lure"); eq(#client.posts, count)
client.key(); wait(4); eq(#client.quotes, beforeQuotes); eq(#client.sent, beforePause)
lure:fire("OnMouseDown"); lure:Click("RightButton")
eq(S.scan.readyLure, nil); eq(lure:GetText(), "Plant Lure"); eq(#client.posts, count)
eq(lastAttempt("cancelled", "right_click").stage, "ready")
eq(buy:IsEnabled(), true); wait(1.19); eq(#client.sent, beforePause)
queueLure(); wait(0.02); eq(lure:GetText(), "Post Lure")
client.bag[1].guid = "other"; confirmLure(); eq(#client.posts, count)
purchaseError("Bag item changed. Nothing posted.")
queueLure(); wait(1.21); client.throttled = true; confirmLure(); client.throttled = false
purchaseError("Auction House busy."); eq(#client.posts, count)
queueLure(); wait(1.21); watch.price = 501; confirmLure()
purchaseError("Lure target changed. Nothing posted."); eq(#client.posts, count)
watch.price = 500; S.Changed(watch)
queueLure(); wait(1.21); lure:fire("OnMouseDown"); wait(30); lure:Click()
eq(S.scan.queuedLure, nil); eq(S.scan.readyLure, nil); eq(#client.posts, count)
purchaseError("Lure expired. Nothing posted.")
eq(lastAttempt("cancelled", "expired").stage, "ready")
queueLure(); auto:Click(); wait(2); eq(S.scan.queuedLure, nil); eq(#client.posts, count)
eq(lastAttempt("cancelled", "stopped").stage, "queued")
manual:Click(); queueLure(); watch.price = 501; S.Changed(watch); wait(1.21)
purchaseError("Lure target changed. Nothing posted."); eq(#client.posts, count)
watch.price = 500; S.Changed(watch)
-- A click on the last in-flight manual query still gets exactly one slot.
wait(1.21); queueLure(); event("COMMODITY_SEARCH_RESULTS_UPDATED", 4338); eq(S.scan.pass, nil)
local searches = #client.sent
client.throttled = true; wait(1.21); eq(#client.posts, count)
client.throttled = false; wait(0); eq(#client.posts, count); confirmLure()
eq(#client.posts, count + 1); eq(client.posts[#client.posts].price, 500)
event("AUCTION_HOUSE_AUCTION_CREATED", 126); wait(2); eq(#client.posts, count + 1); eq(#client.sent, searches)
-- Posting instead of pagination must not lose the pending page or time it out.
client.partial, client.more = true, nil
manual:Click(); wait(1.21); event("COMMODITY_SEARCH_RESULTS_UPDATED", 4338)
plant(); eq(client.more, nil); eq(#client.posts, count + 2)
wait(11); event("AUCTION_HOUSE_AUCTION_CREATED", 127); wait(0)
eq(client.more, 4338); eq(#client.posts, count + 2)
client.partial = false; event("COMMODITY_SEARCH_RESULTS_ADDED", 4338)
auto:Click(); queueLure(); wait(1.21); eq(lure:GetText(), "Post Lure")
auto:Click(); eq(S.scan.readyLure, nil); eq(#client.posts, count + 2)
auto:Click(); queueLure(); wait(1.21); event("AUCTION_HOUSE_CLOSED")
eq(S.scan.readyLure, nil); eq(#client.posts, count + 2)
eq(lastAttempt("cancelled", "auction_closed").stage, "ready")
event("AUCTION_HOUSE_SHOW"); wait(0); auto:Click()
plant(); event("AUCTION_HOUSE_CLOSED"); event("AUCTION_HOUSE_POST_ERROR")
eq(client.notice, "Sniper: Could not post lure."); eq(S.scan.post, nil)
eq(lastAttempt("failed", "post_error").events[4].event, "AUCTION_HOUSE_CLOSED")
-- Forever loads the crafting form on demand. The last AH close left its frame
-- shown in the mock, so also verify the auction event gate independently.
local form = CreateFrame("Frame")
local reagents = CreateFrame("Frame", nil, form)
form.Reagents = reagents
reagents.Label = reagents:CreateFontString()
function reagents.Label:GetStringWidth() return self.measured or 0 end
Enum.CraftingReagentType = { Basic = 1 }
function form:Init(materials)
    self.materials = materials
    reagents:SetShown(materials ~= nil)
end
function form:GetRecipeInfo() return self.materials end
function form:GetSlotsByReagentType(kind)
    assert(kind == Enum.CraftingReagentType.Basic)
    return self.materials
end
local function ingredient(id)
    local slot = CreateFrame("Frame", nil, reagents)
    slot.Name = slot:CreateFontString()
    slot.Name:SetText("0/3 Item " .. id)
    slot.schematic = { reagentType = 1, quantityRequired = 3, reagents = { { itemID = id } } }
    function slot.schematic:GetQuantityRequired(reagent)
        return reagent.quantity or self.quantityRequired
    end
    function slot:GetReagentSlotSchematic() return self.schematic end
    return slot
end
local function priceLabel(slot)
    for _, f in ipairs(client.frames) do
        if f.parent == slot and f ~= slot.Name and f.kind == "Texture" then return f end
    end
end
ProfessionsFrame = { CraftingPage = { SchematicForm = form } }
local clothSlot, dye = ingredient(4338), ingredient(2325)
form:Init({ clothSlot, dye })
event("ADDON_LOADED", "Blizzard_Professions")
local snipe = find("Button", "Snipe")
eq(snipe:IsVisible(), false); eq(priceLabel(clothSlot), nil)
eq(snipe.ignoreInLayout, true); reagents:SetScript("OnUpdate", nil)
local cached = { [4338] = 45050 }
local lookups, sent = 0, #client.sent
Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function(caller, id)
    assert(caller == "Sniper" and type(id) == "number")
    lookups = lookups + 1
    return cached[id]
end } } }
wait(1); eq(lookups, 2); eq(#client.sent, sent)
local price = priceLabel(clothSlot)
local caption = "|cffffd100Auction:|r"
eq(price:GetText(), caption .. " " .. S.Money(45050, true))
for _, coin in ipairs({ "Gold", "Silver", "Copper" }) do
    eq(price:GetText():find("UI-" .. coin .. "Icon:", 1, true) ~= nil, true)
end
eq(price.color[1], 1); eq(price.color[2], 1); eq(price.color[3], 1)
eq(price.width, 270); eq(price.points.TOPLEFT.y, -32)
eq(clothSlot.Name:GetText(), "0/3 Item 4338"); eq(clothSlot.Name.height, 27)
eq(priceLabel(dye):GetText(), caption .. " |cff999999—|r")
form:Hide(); wait(2); eq(lookups, 2); eq(clothSlot.Name.height, 36)
cached[4338] = 200; form:Show(); eq(price:GetText(), caption .. " " .. S.Money(200, true))
clothSlot.schematic.quantityRequired = 5; wait(1)
eq(price:GetText(), caption .. " " .. S.Money(200, true))
form:Init({ dye }); eq(price:IsShown(), false); eq(clothSlot.Name.height, 36)
-- A five-material enchant must leave Optional Target and the footer in place.
-- Forever's 160 x 50 slots start 45 units apart in each column.
Professions = { LayoutReagentSlots = function() error("Sniper must not resize the recipe grid") end }
local function checkSlot(slot, narrow, hasVendor)
    local auction = priceLabel(slot)
    local origin = auction.points.TOPLEFT
    eq(origin.x, 46); eq(auction.width, narrow and 112 or 270)
    eq(origin.x + auction.width <= (narrow and 160 or 325), true)
    local nameTop = 25 - slot.Name.points.LEFT.y - slot.Name.height / 2
    eq(nameTop + slot.Name.height <= -origin.y, true)
    local bottom = -origin.y + auction.height
    if hasVendor then
        local vendor = auction.vendor
        eq(vendor.points.TOPLEFT.relative, auction); eq(vendor.width, auction.width)
        bottom = bottom - vendor.points.TOPLEFT.y + vendor.height
    end
    eq(bottom <= 50 and bottom - nameTop <= 45, true)
end
local originalHeight = reagents.height
local shard = ingredient(55)
shard.Name:SetText("0/6 Large Glimmering Shard")
form:Init({ clothSlot, dye, shard, ingredient(4338), ingredient(56) })
eq(price:GetText(), caption .. " " .. S.Money(200, true)); eq(price:IsVisible(), true)
checkSlot(clothSlot, true, false); checkSlot(shard, true, false)
eq(shard.Name.height, 27); eq(reagents.height, originalHeight)
-- A UI script replacement must not stop price refreshes on an open form.
form:SetScript("OnUpdate", nil); cached[4338] = 213; wait(1)
eq(price:GetText(), caption .. " " .. S.Money(213, true))
cached[4338] = 200; wait(1)
form.isRecraft = true
form:Init({ clothSlot, dye, ingredient(4338), ingredient(55) }); checkSlot(clothSlot, true, false)
form.isRecraft = false; form.salvageSlot = CreateFrame("Frame", nil, reagents)
form:Init({ clothSlot, dye, ingredient(4338), ingredient(55) }); checkSlot(clothSlot, true, false)
-- Merchant costs are already per unit, not sell values or recipe totals.
local merchant = { [2325] = 125.5, [4338] = 0 }
Auctionator.API.v1.GetVendorPriceByItemID = function(caller, id)
    assert(caller == "Sniper" and type(id) == "number")
    return merchant[id]
end
wait(1)
local vendor = priceLabel(dye).vendor
local vendorCaption = "|cffffd100Vendor:|r "
eq(priceLabel(dye):GetText(), caption .. " |cff999999—|r")
eq(vendor:GetText(), vendorCaption .. S.Money(126, true)); eq(vendor:IsVisible(), true)
checkSlot(dye, true, true); eq(dye.Name.textScale, 0.8)
eq(vendor.color[1], 1); eq(vendor.color[2], 1); eq(vendor.color[3], 1)
eq(price.vendor, nil); wait(1); eq(reagents.height, originalHeight)
form.salvageSlot = nil
form:Init({ clothSlot, dye, ingredient(4338), ingredient(0) })
eq(price.points.TOPLEFT.y, -32); eq(price:GetText(), caption .. " " .. S.Money(200, true))
eq(priceLabel(clothSlot), price); eq(price:IsVisible(), true)
checkSlot(dye, false, true); eq(dye.Name.textScale, 1); eq(vendor:IsVisible(), true)
merchant[2325] = 45050; wait(1)
eq(vendor:GetText(), vendorCaption .. S.Money(45050, true))
merchant[2325] = nil; wait(1); eq(vendor:IsShown(), false); checkSlot(dye, false, false)
merchant[4338] = 400; wait(1); checkSlot(clothSlot, false, true)
eq(price.vendor:GetText(), vendorCaption .. S.Money(400, true)); eq(price.vendor:IsVisible(), true)
eq(price:GetText(), caption .. " " .. S.Money(200, true))
form:Hide(); eq(price.vendor:IsShown(), false); eq(clothSlot.Name.width, 108); eq(clothSlot.Name.height, 36)
form:Show(); eq(price.vendor:IsVisible(), true)
Auctionator.API.v1.GetVendorPriceByItemID = nil; wait(1)
eq(price.vendor:IsShown(), false); eq(price:IsVisible(), true); eq(reagents.height, originalHeight)
event("AUCTION_HOUSE_SHOW"); wait(0); eq(snipe:IsVisible(), true)
eq(snipe.points.LEFT.x, 190); reagents.Label.measured = 79; wait(1)
eq(snipe.points.LEFT.relative, reagents.Label); eq(snipe.points.LEFT.x, 89)
local old, savedHistory, session = SniperDB.items, SniperDB.history, S.session
S.panel:Hide(); eq(snipe:IsVisible(), true)
client.uncached = 2325; snipe:Click(); eq(SniperDB.items, old)
client.uncached = nil; snipe:Click(); eq(S.panel:IsVisible(), true); eq(S.panel.raised, true)
local imported = SniperDB.items
eq(#imported, 2); eq(imported[1].id, 4338); eq(imported[2].id, 2325)
eq(imported[2].icon, 2525)
for i, row in ipairs(imported) do
    eq(row.enabled, true); eq(find("CheckButton", nil, i):GetChecked(), true)
    eq(not S.Eligible(row), true)
end
eq(imported[1].price, nil); eq(imported[1].limit, nil)
eq(SniperDB.history, savedHistory); eq(S.session, session); eq(#client.sent, sent)
eq(S.scan.status, "Stopped"); eq(buy:IsEnabled(), false)
-- A watchlist replacement stops a scan and invalidates queued sales and stale Add results.
client.uncached = 999; submit(input, "999")
submit(find("EditBox"), "5s"); eq(S.Eligible(imported[1]), true)
find("CheckButton", nil, 2):Click() -- Keep only the cloth watch active for this cache test.
-- Keep the same recipe open across successive scans, even when the public
-- Auctionator cache lags behind, then accept a newer price from Auctionator.
S.Start(true)
for _, unit in ipairs({ 601, 375 }) do
    wait(1.21)
    client.commodities[4338] = { tier(4338, 6, unit) }
    local before = lookups
    event("COMMODITY_SEARCH_RESULTS_UPDATED", 4338)
    eq(lookups, before); wait(0)
    eq(S.scan.prices[4338], unit)
    eq(price:GetText(), caption .. " " .. S.Money(unit, true))
    eq(priceLabel(dye):GetText(), caption .. " |cff999999—|r")
    if unit == 601 then
        wait(1); eq(price:GetText(), caption .. " " .. S.Money(unit, true))
    end
end
eq(#client.sent, sent + 2); sent = #client.sent
cached[4338] = 355; wait(1); eq(#client.sent, sent)
eq(price:GetText(), caption .. " " .. S.Money(355, true))
-- A scan can supply the first known price. An empty result falls back to
-- Auctionator rather than leaving an obsolete live price in the recipe.
cached[4338] = nil; wait(0.21)
client.commodities[4338] = { tier(4338, 1, 410) }
event("COMMODITY_SEARCH_RESULTS_UPDATED", 4338); wait(0)
eq(price:GetText(), caption .. " " .. S.Money(410, true))
wait(1.21); cached[4338] = 414; client.commodities[4338] = {}
event("COMMODITY_SEARCH_RESULTS_UPDATED", 4338); wait(0)
eq(price:GetText(), caption .. " " .. S.Money(414, true))
eq(#client.sent, sent + 2); sent = #client.sent
queueLure(); eq(S.scan.queuedLure.row, imported[1])
form:Init({ dye }); snipe:Click(); eq(S.scan.queuedLure, nil); eq(S.scan.auto, false)
client.uncached = nil; event("ITEM_DATA_LOAD_RESULT", 999, true)
eq(#SniperDB.items, 1); eq(SniperDB.items[1].id, 2325); eq(input:GetText(), "")
local dyeList = SniperDB.items
form:Init(nil); eq(snipe:IsVisible(), false); eq(SniperDB.items, dyeList)
form:Init({ ingredient(0) }); eq(snipe:IsVisible(), false)
form:Init({ clothSlot }); S.scan.post = {}; snipe:Click(); S.scan.post = nil
eq(SniperDB.items, dyeList); eq(client.notice, "Sniper: Finish the current transaction first.")
clothSlot.schematic.reagents[2] = { itemID = 777, quantity = 2 }
function clothSlot:GetAllocationDetails() return false, 2 end
cached[777] = 321; wait(1); eq(price:GetText(), caption .. " " .. S.Money(321, true))
snipe:Click(); eq(SniperDB.items[1].id, 777)
event("AUCTION_HOUSE_CLOSED"); eq(snipe:IsVisible(), false); eq(price:IsVisible(), true)
cached[777] = 300; wait(1); eq(price:GetText(), caption .. " " .. S.Money(300, true)); eq(#client.sent, sent)
clothSlot:Hide(); wait(1); eq(price:IsShown(), false); eq(clothSlot.Name.height, 36)
clothSlot:Show(); wait(1); eq(price:IsVisible(), true)
Auctionator = nil; wait(1); eq(price:IsShown(), false); eq(clothSlot.Name.height, 36)
event("AUCTION_HOUSE_SHOW"); wait(0); eq(snipe:IsVisible(), true)
form:Init({ dye }); snipe:Click(); eq(SniperDB.items[1].id, 2325)
-- Each attempt ends exactly once. Lure receipts never count toward purchase history.
local purchases, listings = 0, 0
for id, attempt in ipairs(attempts) do
    eq(attempt.id, id); eq(attempt.status ~= "pending", true); eq(attempt.elapsedMs >= 0, true)
    eq(attempt.kind == "buy" or attempt.kind == "lure", true)
    if attempt.status ~= "success" then eq(type(attempt.reason), "string")
    elseif attempt.kind == "buy" then purchases = purchases + 1
    else listings = listings + 1; eq(attempt.submitted, true) end
end
eq(purchases, #history); eq(listings, 6); eq(SniperDB.attempts, attempts)
-- An earlier queued lure may be pending alongside a purchase on reload.
local queued = { kind = "lure", status = "pending", stage = "queued" }
local interrupted = { status = "pending", stage = "confirm" }
attempts[#attempts + 1] = queued
attempts[#attempts + 1] = interrupted
S.LoadAttempts(); eq(lastAttempt("unknown", "session_ended"), interrupted)
eq(queued.status, "cancelled"); eq(queued.reason, "session_ended"); eq(interrupted.kind, "buy")
local submitted = { kind = "lure", status = "pending", stage = "post", submitted = true }
attempts[#attempts + 1] = submitted
S.LoadAttempts(); eq(lastAttempt("unknown", "session_ended"), submitted)
-- Tooltips explain controls clearly in both enabled and disabled states.
buy:fire("OnEnter"); eq(client.tooltip, "Buy Current Match"); eq(#client.tooltipLines, 1); buy:fire("OnLeave")
auto:fire("OnEnter"); eq(client.tooltip, "Auto Scan"); eq(#client.tooltipLines, 1); auto:fire("OnLeave")
manual:fire("OnEnter"); eq(client.tooltip, "Manual Scan"); eq(#client.tooltipLines, 1); manual:fire("OnLeave")
lure:fire("OnEnter"); eq(client.tooltip, "Plant Lure")
eq(client.tooltipLines[1], "Sells 1 item from your bags at a low price to bait undercutters.")
eq(type(client.tooltipLines[2]), "string"); lure:fire("OnLeave")
lurePrice:fire("OnEnter"); eq(client.tooltip, "Lure Price"); eq(#client.tooltipLines, 1); lurePrice:fire("OnLeave")
minimum:fire("OnEnter"); eq(client.tooltip, "Min Purchase Qty"); eq(#client.tooltipLines, 1); minimum:fire("OnLeave")
maximumPurchase:fire("OnEnter"); eq(client.tooltip, "Max Purchase Qty"); eq(#client.tooltipLines, 1); maximumPurchase:fire("OnLeave")
find("EditBox"):fire("OnEnter"); eq(client.tooltip, "Max Price"); eq(#client.tooltipLines, 1); find("EditBox"):fire("OnLeave")
find("EditBox", nil, 2):fire("OnEnter"); eq(client.tooltip, "Max Total Quantity"); eq(#client.tooltipLines, 1); find("EditBox", nil, 2):fire("OnLeave")
find("Button", "Remove"):fire("OnEnter"); eq(client.tooltip, "Remove"); eq(#client.tooltipLines, 1); find("Button", "Remove"):fire("OnLeave")
snipe:fire("OnEnter"); eq(client.tooltip, "Snipe Recipe Materials"); eq(#client.tooltipLines, 2); snipe:fire("OnLeave")

-- Blank-price watches update market prices in Auto Scan without creating BUY offers.
do
    local commodity = { id = 11, name = "Cloth", icon = 1, limit = 8, enabled = false }
    local gear = { id = 12, name = "Gear", icon = 1, enabled = true }
    S.ReplaceWatches({ commodity, gear })
    find("CheckButton"):Click(); eq(commodity.enabled, true)
    local queries = #client.sent
    manual:Click(); wait(1.21); eq(#client.sent, queries)
    client.commodities[11] = { tier(11, 4, 200, 4) }
    client.items[12] = { { itemKey = key, auctionID = 1, buyoutAmount = 300 } }
    client.partial, client.more = true, nil
    auto:Click(); wait(1.21); eq(client.sent[queries + 1], 11)
    event("COMMODITY_SEARCH_RESULTS_UPDATED", 11)
    wait(1.21); eq(client.more, 11)
    client.commodities[11][2] = tier(11, 2, 400)
    event("COMMODITY_SEARCH_RESULTS_ADDED", 11)
    eq(market(1), "4s"); status("Watching")
    wait(1.21); eq(client.sent[queries + 2], 12)
    event("ITEM_SEARCH_RESULTS_UPDATED", key)
    eq(market(2), "3s"); status("Watching")
    client.partial = false
    submit(find("EditBox"), "5s")
    wait(1.21); event("COMMODITY_SEARCH_RESULTS_UPDATED", 11); status("Match Found")
    submit(find("EditBox"), "")
    eq(commodity.enabled, true); status("Watching")
    auto:Click()
end

-- Cap the purchase across price tiers without lowering the eligible supply or total watch limit.
do
    local watched = { id = 11, name = "Cloth", icon = 1, price = 500, limit = 6, enabled = true }
    S.ReplaceWatches({ watched })
    submit(minimum, "5")
    submit(maximumPurchase, "3"); eq(SniperDB.maxPurchaseQty, 3)
    submit(maximumPurchase, "2.5"); eq(maximumPurchase:GetText(), "3")
    submit(maximumPurchase, "2", "OnEscapePressed"); eq(SniperDB.maxPurchaseQty, 3)
    client.money = 1000000
    client.commodities[11] = { tier(11, 2, 400), tier(11, 8, 450) }
    manual:Click(); wait(1.21); event("COMMODITY_SEARCH_RESULTS_UPDATED", 11)
    eq(S.scan.match.available, 10); eq(S.scan.match.quantity, 3); eq(S.scan.match.total, 1250)
    submit(maximumPurchase, "2")
    eq(S.scan.match.available, 10); eq(S.scan.match.quantity, 2); eq(S.scan.match.total, 800)
    eq(#S.scan.match.levels, 1)
    buy:Click()
    eq(maximumPurchase:IsEnabled(), false); eq(client.quotes[#client.quotes][2], 2)
    event("COMMODITY_PRICE_UPDATED", 400, 800); event("COMMODITY_PURCHASE_SUCCEEDED")
    eq(watched.limit, 4); eq(SniperDB.maxPurchaseQty, 2)
    eq(lastAttempt("success").quote.maxPurchaseQty, 2)
    submit(maximumPurchase, "8")
    manual:Click(); wait(1.21); event("COMMODITY_SEARCH_RESULTS_UPDATED", 11)
    eq(S.scan.match.quantity, 4)
    submit(maximumPurchase, "0"); eq(SniperDB.maxPurchaseQty, nil)
    eq(maximumPurchase:GetText(), "")
end

-- Name suggestions debounce, ignore stale and interrupted searches, and select by keyboard or mouse.
do
    S.Stop()
    local oldRows = SniperDB.items
    local exact, prefix, substring = 81, 82, 83
    client.itemNames[exact], client.itemNames[prefix], client.itemNames[substring] =
        "Mageweave Cloth", "Mageweave Cloth Scrap", "Bolt of Mageweave Cloth"
    local function result(id)
        return { itemKey = C_AuctionHouse.MakeItemKey(id) }
    end

    local queries = #client.browseQueries
    input:SetFocus(); input:SetText("Ma"); wait(0.4); eq(#client.browseQueries, queries)
    input:SetText("Mage"); wait(0.2); input:SetText("Mageweave"); wait(0.2)
    eq(#client.browseQueries, queries)
    wait(0.16); eq(client.browseQueries[queries + 1].searchString, "Mageweave")
    input:SetText("Mageweave Cloth")
    client.browse = { result(exact) }
    event("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    wait(0.36); eq(client.browseQueries[queries + 2].searchString, "Mageweave Cloth")
    client.browse = { result(substring), result(prefix), result(exact), result(exact), result(84) }
    event("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    local firstMatch = find("Texture", tostring(exact)).parent
    local nextMatch = find("Texture", tostring(prefix)).parent
    eq(firstMatch.selected:IsShown(), true)
    input:fire("OnArrowPressed", "DOWN"); eq(nextMatch.selected:IsShown(), true)
    input:fire("OnEnterPressed")
    eq(oldRows[2].id, prefix); eq(oldRows[2].enabled, false)
    eq(nextMatch:IsVisible(), false)

    input:SetFocus(); input:SetText("Mageweave Cloth"); wait(0.36)
    local priorQuery = client.browseQueries[#client.browseQueries]
    C_AuctionHouse.SendBrowseQuery({ searchString = "stock search", filters = {}, sorts = priorQuery.sorts })
    event("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    eq(firstMatch:IsVisible(), false)
    eq(find("Texture", "Item search was interrupted. Press Enter to retry."):IsVisible(), true)
    input:SetText("Mageweave"); wait(0.36)
    client.browse = { result(exact) }; client.missingKey = exact
    event("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", client.browse)
    eq(firstMatch:IsVisible(), false)
    eq(find("Texture", "Loading item names…"):IsVisible(), true)
    client.missingKey = nil; event("ITEM_KEY_ITEM_INFO_RECEIVED", exact)
    eq(firstMatch:IsVisible(), true)
    firstMatch:Click(); eq(oldRows[3].id, exact)
    eq(firstMatch:IsVisible(), false)

    input:SetFocus(); input:SetText("NoSuchItem"); wait(0.36)
    client.browse = {}; event("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    eq(find("Texture", "No matching auctions."):IsVisible(), true)
    client.browseError = "Unavailable"
    input:SetText("Mage"); wait(0.36)
    eq(find("Texture", "Item search failed. Press Enter to retry."):IsVisible(), true)
    client.browseError = nil
    input:fire("OnEnterPressed"); wait(0)
    eq(client.browseQueries[#client.browseQueries].searchString, "Mage")
    wait(5.01)
    eq(find("Texture", "Item search timed out. Press Enter to retry."):IsVisible(), true)

    local browseCount, scanCount = #client.browseQueries, #client.sent
    auto:Click(); wait(1.21); eq(#client.sent, scanCount + 1)
    input:SetFocus(); input:SetText("Mageweave"); wait(0.36)
    eq(#client.browseQueries, browseCount)
    event("COMMODITY_SEARCH_RESULTS_UPDATED", oldRows[1].id)
    wait(0.36); eq(#client.browseQueries, browseCount + 1)
    wait(1.21); eq(#client.sent, scanCount + 1)
    event("AUCTION_HOUSE_BROWSE_FAILURE")
    wait(0.01); eq(#client.sent, scanCount + 2)
    auto:Click()
end

-- Stock purchase frames get one Snipe button each, and the click only adds a watch.
do
    local commodityFrame = CreateFrame("Frame", nil, AuctionHouseFrame)
    AuctionHouseFrame.CommoditiesBuyFrame = commodityFrame
    local display = CreateFrame("Frame", nil, commodityFrame)
    commodityFrame.BuyDisplay = display
    display.GetItemID = function(self) return self.itemID end
    display.BuyButton = CreateFrame("Button", nil, display)
    display.BuyButton:SetSize(196, 22)
    local itemFrame = CreateFrame("Frame", nil, AuctionHouseFrame)
    AuctionHouseFrame.ItemBuyFrame = itemFrame
    itemFrame.BuyoutFrame = CreateFrame("Frame", nil, itemFrame)
    itemFrame.BuyoutFrame.BuyoutButton = CreateFrame("Button", nil, itemFrame.BuyoutFrame)
    itemFrame.BuyoutFrame.BuyoutButton:SetSize(110, 22)
    itemFrame:Hide()
    S.Show()

    local commoditySnipe, itemSnipe
    for _, widget in ipairs(client.frames) do
        if widget.text == "Snipe" and widget.parent == display then commoditySnipe = widget end
        if widget.text == "Snipe" and widget.parent == itemFrame.BuyoutFrame then itemSnipe = widget end
    end
    eq(commoditySnipe.points.TOP.relative, display.BuyButton); eq(commoditySnipe.points.TOP.target, "BOTTOM")
    eq(commoditySnipe.width, 196); eq(commoditySnipe.height, 22)
    eq(itemSnipe.points.RIGHT.relative, itemFrame.BuyoutFrame.BuyoutButton)
    eq(itemSnipe:IsVisible(), false)

    local watched, count = SniperDB.items, #SniperDB.items
    local quotes, bids = #client.quotes, #client.bids
    display.itemID = 85
    client.uncached = display.itemID
    S.panel:Hide(); commoditySnipe:Click(); eq(S.panel:IsVisible(), true)
    eq(#watched, count)
    client.uncached = nil; event("ITEM_DATA_LOAD_RESULT", 85, true)
    local added = watched[count + 1]
    eq(added.id, 85); eq(added.enabled, true); eq(added.price, nil)
    submit(GetCurrentKeyBoardFocus(), "5s", "OnTabPressed")
    submit(GetCurrentKeyBoardFocus(), "7")
    find("CheckButton", nil, count + 1):Click()
    commoditySnipe:Click()
    eq(#watched, count + 1); eq(added.enabled, false); eq(added.price, 500); eq(added.limit, 7)
    commodityFrame:Hide(); itemFrame:Show()
    itemFrame.itemKey = C_AuctionHouse.MakeItemKey(86)
    itemSnipe:Click()
    eq(watched[count + 2].id, 86); eq(watched[count + 2].enabled, true)
    eq(commoditySnipe:IsVisible(), false); eq(#client.quotes, quotes); eq(#client.bids, bids)
    local frames = #client.frames
    S.Show(); eq(#client.frames, frames)
end
print("Sniper: " .. checks .. " checks passed")
