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
do
    eq(SLASH_SNIPER1, "/sniper"); eq(SniperMinimapButton.parent, Minimap)
    SniperMinimapButton:Click(); eq(S.panel:IsVisible(), false)
    SlashCmdList.SNIPER(); eq(S.panel:IsVisible(), true)
    SlashCmdList.SNIPER(); eq(S.panel:IsVisible(), true); eq(S.panel.raised, true)
    event("AUCTION_HOUSE_CLOSED")
    local auction = AuctionHouseFrame
    AuctionHouseFrame = nil
    SniperMinimapButton:Click(); eq(S.panel:IsVisible(), true)
    eq(S.panel.points.CENTER.relative, UIParent)
    eq(auto:IsEnabled(), false); eq(manual:IsEnabled(), false); eq(buy:IsEnabled(), false)
    SniperMinimapButton:Click(); eq(S.panel:IsVisible(), false)
    SlashCmdList.SNIPER(); eq(S.panel:IsVisible(), true)
    AuctionHouseFrame = auction
    event("AUCTION_HOUSE_SHOW"); wait(0)
    eq(S.panel.points.TOPLEFT.relative, auction); eq(auto:IsEnabled(), true); eq(manual:IsEnabled(), true)
end
local function watchCheck(index)
    index = index or 1
    for _, frame in ipairs(client.frames) do
        if frame.kind == "CheckButton" and frame.parent.check == frame then
            index = index - 1
            if index == 0 then return frame end
        end
    end
    error("Missing watch checkbox")
end
local firstRow = watchCheck().parent
local input = find("EditBox", nil, 1, find("Button", "Add").parent)
local rows, history = SniperDB.items, SniperDB.history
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
    watchCheck(i):Click()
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
local function bought(i) return watchCheck(i).parent.bought:GetText() end
local function market(i) return watchCheck(i).parent.market:GetText() end
local function scanning(index)
    for i = 1, 5 do
        local cell = watchCheck(i).parent
        eq(cell.scanning:IsShown(), i == index)
    end
end
eq(market(1), "")
eq(bought(1), "0")
submit(firstRow.price, "2g", "OnEscapePressed")
submit(firstRow.price, "bad")
eq(rows[1].price, 500)
local key = C_AuctionHouse.MakeItemKey(12)
client.items[12] = {
    { itemKey = key, auctionID = 8, buyoutAmount = 3, containsAccountItem = true },
    { itemKey = key, auctionID = 9, buyoutAmount = 10000, quantity = 4 },
    { itemKey = key, auctionID = 10, minBid = 4 },
}
client.commodities[11] = { tier(11, 4, 400, 1), tier(11, 2, 450) }
local second = watchCheck(2).parent
second:Click(); scanning(); eq(second:GetHighlightTexture(), nil)
manual:Click(); status("Watching"); scanning(1)
second:Click(); scanning(1)
do
    local band = second.parent.selection
    eq(band:IsShown(), true); eq(band.points.TOPLEFT.relative, second)
    local paused = watchCheck(3)
    paused:Click(); paused:Click()
    eq(band.points.TOPLEFT.relative, second); scanning(1)
end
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
watchCheck(2):Click()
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
submit(firstRow.price, "4s"); status("Watching"); client.key(); eq(#client.quotes, quotes)
submit(firstRow.price, "5s"); nextOffer(); buy:Click(); event("COMMODITY_PRICE_UPDATED", 500, 500)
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
        local row = watchCheck(i).parent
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
do
    local band = second.parent.selection
    eq(band.points.TOPLEFT.relative.row.id, 16); eq(band.width, second.width)
    find("Slider"):SetValue(0); eq(band:IsShown(), false)
    find("Slider"):SetValue(1); eq(band:IsShown(), true); eq(band.points.TOPLEFT.relative.row.id, 16)
end
find("Button", "Remove"):Click(); eq(#rows, 5); checkTable(false)
eq(second.parent.selection:IsShown(), false)
for i = 16, 30 do submit(input, tostring(i)) end
eq(#rows, 20); eq(find("Slider").value, 15)
find("Button", "Remove"):Click(); eq(#rows, 19); eq(find("Slider").value, 14)
input:SetFocus(); ChatFrameUtil.InsertLink("|Hitem:11|h[Duplicate]|h"); find("Button", "Add"):Click()
eq(find("Slider").value, 0); eq(#rows, 19)
submit(firstRow.limit, "")
manual:Click(); wait(1.21); wait(13); status("Stopped")
auto:Click(); eq(auto:GetText(), "Stop")
nextOffer(); auto:Click(); status("Stopped"); eq(auto:GetText(), "Auto Scan")
local sent = #client.sent; wait(20); eq(#client.sent, sent)
-- Edits must invalidate the actual offer, not only its display.
manual:Click(); nextOffer()
submit(firstRow.price, ""); status("Stopped")
eq(rows[1].enabled, true); eq(S.scan.match, nil)
submit(firstRow.price, "5s")
eq(rows[1].price, 500); eq(rows[1].enabled, true)
submit(firstRow.limit, "4")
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
S.Stop() -- Cancel the queued smaller retry before starting a new manual pass.
eq(manual:IsEnabled(), true)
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
-- Debug logging is opt-in; the existing attempts and receipts are independent.
local logging = find("Texture", "Enable logging").parent
local function recent(offset)
    local log = SniperDB.debugLog
    return log.entries[(log.next - 2 - (offset or 0)) % 1000 + 1]
end
eq(logging.parent, find("Texture", "Debug").parent.parent); eq(logging:GetChecked(), false)
eq(SniperDB.debugLog, nil); logging:Click(); eq(SniperDB.logging, true)
-- Above-limit gear still has a market price. A failed refresh must not leave it stale.
watchCheck(2):Click()
client.items[12][2].buyoutAmount = 12000
auto:Click(); wait(1.21); event("ITEM_SEARCH_RESULTS_UPDATED", key)
eq(market(2), "1g 20s"); status("Watching")
wait(1.21); event("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED"); eq(market(2), "")
auto:Click()
-- Native errors appear in red without hiding the next actionable offer.
eq(SniperDB.debugLog, nil) -- no qualifying supply
client.money = 10000; client.items[12][2].buyoutAmount = 10000
submit(firstRow.limit, "1")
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
eq(recent().reason, "auction_error"); eq(recent().events[1].a, 99)
eq(recent().calls[1].api, "PlaceBid"); eq(recent().current.auctionID, 9)
eq(recent(1).kind, "buy"); eq(recent(1).attemptID, recent().attemptID)
eq(recent(4).kind, "check"); eq(recent(4).calls[1].api, "SendSellSearchQuery")
manual:Click(); eq(found:GetText(), ""); eq(errorLabel:GetText(), "")
-- Three eligible rows: highlight before every delay, including auto wraparound.
S.Stop()
submit(watchCheck(3).parent.limit, "1")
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
watchCheck(2):Click(); scanning(1)
watchCheck(1):Click(); scanning(3)
auto:Click(); scanning()
-- The lure controls line up with the scan buttons. Min Qty lives in AddOn settings.
local lure = find("Button", "Post Lure")
local lurePrice = find("EditBox", nil, 1, content)
local minimum = find("EditBox", nil, 1, find("Texture", "Min Qty").parent)
local priceLabel, minLabel = find("Texture", "Lure Price"), find("Texture", "Min Qty")
eq(lure.points.TOPLEFT.x, auto.points.TOPLEFT.x)
eq(lure.points.TOPLEFT.y, buy.points.TOPLEFT.y - buy.height - 8)
eq(lure.points.TOPLEFT.y - lure.height - 8, auto.points.TOPLEFT.y)
eq(priceLabel.points.TOPLEFT.x, lure.width + 8)
eq(lure.width, auto.width); eq(priceLabel.points.TOPLEFT.x, manual.points.TOPLEFT.x)
eq(lurePrice.points.TOPLEFT.x + lurePrice.width, group.width)
eq(minLabel.parent.parent, client.settings.panel)
eq(find("Texture", "Set this above 1 to avoid buying small amounts and potential lures.").parent, minLabel.parent)
minimum:SetFocus(); minimum:SetText("8"); S.Render(); eq(minimum:GetText(), "8")
client.settings.panel:Hide(); eq(SniperDB.minQty, 8); eq(minimum:HasFocus(), false)
client.settings.panel:Show(); eq(minimum:GetText(), "8"); submit(minimum, "")
eq(lure:IsEnabled(), false); eq(minimum:GetText(), ""); eq(SniperDB.minQty, nil)
eq(lurePrice:GetText(), ""); eq(SniperDB.lurePrice, nil)
submit(lurePrice, "4.5s"); eq(SniperDB.lurePrice, 450); eq(lurePrice:GetText(), "4s 50c")
for _, invalid in ipairs({ "0", "0g", "0.00s", "bad" }) do
    submit(lurePrice, invalid); eq(SniperDB.lurePrice, 450); eq(lurePrice:GetText(), "4s 50c")
end
submit(lurePrice, "1g", "OnEscapePressed"); eq(SniperDB.lurePrice, 450)
submit(lurePrice, ""); eq(SniperDB.lurePrice, nil); eq(lurePrice:GetText(), "")
-- Eligible supply across tiers excludes owned items and prices above the cap.
watchCheck(1):Click(); watchCheck(2):Click()
client.commodities[11] = { tier(11, 3, 400, 1), tier(11, 2, 500), tier(11, 9, 501) }
submit(minimum, "5"); eq(SniperDB.minQty, 5)
submit(minimum, "2.5"); eq(minimum:GetText(), "5")
submit(minimum, "3", "OnEscapePressed"); eq(SniperDB.minQty, 5)
manual:Click(); eq(lure:IsEnabled(), false); wait(1.21); event("COMMODITY_SEARCH_RESULTS_UPDATED", 11)
eq(market(1), "4s"); eq(buy:IsEnabled(), false)
wait(1.21); event("ITEM_SEARCH_RESULTS_UPDATED", key); eq(buy:IsEnabled(), false)
-- Four units match, but a one-unit watch would violate the minimum.
S.Stop(); submit(minimum, "4"); manual:Click(); wait(1.21); event("COMMODITY_SEARCH_RESULTS_UPDATED", 11)
eq(S.scan.match, nil); eq(rows[1].limit, 1)
S.Stop(); submit(firstRow.limit, "4"); manual:Click(); nextOffer()
eq(S.scan.match.available, 4); eq(S.scan.match.quantity, 4)
submit(minimum, "5"); eq(buy:IsEnabled(), false)
submit(minimum, "0"); eq(SniperDB.minQty, nil); eq(minimum:GetText(), "")
submit(minimum, "3"); submit(minimum, ""); eq(SniperDB.minQty, nil)
-- Revalidate the minimum against updated supply at BUY time.
S.Stop(); submit(minimum, "4"); manual:Click(); nextOffer()
client.commodities[11][2].quantity = 1
local quoteCount = #client.quotes
buy:Click(); eq(#client.quotes, quoteCount); eq(buy:IsEnabled(), false)
eq(lastAttempt("failed", "below_min_qty").minQty, 4); eq(attempts[#attempts].current.available, 3)
S.Stop(); submit(minimum, "")
submit(firstRow.limit, "1")

local function plant()
    lure:fire("OnMouseDown", "LeftButton"); lure:Click()
end
local commodity = { itemID = 11, kind = 2, guid = "stack", hyperlink = "Cloth", isLocked = true }
local gear = { itemID = 12, kind = 1, guid = "gear", hyperlink = "Hat" }
client.bag = { { itemID = 11, isBound = true }, commodity, gear }
manual:Click(); eq(lure:IsEnabled(), true)
eq(lure:GetText(), "Post 1x @ 5s: Item 11")
event("BAG_UPDATE", 2); event("BAG_UPDATE_DELAYED"); event("ITEM_LOCK_CHANGED")
S.Render(); eq(client.bagReads, nil)
-- Even a click that only clears focus or lacks a recorded press explains itself.
input:SetFocus(); plant(); purchaseError("Text field was active. Nothing posted.")
eq(GetCurrentKeyBoardFocus(), nil); eq(client.bagReads, nil)
lure:Click(); purchaseError("Could not verify lure target. Nothing posted.")
plant(); purchaseError("Item 11 found. Stack is locked."); eq(#client.posts, 0)
eq(client.bagReads, 5)
eq(lastAttempt("failed", "item_locked").stage, "prepare")
eq(recent().kind, "result"); eq(recent().reason, "item_locked"); eq(recent().calls, nil)
eq(recent(1).kind, "plant"); eq(recent(1).attemptID, recent().attemptID)
commodity.isLocked = false; event("ITEM_LOCK_CHANGED"); eq(lure:IsEnabled(), true)
client.deposit = client.money + 1; plant(); eq(#client.posts, 0); client.deposit = 25
purchaseError("Not enough money for the deposit.")
eq(lastAttempt("failed", "insufficient_funds").deposit, client.money + 1)
client.throttled = true; wait(0); eq(lure:GetText(), "Queue 1x @ 5s: Item 11"); plant()
eq(lure:GetText(), "Queued 1x @ 5s: Item 11"); plant(); eq(#client.posts, 0)
client.throttled = false; wait(0); eq(lure:GetText(), "Post 1x @ 5s: Item 11"); eq(#client.posts, 0)
lure:Click("RightButton"); eq(S.scan.queuedLure, nil)
client.throttled = true; wait(0); plant(); eq(S.scan.queuedLure.row, rows[1])
client.bag = { gear }; event("BAG_UPDATE_DELAYED"); eq(S.scan.queuedLure, nil); eq(lure:IsEnabled(), false)
client.bag = { { itemID = 11, isBound = true }, commodity, gear }; event("BAG_UPDATE_DELAYED")
client.throttled = false; wait(0); eq(lure:IsEnabled(), true)
-- A press that began while the AH was busy cannot post when it becomes ready.
client.throttled = true; lure:fire("OnMouseDown"); client.throttled = false; lure:Click()
purchaseError("Auction House busy."); eq(lastAttempt("failed", "throttled").stage, "prepare")
lure:fire("OnMouseDown"); commodity.guid = "replacement"; event("BAG_UPDATE", 2)
lure:Click(); eq(#client.posts, 0); purchaseError("Bags changed. Nothing posted.")
lure:fire("OnMouseDown"); submit(firstRow.price, "5s 1c"); lure:Click(); eq(#client.posts, 0)
purchaseError("Lure target changed. Nothing posted.")
lure:fire("OnEnter"); eq(client.tooltip, "Post 1x Item 11 @ 5s 1c")
eq(client.tooltipLines[1], "One click lists this item from your bags at Max Price.")
eq(client.tooltipLines[2], "24 hours. Deposit: 25c")
lure:fire("OnLeave")
client.silverOnly = true; S.Render(); eq(lure:IsEnabled(), false)
submit(lurePrice, "6s"); eq(lure:IsEnabled(), true); eq(rows[1].price, 501)
eq(lure:GetText(), "Post 1x @ 6s: Item 11")
submit(lurePrice, "4s 1c"); eq(lure:IsEnabled(), false)
client.silverOnly = false; S.Render()
lure:fire("OnMouseDown"); submit(lurePrice, "4s"); lure:Click(); eq(#client.posts, 0)
eq(lastAttempt("cancelled", "target_changed").price, 401)
local beforeLure = #attempts
purchaseError("Lure target changed. Nothing posted.")
lure:fire("OnEnter"); eq(client.tooltip, "Post 1x Item 11 @ 4s"); lure:fire("OnLeave")
plant(); eq(errorLabel:GetText(), "")
local posted = client.posts[1]
eq(posted.kind, "commodity"); eq(posted.item, commodity); eq(posted.price, 400)
eq(posted.quantity, 1); eq(posted.duration, 2); eq(lure:IsEnabled(), false)
eq(lure:GetText(), "Posting..."); eq(minimum:IsEnabled(), false); eq(lurePrice:IsEnabled(), false); eq(buy:IsEnabled(), false)
eq(lastAttempt("pending").stage, "post"); eq(#attempts, beforeLure + 1)
eq(recent().kind, "post"); eq(recent().attemptID, recent(1).attemptID); eq(recent(1).kind, "plant")
eq(recent(1).priceSource, "lurePrice"); eq(recent(1).price, 400); eq(recent(1).deposit, nil)
eq(recent(1).supplySamples ~= nil, true); eq(recent().supplySamples, recent(1).supplySamples)
eq(recent().timeMs - recent(1).timeMs, 0); eq(recent().deposit, 25); eq(recent().bag, 2); eq(recent().slot, 2)
event("UI_ERROR_MESSAGE", 22, "Context only")
plant(); eq(#client.posts, 1); event("AUCTION_HOUSE_AUCTION_CREATED", 123)
eq(client.notice, "Sniper: Planted 1x Item 11 @ 4s."); eq(errorLabel:GetText(), "")
do
    local a = lastAttempt("success")
    eq(#attempts, beforeLure + 1); eq(a.kind, "lure"); eq(a.itemID, 11); eq(a.auctionID, 123)
    eq(a.priceSource, "lurePrice"); eq(a.price, 400); eq(a.maxPrice, 501); eq(a.quantity, 1)
    eq(a.duration, 2); eq(a.deposit, 25); eq(a.depositMoney, client.money)
    eq(a.commodity, true); eq(a.bag, 2); eq(a.slot, 2); eq(a.location, nil); eq(a.seller, nil)
    eq(a.events[1].event, "LURE_READY"); eq(a.events[1].ms, 0)
    eq(a.events[2].event, "POST_CLICK"); eq(a.events[3].event, "POST_SUBMITTED")
    eq(a.events[4].b, "Context only"); eq(a.events[5].event, "AUCTION_HOUSE_AUCTION_CREATED")
    local result = recent()
    eq(result.operation, "lure"); eq(result.kind, "result"); eq(result.attemptID, a.id)
    eq(result.submitted, true); eq(result.auctionID, 123); eq(result.status, "success")
    eq(result.events[4].b, "Context only"); eq(result.calls[1].api, "PostCommodity")
    eq(result.quantity, 1); eq(result.duration, 2); eq(result.location, nil); eq(result.seller, nil)
end
eq(#history, 4); eq(rows[1].limit, 1); eq(lure:IsEnabled(), true)
-- Do not post a different item if the scan advances mid-click.
lure:fire("OnMouseDown"); nextOffer(); scanning(2); lure:Click(); eq(#client.posts, 1)
eq(lastAttempt("failed", "unverified_target").submitted, nil)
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
eq(recent().reason, "post_error"); eq(recent().commodity, false); eq(recent().calls[1].api, "PostItem")
local matchText = found:GetText()
local resumed = #client.sent
wait(2); eq(errorLabel.alpha, 1); eq(#client.sent, resumed + 1); eq(client.sent[#client.sent], 12)
wait(1); eq(errorLabel.alpha, 0.5)
wait(1); eq(errorLabel:GetText(), ""); eq(found:GetText(), matchText)
-- Clear the shared override to use the highlighted row's own Max Price again.
submit(lurePrice, ""); eq(SniperDB.lurePrice, nil); eq(rows[2].price, 10000)
-- A queued lure stays pinned when the highlight advances.
eq(lure:IsEnabled(), true); plant(); event("ITEM_SEARCH_RESULTS_UPDATED", key); scanning(3)
eq(lure:GetText(), "Post 1x @ 1g: Item 12")
wait(2); eq(#client.sent, resumed + 1); lure:Click("RightButton"); eq(S.scan.queuedLure, nil)
eq(#client.posts, 2)
S.Stop(); manual:Click(); nextOffer(); scanning(2)
client.warning = true
lure:fire("OnEnter"); eq(client.tooltip, "Post 1x Item 12 @ 1g"); lure:fire("OnLeave")
plant(); eq(#client.posts, 3)
eq(client.posts[3].item, gear); eq(#client.sent, resumed + 2)
-- Native warnings wait for a real confirmation; cancellation releases the sale lock.
local seller = AuctionHouseFrame.ItemSellFrame
eq(seller.pendingPost[5], 10000); eq(lure:IsEnabled(), false)
client.warning = false; wait(0); eq(seller.pendingPost, nil); eq(lure:IsEnabled(), true)
purchaseError("Lure cancelled.")
eq(lastAttempt("cancelled", "warning_cancelled").events[4].event, "POST_WARNING")
eq(recent().reason, "warning_cancelled"); eq(recent().events[4].event, "POST_WARNING")
eq(recent().priceSource, "maxPrice"); eq(recent().price, 10000)
eq(attempts[#attempts].priceSource, "maxPrice"); eq(attempts[#attempts].price, 10000)
S.Stop(); manual:Click(); nextOffer(); scanning(2)
client.warning = true; plant(); client.bag[3] = nil; wait(0)
eq(seller.pendingPost, nil); eq(client.warning, false); eq(lure:IsEnabled(), false)
purchaseError("Bag item changed. Lure cancelled.")
eq(lastAttempt("cancelled", "bag_item_changed").stage, "post")
plant(); eq(#client.posts, 4)
client.equipped = 12; event("BAG_UPDATE_DELAYED"); eq(lure:IsEnabled(), false)
client.bag[3] = gear; event("BAG_UPDATE_DELAYED"); eq(lure:IsEnabled(), true)
client.equipped = nil
plant(); wait(13); eq(S.scan.post, nil); eq(#client.posts, 5)
purchaseError("No posting receipt. Check your auctions.")
eq(lastAttempt("unknown", "receipt_timeout").submitted, true)
eq(recent().status, "unknown"); eq(recent().calls[1].durationMs, 13000)
-- A receipt can arrive synchronously inside the posting call.
client.postEvent = "AUCTION_HOUSE_AUCTION_CREATED"; plant(); client.postEvent = nil
eq(S.scan.post, nil); eq(#client.posts, 6); eq(#history, 4); eq(errorLabel:GetText(), "")
eq(lastAttempt("success").auctionID, 123); eq(attempts[#attempts].kind, "lure")
eq(recent().auctionID, 123); eq(recent().calls[1].dispatchMs, 0); eq(recent().calls[1].durationMs, 0)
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
lure:fire("OnEnter"); eq(client.tooltip, "Post 1x Mageweave Cloth @ 22s")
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
client.bag = {}; event("BAG_UPDATE", 4); eq(lure:IsEnabled(), false); plant(); eq(#client.posts, 8)
lure:fire("OnLeave"); S.Stop()
-- A partial page must cover both the purchase cap and all ten price levels.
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
local function levels(qty)
    local page = {}
    if qty then page[1] = tier(11, qty, 500) end
    for i = 1, 11 do page[#page + 1] = tier(11, 6, 500 + i) end
    return page
end
partialScan(11, levels(3))
eq(S.scan.query, nil); eq(S.scan.match.quantity, 3); eq(S.scan.match.total, 1500)
wait(1.21); eq(client.more, nil); eq(client.bagReads, reads)
local confirms = #client.confirms
buy:Click(); event("COMMODITY_PRICE_UPDATED", 500, 1500)
eq(#client.confirms, confirms + 1); eq(client.confirms[confirms + 1][2], 3)
event("COMMODITY_PURCHASE_SUCCEEDED"); eq(client.bagReads, reads)
SniperDB.minQty = 4
partialScan(11, levels(3))
eq(S.scan.query, nil); eq(buy:IsEnabled(), false); eq(S.scan.prices[11], 500)
SniperDB.minQty = nil
partialScan(11, levels())
eq(S.scan.query, nil); eq(buy:IsEnabled(), false); eq(S.scan.prices[11], 501)
partialScan(11, { tier(11, 1, 500) }); wait(1.21); eq(client.more, 11)
client.commodities[11][2] = tier(11, 3, 500)
client.commodities[11][3] = tier(11, 1, 510)
client.partial = false; event("COMMODITY_SEARCH_RESULTS_ADDED", 11)
eq(S.scan.query, nil); eq(S.scan.match.quantity, 4); eq(S.scan.match.total, 2000)
partialScan(11, {}); wait(1.21); eq(client.more, 11)
local cheap = { itemKey = key, auctionID = 1, buyoutAmount = 500 }
local costly = { itemKey = key, auctionID = 2, buyoutAmount = 501 }
do
    local page = { cheap, costly }
    for i = 3, 11 do page[i] = { itemKey = key, auctionID = i, buyoutAmount = 499 + i } end
    page[12] = { itemKey = key, auctionID = 12, minBid = 1 }
    partialScan(12, page)
end
eq(S.scan.query, nil); eq(S.scan.match.auctionID, 1); wait(1.21); eq(client.more, nil)
partialScan(12, { cheap }); wait(1.21); eq(client.more, 12)
client.missingKey = 12 -- The initial query couldn't request a buyout sort.
partialScan(12, { costly }); wait(1.21); eq(client.more, 12)
eq(client.bagReads, reads)
S.Stop(); client.partial, client.missingKey = false, nil
do
    local row = { id = 11, name = "Supply", icon = 1, enabled = true, price = 500, limit = 1 }
    SniperDB.items = { row }
    local function check(qty, seconds, expected)
        -- All ten levels are above the cap. Split the lowest level, exclude our
        -- own units and vary the eleventh level in the opposite direction.
        local page = { tier(11, 100, 501, 100), tier(11, 10000 - qty, 512) }
        for i = 3, 11 do page[#page + 1] = tier(11, 1, 500 + i) end
        page[#page + 1] = tier(11, 3, 502, 2)
        page[#page + 1] = tier(11, qty - 10, 502)
        client.commodities[11] = page
        if row.price then manual:Click() else auto:Click() end
        wait(seconds); event("COMMODITY_SEARCH_RESULTS_UPDATED", 11)
        eq(S.scan.match, nil); eq(firstRow.trend:GetText(), expected); S.Stop()
    end
    eq(S.SupplyWindow(), 180)
    for _, case in ipairs({ { 0, "0%", 0.68, 0.68 }, { 1, "+1%", 0.68, 0.68 }, { -1, "-1%", 0.68, 0.68 },
        { 4, "+4%", 0.59, 0.82 }, { 10, "+10%", 0.42, 0.94 }, { 20, "+20%", 0.18, 1 },
        { -4, "-4%", 0.82, 0.59 }, { -10, "-10%", 0.94, 0.42 }, { -20, "-20%", 1, 0.18 } }) do
        for i = 0, 9 do
            check(900 + i * case[1], i == 0 and 181 or 1.2, i == 9 and case[2] or "")
        end
        eq(firstRow.trend.color[1], case[3]); eq(firstRow.trend.color[2], case[4])
    end
    firstRow.supply:fire("OnEnter"); eq(client.tooltip, "Supply")
    eq(client.tooltipLines[1], "Sniping is most effective when the supply is growing quickly")
    firstRow.supply:fire("OnLeave")
    firstRow.supply:Click(); eq(firstRow.limit:IsVisible(), true); eq(firstRow.limit:HasFocus(), true)
    firstRow.limit:fire("OnEscapePressed"); eq(firstRow.limit:IsShown(), false); eq(row.limit, 1)
    submit(firstRow.price, "4s"); eq(firstRow.trend:GetText(), "-20%")
    wait(170); eq(firstRow.trend:GetText(), "")
    -- Equal endpoints, but a falling fitted slope. A price-only scan uses the same depth.
    row.price = nil
    for i = 1, 10 do
        local qty = i == 2 and 155 or i == 9 and 45 or 100
        check(qty, i == 1 and 181 or 2, i == 10 and "-35%" or "")
    end
    -- Even after 30 seconds, nine samples aren't enough. The fitted end is negative.
    check(500, 181, "")
    for i = 2, 10 do check(20, 6, i == 10 and "-100%" or "") end
    -- A late spike can put the fitted start below zero.
    for i = 1, 10 do check(i == 10 and 500 or 20, i == 1 and 181 or 2, "") end
    -- Only losses at the front of the book count. Raw depth still includes all listings.
    local function compare(before, after, expected, depth)
        for i = 1, 10 do
            client.commodities[11] = i <= 5 and before or after
            auto:Click(); wait(i == 1 and 181 or 2); event("COMMODITY_SEARCH_RESULTS_UPDATED", 11); S.Stop()
        end
        eq(firstRow.trend:GetText(), expected)
        local _, actual = S.SupplyTrend(row)
        eq(actual, depth)
    end
    local a, b, c, d = tier(11, 10, 100), tier(11, 12, 110), tier(11, 13, 112), tier(11, 14, 120)
    local book = { a, b, c, d }
    compare(book, { c, d }, "-57%", 27) -- 22 cleared across two levels
    compare(book, { a, c }, "0%", 23) -- both deeper removals ignored
    compare(book, { tier(11, 5, 100), b, c }, "-14%", 30) -- five sold, not nineteen
    compare(book, { tier(11, 10, 112), d }, "-64%", 24) -- two levels plus part of a third
    compare(book, { a, b, c, tier(11, 19, 120) }, "+14%", 54)
    compare(book, {}, "-100%", 0)
    local ten, shifted = {}, {}
    for i = 1, 11 do ten[i] = tier(11, 10, i) end
    for i = 1, 10 do shifted[i] = ten[i + 1] end
    compare(ten, shifted, "-13%", 100) -- level eleven was already there
    compare(ten, { ten[11] }, "-100%", 10) -- all ten tracked levels cleared
    -- A partial page ending at level ten may have more units at that price.
    client.commodities[11] = levels(); table.remove(client.commodities[11])
    client.partial, client.more = true, nil
    auto:Click(); wait(1.21); event("COMMODITY_SEARCH_RESULTS_UPDATED", 11)
    wait(1.21); eq(client.more, 11)
    client.commodities[11][11] = tier(11, 3, 510)
    client.commodities[11][12] = tier(11, 10, 511)
    event("COMMODITY_SEARCH_RESULTS_ADDED", 11); eq(S.scan.query, nil); S.Stop()
    client.partial = false
    local gear = { id = 12, name = "Gear", icon = 1, enabled = true, price = 500 }
    SniperDB.items = { gear }
    client.items[12] = { cheap, costly }
    for i = 1, 10 do
        if i == 10 then client.items[12][3] = { itemKey = key, auctionID = 4, buyoutAmount = 450 } end
        manual:Click(); wait(8); event("ITEM_SEARCH_RESULTS_UPDATED", key); S.Stop()
    end
    eq(firstRow.trend:GetText(), "+26%")
    local logged = recent()
    eq(logged.kind, "check"); eq(logged.supplySamples, 10); eq(logged.supplySpan, 72)
    eq(logged.supplyDepth, 3); eq(logged.supplyTrend, S.SupplyTrend(gear))
    eq(logged.supplyTrend > 26 and logged.supplyTrend < 27, true)
    eq(recent(1).supplySamples, 9); eq(recent(1).supplyTrend, nil)
end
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
-- Include positive supply rejected by Min Qty, not owner-only or over-limit supply.
do
    local previous = recent()
    S.SetMinimum(4)
    client.commodities[4338] = { tier(4338, 2, 400, 2), tier(4338, 8, 501) }
    manual:Click(); wait(1.21); event("COMMODITY_SEARCH_RESULTS_UPDATED", 4338)
    eq(recent(), previous)
    client.commodities[4338][3] = tier(4338, 4, 500, 1)
    local send = C_AuctionHouse.SendSearchQuery
    C_AuctionHouse.SendSearchQuery = function(...)
        client.now = client.now + 0.003
        return send(...)
    end
    manual:Click(); wait(1.21); wait(0.070); event("COMMODITY_SEARCH_RESULTS_UPDATED", 4338)
    C_AuctionHouse.SendSearchQuery = send
    local check = recent()
    eq(check.kind, "check"); eq(check.reason, "below_min_qty"); eq(check.order.available, 3)
    eq(check.minQty, 4); eq(check.maxPrice, 500); eq(check.market, 500); eq(check.order.row, nil)
    eq(check.supplyDepth, 11); eq(check.supplySamples, 2); eq(check.supplyTrend, nil)
    eq(math.floor(check.supplySpan * 1000 + 0.5), 1283)
    eq(check.calls[1].api, "SendSearchQuery"); eq(check.calls[1].dispatchMs, 3); eq(check.calls[1].durationMs, 73)
    eq(check.timeMs - check.calls[1].timeMs, 73); eq(check.timeMs % 1, 0)
    S.SetMinimum(nil)
end
-- Diagnostics must not turn a failed or unacknowledged submission into a receipt.
do
    local start, receipts = #attempts, #history
    preview(3, 400); cloth(0, 400); buy:Click()
    eq(lastAttempt("failed", "no_supply").stage, "click")
    eq(recent().reason, "no_supply"); eq(recent().calls, nil); eq(recent(1).preview.quantity, 3)
    preview(3, 400); buy:Click(); wait(0.125); event("COMMODITY_PRICE_UPDATED", 420, 1260)
    cloth(1, 700); wait(0.05); event("UI_ERROR_MESSAGE", 22, "Auction not found")
    event("COMMODITY_PURCHASE_FAILED")
    local failed = lastAttempt("failed", "purchase_failed")
    eq(failed.events[1].ms, 125); eq(failed.events[2].b, "Auction not found")
    eq(failed.events[3].event, "COMMODITY_PURCHASE_FAILED"); eq(failed.elapsedMs, 175)
    eq(failed.current.total, 1200); eq(failed.quote.total, 1260)
    eq(failed.failureCache.market, 700); eq(failed.failureCache.order.available, 0)
    local result = recent()
    eq(result.kind, "result"); eq(result.reason, "purchase_failed"); eq(result.attemptID, failed.id)
    eq(result.events[2].b, "Auction not found"); eq(result.failureCache.market, 700)
    eq(result.calls[1].api, "StartCommoditiesPurchase"); eq(result.calls[1].durationMs, 125)
    eq(result.calls[2].api, "ConfirmCommoditiesPurchase"); eq(result.calls[2].durationMs, 50)
    eq(recent(1).kind, "settlement"); eq(recent(1).attemptID, failed.id)
    eq(result.supplyDepth, 3); eq(recent(1).supplyDepth, 3); eq(recent(2).supplyDepth, 3)
    eq(result.supplySpan, recent(2).supplySpan); eq(failed.supplyDepth, nil)
    eq(result.timeMs - recent(2).timeMs, 175); eq(result.quoteDelta, 60)
    eq(S.scan.recheck.attemptID, failed.id)
    S.Stop() -- Start the receipt-timeout case independently of the queued retry.
    preview(3, 400); buy:Click(); event("COMMODITY_PRICE_UPDATED", 400, 1200)
    event("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED"); wait(13)
    eq(lastAttempt("unknown", "receipt_timeout").stage, "confirm")
    eq(recent().status, "unknown"); eq(recent().calls[2].durationMs, 13000)
    event("COMMODITY_PURCHASED", 4338, 3); eq(#attempts, start + 3)
    local ah = C_AuctionHouse
    local request, confirm = ah.StartCommoditiesPurchase, ah.ConfirmCommoditiesPurchase
    ah.StartCommoditiesPurchase = function() error("request rejected", 0) end
    preview(3, 400); buy:Click(); eq(lastAttempt("failed", "start_error").apiError, "request rejected")
    eq(recent().apiError, "request rejected"); eq(recent().calls[1].response, "start_error")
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
    eq(recent().status, "success"); eq(recent().quoteDelta, 60); eq(recent().quote.total, 1000)
    eq(recent(1).kind, "settlement"); eq(recent(1).status, "success")
    eq(recent(2).preview.quantity, 4); eq(recent().current.quantity, 2)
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
eq(recent().reason, "slippage"); eq(recent().quoteDelta, 301); eq(recent().maxTotal, 1500)
eq(recent().calls[2].api, "CancelCommoditiesPurchase")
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
    preview(100, 400); buy:Click()
    local sentBeforeSlip = #client.sent
    event("COMMODITY_PRICE_UPDATED", 600, 60000)
    eq(client.cancels, cancels + 1); eq(watch.limit, 100); eq(#history, receipts)
    eq(S.ActiveRow(), watch); eq(buy:IsEnabled(), false); eq(buy:GetText(), "BUY")
    eq(found:GetText():find("Rechecking.+Mageweave Cloth") ~= nil, true)
    eq(#client.sent, sentBeforeSlip + 1); eq(client.sent[#client.sent], 4338)
    eq(S.scan.query.started, client.now)
    client.key(); buy:Click(); wait(0.05); eq(#client.sent, sentBeforeSlip + 1)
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
    eq(recent().retryOf, #attempts - 1); eq(recent(3).kind, "recheck")
    eq(recent(3).reason, "supply_decreased"); eq(recent(3).failedQty, 100); eq(recent(3).order.retryCap, 20)
    eq(recent(3).calls[1].timeMs, recent(4).timeMs); eq(recent(3).calls[1].durationMs, 50)
    local dispatch = recent(3).dispatch
    eq(dispatch.trigger, "slippage"); eq(dispatch.firstCheckReady, true)
    eq(dispatch.addonWaitMs, 0); eq(dispatch.ahUnavailableMs, 0); eq(dispatch.deferredFrames, 0)
    eq(dispatch.firstCheckTimeMs, recent(3).calls[1].timeMs)
    local function slip()
        buy:Click()
        event("COMMODITY_PRICE_UPDATED", 600, S.scan.pending.order.quantity * 600)
    end
    local function refresh(qty)
        wait(1.21); eq(S.scan.query.row, watch); cloth(qty, 400)
        event("COMMODITY_SEARCH_RESULTS_UPDATED", 4338)
    end
    -- Measure cancellation work and the ~500 ms AH wait separately. Native
    -- signals are bounded observations, not permission to dispatch.
    local systemReady, searchReady = "AUCTION_HOUSE_THROTTLED_SYSTEM_READY", "AUCTION_HOUSE_THROTTLED_SPECIFIC_SEARCH_READY"
    local cancel = C_AuctionHouse.CancelCommoditiesPurchase
    C_AuctionHouse.CancelCommoditiesPurchase = function()
        cancel()
        client.now = client.now + 0.005
        event(systemReady)
    end
    preview(10, 400); client.throttled = true
    local sent = #client.sent
    slip(); C_AuctionHouse.CancelCommoditiesPurchase = cancel
    wait(0.2); wait(0.29); eq(#client.sent, sent); eq(S.scan.query, nil)
    client.now = client.now + 0.003
    event(searchReady); eq(#client.sent, sent) -- still throttled
    client.throttled = false
    for _ = 1, 8 do event(systemReady) end
    eq(#client.sent, sent) -- don't dispatch on the native event itself
    wait(0.01); eq(#client.sent, sent + 1)
    event(systemReady) -- outside the pre-dispatch observation window
    wait(0.03); eq(#client.sent, sent + 1); event("COMMODITY_SEARCH_RESULTS_UPDATED", watch.id)
    dispatch = recent().dispatch
    eq(dispatch.firstCheckReady, false); eq(dispatch.addonWaitMs, 5); eq(dispatch.ahUnavailableMs, 503)
    eq(dispatch.deferredFrames, 2); eq(dispatch.queuedTimeMs, dispatch.firstCheckTimeMs)
    eq(dispatch.readyTimeMs, recent().calls[1].timeMs); eq(dispatch.endTimeMs, dispatch.readyTimeMs)
    eq(recent().calls[1].timeMs - recent(1).timeMs, 503)
    eq(dispatch.throttleReadyEventSupport[systemReady], true); eq(dispatch.throttleReadyEventSupport[searchReady], true)
    local signals = dispatch.throttleReadyEvents
    eq(dispatch.throttleReadyEventCount, 10); eq(#signals, 8)
    eq(signals[1].event, systemReady); eq(signals[1].timeMs - dispatch.triggerTimeMs, 5)
    eq(signals[2].event, searchReady); eq(signals[2].timeMs - dispatch.triggerTimeMs, 498)
    S.Stop()
    -- An expiry before the first send still has a closed wait window, but no ready poll or search call.
    preview(10, 400); client.throttled = true; slip(); wait(0.02); wait(12)
    client.throttled = false
    eq(recent().reason, "throttle_timeout"); eq(recent().calls, nil)
    dispatch = recent().dispatch
    eq(dispatch.firstCheckReady, false); eq(dispatch.readyTimeMs, nil)
    eq(dispatch.ahUnavailableMs, 12020); eq(dispatch.deferredFrames, 1)
    status("Stopped")
    -- Rebuild the reduced total from the cheapest tiers, not the rejected average.
    preview(10, 400); slip()
    client.commodities[4338] = { tier(4338, 8, 480), tier(4338, 2, 300) }
    event("COMMODITY_SEARCH_RESULTS_UPDATED", 4338)
    eq(S.scan.match.total, 2040); eq(S.scan.match.levels[2].quantity, 3)
    eq(recent().reason, "retry_reduced"); eq(recent().retryOf, #attempts)
    eq(recent().order.reducedFrom, 10); eq(recent().order.quantity, 5); eq(recent().order.total, 2040)
    cloth(3, 450); buy:Click(); eq(client.quotes[#client.quotes][2], 3)
    eq(S.scan.pending.order.total, 1350); event("COMMODITY_PRICE_UNAVAILABLE"); status("Stopped")
    -- Listings can lag behind the quote. Repeated retries strictly decrease,
    -- even if an automatic pass or a click sees more supply than before.
    watch.limit = nil; S.Start(true); refresh(9); slip()
    eq(S.scan.query.row, watch); eq(S.scan.query.started, client.now)
    status("Watching"); refresh(10); status("Match Found")
    eq(S.scan.match.quantity, 4); eq(S.scan.match.total, 1600)
    eq(found:GetText():find("reduced from 9") ~= nil, true)
    refresh(20); eq(S.scan.match.quantity, 4); eq(S.scan.match.available, 20)
    slip(); eq(client.quotes[#client.quotes][2], 4); refresh(20)
    eq(S.scan.match.quantity, 2); slip(); refresh(20); eq(S.scan.match.quantity, 1)
    slip(); eq(S.scan.recheck, nil); eq(#history, receipts + 1); S.Stop()
    -- Keep the retry at the minimum, and stop when no smaller valid order exists.
    S.SetMinimum(5); preview(9, 400); slip(); refresh(10); eq(S.scan.match.quantity, 5)
    slip(); eq(S.scan.recheck, nil); status("Stopped")
    preview(10, 400); slip(); refresh(4); status("Stopped"); purchaseError("Supply below Min Qty.")
    eq(recent().kind, "recheck"); eq(recent().reason, "below_min_qty"); eq(recent().order.available, 4)
    S.SetMinimum(nil); preview(10, 400); slip(); refresh(0); status("Stopped")
    purchaseError("No qualifying supply left.")
    eq(recent().kind, "recheck"); eq(recent().reason, "no_supply")
    preview(10, 400); slip(); refresh(5); S.SetMinimum(6); status("Stopped"); S.SetMinimum(nil)
    preview(10, 400); slip()
    event("AUCTION_HOUSE_SHOW_ERROR", 99); wait(12); status("Stopped")
    purchaseError("Search timed out for Mageweave Cloth.")
    eq(recent().reason, "search_timeout"); eq(recent().calls[1].durationMs, 12000)
    eq(recent().events[1].event, "AUCTION_HOUSE_SHOW_ERROR"); eq(recent().events[1].a, 99)
    preview(10, 400); slip(); event("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED")
    status("Stopped"); purchaseError("Recheck interrupted.")
    eq(recent().reason, "message_dropped"); eq(recent().calls[1].response, "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED")
    -- Ignore stale quotes and unrelated results; wait for all eligible tiers.
    preview(10, 400); slip()
    event("COMMODITY_PRICE_UPDATED", 400, 4000); event("COMMODITY_SEARCH_RESULTS_UPDATED", 11)
    event("ITEM_SEARCH_RESULTS_UPDATED", C_AuctionHouse.MakeItemKey(4338))
    eq(buy:IsEnabled(), false); eq(S.scan.query.waiting, true)
    client.partial, client.more = true, nil; cloth(3, 400)
    event("COMMODITY_SEARCH_RESULTS_UPDATED", 4338); eq(buy:IsEnabled(), false)
    wait(1.21); eq(client.more, 4338)
    client.commodities[4338][2] = tier(4338, 5, 450, 2)
    client.commodities[4338][3] = tier(4338, 10, 550)
    client.partial = false; event("COMMODITY_SEARCH_RESULTS_ADDED", 4338)
    eq(S.scan.match.quantity, 6); eq(S.scan.match.total, 2550); eq(S.scan.match.available, 6)
    eq(recent().calls[2].api, "RequestMoreCommoditySearchResults")
    eq(recent().calls[2].response, "COMMODITY_SEARCH_RESULTS_ADDED")
    eq(recent().calls[1].durationMs, 0); eq(recent().calls[2].durationMs, 0)
    client.money = 2000; buy:Click(); purchaseError("Not enough money.")
    client.money = 100000; cloth(10, 400); buy:Click(); eq(client.quotes[#client.quotes][2], 6)
    event("COMMODITY_PRICE_UNAVAILABLE"); status("Stopped")
    preview(10, 400); slip(); S.Changed(watch); status("Stopped")
    eq(recent().kind, "recheck"); eq(recent().reason, "watch_changed")
    preview(10, 400); slip(); C_AuctionHouse.StartCommoditiesPurchase(88, 1)
    event("COMMODITY_SEARCH_RESULTS_UPDATED", 4338); status("Stopped")
    -- A press cannot carry through a purchase or take its immediate recheck slot.
    S.Start(true); refresh(10); lure:fire("OnMouseDown"); slip(); eq(S.scan.query.row, watch)
    eq(lure:IsEnabled(), false); lure:Click(); eq(S.scan.post, nil)
    event("COMMODITY_SEARCH_RESULTS_UPDATED", watch.id); wait(1.19)
    eq(S.scan.post, nil); S.Stop()
    -- Hold queued matches behind the retry while another row finishes a page.
    local other = { id = 11, icon = 1, name = "Other", enabled = true, price = 500 }
    SniperDB.items[2] = other
    preview(10, 400); wait(1.21); eq(S.scan.query.row, other); slip()
    client.commodities[11] = { tier(11, 2, 400) }
    event("COMMODITY_SEARCH_RESULTS_UPDATED", 11); eq(S.scan.offers[1].row, other)
    eq(S.scan.query.row, watch); eq(S.scan.query.started, client.now)
    status("Watching"); eq(S.scan.match, nil); client.key(); eq(S.scan.pending, nil)
    refresh(8); eq(S.scan.match.row, watch); eq(S.scan.match.quantity, 8)
    eq(S.scan.offers[2].row, other); slip(); refresh(0); eq(S.scan.match.row, other)
    -- Do not reset another row's page timer or wait an extra slot after its last page.
    preview(10, 400); wait(1.21); client.partial, client.more = true, nil
    event("COMMODITY_SEARCH_RESULTS_UPDATED", other.id); wait(0.8); slip()
    wait(0.39); eq(client.more, nil); wait(0.02); eq(client.more, other.id)
    eq(S.scan.query.row, other); client.partial = false
    event("COMMODITY_SEARCH_RESULTS_ADDED", other.id)
    eq(S.scan.query.row, watch); eq(S.scan.query.started, client.now); S.Stop()
    -- A queued retry cancelled by an edit must not disturb a different query.
    preview(10, 400); wait(1.21); slip(); wait(0.1); watch.enabled = false; S.Changed(watch)
    eq(S.scan.recheck, nil); eq(S.scan.query.row, other)
    dispatch = recent().dispatch
    eq(dispatch.firstCheckTimeMs, nil); eq(dispatch.ahUnavailableMs, 0)
    eq(dispatch.addonWaitMs, 100); eq(dispatch.deferredFrames, 1)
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
eq(lure:IsEnabled(), false)
client.bag = { { itemID = 4338, kind = 2, guid = "cloth", hyperlink = "Mageweave Cloth", isLocked = true } }
event("BAG_UPDATE_DELAYED"); eq(lure:IsEnabled(), true)
plant(); purchaseError("Mageweave Cloth found. Stack is locked.")
wait(1.21); event("COMMODITY_SEARCH_RESULTS_UPDATED", 4338)
purchaseError("Mageweave Cloth found. Stack is locked.")
cloth(3, 400); wait(1.21); event("COMMODITY_SEARCH_RESULTS_UPDATED", 4338)
eq(errorLabel:GetText(), ""); eq(S.scan.match.quantity, 3)
client.bag[1].isLocked = false
plant(); event("AUCTION_HOUSE_SHOW_ERROR", 42); purchaseError("Item not found.")
eq(lastAttempt("failed", "post_error").events[4].a, 42); eq(attempts[#attempts].message, "Item not found.")
eq(recent().events[4].a, 42); eq(recent().message, "Item not found.")
plant(); event("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED"); purchaseError("Posting interrupted. Check your auctions.")
eq(lastAttempt("unknown", "message_dropped").stage, "post")
do
    local post = C_AuctionHouse.PostCommodity
    C_AuctionHouse.PostCommodity = function() error("listing rejected", 0) end
    plant(); eq(lastAttempt("failed", "post_api_error").apiError, "listing rejected")
    eq(recent().apiError, "listing rejected"); eq(recent().submitted, false)
    eq(recent().calls[1].response, "post_api_error")
    C_AuctionHouse.PostCommodity = post
end
-- Only a fresh left click on the displayed sale can submit.
local count = #client.posts
lure:fire("OnMouseDown", "RightButton"); lure:Click("RightButton"); eq(#client.posts, count)
lure:fire("OnMouseDown"); client.bag[1].guid = "other"; lure:Click()
purchaseError("Bag item changed. Nothing posted."); eq(#client.posts, count)
lure:fire("OnMouseDown"); client.throttled = true; lure:Click(); client.throttled = false; wait(0)
purchaseError("Auction House busy."); eq(#client.posts, count)
lure:fire("OnMouseDown"); watch.price = 501; lure:Click()
purchaseError("Lure target changed. Nothing posted."); eq(#client.posts, count)
watch.price = 500; S.Changed(watch)
lure:fire("OnMouseDown"); client.deposit = 26; lure:Click(); client.deposit = 25
purchaseError("Duration or deposit changed. Nothing posted."); eq(#client.posts, count)
-- Even a change between seeing the tooltip and pressing must not change the terms.
lure:fire("OnEnter"); client.duration = "3"; plant(); client.duration = nil; lure:fire("OnLeave")
eq(lastAttempt("cancelled", "terms_changed").duration, 3); eq(#client.posts, count)
client.deposit = nil; plant(); client.deposit = 25
eq(lastAttempt("failed", "deposit_unavailable").submitted, nil); eq(#client.posts, count)
lure:fire("OnMouseDown"); AuctionHouseFrame.ItemSellFrame.pendingPost = {}; lure:Click()
eq(lastAttempt("failed", "transaction_busy").submitted, nil); eq(#client.posts, count)
AuctionHouseFrame.ItemSellFrame.pendingPost = nil; wait(0)
lure:fire("OnMouseDown"); auto:Click(); wait(2); lure:Click(); eq(#client.posts, count)
-- No deferred post on the last in-flight manual query, even after throttle clears.
manual:Click(); wait(1.21); eq(lure:IsEnabled(), true); plant()
eq(lure:GetText(), "Queued 1x @ 5s: Mageweave Cloth")
event("COMMODITY_SEARCH_RESULTS_UPDATED", 4338); eq(S.scan.pass, nil)
local searches = #client.sent
client.throttled = true; wait(1.21); client.throttled = false; wait(0)
eq(#client.posts, count); eq(#client.sent, searches)
eq(lure:GetText(), "Post 1x @ 5s: Mageweave Cloth")
lure:fire("OnMouseDown"); wait(15); lure:Click()
eq(S.scan.queuedLure, nil); eq(lure:IsEnabled(), false); eq(#client.posts, count)
-- While the post awaits its own receipt, no fresh query may start.
manual:Click(); plant(); eq(#client.posts, count + 1); eq(client.posts[#client.posts].price, 500)
wait(2); eq(#client.sent, searches); event("AUCTION_HOUSE_AUCTION_CREATED", 126)
wait(0); eq(#client.sent, searches + 1); eq(#client.posts, count + 1)
-- Queueing between pages must not interrupt pagination.
client.partial, client.more = true, nil
event("COMMODITY_SEARCH_RESULTS_UPDATED", 4338); plant(); eq(S.scan.queuedLure.row, watch)
wait(1.21); eq(client.more, 4338); eq(#client.posts, count + 1)
client.partial = false; event("COMMODITY_SEARCH_RESULTS_ADDED", 4338)
eq(lure:GetText(), "Post 1x @ 5s: Mageweave Cloth"); eq(#client.posts, count + 1)
plant(); eq(#client.posts, count + 2); eq(S.scan.queuedLure, nil)
wait(11); event("AUCTION_HOUSE_AUCTION_CREATED", 127)
eq(recent().calls[1].durationMs, 11000); eq(recent().auctionID, 127)
lure:fire("OnMouseDown"); event("AUCTION_HOUSE_CLOSED"); lure:Click(); eq(#client.posts, count + 2)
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
    eq(row.enabled, true); eq(watchCheck(i):GetChecked(), true)
    eq(not S.Eligible(row), true)
end
eq(imported[1].price, nil); eq(imported[1].limit, nil)
eq(SniperDB.history, savedHistory); eq(S.session, session); eq(#client.sent, sent)
eq(S.scan.status, "Stopped"); eq(buy:IsEnabled(), false)
-- A watchlist replacement stops a scan and invalidates queued sales and stale Add results.
client.uncached = 999; submit(input, "999")
submit(firstRow.price, "5s"); eq(S.Eligible(imported[1]), true)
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
    if unit == 601 then
        wait(1); eq(price:GetText(), caption .. " " .. S.Money(unit, true))
        wait(0.21); eq(client.sent[#client.sent], 2325)
        client.commodities[2325] = { tier(2325, 2, 105) }
        event("COMMODITY_SEARCH_RESULTS_UPDATED", 2325); wait(0)
        eq(priceLabel(dye):GetText(), caption .. " " .. S.Money(105, true))
        eq(S.scan.match, nil)
        watchCheck(2):Click() -- Isolate the cloth cache for subsequent passes.
    end
end
eq(#client.sent, sent + 3); sent = #client.sent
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
lure:fire("OnMouseDown"); form:Init({ dye }); snipe:Click(); lure:Click()
eq(S.scan.post, nil); eq(S.scan.auto, false)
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
eq(recent().status, "unknown"); eq(recent().reason, "session_ended"); eq(recent().stage, "confirm")
eq(queued.status, "cancelled"); eq(queued.reason, "session_ended"); eq(interrupted.kind, "buy")
local submitted = { kind = "lure", status = "pending", stage = "post", submitted = true }
attempts[#attempts + 1] = submitted
S.LoadAttempts(); eq(lastAttempt("unknown", "session_ended"), submitted)
eq(recent().operation, "lure"); eq(recent().reason, "session_ended"); eq(recent().submitted, true)
-- Tooltips explain controls clearly in both enabled and disabled states.
buy:fire("OnEnter"); eq(client.tooltip, "Buy Current Match"); eq(#client.tooltipLines, 1); buy:fire("OnLeave")
auto:fire("OnEnter"); eq(client.tooltip, "Auto Scan"); eq(#client.tooltipLines, 1); auto:fire("OnLeave")
manual:fire("OnEnter"); eq(client.tooltip, "Manual Scan"); eq(#client.tooltipLines, 1); manual:fire("OnLeave")
lure:fire("OnEnter"); eq(client.tooltip, "Post Lure")
eq(client.tooltipLines[1], "Sells 1 item from your bags at a low price to bait undercutters.")
eq(type(client.tooltipLines[2]), "string"); lure:fire("OnLeave")
lurePrice:fire("OnEnter"); eq(client.tooltip, "Lure Price"); eq(#client.tooltipLines, 1); lurePrice:fire("OnLeave")
minimum:fire("OnEnter"); eq(client.tooltip, "Min Qty"); eq(#client.tooltipLines, 1); minimum:fire("OnLeave")
firstRow.price:fire("OnEnter"); eq(client.tooltip, "Max Price"); eq(#client.tooltipLines, 1); firstRow.price:fire("OnLeave")
firstRow.limit:fire("OnEnter"); eq(client.tooltip, "Max Qty"); eq(#client.tooltipLines, 1); firstRow.limit:fire("OnLeave")
find("Button", "Remove"):fire("OnEnter"); eq(client.tooltip, "Remove"); eq(#client.tooltipLines, 1); find("Button", "Remove"):fire("OnLeave")
snipe:fire("OnEnter"); eq(client.tooltip, "Snipe Recipe Materials"); eq(#client.tooltipLines, 2); snipe:fire("OnLeave")
-- A shortcut follows the stock pane's current item, even after Sniper is closed.
do
    local bulk = CreateFrame("Frame", nil, AuctionHouseFrame)
    bulk.BuyButton = CreateFrame("Button", nil, bulk)
    function bulk:GetItemID() return self.current end
    local footer = CreateFrame("Frame", nil, AuctionHouseFrame)
    footer.BuyoutButton = CreateFrame("Button", nil, footer)
    AuctionHouseFrame.CommoditiesBuyFrame = { BuyDisplay = bulk }
    local bid = CreateFrame("Frame", nil, AuctionHouseFrame)
    AuctionHouseFrame.ItemBuyFrame = { BuyoutFrame = footer, BidFrame = bid }
    local function buttonFor(parent)
        local result
        for _, frame in ipairs(client.frames) do
            if frame.parent == parent and frame:GetText() == "Snipe" then
                eq(result, nil)
                result = frame
            end
        end
        return assert(result)
    end
    for i = 1, 2 do event("AUCTION_HOUSE_CLOSED"); event("AUCTION_HOUSE_SHOW"); wait(0) end
    local fromBuy, fromBuyout = buttonFor(bulk), buttonFor(footer)
    eq(fromBuy.points.TOPLEFT.relative, bulk.BuyButton)
    eq(fromBuyout.points.RIGHT.relative, bid)
    eq(fromBuyout.points.RIGHT.x < 0, true); eq(fromBuyout.points.RIGHT.y, 0)
    local existing = { id = 42, name = "Keep", icon = 1, price = 99, limit = 2, enabled = false }
    local watches = { existing }
    S.ReplaceWatches(watches)
    local attemptsBefore = #SniperDB.attempts
    S.panel:Hide(); bulk.current = 42; fromBuy:Click()
    eq(S.panel:IsVisible(), true); eq(#watches, 1); eq(watches[1], existing)
    eq(existing.enabled, false); eq(existing.price, 99); eq(existing.limit, 2)
    bulk.current, client.uncached = 43, 43
    fromBuy:Click(); eq(#watches, 1)
    client.uncached = nil; event("ITEM_DATA_LOAD_RESULT", 43, true)
    eq(watches[2].id, 43); eq(watches[2].enabled, true); eq(watches[2].price, nil)
    eq(GetCurrentKeyBoardFocus(), watchCheck(2).parent.price)
    local item = C_AuctionHouse.MakeItemKey(44)
    AuctionHouseFrame.ItemBuyFrame.itemKey = item
    item.battlePetSpeciesID = 6; fromBuyout:Click(); eq(#watches, 2)
    item.battlePetSpeciesID = 0; fromBuyout:Click()
    eq(watches[3].id, 44); eq(watches[3].enabled, true)
    eq(#SniperDB.attempts, attemptsBefore); status("Stopped")
end

-- Unpriced watches can read the market but cannot order or list, even with a lure override.
do
    local id = 1234
    local watch = { id = id, name = "Silk", icon = 1, enabled = false }
    S.ReplaceWatches({ watch })
    local cell = watchCheck().parent
    cell.check:Click(); eq(cell.check:GetChecked(), true)
    local before = #client.sent
    manual:Click(); status("Stopped"); wait(2); eq(#client.sent, before)
    submit(cell.limit, "0"); auto:Click(); status("Stopped")
    submit(cell.limit, "3"); submit(lurePrice, "1s"); auto:Click(); status("Watching")
    eq(lure:IsEnabled(), false); eq(S.LurePrice(watch), nil)
    client.partial, client.more = true, nil
    client.commodities[id] = { tier(id, 3, 12, 3) }
    wait(1.3); event("COMMODITY_SEARCH_RESULTS_UPDATED", id)
    wait(1.3); eq(client.more, id)
    client.commodities[id][2] = tier(id, 8, 325, 2)
    client.partial = false
    event("COMMODITY_SEARCH_RESULTS_ADDED", id)
    eq(S.scan.prices[id], 325); eq(S.scan.query, nil); eq(#S.scan.offers, 0)
    eq(S.Order(watch, C_AuctionHouse.MakeItemKey(id), true), nil)
    local prior = #client.quotes
    client.key(); buy:Click(); eq(#client.quotes, prior)
    client.partial = false
    submit(cell.price, "4s"); wait(1.3); event("COMMODITY_SEARCH_RESULTS_UPDATED", id)
    status("Match Found"); eq(S.scan.match.quantity, 3)
    submit(cell.price, ""); status("Watching"); eq(#S.scan.offers, 0)
    client.commodities[id] = {}; wait(1.3); event("COMMODITY_SEARCH_RESULTS_UPDATED", id)
    eq(market(1), ""); eq(cell.check:GetChecked(), true); S.Stop()
    submit(lurePrice, "")
end

-- An item search without a known buyout sort must page past the first buyout.
do
    local id = 1235
    local gearKey = C_AuctionHouse.MakeItemKey(id)
    S.ReplaceWatches({ { id = id, name = "Boots", icon = 1, enabled = true } })
    client.items[id] = {
        { auctionID = 1, itemKey = gearKey, buyoutAmount = 2, containsAccountItem = true },
        { auctionID = 2, itemKey = gearKey, buyoutAmount = 550 },
    }
    client.missingKey, client.partial, client.more = id, true, nil
    auto:Click(); wait(1.3); event("ITEM_SEARCH_RESULTS_UPDATED", gearKey)
    eq(market(1), ""); wait(1.3); eq(client.more, id)
    client.items[id][3] = { auctionID = 3, itemKey = gearKey, buyoutAmount = 301 }
    client.partial, client.missingKey = false, nil
    event("ITEM_SEARCH_RESULTS_ADDED", gearKey)
    eq(S.scan.prices[id], 301); eq(S.scan.match, nil)
    client.partial = true; wait(1.3); event("ITEM_SEARCH_RESULTS_UPDATED", gearKey)
    wait(1.3); eq(client.more, id)
    client.partial = false; event("ITEM_SEARCH_RESULTS_ADDED", gearKey)
    eq(S.scan.query, nil); eq(S.scan.prices[id], 301); eq(S.scan.match, nil)
    client.partial = false; S.Stop()
end

-- Quantity aggression uses the selected item's stack size and matching supply,
-- not the number of listings, total market supply or units owned by the buyer.
do
    local canvas = client.settings.panel
    local panel = minimum.parent
    eq(panel.parent, canvas)
    eq(client.settings.name, "Sniper"); eq(find("Texture", "Aggression").parent, panel)
    local dropdown = find("DropdownButton")
    local modes = dropdown.options
    eq(dropdown.parent, panel); eq(#modes, 4)
    for i, name in ipairs({ "Maximum", "High", "Medium", "Low" }) do
        eq(modes[i].label, name); eq(modes[i].selected(), i == 1)
    end
    local id = 12001
    local row = { id = id, icon = 1, name = "Test cloth", enabled = true, price = 500 }
    local itemKey = C_AuctionHouse.MakeItemKey(id)
    S.ReplaceWatches({ row })
    local function stock(n)
        client.commodities[id] = { tier(id, 20, 501), tier(id, n + 2, 400, 2) }
    end
    local function quantity(n, expected)
        stock(n)
        local order = S.Order(row, itemKey, true)
        eq(order.available, n); eq(order.quantity, expected); eq(order.total, expected * 400)
    end
    client.stacks[id] = 20
    quantity(101, 101)
    modes[2].choose(); quantity(60, 60); quantity(61, 55); quantity(70, 63)
    row.limit = 51; quantity(100, 46); row.limit = nil
    modes[3].choose(); quantity(20, 20); quantity(21, 15); quantity(60, 42); quantity(61, 43); quantity(200, 140)
    modes[4].choose(); quantity(10, 10); quantity(11, 6); quantity(20, 10); quantity(21, 11); quantity(200, 100)
    client.stacks[id] = 5
    quantity(2, 2); quantity(3, 2); quantity(5, 3); quantity(6, 3)
    modes[3].choose(); quantity(5, 5); quantity(6, 5); quantity(15, 11); quantity(16, 12)
    modes[2].choose(); quantity(15, 15); quantity(16, 15)
    local maxStack = C_Item.GetItemMaxStackSizeByID
    C_Item.GetItemMaxStackSizeByID = nil; quantity(20, 18)
    client.uncached = id; quantity(20, 20); client.uncached = nil
    C_Item.GetItemMaxStackSizeByID = maxStack

    -- Changing settings resizes an existing offer. BUY uses the latest tiers,
    -- and changing the dropdown mid-quote must not change the submitted quantity.
    client.money = 1000000
    client.commodities[id] = { tier(id, 11, 450), tier(id, 5, 300), tier(id, 20, 600) }
    manual:Click(); wait(1.21); event("COMMODITY_SEARCH_RESULTS_UPDATED", id)
    eq(S.scan.match.quantity, 15); eq(S.scan.match.total, 6000)
    -- The title-bar shortcut edits the same controls without interrupting the offer.
    local cog = SniperSettingsButton
    eq(cog.parent.parent, SniperFrame); eq(cog.points.RIGHT.relative, cog.parent)
    eq(cog:GetNormalTexture().texture, "Interface\\WorldMap\\GEAR_64GREY")
    cog:fire("OnEnter"); eq(client.tooltip, "Sniper Settings"); cog:fire("OnLeave")
    canvas:Hide(); cog:Click()
    local window = SniperSettingsFrame
    eq(window:IsVisible(), true); eq(window.raised, true); eq(window.toplevel, true)
    eq(logging.parent.parent, window); eq(logging:GetChecked(), true)
    eq(window:GetFrameStrata(), "DIALOG"); eq(UISpecialFrames[#UISpecialFrames], "SniperSettingsFrame")
    eq(panel.parent, window); eq(dropdown:IsVisible(), true); eq(modes[2].selected(), true)
    local created = #client.frames
    cog:Click(); eq(#client.frames, created); eq(S.scan.match.quantity, 15)
    modes[4].choose(); eq(S.scan.match.quantity, 8)
    modes[1].choose(); eq(S.scan.match.quantity, 16)
    modes[3].choose(); eq(S.scan.match.quantity, 12)
    window:Hide(); eq(panel.parent, canvas); eq(S.scan.match.quantity, 12)
    canvas:Show(); eq(modes[3].selected(), true)
    client.commodities[id][1].quantity = 10
    client.key(); eq(client.quotes[#client.quotes][2], 11)
    local pending = S.scan.pending.order
    eq(pending.levels[2].quantity, 6); eq(pending.total, 4200)
    modes[4].choose(); event("COMMODITY_PRICE_UPDATED", 382, 4200)
    eq(client.confirms[#client.confirms][2], 11); event("COMMODITY_PURCHASED", id, 11)
    local current = lastAttempt("success").current
    eq(current.stackSize, 5); eq(current.aggression, "Medium"); eq(current.buyPercent, 70)
    stock(5); manual:Click(); wait(1.21); event("COMMODITY_SEARCH_RESULTS_UPDATED", id)
    eq(S.scan.match.quantity, 3); submit(minimum, "4"); eq(S.scan.match.quantity, 4)
    submit(minimum, ""); eq(S.scan.match.quantity, 3)
    buy:Click(); eq(client.quotes[#client.quotes][2], 3)
    event("COMMODITY_PRICE_UPDATED", 501, 1503); wait(1.21); event("COMMODITY_SEARCH_RESULTS_UPDATED", id)
    eq(S.scan.match.quantity, 1); modes[1].choose(); eq(S.scan.match.quantity, 1); S.Stop()

    -- The five-click editor belongs to Settings, not the Auction House panel.
    local label = find("Texture", "Maximum Quantity").parent
    local description = find("Texture", "Smaller orders can still go through if another buyer gets some of the items first.")
    eq(label.parent, panel); eq(description.points.TOPLEFT.y < label.points.TOPLEFT.y, true)
    canvas:Hide(); cog:Click(); eq(panel.parent, window)
    eq(dropdown.points.TOPLEFT.relative, description)
    local before = #client.frames
    eq(SniperQuantityEditorUnlocked, nil)
    for i = 1, 4 do label:Click() end
    eq(#client.frames, before); label:Click()
    local editor = find("Texture", "stacks match.").parent
    eq(editor.parent, panel); eq(editor:IsVisible(), true)
    eq(SniperQuantityEditorUnlocked, true)
    before = #client.frames
    for i = 1, 5 do label:Click() end
    eq(#client.frames, before)
    local boxes = {}
    for _, frame in ipairs(client.frames) do
        if frame.kind == "EditBox" and frame.parent == editor then boxes[#boxes + 1] = frame end
    end
    local percent, stacks = boxes[1], boxes[2]
    eq(percent:IsEnabled(), false); eq(stacks:IsEnabled(), false)
    eq(find("Texture", "stacks match.").color[1], 0.5)
    modes[2].choose(); eq(percent:IsEnabled(), true); eq(stacks:IsEnabled(), true)
    eq(percent:GetText(), "90"); eq(stacks:GetText(), "3")
    submit(percent, "80"); submit(stacks, "1.5"); quantity(8, 7)
    for _, bad in ipairs({ "0", "101", "-2", "abc", "", "1.2" }) do
        submit(percent, bad); eq(percent:GetText(), "80")
    end
    submit(stacks, "-1"); eq(stacks:GetText(), "1.5")
    submit(stacks, "7", "OnEscapePressed"); eq(stacks:GetText(), "1.5")
    modes[3].choose(); eq(percent:GetText(), "70"); eq(stacks:GetText(), "1")
    submit(stacks, "4"); eq(stacks:GetText(), "4"); quantity(20, 20); quantity(21, 15); quantity(50, 35)
    submit(stacks, "1")
    percent:SetFocus(); percent:SetText("60"); modes[4].choose()
    eq(percent:GetText(), "50"); eq(stacks:GetText(), "0.5")
    submit(stacks, "2"); quantity(10, 10); quantity(11, 6); quantity(100, 50)
    submit(stacks, "0.25"); submit(percent, "40")
    modes[3].choose(); eq(percent:GetText(), "60"); eq(stacks:GetText(), "1")
    modes[2].choose(); eq(percent:GetText(), "80"); eq(stacks:GetText(), "1.5")
    modes[1].choose(); eq(percent:IsEnabled(), false); eq(stacks:IsEnabled(), false); quantity(80, 80)
    modes[4].choose(); minimum:SetFocus(); minimum:SetText("2")
    canvas:Show(); eq(window:IsShown(), false); eq(panel.parent, canvas); eq(editor:IsVisible(), true)
    eq(minimum:HasFocus(), false); eq(SniperDB.minQty, 2); submit(minimum, "")
    eq(SniperDB.aggression.quantity, "Low"); eq(SniperDB.aggression.Low.stacks, 0.25)
    eq(SniperDB.aggression.High.percent, 80); eq(SniperDB.aggression.Medium.percent, 60)
    quantity(5, 2)
    -- Reparented edit boxes can lose their displayed text while hidden. Both
    -- entry points must restore the saved values without a dropdown change.
    submit(minimum, "3"); canvas:Hide()
    percent:SetText(""); stacks:SetText(""); minimum:SetText("")
    cog:Click(); eq(panel.parent, window); eq(minimum:GetText(), "3")
    eq(editor:IsVisible(), true); eq(percent:GetText(), "40"); eq(stacks:GetText(), "0.25")
    SniperFrame:Hide(); eq(window:IsShown(), false); eq(panel.parent, canvas)
    S.Show(); percent:SetText(""); stacks:SetText(""); minimum:SetText("")
    canvas:Show(); eq(dropdown:IsVisible(), true); eq(modes[4].selected(), true)
    eq(percent:GetText(), "40"); eq(stacks:GetText(), "0.25"); eq(minimum:GetText(), "3")
    submit(minimum, "")

    -- The Debug unlock is independent of logging and the quantity editor.
    local heading = find("Texture", "Debug").parent
    eq(SniperDB.checkDelayMs, nil); eq(S.CheckDelay(), 1.2)
    before = #client.frames
    for i = 1, 4 do heading:Click() end
    canvas:Hide(); cog:Click()
    for i = 1, 4 do heading:Click() end
    eq(#client.frames, before); eq(SniperDB.checkDelayMs, nil)
    heading:Click()
    local delay = find("EditBox", nil, 2, panel)
    eq(delay:IsVisible(), true); eq(delay:GetText(), "1200"); eq(SniperDB.checkDelayMs, 1200)
    local supply = find("EditBox", nil, 3, panel)
    eq(supply:IsVisible(), true); eq(supply:GetText(), "3")
    submit(supply, "1"); eq(S.SupplyWindow(), 60)
    for _, bad in ipairs({ "0", "-1", "1.5", "bad" }) do
        submit(supply, bad); eq(supply:GetText(), "1")
    end
    submit(supply, ""); eq(S.SupplyWindow(), 180)
    submit(supply, "5"); eq(S.SupplyWindow(), 300)
    before = #client.frames
    for i = 1, 5 do heading:Click() end
    eq(#client.frames, before); eq(logging:GetChecked(), true)
    submit(delay, "750"); eq(S.CheckDelay(), 0.75)
    for _, bad in ipairs({ "-1", "2.5", "bad" }) do
        submit(delay, bad); eq(delay:GetText(), "750"); eq(SniperDB.checkDelayMs, 750)
    end
    submit(delay, "999", "OnEscapePressed"); eq(delay:GetText(), "750")
    submit(delay, "0"); eq(S.CheckDelay(), 0)
    submit(delay, ""); eq(delay:GetText(), "1200"); eq(SniperDB.checkDelayMs, 1200)
    delay:SetFocus(); delay:SetText("650"); window:Hide()
    eq(SniperDB.checkDelayMs, 650); eq(delay:HasFocus(), false)
    delay:SetText(""); canvas:Show(); eq(delay:GetText(), "650")
    canvas:Hide(); delay:SetText(""); cog:Click(); eq(delay:GetText(), "650")
    window:Hide(); canvas:Show()
    -- Rebuilding settings after a reload restores the editor without another five clicks.
    S.RegisterSettings()
    logging = find("Texture", "Enable logging", 2).parent
    eq(logging:GetChecked(), true)
    local restoredDelay = find("EditBox", nil, 2, logging.parent)
    eq(restoredDelay:IsVisible(), true); eq(restoredDelay:GetText(), "650")
    eq(find("EditBox", nil, 3, logging.parent):GetText(), "5")
    eq(S.CheckDelay(), 0.65)
    local restored = find("DropdownButton", nil, 2).options
    local restoredEditor = find("Texture", "stacks match.", 2).parent
    eq(restoredEditor:IsVisible(), true); eq(restoredEditor.parent.parent, client.settings.panel)
    eq(find("EditBox", nil, 1, restoredEditor):GetText(), "40")
    eq(find("EditBox", nil, 2, restoredEditor):GetText(), "0.25")
    eq(restored[4].selected(), true); quantity(5, 2)
    restored[2].choose(); quantity(8, 7)
    restored[3].choose(); quantity(10, 6)
    restored[1].choose(); quantity(10, 10)
    eq(find("EditBox", nil, 1, restoredEditor):IsEnabled(), false)
    -- A different character gets the account unlock but not the first character's rules.
    local saved = SniperDB
    SniperDB = {}
    S.RegisterSettings()
    local otherEditor = find("Texture", "stacks match.", 3).parent
    eq(otherEditor:IsVisible(), true); eq(find("EditBox", nil, 1, otherEditor):IsEnabled(), false)
    eq(SniperDB.aggression.quantity, "Maximum"); eq(SniperDB.aggression.Low, nil)
    eq(find("Texture", "Enable logging", 3).parent:GetChecked(), false); eq(SniperDB.debugLog, nil)
    eq(SniperDB.checkDelayMs, nil); eq(S.CheckDelay(), 1.2)
    SniperDB = saved
end

-- Real searches overwrite only the oldest slot, even after rebuilding settings.
do
    S.Stop()
    local log = SniperDB.debugLog
    local row = { id = 4338, name = "Cloth", price = 500, enabled = true, icon = 1 }
    S.ReplaceWatches({ row })
    local function check(n)
        cloth(n, 400); S.Start(false); wait(1.21); event("COMMODITY_SEARCH_RESULTS_UPDATED", row.id)
    end
    local nextSlot = log.next
    for n = 1, 1001 do check(n) end
    eq(#log.entries, 1000); eq(log.next, nextSlot % 1000 + 1)
    eq(recent().order.available, 1001); eq(log.entries[log.next].order.available, 2)
    local newest = recent()
    logging:Click(); eq(SniperDB.logging, false)
    S.Start(false); plant(); eq(S.scan.post ~= nil, true); event("AUCTION_HOUSE_AUCTION_CREATED", 128)
    check(3); buy:Click(); event("COMMODITY_PRICE_UNAVAILABLE")
    eq(recent(), newest); eq(#log.entries, 1000)
end

-- Start each transaction scenario with a clean character and mock Auction House.
for _, scenario in ipairs({ "rejection-retry", "freshness", "settlement" }) do
    SniperDB, ProfessionsFrame = nil, nil
    local unsupportedEvents = scenario == "rejection-retry" and {
        AUCTION_HOUSE_THROTTLED_SYSTEM_READY = "error", AUCTION_HOUSE_THROTTLED_SPECIFIC_SEARCH_READY = "false",
    } or nil
    local fixture, addon = assert(loadfile("tests/client.lua"))(unsupportedEvents)
    dofile("tests/" .. scenario .. ".lua")(addon, fixture, eq)
end
print("Sniper: " .. checks .. " checks passed")
