local _, S = ...

local function milliseconds(seconds)
    return math.floor(seconds * 1000 + 0.5)
end

-- Anchor the precise monotonic clock once. Server time only has whole seconds;
-- mixing the two clocks' fractional parts on every read could run backwards.
local clock = GetTimePreciseSec or GetTime
local epoch
function S.DebugTime()
    return milliseconds(epoch + clock())
end

local function entry(kind, itemID)
    if not SniperDB.logging then return end
    local log = SniperDB.debugLog
    if not log then
        log = { next = 1, entries = {} }
        SniperDB.debugLog = log
    end
    local record = { kind = kind, itemID = itemID, timeMs = S.DebugTime() }
    log.entries[log.next] = record
    log.next = log.next % 1000 + 1
    return record
end

local function captureSupply(record, row)
    record.supplyTrend, record.supplyDepth, record.supplySamples, record.supplySpan = S.SupplyTrend(row)
end

-- Preserve the click snapshot through settlement without saving debug data in attempt history.
local clicks = {}
local function attemptEntry(kind, attempt, row)
    local record = entry(kind, attempt.itemID)
    if not record then return end
    local click = clicks[attempt]
    if row then
        captureSupply(record, row)
        clicks[attempt] = record
    elseif click then
        record.supplyTrend, record.supplyDepth = click.supplyTrend, click.supplyDepth
        record.supplySamples, record.supplySpan = click.supplySamples, click.supplySpan
    end
    record.operation, record.attemptID, record.stage = attempt.kind, attempt.id, attempt.stage
    record.name, record.auto, record.money = attempt.name, attempt.auto, attempt.money
    record.maxPrice, record.retryOf = attempt.maxPrice, attempt.retryOf
    if attempt.kind == "lure" then
        record.price, record.priceSource, record.quantity = attempt.price, attempt.priceSource, attempt.quantity
        record.commodity, record.bag, record.slot = attempt.commodity, attempt.bag, attempt.slot
        record.duration, record.deposit, record.depositMoney = attempt.duration, attempt.deposit, attempt.depositMoney
        record.market, record.submitted, record.auctionID = attempt.market, attempt.submitted, attempt.auctionID
    end
    return record
end

local SETTLEMENT_GRACE, MONEY_SAMPLE_LIMIT = 2, 8
local settlement, settlementDeadline

local function activeSettlement()
    if settlement and (not SniperDB.logging or GetTime() >= settlementDeadline) then settlement = nil end
    return settlement
end

local function balance(record)
    local money = GetMoney()
    return { money = money, timeMs = S.DebugTime(), delta = money - (record.confirmBefore and record.confirmBefore.money or money) }
end

function S.BeginSettlement(attempt, quantity, receiptDeadline)
    local record = attemptEntry("settlement", attempt)
    if not record then return end
    record.quantity = quantity
    record.previewTotal, record.currentTotal, record.quoteTotal = attempt.preview.total, attempt.current.total, attempt.quote.total
    record.moneyUpdates = {}
    record.confirmBefore = balance(record)
    settlement, settlementDeadline = record, receiptDeadline + SETTLEMENT_GRACE
    return record
end

function S.SettlementDispatched(record, ok)
    if not record or record ~= activeSettlement() then return end
    record.confirmAfter, record.confirmCallOK = balance(record), ok
end

function S.TickSettlement()
    activeSettlement()
end

-- Event snapshots are balance observations, not charges. Even a keyed
-- commodity receipt identifies only an item and quantity, not a transaction ID.
function S.SettlementEvent(event, a, b)
    local record = activeSettlement()
    if not record then return end
    if event == "PLAYER_MONEY" then
        local updates = record.moneyUpdates
        if #updates < MONEY_SAMPLE_LIMIT then updates[#updates + 1] = balance(record)
        else record.moneyUpdatesDropped = (record.moneyUpdatesDropped or 0) + 1 end
    elseif event == "COMMODITY_PURCHASE_SUCCEEDED" then
        record.unkeyedSuccess = record.unkeyedSuccess or balance(record)
    elseif event == "COMMODITY_PURCHASED" and a == record.itemID and b == record.quantity then
        record.keyedReceipt = record.keyedReceipt or balance(record)
    elseif not record.competingEvent and (event == "OTHER_QUOTE" or event == "COMMODITY_PURCHASED"
        or event == "POST_CLICK" or event == "AUCTION_HOUSE_AUCTION_CREATED"
        or (event == "AUCTION_HOUSE_PURCHASE_COMPLETED" and type(a) == "number" and a > 0)) then
        record.competingEvent = { event = event, a = a, b = b, timeMs = S.DebugTime() }
    end
end

local function logResult(attempt, calls)
    local record = attemptEntry("result", attempt)
    if not record then return end
    record.status, record.reason, record.message = attempt.status, attempt.reason, attempt.message
    record.apiError, record.events, record.calls = attempt.apiError, attempt.events, calls
    record.elapsedMs, record.failureCache = attempt.elapsedMs, attempt.failureCache
    record.refreshed, record.current, record.market = attempt.refreshed, attempt.current, attempt.market
    record.quote = attempt.quote
    if attempt.quote and attempt.quote.total and attempt.current then
        record.quoteDelta = attempt.quote.total - attempt.current.total
        record.maxTotal = attempt.quote.maxPrice and attempt.quote.maxPrice * attempt.current.quantity
    end
end

function S.LoadAttempts()
    settlement = nil
    epoch = epoch or GetServerTime() - clock()
    SniperDB.attempts = SniperDB.attempts or {}
    -- Legacy queued lures could outlive several BUYs. Neither their position
    -- nor the last log entry tells us which operations lost their receipts.
    for _, attempt in ipairs(SniperDB.attempts) do
        attempt.kind = attempt.kind or "buy"
        if attempt.status == "pending" then
            local unposted = attempt.kind == "lure" and not attempt.submitted
            attempt.status, attempt.reason = unposted and "cancelled" or "unknown", "session_ended"
            logResult(attempt)
        end
    end
end

-- Never save a live watch, item key or pending transaction. Price levels are
-- immutable: ApplyQuote replaces the list rather than editing observed tiers.
function S.OrderSnapshot(order)
    if not order then return end
    local retry = order.retry
    return {
        itemID = order.row.id, auctionID = order.auctionID, available = order.available,
        aggression = order.aggression, stackSize = order.stackSize, buyPercent = order.buyPercent,
        quantity = order.quantity, total = order.total, levels = order.levels,
        ageMs = order.seenAt and milliseconds(GetTime() - order.seenAt),
        searchMs = order.searchStarted and milliseconds(order.seenAt - order.searchStarted),
        retryCap = retry and retry.cap,
        reducedFrom = retry and retry.reducedFrom,
    }
end

function S.OrderReason(order, price, rejected)
    if order then return "match" end
    if not rejected then return "ineligible" end
    if rejected.available > 0 then return "below_min_qty" end
    return price and "above_max_price" or "no_supply"
end

function S.DebugCheck(row, order, price, rejected, query, retry, reason, message)
    if not SniperDB.logging then return end
    local observed = order or rejected
    if not retry and (not observed or observed.available == 0) then return end
    local record = entry(retry and "recheck" or "check", row.id)
    captureSupply(record, row)
    record.name, record.auto, record.market = row.name, S.scan.auto, price
    record.maxPrice, record.maxQty, record.minQty = row.price, row.limit, SniperDB.minQty or 1
    record.order, record.message = S.OrderSnapshot(observed), message
    record.calls = query and query.calls
    record.events = query and query.events
    record.reason = reason or S.OrderReason(order, price, rejected)
    if retry then
        record.retryOf, record.failedQty = retry.attemptID, retry.failed
        if retry.dispatch and retry.dispatch.endTimeMs then record.dispatch = retry.dispatch end
        if order then
            record.reason = order.retry.reducedFrom and "retry_reduced" or "supply_decreased"
        end
    elseif observed.retry then
        record.retryOf = observed.retry.attemptID
    end
end

function S.BeginAttempt(kind, match)
    -- Do not carry a previous purchase's observation into a new BUY.
    if kind == "buy" then settlement = nil end
    local row, attempts = match.row, SniperDB.attempts
    local attempt = {
        id = #attempts + 1, time = GetServerTime(), uptime = GetTime(), kind = kind,
        status = "pending", stage = "click", itemID = row.id, name = row.name,
        maxPrice = row.price, money = GetMoney(), auto = S.scan.auto, events = {},
    }
    if kind == "lure" then
        attempt.quantity, attempt.price = 1, match.price
        attempt.priceSource = match.priceSource
        attempt.market = S.scan.prices[row.id]
        attemptEntry("plant", attempt, row)
    else
        attempt.maxQty, attempt.minQty = row.limit, SniperDB.minQty
        attempt.preview = S.OrderSnapshot(match)
        attempt.retryOf = match.retry and match.retry.attemptID
        local record = attemptEntry("buy", attempt, row)
        if record then
            record.preview, record.maxQty, record.minQty = attempt.preview, row.limit, SniperDB.minQty or 1
        end
    end
    attempts[attempt.id] = attempt
    return attempt
end

function S.AttemptEvent(attempt, event, a, b)
    if event == "POST_CLICK" then
        S.SettlementEvent(event)
        attemptEntry("post", attempt)
    end
    local events = attempt.events
    events[#events + 1] = {
        ms = milliseconds(GetTime() - attempt.uptime), stage = attempt.stage,
        event = event, a = a, b = b,
    }
end

-- A generic server rejection can coincide with changed listings. Read only
-- the local cache; stale or missing results must not affect transaction cleanup.
function S.FailureSnapshot(pending)
    local order = pending.order
    local ok, current, price, _, rejected = pcall(S.Order, order.row, order.key, not order.auctionID, order.retry)
    if ok then
        pending.attempt.failureCache = { market = price, order = S.OrderSnapshot(current or rejected) }
    end
end

function S.EndAttempt(attempt, status, reason, message, calls)
    attempt.status, attempt.reason, attempt.message = status, reason, message
    attempt.elapsedMs = milliseconds(GetTime() - attempt.uptime)
    local record = activeSettlement()
    if record and record.attemptID == attempt.id then
        record.status, record.reason, record.resultTimeMs = status, reason, S.DebugTime()
        settlementDeadline = math.min(settlementDeadline, GetTime() + SETTLEMENT_GRACE)
    end
    logResult(attempt, calls)
    clicks[attempt] = nil
end
