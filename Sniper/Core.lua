local name, S = ...
if select(4, GetBuildInfo()) ~= 16001 then return end

BINDING_HEADER_SNIPER = "Sniper"
BINDING_NAME_SNIPER_BUY = "Buy current match"
local frame = CreateFrame("Frame")
local events = {
    "ADDON_LOADED", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED",
    "ITEM_DATA_LOAD_RESULT", "UI_ERROR_MESSAGE", "PLAYER_MONEY",
    "COMMODITY_SEARCH_RESULTS_UPDATED", "COMMODITY_SEARCH_RESULTS_ADDED",
    "ITEM_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_ADDED",
    "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED", "AUCTION_HOUSE_SHOW_ERROR",
    "AUCTION_HOUSE_AUCTION_CREATED", "AUCTION_HOUSE_POST_ERROR",
    "COMMODITY_PRICE_UPDATED", "COMMODITY_PRICE_UNAVAILABLE", "COMMODITY_PURCHASE_FAILED",
    "COMMODITY_PURCHASE_SUCCEEDED", "COMMODITY_PURCHASED", "AUCTION_HOUSE_PURCHASE_COMPLETED",
}
for _, event in ipairs(events) do frame:RegisterEvent(event) end

-- These notifications are diagnostic only; some clients do not expose them.
local throttleReadyEventSupport = {}
for _, event in ipairs({ "AUCTION_HOUSE_THROTTLED_SYSTEM_READY", "AUCTION_HOUSE_THROTTLED_SPECIFIC_SEARCH_READY" }) do
    local ok, registered = pcall(frame.RegisterEvent, frame, event)
    throttleReadyEventSupport[event] = ok and registered ~= false
end
S.throttleReadyEventSupport = throttleReadyEventSupport

frame:SetScript("OnEvent", function(self, event, first, ...)
    if event == "ADDON_LOADED" then
        if first == name then
            SniperDB = SniperDB or { items = {}, history = {} }
            S.LoadAttempts()
            S.RegisterSettings()
            S.CreateLaunchers()
            hooksecurefunc(C_AuctionHouse, "StartCommoditiesPurchase", function(itemID, quantity)
                local pending = S.scan.pending
                if not (pending and pending.starting) then S.SettlementEvent("OTHER_QUOTE", itemID, quantity) end
                S.OtherQuote(itemID, quantity)
            end)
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
            if AuctionHouseFrame then S.AttachWatchShortcuts(AuctionHouseFrame) end
            S.RefreshRecipe()
        end)
    elseif event == "AUCTION_HOUSE_CLOSED" then
        S.auctionOpen = false
        local transaction = S.scan.pending or S.scan.post
        if transaction then S.AttemptEvent(transaction.attempt, event) end
        S.RefreshRecipe()
        if S.panel then S.panel:Hide() end
    elseif event == "ITEM_DATA_LOAD_RESULT" then
        S.ItemLoaded(first, ...)
    elseif event == "PLAYER_MONEY" then
        S.SettlementEvent(event)
    elseif throttleReadyEventSupport[event] then
        S.RecheckThrottleReadyEvent(event)
    else
        S.SettlementEvent(event, first, ...)
        if S.scan.post and S.PostEvent(event, first, ...) then return end
        S.AuctionEvent(event, first, ...)
    end
end)

-- Continue waiting for a submitted purchase receipt even if the panel closes.
frame:SetScript("OnUpdate", function()
    S.TickSettlement()
    if S.scan.post then S.TickPost()
    elseif S.scan.pass or S.scan.auto or S.scan.pending then S.Tick(true) end
end)
