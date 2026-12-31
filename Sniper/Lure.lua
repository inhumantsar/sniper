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

function S.EndLure(attempt, status, reason, message, calls)
    S.EndAttempt(attempt, status, reason, message, calls)
    S.Render(message)
end

function S.SetLurePrice(value)
    if scan.pending or scan.post or SniperDB.lurePrice == value then return end
    SniperDB.lurePrice = value
    S.RefreshLure()
end

local function getTarget()
    if scan.pending then return nil, "Purchase in progress." end
    if scan.recheck then return nil, "Rechecking a purchase." end
    local row = S.ActiveRow()
    local price = S.LurePrice(row)
    if row and not row.price then return nil, "Price tracking only. Set Max Price to post a lure." end
    if not price then return nil, "Start scanning to post the highlighted item." end
    if not AH.SupportsCopperValues() and price % 100 ~= 0 then
        return nil, "This Auction House requires a whole-silver lure price."
    end
    return { row = row, price = price, priceSource = SniperDB.lurePrice and "lurePrice" or "maxPrice" }
end

-- Nothing waits for a future scan slot. A busy click cannot authorize a later sale.
local function busyReason()
    if not S.auctionOpen or scan.pending or scan.post or scan.recheck or scan.query then
        return "Wait for the current Auction House operation to finish."
    end
    local frame = AuctionHouseFrame
    if (frame.BuyDialog and frame.BuyDialog:IsShown()) or (frame.DialogOverlay and frame.DialogOverlay:IsShown())
        or frame.CommoditiesSellFrame.pendingPost or frame.ItemSellFrame.pendingPost
        or (AuctionHouseMultisellProgressFrame and AuctionHouseMultisellProgressFrame:IsShown()) then
        return "Finish the other Auction House transaction first."
    end
    if not AH.IsThrottledMessageSystemReady() then return "Auction House busy.", "throttled" end
end

local function prepare(current)
    local post, problem, code = findItem(current.row)
    if not post then return nil, problem, code end
    local duration = tonumber(GetCVar("auctionHouseDurationDropdown"))
    if duration ~= 2 and duration ~= 3 then duration = 1 end
    post.row, post.price, post.duration = current.row, current.price, duration
    if post.commodity then post.deposit = AH.CalculateCommodityDeposit(post.row.id, duration, 1)
    else post.deposit = AH.CalculateItemDeposit(post.location, duration, 1) end
    return post
end

local function showTip()
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    if scan.post then
        GameTooltip:SetText("Posting " .. scan.post.row.name .. "...")
    elseif target then
        GameTooltip:SetText("Post 1x " .. target.row.name .. " @ " .. S.Money(target.price))
        local source = target.priceSource == "maxPrice" and "Max Price" or "Lure Price"
        GameTooltip:AddLine("One click lists this item from your bags at " .. source .. ".", 1, 1, 1, true)
        if reason then
            GameTooltip:AddLine(reason, 1, 0.82, 0, true)
        else
            local post, problem = prepare(target)
            target.preview = post
            if post and post.deposit then
                local deposit = post.deposit == 0 and "0c" or S.Money(post.deposit)
                GameTooltip:AddLine((12 * 2 ^ (post.duration - 1)) .. " hours. Deposit: " .. deposit, 1, 1, 1)
            else
                GameTooltip:AddLine(problem or "Deposit unavailable.", 1, 0.82, 0, true)
            end
        end
    else
        GameTooltip:SetText("Post Lure")
        GameTooltip:AddLine("Sells 1 item from your bags at a low price to bait undercutters.", 1, 1, 1, true)
        GameTooltip:AddLine(reason, 1, 0.82, 0, true)
    end
    GameTooltip:Show()
end

local function refreshAvailability()
    if not target then return end
    local busy = busyReason()
    if busy == reason then return end
    reason = busy
    if busy then button.pressed = nil end
    button:SetEnabled(not busy)
    if hovering then showTip() end
end

function S.RefreshLure()
    if not button then return end
    target, reason = getTarget()
    if target then reason = busyReason() end
    if not target or reason then button.pressed = nil end
    button:SetEnabled(target ~= nil and not reason)
    -- Put the price before long item names so it cannot be truncated away.
    button:SetText(scan.post and "Posting..." or target and
        ("Post 1x @ " .. S.Money(target.price) .. ": " .. target.row.name) or "Post Lure")
    if hovering then showTip() end
end

local function finish(status, reason, errorMessage)
    local post = scan.post
    S.AuctionResponse(post, reason or status)
    -- Never clear another seller's confirmation.
    if post.confirmation and post.seller.pendingPost == post.confirmation then
        post.seller.pendingPost = nil
    end
    scan.post = nil
    if status == "success" then
        S.Notify("Planted 1x " .. post.row.name .. " @ " .. S.Money(post.price) .. ".")
    end
    S.EndLure(post.attempt, status, reason, errorMessage, post.calls)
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

-- Only invoked synchronously from a verified left click.
local function postLure(post, attempt)
    local duration = post.duration
    post.attempt = attempt
    post.seller = post.commodity and AuctionHouseFrame.CommoditiesSellFrame or AuctionHouseFrame.ItemSellFrame
    scan.matchError = nil
    S.AttemptEvent(attempt, "LURE_READY", post.bag, post.slot)
    S.AttemptEvent(attempt, "POST_CLICK")
    post.deadline = GetTime() + 12
    scan.post = post
    attempt.stage, attempt.submitted = "post", true
    S.AttemptEvent(attempt, "POST_SUBMITTED")
    button:SetEnabled(false)
    local function submit(api, ...)
        local ok, confirm = pcall(S.AuctionRequest, post, api, ...)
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
    if post.commodity then submit("PostCommodity", post.location, duration, 1, post.price)
    else submit("PostItem", post.location, duration, 1, nil, post.price) end
end

local function press(self, mouse)
    self.pressed = nil
    if (mouse and mouse ~= "LeftButton") or not target or not self:IsEnabled() then return end
    local down = { target = target, focus = GetCurrentKeyBoardFocus() }
    self.pressed = down
    if down.focus then return end
    down.problem, down.code = busyReason()
    if down.problem then return end
    -- Pin the actual tooltip terms if visible; release always reads the live slot again.
    if hovering and target.preview then down.post = target.preview
    else down.post, down.problem, down.code = prepare(target) end
end

local function plant(self, mouse)
    local down = self.pressed
    self.pressed = nil
    if mouse ~= "LeftButton" or not self:IsVisible() or not target or scan.post then return end
    local clicked = down and down.target or target
    local attempt = S.BeginAttempt("lure", clicked)
    if GetCurrentKeyBoardFocus() or (down and down.focus) then
        S.ClearFocus()
        return S.EndLure(attempt, "cancelled", "text_focus", "Text field was active. Nothing posted.")
    end
    if not down then return S.EndLure(attempt, "failed", "unverified_target", "Could not verify lure target. Nothing posted.") end
    if down.bagsChanged then return S.EndLure(attempt, "cancelled", "bags_changed", "Bags changed. Nothing posted.") end
    local current = getTarget()
    if not current or clicked.row ~= current.row or clicked.price ~= current.price or clicked.priceSource ~= current.priceSource then
        return S.EndLure(attempt, "cancelled", "target_changed", "Lure target changed. Nothing posted.")
    end
    attempt.stage = "prepare"
    if down.problem then return S.EndLure(attempt, "failed", down.code or "transaction_busy", down.problem) end
    local problem, code = busyReason()
    if problem then return S.EndLure(attempt, "failed", code or "transaction_busy", problem) end
    local post
    post, problem, code = prepare(current)
    if not post then return S.EndLure(attempt, "failed", code, problem) end
    local prior = down.post
    if post.guid ~= prior.guid or post.commodity ~= prior.commodity or post.link ~= prior.link then
        return S.EndLure(attempt, "cancelled", "bag_item_changed", "Bag item changed. Nothing posted.")
    end
    attempt.commodity, attempt.bag, attempt.slot = post.commodity, post.bag, post.slot
    attempt.duration, attempt.deposit, attempt.depositMoney = post.duration, post.deposit, GetMoney()
    if not post.deposit then return S.EndLure(attempt, "failed", "deposit_unavailable", "Deposit unavailable.") end
    if post.duration ~= prior.duration or post.deposit ~= prior.deposit then
        return S.EndLure(attempt, "cancelled", "terms_changed", "Duration or deposit changed. Nothing posted.")
    end
    if attempt.depositMoney < post.deposit then
        return S.EndLure(attempt, "failed", "insufficient_funds", "Not enough money for the deposit.")
    end
    postLure(post, attempt)
end

function S.CreateLure(parent, y, width, height)
    button = S.Button(parent, "Post Lure", 0, y, width, plant)
    button:SetHeight(height)
    button:SetMotionScriptsWhileDisabled(true)
    button:RegisterForClicks("LeftButtonUp")
    button:RegisterEvent("BAG_UPDATE")
    button:HookScript("OnEvent", function(self, event)
        if event == "BAG_UPDATE" and self.pressed then self.pressed.bagsChanged = true end
    end)
    button:HookScript("OnUpdate", refreshAvailability)
    button:HookScript("OnMouseDown", press)
    button:HookScript("OnHide", function(self) self.pressed, hovering = nil, false end)
    button:HookScript("OnEnter", function() hovering = true; showTip() end)
    button:HookScript("OnLeave", function(self) self.pressed, hovering = nil, false; GameTooltip:Hide() end)
end
