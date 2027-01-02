local _, S = ...
local AH = C_AuctionHouse
local scan = { offers = {}, prices = {}, auto = false }
S.scan = scan
local TIMEOUT = 12
local STALE_OFFER_AGE = 1
local REJECTION_COOLDOWN = 0.5
local DATABASE_ERROR_GRACE, RECOVERY_TIMEOUT = 0.5, 1.5

-- A search and a purchase can be in flight together. Keep each call with its
-- owner until a matching response arrives, not just until the API returns.
local function response(owner, event)
    local call = owner and owner.call
    if not call then return end
    call.durationMs, call.response = S.DebugTime() - call.timeMs, event
    -- An API exception returns through pcall before request can set this.
    call.dispatchMs = call.dispatchMs or call.durationMs
    owner.call = nil
end

local function request(owner, api, ...)
    if not SniperDB.logging then return AH[api](...) end
    local call = { api = api, timeMs = S.DebugTime() }
    owner.calls = owner.calls or {}
    owner.calls[#owner.calls + 1] = call
    owner.call = call
    local result = AH[api](...)
    call.dispatchMs = S.DebugTime() - call.timeMs
    if api == "CancelCommoditiesPurchase" then response(owner, "returned") end
    return result
end

S.AuctionRequest, S.AuctionResponse = request, response

local THROTTLE_EVENT_SAMPLE_LIMIT = 8
local recheckDispatch

function S.RecheckThrottleReadyEvent(event)
    local dispatch = recheckDispatch
    if not dispatch or not SniperDB.logging then return end
    dispatch.throttleReadyEventCount = dispatch.throttleReadyEventCount + 1
    local events = dispatch.throttleReadyEvents
    if #events < THROTTLE_EVENT_SAMPLE_LIMIT then
        events[#events + 1] = { event = event, timeMs = S.DebugTime() }
    end
end

local function endRecheckDispatch(dispatch)
    if not dispatch or dispatch ~= recheckDispatch then return end
    recheckDispatch = nil
    if not SniperDB.logging then return end
    local now = S.DebugTime()
    dispatch.endTimeMs = now
    dispatch.addonWaitMs = (dispatch.firstCheckTimeMs or now) - dispatch.triggerTimeMs
    -- Polling estimates the unavailable interval; native events are unkeyed and
    -- can describe another request, or arrive before our next readiness check.
    dispatch.ahUnavailableMs = dispatch.firstCheckReady == false
        and (dispatch.readyTimeMs or now) - dispatch.firstCheckTimeMs or 0
end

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

local function canScan(row)
    if scan.auto and row.price == nil then return S.Watched(row) end
    return S.Eligible(row)
end

local function pass()
    local rows = {}
    for _, row in ipairs(SniperDB.items) do
        if canScan(row) then rows[#rows + 1] = row end
    end
    scan.commodityRefresh = nil
    scan.pass = #rows > 0 and rows or nil
    scan.index = 1
    scan.due = GetTime() + S.CheckDelay()
end

-- Only the first search of a recheck bypasses the scan interval. Preserve an
-- active query's page schedule; advance calls us again when that row finishes.
local function resumeScan(message)
    if not scan.recheck then
        scan.due = GetTime() + S.CheckDelay()
    elseif not scan.query then
        scan.due = math.max(GetTime(), scan.recheck.notBefore)
    end
    update(message)
    -- Use the normal throttle and timeout checks, even on the failure event itself.
    if scan.recheck and not scan.query then S.Tick() end
end

local function advance(message, dispatchedAt)
    local previousDue = scan.due
    scan.query = nil
    -- A row can be disabled or removed after the pass was built.
    repeat
        scan.index = scan.index + 1
    until not scan.pass[scan.index] or canScan(scan.pass[scan.index])
    if not scan.pass[scan.index] then
        scan.pass = nil
        if scan.auto then pass() end
    end
    scan.commodityRefresh = nil
    local displayed = scan.offers[1]
    if dispatchedAt and scan.auto and scan.pass and not scan.pending and not scan.recheck and displayed
        and displayed.row == scan.pass[scan.index] and displayed.seenAt and not displayed.auctionID
        and not displayed.retry then
        -- Overlap response time without cutting into the offer's first second,
        -- the request spacing, or a purchase cooldown set while awaiting results.
        local due = math.max(previousDue, dispatchedAt + S.CheckDelay(), displayed.seenAt + STALE_OFFER_AGE)
        scan.commodityRefresh = { order = displayed, due = due }
    end
    resumeScan(message)
end

local function searchResult(row, order, price, problem, rejected, reason)
    if order then
        order.seenAt = GetTime()
        order.searchStarted = scan.query.started
    end
    scan.prices[row.id] = price
    S.RecipeScanResult(row.id)
    local retry = scan.recheck and scan.recheck.row == row and scan.recheck
    if retry then endRecheckDispatch(retry.dispatch) end
    response(scan.query, reason)
    S.DebugCheck(row, order, price, rejected, scan.query, retry, reason, problem)
    if retry then
        local attempt = SniperDB.attempts[retry.attemptID]
        scan.recheck = nil
        if order then table.insert(scan.offers, 1, order)
        else problem = problem or "No qualifying supply left." end
        attempt.recheck = { market = price, order = S.OrderSnapshot(order or rejected), message = problem }
        advance(problem)
    else
        offer(row, order)
        if problem then S.Notify(problem) end
        advance(nil, not reason and scan.query and scan.query.dispatchedAt)
    end
end

function S.ActiveRow()
    if not scan.pending and not scan.post and scan.pass then return scan.pass[scan.index] end
end

-- Rebuild cached offers from the cheapest tiers when sizing changes. Leave
-- submitted orders alone: their quantities are fixed by the server quote.
function S.RefreshQuantities()
    for i = #scan.offers, 1, -1 do
        local old = scan.offers[i]
        if old.auctionID then
            if old.quantity < (SniperDB.minQty or 1) then table.remove(scan.offers, i) end
        else
            local resized, price, _, rejected = S.Order(old.row, old.key, true, old.retry)
            S.DebugCheck(old.row, resized, price, rejected, nil, nil, resized and "settings_changed")
            if resized then
                resized.seenAt, resized.searchStarted = old.seenAt, old.searchStarted
                scan.offers[i] = resized
            else
                table.remove(scan.offers, i)
            end
        end
    end
    update()
end

function S.SetMinimum(value)
    if scan.pending or scan.post or SniperDB.minQty == value then return end
    SniperDB.minQty = value
    S.RefreshQuantities()
end

local function cancelRecheck(reason)
    local retry = scan.recheck
    local query = scan.query and scan.query.row == retry.row and scan.query or nil
    endRecheckDispatch(retry.dispatch)
    response(query, reason)
    S.DebugCheck(retry.row, nil, nil, nil, query, retry, reason)
end

function S.Changed(row, reason)
    if scan.queuedLure and scan.queuedLure.row == row then scan.queuedLure = nil end
    local rechecking = scan.recheck and scan.recheck.row == row
    if rechecking then
        cancelRecheck(reason or "watch_changed")
        scan.recheck, scan.matchError = nil, nil
        -- A recheck queued behind another query is always the next slot.
        if scan.pass[scan.index] ~= row then table.remove(scan.pass, scan.index + 1) end
    end
    local eligible = canScan(row)
    if not eligible then scan.prices[row.id] = nil end
    offer(row, nil)
    if scan.pass and scan.pass[scan.index] == row and (rechecking or scan.query or not eligible) then
        advance()
    else
        update()
    end
end

function S.Stop()
    scan.queuedLure = nil
    local reason = S.auctionOpen and "stopped" or "auction_closed"
    if scan.recheck then cancelRecheck(reason) end
    scan.auto, scan.pass, scan.query, scan.offers = false, nil, nil, {}
    scan.recheck, scan.matchError = nil, nil
    -- A submitted transaction can complete after the window is closed.
    if scan.pending and scan.pending.attempt.stage == "quote" then
        local pending = scan.pending
        scan.pending = nil
        response(pending, reason)
        request(pending, "CancelCommoditiesPurchase")
        S.EndAttempt(pending.attempt, "cancelled", reason, nil, pending.calls)
    elseif scan.pending and scan.pending.attempt.stage == "confirm" then
        scan.pending.recheckCancelled = true
    end
    update()
end

-- Keep samples out of saved watch rows. Changing a buy limit doesn't change depth.
local histories = setmetatable({}, { __mode = "k" })
local function recentSupply(row)
    local history = histories[row]
    if not history then return end
    local cutoff = GetTime() - S.SupplyWindow()
    while history.first and history.first.time < cutoff do
        history.first, history.trend = history.first.next, nil
        history.samples = history.samples - 1
    end
    if history.first then return history end
    histories[row] = nil
end

-- A sale can clear several cheapest levels and part of the new lowest one.
-- Missing units above that price may just be cancellations. Compare by price,
-- not rank: deeper listings moving into the top ten aren't necessarily new.
local function supplyChange(previous, current)
    if not current[1] then return -previous.total end
    local change, i = 0, 1
    for rank, level in ipairs(current) do
        while previous[i] and previous[i].price < level.price do
            if rank == 1 then change = change - previous[i].units end
            i = i + 1
        end
        if previous.truncated and level.price > previous.tenth then break end
        local old = previous[i]
        local delta = level.units
        if old and old.price == level.price then
            delta = delta - old.units
            i = i + 1
        end
        if rank == 1 or delta > 0 then change = change + delta end
    end
    return change
end

local function recordSupply(row, depth)
    local sample = { time = GetTime(), count = depth.total }
    local history = recentSupply(row)
    if history then
        sample.change = supplyChange(history.depth, depth)
        history.depth = depth
        history.last.next, history.last, history.trend = sample, sample, nil
        history.samples = history.samples + 1
    else
        histories[row] = { first = sample, last = sample, samples = 1, depth = depth }
    end
end

local function regression(history)
    local first = history.first
    local span = history.last.time - first.time
    if history.samples < 10 or span <= 0 then return end
    -- Fit against elapsed seconds so irregular scan intervals retain their timing.
    local n, x, y, xx, xy = 0, 0, 0, 0, 0
    -- Rebase on actual depth at the window start; never carry adjustments
    -- from expired comparisons into the new window.
    local sample, supply = first, first.count
    while sample do
        local t = sample.time - first.time
        if sample ~= first then supply = math.max(0, supply + sample.change) end
        n, x, y = n + 1, x + t, y + supply
        xx, xy = xx + t * t, xy + t * supply
        sample = sample.next
    end
    if y == 0 then return 0 end
    local slope = (n * xy - x * y) / (n * xx - x * x)
    local start = (y - slope * x) / n
    -- A nonpositive fitted baseline has no meaningful percentage change.
    if start <= 0 then return end
    local finish = math.max(0, start + slope * span)
    return (finish - start) * 100 / start
end

function S.SupplyTrend(row)
    local history = recentSupply(row)
    if not history then return nil, nil, 0, 0 end
    if not history.trend then history.trend = regression(history) end
    return history.trend, history.last.count, history.samples, history.last.time - history.first.time
end

function S.Start(auto)
    if not S.auctionOpen or scan.pending or scan.post then return end
    S.Stop()
    scan.auto = auto
    pass()
    if not scan.pass then
        scan.auto = false
        S.Notify(auto and "Check a watch with Max Qty above zero or blank."
            or "Manual Scan needs a checked watch with a Max Price and remaining quantity.")
        return
    end
    update()
end

-- Reserve the next free search slot, without interrupting another row's
-- in-flight query or pagination. A completed manual pass gets just one row.
local function recheck(order, attemptID, dispatch, cooldown)
    if not scan.pass then scan.pass, scan.index = {}, 1 end
    local slot = scan.index + (scan.query and 1 or 0)
    for i = slot, #scan.pass do
        if scan.pass[i] == order.row then table.remove(scan.pass, i); break end
    end
    table.insert(scan.pass, slot, order.row)
    -- The AH can report ready before a rejected confirmation has settled.
    -- Overlap this delay with any other query rather than delaying its pages.
    scan.recheck = { row = order.row, failed = order.quantity, attemptID = attemptID,
        dispatch = dispatch, notBefore = GetTime() + cooldown }
    if dispatch then
        dispatch.queuedTimeMs, dispatch.cooldownMs = S.DebugTime(), cooldown * 1000
    end
end

local function finish(status, reason, message)
    local pending = scan.pending
    scan.pending = nil
    local attempt, order = pending.attempt, pending.order
    local success = status == "success"
    local retry = reason == "slippage" or (reason == "purchase_failed" and attempt.stage == "confirm")
    local dispatch
    if retry and SniperDB.logging then
        dispatch = { trigger = reason, triggerTimeMs = S.DebugTime(), deferredFrames = 0,
            throttleReadyEventCount = 0, throttleReadyEvents = {}, throttleReadyEventSupport = S.throttleReadyEventSupport }
        recheckDispatch = dispatch -- Include native notifications during CancelCommoditiesPurchase.
    end
    response(pending, reason or status)
    if not success and S.auctionOpen then S.FailureSnapshot(pending) end
    if attempt.stage == "quote" then request(pending, "CancelCommoditiesPurchase") end
    S.EndAttempt(attempt, status, reason, message, pending.calls)
    if success then S.Record(order) end
    if retry and S.auctionOpen and not pending.recheckCancelled and S.Eligible(order.row)
        and order.quantity > (SniperDB.minQty or 1) then
        recheck(order, attempt.id, dispatch, reason == "purchase_failed" and REJECTION_COOLDOWN or 0)
    elseif dispatch then
        recheckDispatch = nil
    end
    if success and scan.pass and not canScan(scan.pass[scan.index]) then
        advance()
    else
        resumeScan(message)
    end
end

-- Only a page sorted by the relevant price can rule out cheaper later pages.
-- Only a correctly sorted partial page can prove the tenth level is complete.
local function lastSortedPrice(q, commodity)
    if commodity then
        if q.buyoutSort then return end
        local id = q.row.id
        local n = AH.GetNumCommoditySearchResults(id)
        local last = n > 0 and AH.GetCommoditySearchResultInfo(id, n)
        return last and last.itemID == id and last.unitPrice
    end
    if not q.buyoutSort then return end
    for i = AH.GetNumItemSearchResults(q.key), 1, -1 do
        local last = AH.GetItemSearchResultInfo(q.key, i)
        if last and last.buyoutAmount and last.buyoutAmount > 0 then return last.buyoutAmount end
    end
end

local function results(key, commodity, event)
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
    q.recoverAt = nil -- A matching result wins, even while waiting to retry.
    response(q, event or "cached")
    local full
    if commodity then full = AH.HasFullCommoditySearchResults(id)
    else full = AH.HasFullItemSearchResults(key) end
    local last = not full and lastSortedPrice(q, commodity)
    if full or (last and last > (q.row.price or 0)) then
        local depth = { total = 0, truncated = not full }
        local order, price, problem, rejected
        if q.row.price then
            order, price, problem, rejected = S.Order(q.row, q.key, commodity, retry, depth)
        else
            price = S.MarketPrice(id, q.key, commodity, depth)
        end
        -- More listings at the tenth price may be on the next page.
        if full or (depth.tenth and last > depth.tenth) then
            recordSupply(q.row, depth)
            return searchResult(q.row, order, price, problem, rejected)
        end
    end
    q.waiting = false
    scan.due = GetTime() + S.CheckDelay()
end

local function sendSearch(q, now)
    local sort = Enum.AuctionHouseSortOrder
    local sorts = { { sortOrder = q.buyoutSort and sort.Buyout or sort.Price, reverseSort = false } }
    q.waiting, q.started, q.dispatchedAt = true, now, now
    q.deadline = now + (q.retried and RECOVERY_TIMEOUT or TIMEOUT)
    -- Sell searches are by item ID (all levels/suffixes), not one variant.
    request(q, q.buyoutSort and "SendSellSearchQuery" or "SendSearchQuery", q.key, sorts, true)
end

local function tick()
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
    -- Finish all pages of the current query, then reserve the next slot for a fresh click.
    if scan.queuedLure and not q then return end
    if q and q.recoverAt then
        if now >= q.deadline or (q.retried and now >= q.recoverAt) then
            return searchResult(q.row, nil, nil, "Auction House database error during recheck.", nil, "database_error")
        end
        if now >= q.recoverAt and AH.IsThrottledMessageSystemReady() then
            -- Restart from page one once. Keep the original query's trace and retry cap.
            response(q, "database_error_retry")
            q.recoverAt, q.retried, q.commodity = nil, true, nil
            sendSearch(q, now)
        end
        return
    end
    if q and q.waiting and now >= q.deadline then
        searchResult(q.row, nil, nil, "Search timed out for " .. q.row.name .. ".", nil, "search_timeout")
        return
    end
    local refresh, retry = scan.commodityRefresh, scan.recheck
    local waitingRecheck = retry and (not q or q.row ~= retry.row)
    local due = not waitingRecheck and refresh and refresh.order == scan.match and refresh.due or scan.due
    if not due or now < due or (q and q.waiting) then return end
    if not scan.pass then
        if scan.auto then
            pass()
            if scan.pass then update() end
        end
        return
    end
    local row = scan.pass[scan.index]
    if not canScan(row) then advance(); return end
    local dispatch = waitingRecheck and not q and recheckDispatch
    local ready = AH.IsThrottledMessageSystemReady()
    if dispatch then
        local checkedAt = S.DebugTime()
        if not dispatch.firstCheckTimeMs then
            dispatch.firstCheckTimeMs, dispatch.firstCheckReady = checkedAt, not not ready
        end
        if ready then dispatch.readyTimeMs = checkedAt end
    end
    if not ready then
        if now - scan.due >= TIMEOUT then
            searchResult(row, nil, nil, "Auction House busy. Skipped " .. row.name .. ".", nil, "throttle_timeout")
        end
        return
    end
    if not q then
        local key = AH.MakeItemKey(row.id)
        local info = AH.GetItemKeyInfo(key)
        scan.commodityRefresh = nil
        scan.query = { row = row, key = key, buyoutSort = info and not info.isCommodity }
        if waitingRecheck then endRecheckDispatch(retry.dispatch) end
        sendSearch(scan.query, now)
    else
        q.waiting, q.deadline, q.dispatchedAt = true, now + TIMEOUT, now
        if q.commodity then
            if request(q, "RequestMoreCommoditySearchResults", row.id) then results(row.id, true) end
        else
            if request(q, "RequestMoreItemSearchResults", q.key) then results(q.key, false) end
        end
    end
end

function S.Tick(onFrame)
    if recheckDispatch and not SniperDB.logging then recheckDispatch = nil end
    local dispatch = onFrame and recheckDispatch
    tick()
    -- Only count frames that leave the first send deferred, not event-side ticks.
    if dispatch and dispatch == recheckDispatch then dispatch.deferredFrames = dispatch.deferredFrames + 1 end
end

-- Called only by the BUY button or its binding. Never initiate a bid or
-- request a quote in a timer or in response to a search result.
function S.Buy(pressed)
    local match = scan.match
    if not (pressed or match) or scan.pending or scan.post or not S.panel:IsVisible() then return end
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
        local reason = order and "auction_changed" or S.OrderReason(nil, price, rejected)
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
        ok, err = pcall(request, pending, "PlaceBid", order.auctionID, order.total)
    else
        pending.starting = true
        ok, err = pcall(request, pending, "StartCommoditiesPurchase", row.id, order.quantity)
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
        if retry then S.Changed(retry.row, "quote_replaced") end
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
        response(p, "OTHER_QUOTE")
        S.EndAttempt(p.attempt, "cancelled", "quote_replaced", message, p.calls)
        update(message)
    end
end

function S.AuctionEvent(event, a, b)
    if event == "COMMODITY_SEARCH_RESULTS_UPDATED" or event == "COMMODITY_SEARCH_RESULTS_ADDED" then
        return results(a, true, event)
    elseif event == "ITEM_SEARCH_RESULTS_UPDATED" or event == "ITEM_SEARCH_RESULTS_ADDED" then
        return results(a, false, event)
    elseif event == "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED" and scan.query then
        local row = scan.query.row
        local interrupted = scan.recheck and scan.recheck.row == row
        response(scan.query, event)
        searchResult(row, nil, nil, interrupted and "Recheck interrupted." or nil, nil, "message_dropped")
    end
    -- Errors have no search ID. Keep accepting matching results during the
    -- grace period, and never let duplicate errors extend the wait.
    local q = scan.query
    if q and q.waiting and (event == "AUCTION_HOUSE_SHOW_ERROR" or event == "UI_ERROR_MESSAGE") then
        local auctionError = event == "AUCTION_HOUSE_SHOW_ERROR"
        local databaseError = auctionError and a == Enum.AuctionHouseError.DatabaseError
        if databaseError and scan.recheck and scan.recheck.row == q.row and not q.recoverAt then
            local now = GetTime()
            q.recoverAt = now + DATABASE_ERROR_GRACE
            q.deadline = math.min(q.deadline, now + RECOVERY_TIMEOUT)
        end
        if SniperDB.logging then
            local message = auctionError and AuctionHouseUtil and AuctionHouseUtil.GetErrorText(a)
            if databaseError and (not message or message == "") then message = "DatabaseError" end
            q.events = q.events or {}
            q.events[#q.events + 1] = { timeMs = S.DebugTime(), event = event, a = a, b = b,
                message = message or nil }
        end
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
        response(p, event)
        local changed = b ~= order.total
        attempt.quote = { unitPrice = a, total = b, money = GetMoney(), maxPrice = order.row.price,
            maxQty = order.row.limit, enabled = order.row.enabled }
        local problem, reason = S.ApplyQuote(order, a, b, attempt.quote.money)
        if problem then finish("failed", reason, problem); return end
        attempt.stage, p.deadline = "confirm", GetTime() + TIMEOUT
        local settlement = S.BeginSettlement(attempt, order.quantity, p.deadline)
        local ok, err = pcall(request, p, "ConfirmCommoditiesPurchase", order.row.id, order.quantity)
        S.SettlementDispatched(settlement, ok)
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
