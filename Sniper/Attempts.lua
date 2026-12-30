local _, S = ...

local function milliseconds(seconds)
    return math.floor(seconds * 1000 + 0.5)
end

function S.LoadAttempts()
    SniperDB.attempts = SniperDB.attempts or {}
    -- A queued lure can outlive several BUY attempts. Neither its position
    -- nor the last log entry tells us which operations lost their receipts.
    for _, attempt in ipairs(SniperDB.attempts) do
        attempt.kind = attempt.kind or "buy"
        if attempt.status == "pending" then
            local unposted = attempt.kind == "lure" and not attempt.submitted
            attempt.status, attempt.reason = unposted and "cancelled" or "unknown", "session_ended"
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

function S.BeginAttempt(kind, match)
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
    else
        attempt.maxQty, attempt.minQty = row.limit, SniperDB.minQty
        attempt.preview = S.OrderSnapshot(match)
        attempt.retryOf = match.retry and match.retry.attemptID
    end
    attempts[attempt.id] = attempt
    return attempt
end

function S.AttemptEvent(attempt, event, a, b)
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

function S.EndAttempt(attempt, status, reason, message)
    attempt.status, attempt.reason, attempt.message = status, reason, message
    attempt.elapsedMs = milliseconds(GetTime() - attempt.uptime)
end
