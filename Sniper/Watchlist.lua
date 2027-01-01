local _, S = ...
local VISIBLE, HEIGHT = 5, 27
S.LIST_WIDTH, S.LIST_HEIGHT = 472, 59 + HEIGHT * VISIBLE
local PADDING, SCROLL_SPACE = 6, 16
local MARKET_X, MARKET_WIDTH, BOUGHT_X = 299, 64, 369
local TABLE_WIDTH = S.LIST_WIDTH - 2 * PADDING
local list, input, addButton, remove, scrollbar, empty, hint, boughtHeader, lurePrice
local cells, offset, selected, loading = {}, 0

local function inputBox(parent, x, y, width)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetSize(width, 22)
    box:SetPoint("TOPLEFT", x, y)
    box:SetAutoFocus(false)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEscapePressed", function(self)
        self:SetText(self.saved or "")
        self:ClearFocus()
    end)
    return box
end

local function setValue(box, text)
    if not box:HasFocus() then
        box.saved = text
        box:SetText(text)
        box:SetCursorPosition(0)
    end
end

local trendColors = {
    [-3] = { 1, 0.18, 0.18 }, [-2] = { 0.94, 0.42, 0.42 }, [-1] = { 0.82, 0.59, 0.59 },
    [0] = { 0.68, 0.68, 0.68 },
    [1] = { 0.59, 0.82, 0.59 }, [2] = { 0.42, 0.94, 0.42 }, [3] = { 0.18, 1, 0.18 },
}

local function drawTrend(cell)
    local paused = cell.row.limit == 0
    local rate = not paused and S.SupplyTrend(cell.row)
    local band, text = 0, paused and "Paused" or ""
    if rate then
        local magnitude = math.abs(rate)
        local strength = magnitude <= 2 and 0 or magnitude >= 15 and 3 or magnitude >= 5 and 2 or 1
        band = rate < 0 and -strength or strength
        text = magnitude < 0.5 and "0%" or string.format("%+.0f%%", rate)
    end
    local color = trendColors[band]
    cell.trend:SetTextColor(color[1], color[2], color[3])
    cell.trend:SetText(text)
end

function S.DrawRows()
    local rows, busy = SniperDB.items, S.scan.pending ~= nil or S.scan.post ~= nil
    -- The pass advances before the delay; the query only exists after it.
    local active = S.ActiveRow()
    local maximum = math.max(0, #rows - VISIBLE)
    offset = math.min(offset, maximum)
    scrollbar:SetMinMaxValues(0, math.max(1, maximum))
    scrollbar:SetValue(offset)
    scrollbar:SetShown(maximum > 0)
    local width = TABLE_WIDTH - (maximum > 0 and SCROLL_SPACE or 0)
    if list.rowWidth ~= width then
        list.rowWidth = width
        boughtHeader:SetWidth(width - BOUGHT_X)
        for _, cell in ipairs(cells) do
            cell:SetWidth(width)
            cell.bought:SetWidth(width - BOUGHT_X)
        end
    end
    empty:SetShown(#rows == 0)
    lurePrice:SetEnabled(not busy)
    setValue(lurePrice, S.Money(SniperDB.lurePrice))
    input:SetEnabled(not busy)
    addButton:SetEnabled(not busy)
    remove:SetEnabled(selected ~= nil and not busy)
    list.selection:Hide()
    for i, cell in ipairs(cells) do
        local row = rows[offset + i]
        cell.row = row
        cell:SetShown(row ~= nil)
        cell.scanning:SetShown(row ~= nil and row == active)
        if row then
            if row == selected then
                list.selection:SetPoint("TOPLEFT", cell, "TOPLEFT")
                list.selection:SetSize(width, HEIGHT)
                list.selection:Show()
            end
            local stats = S.session[row.id]
            cell.check:SetChecked(row.enabled)
            cell.check:SetEnabled(not busy)
            cell.icon:SetTexture(row.icon)
            cell.name:SetText(row.name)
            cell.market:SetText(S.Money(S.scan.prices[row.id]))
            cell.price:SetEnabled(not busy)
            cell.limit:SetEnabled(not busy)
            setValue(cell.price, S.Money(row.price))
            setValue(cell.limit, row.limit and tostring(row.limit) or "")
            cell.supply:SetEnabled(not busy)
            drawTrend(cell)
            local price = stats and S.Average(stats.spent, stats.bought)
            cell.bought:SetText(price and (stats.bought .. " @ " .. S.Money(price)) or "0")
        end
    end
end

local function clearFocus()
    input:ClearFocus()
    lurePrice:ClearFocus()
    for _, cell in ipairs(cells) do
        cell.price:ClearFocus()
        cell.limit:ClearFocus()
    end
end
S.ClearFocus = clearFocus

-- Only commit complete recipes. An outstanding Add lookup belongs to the old list.
function S.ReplaceWatches(rows)
    if #rows == 0 or S.scan.pending or S.scan.post then return end
    if not S.panel or not S.panel:IsVisible() then S.Show() end
    if not S.panel or not S.panel:IsVisible() then return end
    clearFocus()
    selected, loading, offset = nil, nil, 0
    input:SetText("")
    SniperDB.items = rows
    S.scan.prices = {}
    S.Stop()
    S.panel:Raise()
end

local function scroll(value)
    value = math.max(0, math.min(value, #SniperDB.items - VISIBLE))
    if value == offset then return end
    clearFocus()
    offset = value
    S.DrawRows()
end

local function focus(index, field)
    if not SniperDB.items[index] or S.scan.pending or S.scan.post then return end
    if index <= offset then scroll(index - 1)
    elseif index > offset + VISIBLE then scroll(index - VISIBLE) end
    local box = cells[index - offset][field]
    box:Show()
    box:SetFocus()
end

function S.CreateLurePrice(parent, x, y, width, height)
    local tip = "Optional listing price when planting a lure (e.g. 4g 50s). Leave blank to use the currently scanned item's Max Price. Never changes your buy limit."
    local label = S.Label(parent, "Lure Price", x, y - math.floor((height - 17) / 2), 68, "CENTER")
    S.LabelTooltip(parent, label, "Lure Price", tip)
    lurePrice = inputBox(parent, x + 78, y - math.floor((height - 22) / 2), width - 78)
    lurePrice:SetTextInsets(0, 6, 0, 0)
    lurePrice:SetJustifyH("RIGHT")
    lurePrice:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    lurePrice:SetScript("OnEditFocusLost", function(self)
        self:HighlightText(0, 0)
        local value, err = S.Price(self:GetText())
        if err then S.Notify(err) else S.SetLurePrice(value) end
        S.DrawRows()
    end)
    S.Tooltip(lurePrice, "Lure Price", tip)
end

local function edit(cell, index, key, x, width, parse, title, tip)
    local box = inputBox(cell, x, -2, width)
    box:SetJustifyH("RIGHT")
    -- InputBoxTemplate extends the left cap by 5, but the right cap is flush.
    box:SetTextInsets(0, 6, 0, 0)
    box:SetScript("OnEditFocusGained", function(self)
        selected = cell.row
        self:HighlightText()
        S.DrawRows()
    end)
    box:SetScript("OnEditFocusLost", function(self)
        if key == "limit" then self:Hide(); cell.supply:Show() end
        self:HighlightText(0, 0)
        local value, err = parse(self:GetText())
        local row = cell.row
        if err then S.Notify(err) end
        if not err and row and not S.scan.pending and not S.scan.post and value ~= row[key] then
            row[key] = value
            S.Changed(row)
        else
            setValue(self, self.saved or "")
        end
    end)
    box:SetScript("OnTabPressed", function(self)
        self:ClearFocus()
        local back = IsShiftKeyDown()
        local nextRow = offset + index
        if key == "limit" and not back then nextRow = nextRow + 1 end
        if key == "price" and back then nextRow = nextRow - 1 end
        focus(nextRow, key == "price" and "limit" or "price")
    end)
    S.Tooltip(box, title, tip)
    return box
end

local function add(watch)
    local id = watch.id
    if S.scan.pending or S.scan.post then return end
    if not id or id < 1 or id > 2147483647 then S.Notify("Enter an item ID or item link."); return end
    clearFocus()
    loading = nil
    local rows = SniperDB.items
    local index
    for i, row in ipairs(rows) do
        if row.id == id then
            index = i
            S.Notify("Already in watchlist.")
            break
        end
    end
    if not index then
        local name, _, _, _, _, _, _, _, _, icon = C_Item.GetItemInfo(id)
        if not name then
            loading = watch
            C_Item.RequestLoadItemDataByID(id)
            S.Notify("Loading item #" .. id .. "…")
            C_Timer.After(8, function()
                if loading == watch then loading = nil; S.Notify("Item not found. Check the ID.") end
            end)
            return
        end
        index = #rows + 1
        watch.name, watch.icon = name, icon
        rows[index] = watch
    end
    selected = rows[index]
    input:SetText("")
    S.DrawRows()
    focus(index, "price")
end

function S.ItemLoaded(id, success)
    if not loading or id ~= loading.id then return end
    local watch = loading
    loading = nil
    if not success or not C_Item.GetItemInfo(id) then S.Notify("Item not found. Check the ID."); return end
    add(watch)
end

-- The stock buy panes are reused for different listings. Resolve the item on click.
local function shortcut(pane, currentItem)
    local button = CreateFrame("Button", nil, pane, "UIPanelButtonTemplate")
    button:SetText("Snipe")
    button.ignoreInLayout = true
    S.Tooltip(button, "Watch this item", "Add it to Sniper without buying it. Existing settings stay unchanged.")
    button:SetScript("OnClick", function()
        if not S.auctionOpen then return end
        if S.scan.pending or S.scan.post then return S.Notify("Finish the current transaction first.") end
        local id = currentItem()
        if not id or id <= 0 then return S.Notify("Select an auction item Sniper can watch.") end
        if not S.panel:IsVisible() then S.Show() end
        S.panel:Raise()
        add({ id = id, enabled = true })
    end)
    return button
end

local commodityButton, itemButton
function S.AttachWatchShortcuts(auction)
    local display = auction.CommoditiesBuyFrame and auction.CommoditiesBuyFrame.BuyDisplay
    if not commodityButton and display and display.BuyButton and display.GetItemID then
        commodityButton = shortcut(display, function() return display:GetItemID() end)
        commodityButton:SetHeight(22)
        commodityButton:SetPoint("TOPLEFT", display.BuyButton, "BOTTOMLEFT", 0, -4)
        commodityButton:SetPoint("TOPRIGHT", display.BuyButton, "BOTTOMRIGHT", 0, -4)
    end
    local pane = auction.ItemBuyFrame
    local footer = pane and pane.BuyoutFrame
    if not itemButton and footer and footer.BuyoutButton then
        itemButton = shortcut(footer, function()
            local item = pane.itemKey
            if item and not (item.battlePetSpeciesID and item.battlePetSpeciesID > 0) then return item.itemID end
        end)
        itemButton:SetSize(110, 22)
        -- Bid includes the money fields and extends into the gap before Buyout.
        itemButton:SetPoint("RIGHT", pane.BidFrame or footer.BuyoutButton, "LEFT", -8, 0)
    end
end

local function drop()
    local kind, id = GetCursorInfo()
    if kind == "item" and not S.scan.pending and not S.scan.post then
        ClearCursor()
        add({ id = id, enabled = false })
        return true
    end
end

local function submit()
    local text = input:GetText()
    local id = tonumber(text:match("item:(%d+)") or text:match("^%s*(%d+)%s*$"))
    add({ id = id, enabled = false })
end

local function insertLink(link)
    if input:HasFocus() and link and link:find("item:", 1, true) then input:SetText(link) end
end

local SUPPLY_TIP = "Estimated change in supply at the 10 lowest prices over the observed window. Green means growth, red means decline, and grey means a change of 2% or less. Requires 10 scans per item."

local function makeRow(i)
    local cell = CreateFrame("Button", nil, list)
    cells[i] = cell
    cell:SetPoint("TOPLEFT", 0, -(i - 1) * HEIGHT)
    cell:SetHeight(HEIGHT)
    cell.scanning = cell:CreateTexture(nil, "BACKGROUND")
    cell.scanning:SetAllPoints()
    cell.scanning:SetColorTexture(1, 0.78, 0.15, 0.14)
    cell:SetScript("OnReceiveDrag", drop)
    cell:SetScript("OnClick", function()
        if drop() then return end
        clearFocus()
        selected = cell.row
        S.DrawRows()
    end)
    cell:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.row.id)
        GameTooltip:AddLine("Max Qty remaining: " .. (self.row.limit or "unlimited"), 1, 0.82, 0)
        local market = self.market:GetText()
        if market and market ~= "" then GameTooltip:AddLine("Lowest AH Price: " .. market, 1, 0.82, 0) end
        local bought = self.bought:GetText()
        if bought ~= "0" then GameTooltip:AddLine("Session Bought: " .. bought, 1, 0.82, 0) end
        GameTooltip:Show()
    end)
    cell:SetScript("OnLeave", function() GameTooltip:Hide() end)
    cell.check = CreateFrame("CheckButton", nil, cell, "UICheckButtonTemplate")
    cell.check:SetPoint("LEFT", -2, 0)
    cell.check:SetSize(26, 26)
    cell.check:SetMotionScriptsWhileDisabled(true)
    S.Tooltip(cell.check, "Watch Item", "Check to scan this item. Leave Max Price blank to monitor prices only in Auto Scan.")
    cell.check:SetScript("OnClick", function(self)
        local checked = self:GetChecked() and true or false
        clearFocus()
        local row = cell.row
        row.enabled = checked
        S.Changed(row)
    end)
    cell.icon = cell:CreateTexture(nil, "ARTWORK")
    cell.icon:SetSize(21, 21)
    cell.icon:SetPoint("LEFT", 25, 0)
    cell.name = S.Label(cell, "", 50, -5, 108, "LEFT")
    cell.price = edit(cell, i, "price", 166, 65, S.Price, "Max Price", "Most you'll pay per item (e.g. 4g 50s, 4.5g, or 30c). Leave blank for price tracking only in Auto Scan.")
    cell.limit = edit(cell, i, "limit", 244, 49, S.Quantity, "Max Qty", "How many more to buy (counts down as you purchase). Leave blank for unlimited, or 0 to pause.")
    cell.limit:Hide()
    cell.supply = CreateFrame("Button", nil, cell)
    cell.supply:SetPoint("TOPLEFT", 236, -2)
    cell.supply:SetSize(59, 22)
    cell.trend = S.Label(cell.supply, "", 0, -3, 59, "CENTER", "GameFontHighlight")
    cell.supply:SetScript("OnClick", function() focus(offset + i, "limit") end)
    cell.limit:HookScript("OnEditFocusGained", function() cell.supply:Hide() end)
    S.Tooltip(cell.supply, "Supply", SUPPLY_TIP)
    cell.market = S.Label(cell, "", MARKET_X, -5, MARKET_WIDTH, "RIGHT", "GameFontHighlightSmall")
    cell.bought = S.Label(cell, "", BOUGHT_X, -5, TABLE_WIDTH - BOUGHT_X, "RIGHT", "GameFontHighlightSmall")
end

function S.CreateList(panel)
    local group = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    group:SetPoint("TOPLEFT", 0, 0)
    group:SetSize(S.LIST_WIDTH, S.LIST_HEIGHT)
    group:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12 })
    group:SetBackdropBorderColor(0.72, 0.66, 0.52)

    list = CreateFrame("Frame", nil, group)
    list:SetPoint("TOPLEFT", PADDING, -53)
    list:SetSize(TABLE_WIDTH, HEIGHT * VISIBLE)
    list:EnableMouse(true)
    list:EnableMouseWheel(true)
    -- Expire old comparisons even while scanning is stopped.
    local nextRefresh = 0
    list:SetScript("OnUpdate", function()
        local now = GetTime()
        if now < nextRefresh then return end
        nextRefresh = now + 1
        for _, cell in ipairs(cells) do
            if cell.row then drawTrend(cell) end
        end
    end)
    -- One gold band follows the selected watch, not a recycled row or the scan cursor.
    list.selection = list:CreateTexture(nil, "BACKGROUND")
    list.selection:SetColorTexture(1, 0.64, 0.02, 0.35)
    list:SetScript("OnMouseWheel", function(_, delta) scroll(offset - delta) end)
    list:SetScript("OnReceiveDrag", drop)
    list:SetScript("OnMouseDown", drop)
    S.Label(list, "Item", 25, 20, 120, "LEFT")
    S.Label(list, "Max Price", 160, 20, 71, "RIGHT")
    local supplyHeader = S.Label(list, "Supply", 236, 20, 59, "CENTER")
    S.LabelTooltip(list, supplyHeader, "Supply", SUPPLY_TIP)
    local priceHeader = S.Label(list, "Price", MARKET_X, 20, MARKET_WIDTH, "RIGHT")
    S.LabelTooltip(list, priceHeader, "Price", "Lowest buyout seen on the last scan (even if above Max Price).")
    boughtHeader = S.Label(list, "Bought", BOUGHT_X, 20, TABLE_WIDTH - BOUGHT_X, "RIGHT")
    S.LabelTooltip(list, boughtHeader, "Bought", "Quantity and average unit price bought this session. Resets on reload or login.")
    empty = S.Label(list, "Drop an item here, or enter an ID or link above.", 0, -55, TABLE_WIDTH, "CENTER", "GameFontHighlight")
    scrollbar = CreateFrame("Slider", nil, list)
    scrollbar:SetPoint("TOPRIGHT", 0, 0)
    scrollbar:SetSize(14, HEIGHT * VISIBLE)
    scrollbar:SetOrientation("VERTICAL")
    scrollbar:SetValueStep(1)
    scrollbar:SetObeyStepOnDrag(true)
    scrollbar:SetThumbTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
    scrollbar:GetThumbTexture():SetSize(18, 28)
    scrollbar:SetScript("OnValueChanged", function(_, value) scroll(math.floor(value + 0.5)) end)
    for i = 1, VISIBLE do makeRow(i) end
    input = inputBox(group, 13, -7, 285)
    hint = S.Label(input, "Item ID, Shift-click link, or drop", 4, -3, 270, "LEFT", "GameFontDisableSmall")
    input:SetScript("OnTextChanged", function(self) hint:SetShown(self:GetText() == "") end)
    input:SetScript("OnEnterPressed", submit)
    input:SetScript("OnReceiveDrag", drop)
    input:HookScript("OnMouseDown", drop)
    if ChatFrameUtil and ChatFrameUtil.InsertLink then hooksecurefunc(ChatFrameUtil, "InsertLink", insertLink) end
    if ChatEdit_InsertLink then hooksecurefunc("ChatEdit_InsertLink", insertLink) end
    addButton = S.Button(group, "Add", 308, -6, 66, submit)
    remove = S.Button(group, "Remove", 379, -6, 87, function()
        clearFocus()
        for i, row in ipairs(SniperDB.items) do
            if row == selected then
                selected, row.enabled = nil, false
                table.remove(SniperDB.items, i)
                S.Changed(row)
                return
            end
        end
    end)
    remove:SetMotionScriptsWhileDisabled(true)
    S.Tooltip(remove, "Remove", "Remove the selected item from your watchlist. Purchase history is kept.")
    panel:HookScript("OnHide", function() loading = nil; clearFocus() end)
end
