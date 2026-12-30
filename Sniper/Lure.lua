local _, S = ...
local AH, bags, scan = C_AuctionHouse, C_Container, S.scan
local button, target, reason, hovering

-- Read the same live bag locations that PostCommodity/PostItem will use. A
-- container's cached tooltip data need not be ready to sell from a stack.
local function candidate(location, row)
    if C_Item.IsLocked(location) then return nil, "Stack is locked.", "item_locked" end
    if C_Item.IsBound(location) then return nil, "Item is bound.", "item_bound" end
    if not AH.IsSellItemValid(location, false) then return nil, "Auction House rejected the item.", "item_invalid" end

    local kind = AH.GetItemCommodityStatus(location)
    if kind == Enum.ItemCommodityStatus.Unknown then
        local info = AH.GetItemKeyInfo(AH.MakeItemKey(row.id))
        if info and info.isCommodity then kind = Enum.ItemCommodityStatus.Commodity end
    end
    local commodity = kind == Enum.ItemCommodityStatus.Commodity
    local guid, link = C_Item.GetItemGUID(location), C_Item.GetItemLink(location)
    if not guid or (not commodity and (kind ~= Enum.ItemCommodityStatus.Item or not link)) then
        return nil, "Item data is not ready.", "item_data_unavailable"
    end
    return { location = location, guid = guid, commodity = commodity, link = link or row.name }
end

local function findItem(row)
    local item, reason, code
    local location = ItemLocation:CreateEmpty()
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS do
        for slot = 1, bags.GetContainerNumSlots(bag) do
            location:SetBagAndSlot(bag, slot)
            if C_Item.DoesItemExist(location) and C_Item.GetItemID(location) == row.id then
                local found, problem, failure = candidate(location, row)
                if found then found.bag, found.slot = bag, slot end
                if not found then
                    reason, code = problem, failure
                elseif found.commodity then
                    return found -- PostCommodity takes one unit from any usable stack.
                elseif item and item.link ~= found.link then
                    return nil, "Multiple variants of " .. row.name .. " in bags. List manually.", "multiple_variants"
                elseif not item then
                    item = found
                    location = ItemLocation:CreateEmpty() -- keep the chosen location intact
                end
            end
        end
    end
    if item then return item end
    if reason then return nil, row.name .. " found. " .. reason, code end
    return nil, row.name .. " (#" .. row.id .. ") not found in carried bags.", "item_missing"
end

function S.LurePrice(row)
    if row and S.Eligible(row) then return SniperDB.lurePrice or row.price end
end

function S.EndLure(attempt, status, reason, message)
    S.EndAttempt(attempt, status, reason, message)
    S.Render(message)
end

function S.SetLurePrice(value)
    if scan.pending or scan.post or SniperDB.lurePrice == value then return end
    SniperDB.lurePrice = value
    local lure = scan.readyLure or scan.queuedLure
    if lure and S.LurePrice(lure.row) ~= lure.price then
        if scan.readyLure then S.ReleaseLure() else scan.queuedLure = nil end
        return S.EndLure(lure.attempt, "cancelled", "price_changed", "Lure price changed. Nothing posted.")
    end
    S.RefreshLure()
end

local function getTarget(queued)
    if scan.pending then return nil, "Purchase in progress.", "purchase_pending" end
    local row = queued and queued.row or S.ActiveRow()
    local price = S.LurePrice(row)
    if queued and price ~= queued.price then
        return nil, "Lure target changed. Nothing posted.", "target_changed"
    end
    if row and not row.price then
        return nil, "Set a Max Price for the highlighted item.", "no_target"
    end
    if not price then return nil, "Start scanning to queue the highlighted item.", "no_target" end
    if not AH.SupportsCopperValues() and price % 100 ~= 0 then
        return nil, "This Auction House requires a whole-silver lure price.", "silver_required"
    end
    return { row = row, price = price, priceSource = SniperDB.lurePrice and "lurePrice" or "maxPrice" }
end

local function showTip()
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    if scan.post then
        GameTooltip:SetText("Posting " .. scan.post.row.name .. "...")
    elseif scan.readyLure then
        local lure = scan.readyLure
        GameTooltip:SetText("Post 1x " .. lure.row.name .. " @ " .. S.Money(lure.price))
        GameTooltip:AddLine("Left-click to list this item from your bags. Right-click to cancel and resume scanning.", 1, 1, 1, true)
    elseif scan.queuedLure then
        local lure = scan.queuedLure
        GameTooltip:SetText("Queued 1x " .. lure.row.name .. " @ " .. S.Money(lure.price))
        GameTooltip:AddLine("Waiting for the current scan to finish before preparing the auction.", 1, 1, 1, true)
    elseif target then
        GameTooltip:SetText("Plant 1x " .. target.row.name .. " @ " .. S.Money(target.price))
        GameTooltip:AddLine("Sells 1 item from your bags at a low price to bait undercutters. You'll confirm before posting; uses your normal AH duration and deposit.", 1, 1, 1, true)
    else
        GameTooltip:SetText("Plant Lure")
        GameTooltip:AddLine("Sells 1 item from your bags at a low price to bait undercutters.", 1, 1, 1, true)
        GameTooltip:AddLine(reason, 1, 0.82, 0, true)
    end
    GameTooltip:Show()
end

function S.RefreshLure()
    if not button then return end
    target, reason = getTarget()
    button:SetEnabled(not scan.post and not scan.queuedLure and (scan.readyLure ~= nil or target ~= nil))
    button:SetText(scan.post and "Posting..." or scan.readyLure and "Post Lure"
        or scan.queuedLure and "Lure Queued" or "Plant Lure")
    if hovering then showTip() end
end

local function finish(status, reason, errorMessage)
    local post = scan.post
    -- Never clear another seller's confirmation.
    if post.confirmation and post.seller.pendingPost == post.confirmation then
        post.seller.pendingPost = nil
    end
    scan.post = nil
    if status == "success" then
        S.Notify("Planted 1x " .. post.row.name .. " @ " .. S.Money(post.price) .. ".")
    end
    S.EndLure(post.attempt, status, reason, errorMessage)
end

function S.PostEvent(event, code, detail)
    local attempt = scan.post.attempt
    if event == "AUCTION_HOUSE_AUCTION_CREATED" then
        S.AttemptEvent(attempt, event, code, detail)
        attempt.auctionID = code
        finish("success")
    elseif event == "AUCTION_HOUSE_POST_ERROR" or event == "AUCTION_HOUSE_SHOW_ERROR" then
        S.AttemptEvent(attempt, event, code, detail)
        local message = code and AuctionHouseUtil and AuctionHouseUtil.GetErrorText(code)
        finish("failed", "post_error", message and message ~= "" and message or "Could not post lure.")
    elseif event == "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED" then
        S.AttemptEvent(attempt, event, code, detail)
        finish("unknown", "message_dropped", "Posting interrupted. Check your auctions.")
    elseif event == "UI_ERROR_MESSAGE" then
        S.AttemptEvent(attempt, event, code, detail)
    else
        return false
    end
    return true
end

function S.TickPost()
    local post = scan.post
    if post.confirmation and post.seller.pendingPost == post.confirmation then
        if not StaticPopup_Visible("AUCTION_HOUSE_POST_WARNING") then
            finish("cancelled", "warning_cancelled", "Lure cancelled.")
        elseif not C_Item.DoesItemExist(post.location) or C_Item.GetItemGUID(post.location) ~= post.guid then
            StaticPopup_Hide("AUCTION_HOUSE_POST_WARNING")
            finish("cancelled", "bag_item_changed", "Bag item changed. Lure cancelled.")
        else
            post.deadline = GetTime() + 12
        end
    elseif GetTime() >= post.deadline then
        finish("unknown", "receipt_timeout", "No posting receipt. Check your auctions.")
    end
end

local function prepare(queued)
    local current, problem, code = getTarget(queued)
    if not current then return nil, problem, code end
    local frame = AuctionHouseFrame
    if (frame.BuyDialog and frame.BuyDialog:IsShown()) or (frame.DialogOverlay and frame.DialogOverlay:IsShown())
        or frame.CommoditiesSellFrame.pendingPost or frame.ItemSellFrame.pendingPost
        or (AuctionHouseMultisellProgressFrame and AuctionHouseMultisellProgressFrame:IsShown()) then
        return nil, "Finish the other Auction House transaction first.", "transaction_busy"
    end
    local post, reason, failure = findItem(current.row)
    if not post then return nil, reason, failure end
    local attempt = queued.attempt
    post.row, post.price, post.attempt = current.row, current.price, attempt
    attempt.commodity, attempt.bag, attempt.slot = post.commodity, post.bag, post.slot
    local duration = tonumber(GetCVar("auctionHouseDurationDropdown")) or 1
    if duration ~= 2 and duration ~= 3 then duration = 1 end
    local deposit
    if post.commodity then deposit = AH.CalculateCommodityDeposit(post.row.id, duration, 1)
    else deposit = AH.CalculateItemDeposit(post.location, duration, 1) end
    attempt.duration, attempt.deposit, attempt.depositMoney = duration, deposit, GetMoney()
    if not deposit then return nil, "Deposit unavailable.", "deposit_unavailable" end
    if attempt.depositMoney < deposit then return nil, "Not enough money for the deposit.", "insufficient_funds" end

    post.seller = post.commodity and frame.CommoditiesSellFrame or frame.ItemSellFrame
    post.duration = duration
    return post
end

function S.PrepareLure(queued)
    local attempt = queued.attempt
    if not S.panel:IsVisible() then return S.EndAttempt(attempt, "cancelled", "panel_closed") end
    attempt.stage = "prepare"
    local post, problem, code = prepare(queued)
    if not post then return S.EndLure(attempt, "failed", code, problem) end
    attempt.stage = "ready"
    S.AttemptEvent(attempt, "LURE_READY", post.bag, post.slot)
    post.expires = GetTime() + 30
    scan.readyLure = post
    scan.matchError = nil
    S.Render()
end

-- Called only from Post Lure's OnClick, never from the watching loop.
local function postLure(prepared)
    local attempt = prepared.attempt
    if GetTime() >= prepared.expires then return S.EndLure(attempt, "cancelled", "expired", "Lure expired. Nothing posted.") end
    if not AH.IsThrottledMessageSystemReady() then return S.EndLure(attempt, "failed", "throttled", "Auction House busy.") end
    local post, problem, code = prepare(prepared)
    if not post then return S.EndLure(attempt, "failed", code, problem) end
    if post.guid ~= prepared.guid or post.commodity ~= prepared.commodity then
        return S.EndLure(attempt, "cancelled", "bag_item_changed", "Bag item changed. Nothing posted.")
    end
    local duration = post.duration
    post.deadline = GetTime() + 12
    scan.post = post
    attempt.stage, attempt.submitted = "post", true
    S.AttemptEvent(attempt, "POST_SUBMITTED")
    button:SetEnabled(false)
    local function submit(fn, ...)
        local ok, confirm = pcall(fn, ...)
        if scan.post ~= post then return end -- synchronous error or receipt
        if not ok then
            attempt.apiError, attempt.submitted = tostring(confirm), false
            return finish("failed", "post_api_error", "Could not post lure.")
        end
        if confirm then
            S.AttemptEvent(attempt, "POST_WARNING")
            -- Forever's own warning dialog calls the sell frame's ConfirmPost on Accept.
            post.seller:CachePendingPost(...)
            post.confirmation = post.seller.pendingPost
        end
        S.Render()
    end
    if post.commodity then submit(AH.PostCommodity, post.location, duration, 1, post.price)
    else submit(AH.PostItem, post.location, duration, 1, nil, post.price) end
end

-- Pin both the target and the button's action at mouse-down. A press begun
-- while queued must never turn into a sale as the scan slot becomes ready.
local function plant(self, mouse)
    local pressed, prepared = self.pressed, scan.readyLure
    self.pressed = nil
    if not self:IsVisible() or scan.queuedLure or scan.post then return end
    if mouse == "RightButton" then
        if prepared and pressed == prepared then
            S.ReleaseLure()
            S.EndLure(prepared.attempt, "cancelled", "right_click")
        end
        return
    end
    local attempt
    if prepared then
        if pressed ~= prepared then return end
        S.ReleaseLure()
        attempt = prepared.attempt
        attempt.stage = "validate"
        S.AttemptEvent(attempt, "POST_CLICK")
    elseif pressed and pressed.expires then
        return
    else
        attempt = S.BeginAttempt("lure", pressed or target)
    end
    if GetCurrentKeyBoardFocus() then
        S.ClearFocus()
        return S.EndLure(attempt, "cancelled", "text_focus", "Text field was active. Nothing posted.")
    end
    if not pressed then return S.EndLure(attempt, "failed", "unverified_target", "Could not verify lure target. Nothing posted.") end
    if self.bagsChanged then return S.EndLure(attempt, "cancelled", "bags_changed", "Bags changed. Nothing posted.") end
    if prepared then return postLure(prepared) end
    local current, problem, code = getTarget()
    if not current then return S.EndLure(attempt, "failed", code, problem) end
    if pressed.row ~= current.row or pressed.price ~= current.price then
        return S.EndLure(attempt, "cancelled", "target_changed", "Lure target changed. Nothing posted.")
    end
    attempt.stage = "queued"
    current.attempt = attempt
    scan.queuedLure = current
    scan.matchError = nil
    S.Render()
end

function S.CreateLure(parent, y, width, height)
    button = S.Button(parent, "Plant Lure", 0, y, width, plant)
    button:SetHeight(height)
    button:SetMotionScriptsWhileDisabled(true)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterEvent("BAG_UPDATE")
    button:HookScript("OnEvent", function(self, event)
        if event == "BAG_UPDATE" and self.pressed then self.bagsChanged = true end
    end)
    button:HookScript("OnMouseDown", function(self)
        self.pressed, self.bagsChanged = scan.readyLure or target, false
    end)
    button:HookScript("OnEnter", function() hovering = true; showTip() end)
    button:HookScript("OnLeave", function() hovering = false; GameTooltip:Hide() end)
end
