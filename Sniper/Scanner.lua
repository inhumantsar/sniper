local _, S = ...
local AH = C_AuctionHouse
local scan = { offers = {}, prices = {}, auto = false }
S.scan = scan
local DELAY, TIMEOUT = 1.2, 12

-- Keep the displayed offer stable while searching other items. Later matches
-- wait behind it and are refreshed (or removed) on subsequent passes.
local function update(errorMessage)
    -- Keep errors through unrelated redraws, not a new offer or purchase.
    local old, current = scan.match, not scan.recheck and scan.offers[1] or nil
    local sameMatch = old == current or (old and current and old.row == current.row
        and old.quantity == current.quantity and old.total == current.total)
    if scan.pending or not sameMatch then scan.matchError = nil end
    scan.match = current
    scan.status = scan.pending and "Buying" or scan.match and "Match Found"
        or (scan.pass or scan.auto) and "Watching" or "Stopped"
    S.Render(errorMessage)
end

local function offer(row, order)
    for i, old in ipairs(scan.offers) do
        if old.row == row then
            if order then scan.offers[i] = order else table.remove(scan.offers, i) end
            return
        end
    end
    if order then table.insert(scan.offers, order) end
end

local function pass()
    local rows = {}
    for _, row in ipairs(SniperDB.items) do
        if S.Eligible(row, scan.auto) then rows[#rows + 1] = row end
    end
    scan.pass = #rows > 0 and rows or nil
    scan.index = 1
    scan.due = GetTime() + DELAY
end

local function advance(message)
    scan.query = nil
    -- A row can be disabled or removed after the pass was built.
    repeat
        scan.index = scan.index + 1
    until not scan.pass[scan.index] or S.Eligible(scan.pass[scan.index], scan.auto)
    if not scan.pass[scan.index] then
        scan.pass = nil
        if scan.auto then pass() end
    end
    scan.due = GetTime() + DELAY
    update(message)
end

local function searchResult(row, order, price, problem, rejected)
    if order then
        order.seenAt = GetTime()
        order.searchStarted = scan.query.started
    end
    scan.prices[row.id] = price
    S.RecipeScanResult(row.id)
    if scan.recheck and scan.recheck.row == row then
        local attempt = SniperDB.attempts[scan.recheck.attemptID]
        scan.recheck = nil
        if order then table.insert(scan.offers, 1, order)
        else problem = problem or "No qualifying supply left." end
        attempt.recheck = { market = price, order = S.OrderSnapshot(order or rejected), message = problem }
        advance(problem)
    else
        offer(row, order)
        if problem then S.Notify(problem) end
        advance()
    end
end

-- Resume the interrupted scan (including pagination) one slot after the click.
function S.ReleaseLure()
    scan.readyLure = nil
    scan.due = GetTime() + DELAY
end

function S.ActiveRow()
    if scan.readyLure then return scan.readyLure.row end
    if not scan.pending and not scan.post and scan.pass then return scan.pass[scan.index] end
end

function S.SetMinimum(value)
    if scan.pending or scan.post or SniperDB.minQty == value then return end
    SniperDB.minQty = value
    for i = #scan.offers, 1, -1 do
        if scan.offers[i].available < (value or 0) then table.remove(scan.offers, i) end
    end
    update()
end

function S.SetMaxPurchaseQty(value)
    if scan.pending or scan.post or SniperDB.maxPurchaseQty == value then return end
    SniperDB.maxPurchaseQty = value
    for i, order in ipairs(scan.offers) do
        if value and order.quantity > value then
            -- Keep the observed prices and supply when shrinking a cached offer.
            local capped = {}
            for key, entry in pairs(order) do capped[key] = entry end
            capped.quantity, capped.total, capped.levels = value, 0, {}
            local remaining = value
            for _, level in ipairs(order.levels) do
                local count = math.min(level.quantity, remaining)
                capped.levels[#capped.levels + 1] = { unitPrice = level.unitPrice, quantity = count }
                capped.total = capped.total + level.unitPrice * count
                remaining = remaining - count
                if remaining == 0 then break end
            end
            scan.offers[i] = capped
        end
    end
    update()
end

function S.Changed(row)
    local rechecking = scan.recheck and scan.recheck.row == row
    if rechecking then
        scan.recheck, scan.matchError = nil, nil
        -- A recheck queued behind another query is always the next slot.
        if scan.pass[scan.index] ~= row then table.remove(scan.pass, scan.index + 1) end
    end
    local eligible = S.Eligible(row, scan.auto)
    if not eligible then scan.prices[row.id] = nil end
    offer(row, nil)
    if scan.pass and scan.pass[scan.index] == row and (rechecking or scan.query or not eligible) then
        advance()
    else
        update()
    end
end

function S.Stop()
    scan.auto, scan.pass, scan.query, scan.offers = false, nil, nil, {}
    local lure = scan.readyLure or scan.queuedLure
    if lure then S.EndAttempt(lure.attempt, "cancelled", S.auctionOpen and "stopped" or "auction_closed") end
    scan.queuedLure, scan.readyLure = nil, nil
    scan.recheck, scan.matchError = nil, nil
    -- A submitted transaction can complete after the window is closed.
    if scan.pending and scan.pending.attempt.stage == "quote" then
        S.EndAttempt(scan.pending.attempt, "cancelled", S.auctionOpen and "stopped" or "auction_closed")
        scan.pending = nil
        AH.CancelCommoditiesPurchase()
    end
    update()
end

function S.Start(auto)
    if scan.pending or scan.post then return end
    S.Stop()
    scan.auto = auto
    pass()
    if not scan.pass then
        scan.auto = false
        S.Notify(auto and "Enable an item with a remaining quantity."
            or "Enable an item with a price and a remaining quantity.")
        return
    end
    update()
end

-- Reserve the next free search slot, without interrupting another row's
-- in-flight query or pagination. A completed manual pass gets just one row.
local function recheck(order, attemptID)
    if not scan.pass then scan.pass, scan.index = {}, 1 end
    local slot = scan.index + (scan.query and 1 or 0)
    for i = slot, #scan.pass do
        if scan.pass[i] == order.row then table.remove(scan.pass, i); break end
    end
    table.insert(scan.pass, slot, order.row)
    scan.recheck = { row = order.row, failed = order.quantity, attemptID = attemptID }
end

local function finish(status, reason, message)
    local pending = scan.pending
    scan.pending = nil
    local success = status == "success"
    S.EndAttempt(pending.attempt, status, reason, message)
    if not success and S.auctionOpen then S.FailureSnapshot(pending) end
    if success then S.Record(pending.order) end
    if pending.attempt.stage == "quote" then AH.CancelCommoditiesPurchase() end
    if reason == "slippage" and pending.order.quantity > 1 then recheck(pending.order, pending.attempt.id) end
    if success and scan.pass and not S.Eligible(scan.pass[scan.index], scan.auto) then
        advance()
    else
        scan.due = GetTime() + DELAY
        update(message)
    end
end

-- Only a page sorted by the relevant price can rule out cheaper later pages.
-- Equality still qualifies: more units at Max Price may follow.
local function pastMaxPrice(q, commodity)
    if not q.row.price then return false end
    if commodity then
        if q.buyoutSort then return false end
        local id = q.row.id
        local n = AH.GetNumCommoditySearchResults(id)
        local last = n > 0 and AH.GetCommoditySearchResultInfo(id, n)
        return last and last.itemID == id and last.unitPrice and last.unitPrice > q.row.price
    end
    if not q.buyoutSort then return false end
    -- Bid-only listings don't tell us where the buyout prices end.
    for i = AH.GetNumItemSearchResults(q.key), 1, -1 do
        local last = AH.GetItemSearchResultInfo(q.key, i)
        if last and last.buyoutAmount and last.buyoutAmount > 0 then
            return last.buyoutAmount > q.row.price
        end
    end
    return false
end

local function results(key, commodity)
    local q = scan.query
    if not q or not q.waiting then return end
    local id = q.row.id
    if commodity then
        if key ~= id then return end
    elseif not key or key.itemID ~= id or key.itemLevel ~= q.key.itemLevel
        or key.itemSuffix ~= q.key.itemSuffix or key.battlePetSpeciesID ~= q.key.battlePetSpeciesID then
        return
    end
    local retry
    if scan.recheck and scan.recheck.row == q.row then retry = scan.recheck
    elseif scan.match and scan.match.row == q.row then retry = scan.match.retry end
    if retry and not commodity then return end
    if q.commodity ~= nil and q.commodity ~= commodity then return end
    q.commodity = commodity
    local full
    if commodity then full = AH.HasFullCommoditySearchResults(id)
    else full = AH.HasFullItemSearchResults(key) end
    local complete = full or pastMaxPrice(q, commodity)
    -- A price-only watch can stop on the first sorted page with a valid listing.
    local sorted = (commodity and not q.buyoutSort) or (not commodity and q.buyoutSort)
    if complete or (not q.row.price and sorted) then
        local order, price, problem, rejected = S.Order(q.row, q.key, commodity, retry, scan.auto)
        if complete or price then return searchResult(q.row, order, price, problem, rejected) end
    end
    q.waiting = false
    scan.due = GetTime() + DELAY
end

function S.Tick()
    local now = GetTime()
    local pending = scan.pending
    if pending then
        if now >= pending.deadline then
            if pending.attempt.stage ~= "quote" then
                S.Stop()
                finish("unknown", "receipt_timeout", "No purchase receipt. Check your mail and quantity limit.")
            else
                finish("failed", "quote_timeout", "Quote expired.")
            end
        end
        return
    end
    local q = scan.query
    if q and q.waiting and now >= q.deadline then
        searchResult(q.row, nil, nil, "Search timed out for " .. q.row.name .. ".")
        return
    end
    local prepared = scan.readyLure
    if prepared then
        local reason, message
        if S.LurePrice(prepared.row) ~= prepared.price then
            reason, message = "target_changed", "Lure target changed. Nothing posted."
        elseif now >= prepared.expires then
            reason, message = "expired", "Lure expired. Nothing posted."
        else
            return
        end
        S.ReleaseLure()
        return S.EndLure(prepared.attempt, "cancelled", reason, message)
    end
    if not scan.due or now < scan.due or (q and q.waiting) then return end
    -- A lure takes one search slot, including between pages or after a final result.
    -- Only prepare here: the restricted Post* call must run from a fresh click.
    local lure = scan.queuedLure
    if lure then
        local ready = AH.IsThrottledMessageSystemReady()
        if not ready and now - scan.due < TIMEOUT then return end
        scan.queuedLure = nil
        scan.due = now + DELAY
        if not ready then return S.EndLure(lure.attempt, "failed", "queue_timeout", "Auction House busy.") end
        return S.PrepareLure(lure)
    end
    if not scan.pass then
        if scan.auto then
            pass()
            if scan.pass then update() end
        end
        return
    end
    local row = scan.pass[scan.index]
    if not S.Eligible(row, scan.auto) then advance(); return end
    if not AH.IsThrottledMessageSystemReady() then
        if now - scan.due >= TIMEOUT then
            searchResult(row, nil, nil, "Auction House busy. Skipped " .. row.name .. ".")
        end
        return
    end
    if not q then
        local key = AH.MakeItemKey(row.id)
        local info = AH.GetItemKeyInfo(key)
        local sort = Enum.AuctionHouseSortOrder
        local gear = info and not info.isCommodity
        scan.query = { row = row, key = key, waiting = true, started = now, deadline = now + TIMEOUT, buyoutSort = gear }
        local sorts = { { sortOrder = gear and sort.Buyout or sort.Price, reverseSort = false } }
        -- Sell searches are by item ID (all levels/suffixes), not one variant.
        local search = gear and AH.SendSellSearchQuery or AH.SendSearchQuery
        search(key, sorts, true)
    else
        q.waiting, q.deadline = true, now + TIMEOUT
        if q.commodity then
            if AH.RequestMoreCommoditySearchResults(row.id) then results(row.id, true) end
        else
            if AH.RequestMoreItemSearchResults(q.key) then results(q.key, false) end
        end
    end
end

-- Called only by the BUY button or its binding. Never initiate a bid or
-- request a quote in a timer or in response to a search result.
function S.Buy(pressed)
    local match = scan.match
    if not (pressed or match) or scan.pending or scan.post or scan.readyLure or not S.panel:IsVisible() then return end
    local attempt = S.BeginAttempt("buy", pressed or match)
    if not match then return S.EndAttempt(attempt, "cancelled", "target_changed") end
    if pressed and pressed ~= match then
        attempt.refreshed = S.OrderSnapshot(match)
        if pressed.row ~= match.row or pressed.auctionID ~= match.auctionID then
            return S.EndAttempt(attempt, "cancelled", "target_changed")
        end
        if pressed.retry and (not match.retry or match.quantity > pressed.quantity) then
            return S.EndAttempt(attempt, "cancelled", "retry_changed")
        end
    end
    if GetCurrentKeyBoardFocus() then
        S.EndAttempt(attempt, "cancelled", "text_focus")
        return S.ClearFocus()
    end
    local function reject(reason, message)
        S.EndAttempt(attempt, "failed", reason, message)
        update(message)
    end
    if AuctionHouseFrame.BuyDialog and AuctionHouseFrame.BuyDialog:IsShown() then
        return reject("dialog_open", "Close the Auction House purchase dialog first.")
    end
    -- Use current eligible supply, not the quantity or total in the preview.
    local row = match.row
    local order, price, _, rejected = S.Order(row, match.key, not match.auctionID, match.retry)
    scan.prices[row.id] = price
    attempt.market, attempt.current = price, S.OrderSnapshot(order or rejected)
    if not order or order.auctionID ~= match.auctionID then
        offer(row, nil)
        local reason
        if order then reason = "auction_changed"
        elseif not rejected then reason = "ineligible"
        elseif rejected.available > 0 then reason = "below_min_qty"
        elseif price then reason = "above_max_price"
        else reason = "no_supply" end
        return reject(reason, "Listing changed.")
    end
    if attempt.money < order.total then
        order.seenAt = GetTime()
        offer(row, order)
        return reject("insufficient_funds", "Not enough money.")
    end
    -- A search for another row may be in flight. Keep its place in the pass.
    if scan.query and scan.query.row == row then advance() end
    offer(row, nil)
    attempt.stage = order.auctionID and "bid" or "quote"
    local pending = { order = order, attempt = attempt, deadline = GetTime() + TIMEOUT }
    scan.pending = pending
    local ok, err
    if order.auctionID then
        ok, err = pcall(AH.PlaceBid, order.auctionID, order.total)
    else
        pending.starting = true
        ok, err = pcall(AH.StartCommoditiesPurchase, row.id, order.quantity)
        pending.starting = nil
    end
    if not ok and scan.pending == pending then
        attempt.apiError = tostring(err)
        finish("failed", "start_error", "Purchase could not start.")
    end
    update()
end

-- Commodity quotes have no item ID. Never confirm another UI's quote.
function S.OtherQuote(itemID, quantity)
    local p = scan.pending
    if not p then
        local retry = scan.recheck or (scan.match and scan.match.retry and scan.match)
        if retry then S.Changed(retry.row) end
        return
    end
    if p.starting then return end
    S.AttemptEvent(p.attempt, "OTHER_QUOTE", itemID, quantity)
    if p.attempt.stage == "confirm" then
        -- Another order can generate an unkeyed success before our receipt.
        p.requireReceipt = true
    elseif p.attempt.stage == "quote" then
        scan.pending = nil
        local message = "Another purchase replaced the quote."
        S.EndAttempt(p.attempt, "cancelled", "quote_replaced", message)
        update(message)
    end
end

function S.AuctionEvent(event, a, b)
    if event == "COMMODITY_SEARCH_RESULTS_UPDATED" or event == "COMMODITY_SEARCH_RESULTS_ADDED" then
        return results(a, true)
    elseif event == "ITEM_SEARCH_RESULTS_UPDATED" or event == "ITEM_SEARCH_RESULTS_ADDED" then
        return results(a, false)
    elseif event == "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED" and scan.query then
        local row = scan.query.row
        local interrupted = scan.recheck and scan.recheck.row == row
        searchResult(row, nil, nil, interrupted and "Recheck interrupted." or nil)
    end
    local p = scan.pending
    if not p then return end
    local order, attempt = p.order, p.attempt
    S.AttemptEvent(attempt, event, a, b)
    if event == "AUCTION_HOUSE_SHOW_ERROR" then
        local message = AuctionHouseUtil and AuctionHouseUtil.GetErrorText(a)
        finish("failed", "auction_error", message and message ~= "" and message or "Auction House purchase failed.")
    elseif attempt.stage == "bid" then
        if event == "AUCTION_HOUSE_PURCHASE_COMPLETED" and a == order.auctionID then finish("success") end
    elseif p.requireReceipt and event ~= "COMMODITY_PURCHASED" then
        return
    elseif attempt.stage == "quote" and event == "COMMODITY_PRICE_UNAVAILABLE" then
        finish("failed", "quote_unavailable", "Quote unavailable.")
    elseif event == "COMMODITY_PURCHASE_FAILED" then
        finish("failed", "purchase_failed", "Purchase failed.")
    elseif attempt.stage == "quote" and event == "COMMODITY_PRICE_UPDATED" then
        local changed = b ~= order.total
        attempt.quote = { unitPrice = a, total = b, money = GetMoney(), maxPrice = order.row.price,
            maxQty = order.row.limit, maxPurchaseQty = SniperDB.maxPurchaseQty, enabled = order.row.enabled }
        local problem, reason = S.ApplyQuote(order, a, b, attempt.quote.money)
        if problem then finish("failed", reason, problem); return end
        attempt.stage, p.deadline = "confirm", GetTime() + TIMEOUT
        local ok, err = pcall(AH.ConfirmCommoditiesPurchase, order.row.id, order.quantity)
        if not ok and scan.pending == p then
            attempt.apiError = tostring(err)
            finish("failed", "confirm_error", "Could not confirm purchase.")
        elseif changed and scan.pending == p then
            update() -- Show the new total only after sending the confirmation.
        end
    elseif attempt.stage == "confirm" and event == "COMMODITY_PURCHASED" then
        if a == order.row.id and b == order.quantity then finish("success")
        else p.requireReceipt = true end
    elseif attempt.stage == "confirm" and event == "COMMODITY_PURCHASE_SUCCEEDED" then
        finish("success")
    end
end
