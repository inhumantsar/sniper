local name, S = ...
if select(4, GetBuildInfo()) ~= 16001 then return end

BINDING_HEADER_SNIPER = "Sniper"
BINDING_NAME_SNIPER_BUY = "Buy current match"
local frame = CreateFrame("Frame")
local events = {
    "ADDON_LOADED", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED",
    "ITEM_DATA_LOAD_RESULT", "UI_ERROR_MESSAGE",
    "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED",
    "AUCTION_HOUSE_BROWSE_FAILURE", "ITEM_KEY_ITEM_INFO_RECEIVED",
    "COMMODITY_SEARCH_RESULTS_UPDATED", "COMMODITY_SEARCH_RESULTS_ADDED",
    "ITEM_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_ADDED",
    "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED", "AUCTION_HOUSE_SHOW_ERROR",
    "AUCTION_HOUSE_AUCTION_CREATED", "AUCTION_HOUSE_POST_ERROR",
    "COMMODITY_PRICE_UPDATED", "COMMODITY_PRICE_UNAVAILABLE", "COMMODITY_PURCHASE_FAILED",
    "COMMODITY_PURCHASE_SUCCEEDED", "COMMODITY_PURCHASED", "AUCTION_HOUSE_PURCHASE_COMPLETED",
}
for _, event in ipairs(events) do frame:RegisterEvent(event) end

frame:SetScript("OnEvent", function(self, event, first, ...)
    if event == "ADDON_LOADED" then
        if first == name then
            SniperDB = SniperDB or { items = {}, history = {} }
            S.LoadAttempts()
            hooksecurefunc(C_AuctionHouse, "StartCommoditiesPurchase", S.OtherQuote)
            hooksecurefunc(C_AuctionHouse, "SendBrowseQuery", S.OtherBrowseQuery)
            for _, method in ipairs({ "SearchForFavorites", "SearchForItemKeys" }) do
                if C_AuctionHouse[method] then
                    hooksecurefunc(C_AuctionHouse, method, function() S.OtherBrowseQuery() end)
                end
            end
            S.Stop()
        elseif first ~= "Blizzard_Professions" then
            return
        end
        if ProfessionsFrame then
            S.AttachProfessions()
            self:UnregisterEvent(event)
        end
    elseif event == "AUCTION_HOUSE_SHOW" then
        -- The stock frame may be loaded on demand by this same event.
        S.auctionOpen = true
        C_Timer.After(0, function()
            if not S.auctionOpen then return end
            S.Show()
            S.RefreshRecipe()
        end)
    elseif event == "AUCTION_HOUSE_CLOSED" then
        S.auctionOpen = false
        S.ItemLookupEvent(event)
        local transaction = S.scan.pending or S.scan.post or S.scan.readyLure or S.scan.queuedLure
        if transaction then S.AttemptEvent(transaction.attempt, event) end
        S.RefreshRecipe()
        if S.panel then S.panel:Hide() end
    elseif event == "ITEM_DATA_LOAD_RESULT" then
        S.ItemLoaded(first, ...)
    elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED"
        or event == "AUCTION_HOUSE_BROWSE_FAILURE" or event == "ITEM_KEY_ITEM_INFO_RECEIVED" then
        S.ItemLookupEvent(event, first)
    else
        if S.scan.post and S.PostEvent(event, first, ...) then return end
        S.AuctionEvent(event, first, ...)
    end
end)

-- Continue waiting for a submitted purchase receipt even if the panel closes.
frame:SetScript("OnUpdate", function()
    if S.scan.post then S.TickPost()
    elseif S.scan.pending then S.Tick()
    elseif not S.TickItemLookup() and (S.scan.pass or S.scan.auto or S.scan.queuedLure or S.scan.readyLure) then S.Tick() end
end)
