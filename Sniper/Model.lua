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

function S.Watched(row)
    return row.enabled and (row.limit == nil or row.limit > 0)
end

-- Orders, quotes and lures always require a positive ceiling, even in Auto Scan.
function S.Eligible(row)
    return S.Watched(row) and (row.price or 0) > 0
end

-- Keep the ten cheapest distinct prices, even if results arrive out of order.
-- The scanner passes a depth accumulator; purchase-time checks don't need one.
local DEPTH = 10
local function addLevel(depth, price, units)
    if depth.tenth and price > depth.tenth then depth.truncated = true; return end
    local i = #depth
    while i > 0 and depth[i].price > price do i = i - 1 end
    if i > 0 and depth[i].price == price then
        depth[i].units = depth[i].units + units
    else
        table.insert(depth, i + 1, { price = price, units = units })
        if #depth > DEPTH then
            depth.total = depth.total - table.remove(depth).units
            depth.truncated = true
        end
        if #depth == DEPTH then depth.tenth = depth[DEPTH].price end
    end
    depth.total = depth.total + units
end

local function bestBuyout(id, key, depth)
    local price, auction
    for i = 1, C_AuctionHouse.GetNumItemSearchResults(key) do
        local item = C_AuctionHouse.GetItemSearchResultInfo(key, i)
        if item and item.auctionID and item.itemKey.itemID == id and not item.containsOwnerItem
            and not item.containsAccountItem and (item.buyoutAmount or 0) > 0 then
            if depth then addLevel(depth, item.buyoutAmount, 1) end
            if not price or item.buyoutAmount < price then
                price, auction = item.buyoutAmount, item.auctionID
            end
        end
    end
    return price, auction
end

local function commodityMarket(id, ceiling, depth)
    local market, supply, prices, count = nil, ceiling and {}, ceiling and {}, 0
    for i = 1, C_AuctionHouse.GetNumCommoditySearchResults(id) do
        local item = C_AuctionHouse.GetCommoditySearchResultInfo(id, i)
        if item and item.itemID == id and not item.containsAccountItem and item.unitPrice > 0 then
            local units = item.quantity - (item.numOwnerItems or 0)
            if units > 0 then
                local price = item.unitPrice
                if not market or price < market then market = price end
                if depth then addLevel(depth, price, units) end
                if ceiling and price <= ceiling then
                    if not supply[price] then prices[#prices + 1] = price end
                    supply[price] = (supply[price] or 0) + units
                    count = count + units
                end
            end
        end
    end
    return market, supply, prices, count
end

function S.MarketPrice(id, key, commodity, depth)
    if commodity then return (commodityMarket(id, nil, depth)) end
    return (bestBuyout(id, key, depth))
end

local function commodityLimit(order)
    local mode, percent, threshold = S.QuantityRule()
    local supply = order.available
    local maximum = math.min(supply, order.row.limit or supply)
    order.aggression = mode
    if mode == "Maximum" or maximum == 0 then return maximum end

    local id = order.row.id
    local size = C_Item.GetItemMaxStackSizeByID and C_Item.GetItemMaxStackSizeByID(id)
    if not size or size <= 0 then size = select(8, C_Item.GetItemInfo(id)) end -- itemStackCount
    if not size or size <= 0 then return maximum end
    order.stackSize = size
    -- Test all matching supply, then scale only what the watch can still buy.
    if supply / size <= threshold then return maximum end
    order.buyPercent = percent
    local target = math.ceil(maximum * percent / 100)
    return math.min(maximum, math.max(target, SniperDB.minQty or 1))
end

-- One commodity order can span many prices. An individual auction buyout
-- targets exactly one auction ID, even if a result represents similar items.
-- Return the lowest available unit price separately, even above the buy limit.
function S.Order(row, key, commodity, retry, depth)
    if not S.Eligible(row) then return end
    local id, market = row.id
    local order = { row = row, key = key, available = 0, quantity = 0, total = 0, levels = {} }
    if not commodity then
        local auction
        market, auction = bestBuyout(id, key, depth)
        if market and market <= row.price then
            order.available, order.quantity = 1, 1
            order.auctionID, order.total = auction, market
            order.levels[1] = { quantity = 1, unitPrice = market }
        end
    else
        local supply, prices
        market, supply, prices, order.available = commodityMarket(id, row.price, depth)
        local limit = commodityLimit(order)
        if retry then
            -- Keep the retry cap separate from the percentage: never scale a retry twice.
            local cap = retry.cap
            local reducedFrom = retry.reducedFrom
            if not cap and order.available >= retry.failed then
                -- A changed minimum must never make a retry as large as the failed order.
                cap = math.min(retry.failed - 1, math.max(SniperDB.minQty or 1, math.floor(retry.failed / 2)))
                reducedFrom = retry.failed
            end
            limit = math.min(limit, cap or math.huge)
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
    -- Never exceed a watch/retry cap to make the minimum. Keep rejected
    -- quantities available to diagnostics, but don't offer them to BUY.
    if order.quantity == 0 then return nil, market, nil, order end
    if order.quantity < (SniperDB.minQty or 1) then
        return nil, market, retry and "Supply below Min Qty." or nil, order
    end
    return order, market
end

-- A quote fixes the requested quantity. WoW returns the unit price and total,
-- not an itemized fill. Check both so rounding cannot hide an over-limit total.
function S.ApplyQuote(order, unitPrice, total, money)
    local row, qty = order.row, order.quantity
    if not S.Eligible(row) or qty < (SniperDB.minQty or 1) or (row.limit and qty > row.limit) then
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
