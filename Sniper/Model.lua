local _, S = ...

local values = { g = 10000, s = 100, c = 1 }
local coins = { g = "Gold", s = "Silver", c = "Copper" }

-- Parse decimals as digits, not floating-point gold. Never round a limit up.
function S.Price(text)
    local input = text:lower():match("^%s*(.-)%s*$")
    if input == "" then return nil end
    local whole, fraction, unit = input:match("^(%d*)%.(%d+)%s*([gs])$")
    local amount = 0
    if whole then
        local digits = unit == "g" and 4 or 2
        if fraction:sub(digits + 1):find("[1-9]") then return nil, "Use whole copper or more." end
        amount = (tonumber(whole) or 0) * values[unit] + tonumber((fraction .. "0000"):sub(1, digits))
    else
        local previous = math.huge
        while input ~= "" do
            local n, suffix, rest = input:match("^(%d+)%s*([gsc])%s*(.*)$")
            if not n or values[suffix] >= previous then return nil, "Use 4g 50s 50c, 4.505g or 4.5s." end
            previous = values[suffix]
            amount = amount + tonumber(n) * previous
            input = rest
        end
    end
    if amount < 1 or amount > 99999999999 then return nil, "Enter a positive price below 10,000,000g." end
    return amount
end

function S.Quantity(text)
    local input = text:match("^%s*(.-)%s*$")
    if input == "" then return nil end
    if not input:match("^%d+$") or tonumber(input) > 2147483647 then
        return nil, "Enter a whole quantity, 0 to pause, or blank for unlimited."
    end
    return tonumber(input)
end

function S.Money(amount, icons)
    if not amount then return "" end
    local parts = {}
    for _, unit in ipairs({ "g", "s", "c" }) do
        local count = math.floor(amount / values[unit])
        amount = amount % values[unit]
        if count > 0 then
            local suffix = icons and ("|TInterface\\MoneyFrame\\UI-" .. coins[unit] .. "Icon:12:12:1:0|t") or unit
            parts[#parts + 1] = count .. suffix
        end
    end
    return table.concat(parts, " ")
end

function S.Average(total, count)
    if count > 0 then return math.floor(total / count + 0.5) end
end

function S.Eligible(row, allowUnpriced)
    return row.enabled and (not row.limit or row.limit > 0)
        and ((row.price and row.price > 0) or (row.price == nil and allowUnpriced))
end

-- One commodity order can span many prices. An individual auction buyout
-- targets exactly one auction ID, even if a result represents similar items.
-- Return the lowest available unit price separately, even above the buy limit.
function S.Order(row, key, commodity, retry, allowUnpriced)
    if not S.Eligible(row, allowUnpriced) then return end
    local ah, id, maxPrice = C_AuctionHouse, row.id, row.price
    local market
    local order = { row = row, key = key, available = 0, quantity = 0, total = 0, levels = {} }
    if not commodity then
        for i = 1, ah.GetNumItemSearchResults(key) do
            local r = ah.GetItemSearchResultInfo(key, i)
            if r and r.itemKey.itemID == id and r.auctionID and not r.containsOwnerItem and not r.containsAccountItem
                and r.buyoutAmount and r.buyoutAmount > 0 and (not market or r.buyoutAmount < market) then
                market = r.buyoutAmount
                if maxPrice and market <= maxPrice then
                    order.available = 1 -- A buyout targets one independent auction.
                    order.auctionID, order.quantity, order.total = r.auctionID, 1, market
                    order.levels[1] = { quantity = 1, unitPrice = market }
                end
            end
        end
    else
        local supply, prices = {}, {}
        for i = 1, ah.GetNumCommoditySearchResults(id) do
            local r = ah.GetCommoditySearchResultInfo(id, i)
            if r and r.itemID == id and not r.containsAccountItem and r.unitPrice > 0 then
                local available = r.quantity - (r.numOwnerItems or 0)
                if available > 0 then
                    if not market or r.unitPrice < market then market = r.unitPrice end
                    if maxPrice and r.unitPrice <= maxPrice then
                        if not supply[r.unitPrice] then prices[#prices + 1] = r.unitPrice end
                        supply[r.unitPrice] = (supply[r.unitPrice] or 0) + available
                        order.available = order.available + available
                    end
                end
            end
        end
        local limit = math.min(row.limit or math.huge, SniperDB.maxPurchaseQty or math.huge)
        if retry then
            -- Take all smaller eligible supply. If listings still show the
            -- rejected quantity, halve it rather than repeating that quote.
            local cap = retry.cap
            local reducedFrom = retry.reducedFrom
            if not cap and order.available >= retry.failed then
                cap, reducedFrom = math.floor(retry.failed / 2), retry.failed
            end
            limit = math.min(limit, cap or math.huge, order.available)
            order.retry = { cap = limit, reducedFrom = reducedFrom, attemptID = retry.attemptID }
        end
        table.sort(prices)
        for _, price in ipairs(prices) do
            local count = math.min(supply[price], limit - order.quantity)
            if count == 0 then break end
            order.levels[#order.levels + 1] = { quantity = count, unitPrice = price }
            order.total = order.total + price * count
            order.quantity = order.quantity + count
        end
    end
    if not maxPrice then return nil, market end
    -- The minimum filters supply before either purchase cap is applied.
    -- Keep rejected supply available to the purchase log, never to BUY.
    if order.quantity == 0 then return nil, market, nil, order end
    if order.available < (SniperDB.minQty or 0) then
        return nil, market, retry and "Supply below Min Purchase Qty." or nil, order
    end
    return order, market
end

-- A quote fixes the requested quantity. WoW returns the unit price and total,
-- not an itemized fill. Check both so rounding cannot hide an over-limit total.
function S.ApplyQuote(order, unitPrice, total, money)
    local row, qty = order.row, order.quantity
    if not S.Eligible(row) or qty <= 0 or (row.limit and qty > row.limit)
        or (SniperDB.maxPurchaseQty and qty > SniperDB.maxPurchaseQty) then
        return "Order no longer within limits.", "limits_changed"
    end
    if not unitPrice or unitPrice <= 0 or not total or total <= 0 then return "Quote unavailable.", "invalid_quote" end
    if unitPrice > row.price or total > row.price * qty then
        -- Round up when only the total reveals a fractional-copper overage.
        local price = math.max(unitPrice, math.ceil(total / qty))
        return "Slippage! New price " .. S.Money(price) .. " exceeds " .. S.Money(row.price), "slippage"
    end
    if total > money then return "Not enough money.", "insufficient_funds" end
    if total ~= order.total then
        -- Never attribute a changed total to the price tiers seen before the quote.
        order.total = total
        order.levels = qty == 1 and { { unitPrice = total, quantity = 1 } } or {}
    end
end

S.session = {}

function S.Record(order)
    local row = order.row
    local stats = S.session[row.id] or { bought = 0, spent = 0 }
    S.session[row.id] = stats
    stats.bought = stats.bought + order.quantity
    stats.spent = stats.spent + order.total
    if row.limit then row.limit = math.max(0, row.limit - order.quantity) end
    table.insert(SniperDB.history, {
        time = GetServerTime(), itemID = row.id, auctionID = order.auctionID,
        quantity = order.quantity, total = order.total, levels = order.levels,
    })
end
