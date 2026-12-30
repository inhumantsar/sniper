local _, S = ...
local VISIBLE, HEIGHT = 5, 27
S.LIST_WIDTH, S.LIST_HEIGHT = 528, 59 + HEIGHT * VISIBLE
local PADDING, SCROLL_SPACE = 6, 16
local TOTAL_X, TOTAL_WIDTH = 238, 111
local MARKET_X, MARKET_WIDTH, BOUGHT_X = 355, 64, 425
local TABLE_WIDTH = S.LIST_WIDTH - 2 * PADDING
local list, input, addButton, remove, scrollbar, empty, hint, boughtHeader
local lurePrice, minimum, maximumPurchase
local cells, offset, selected, loading = {}, 0
local AH, lower = C_AuctionHouse, strlower or string.lower
local characterCount = strlenutf8 or string.len
local dropdown, lookupStatus, lookup, inFlight, choice, sendingLookup
local suggestions, suggestionButtons = {}, {}
local SUGGESTION_COUNT, SUGGESTION_HEIGHT = 6, 23
local LOOKUP_DELAY, LOOKUP_TIMEOUT = 0.35, 5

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
    minimum:SetEnabled(not busy)
    setValue(minimum, SniperDB.minQty and tostring(SniperDB.minQty) or "")
    maximumPurchase:SetEnabled(not busy)
    setValue(maximumPurchase, SniperDB.maxPurchaseQty and tostring(SniperDB.maxPurchaseQty) or "")
    input:SetEnabled(not busy)
    addButton:SetEnabled(not busy)
    if busy then dropdown:Hide() end
    remove:SetEnabled(selected ~= nil and not busy)
    for i, cell in ipairs(cells) do
        local row = rows[offset + i]
        cell.row = row
        cell:SetShown(row ~= nil)
        cell.scanning:SetShown(row ~= nil and row == active)
        cell.selection:SetShown(row ~= nil and row == selected)
        if row then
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
            cell.limit:SetTextColor(1, row.limit == 0 and 0.4 or 1, row.limit == 0 and 0.4 or 1)
            local price = stats and S.Average(stats.spent, stats.bought)
            cell.bought:SetText(price and (stats.bought .. " @ " .. S.Money(price)) or "0")
        end
    end
end

local function clearFocus()
    input:ClearFocus()
    lurePrice:ClearFocus()
    minimum:ClearFocus()
    maximumPurchase:ClearFocus()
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
    cells[index - offset][field]:SetFocus()
end

function S.CreateSettings(parent, y, width, gap)
    local function field(column, label, tip, commit)
        local x = column * (width + gap)
        local caption = S.Label(parent, label, x, y, width, "CENTER")
        S.LabelTooltip(parent, caption, label, tip)
        local box = inputBox(parent, x + 7, y - 19, width - 14)
        box:SetTextInsets(0, 6, 0, 0)
        box:SetJustifyH("RIGHT")
        box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
        box:SetScript("OnEditFocusLost", function(self)
            self:HighlightText(0, 0)
            commit(self:GetText())
            S.DrawRows()
        end)
        S.Tooltip(box, label, tip)
        return box
    end

    lurePrice = field(1, "Lure Price", "Optional listing price when planting a lure (e.g. 4g 50s). Leave blank to use the currently scanned item's Max Price. Never changes your buy limit.", function(text)
        local value, err = S.Price(text)
        if err then S.Notify(err) else S.SetLurePrice(value) end
    end)
    local function quantityField(column, label, tip, save)
        return field(column, label, tip, function(text)
            local value, err = S.Quantity(text)
            if err then S.Notify(label .. " must be a whole number, or blank for no limit.")
            else save(value ~= 0 and value or nil) end
        end)
    end
    minimum = quantityField(2, "Min Purchase Qty", "Minimum units that must be available at or below Max Price before showing a match. Applies to all watches. Leave blank or enter 0 to accept any supply.", S.SetMinimum)
    maximumPurchase = quantityField(3, "Max Purchase Qty", "Most units to buy with one BUY click or keybind. Applies to all watches. Leave blank or enter 0 for no per-purchase cap.", S.SetMaxPurchaseQty)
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

local function add(id, enabled)
    if S.scan.pending or S.scan.post then return end
    if not id or id < 1 or id > 2147483647 then S.Notify("Enter a valid item ID or item link."); return end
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
            local request = { id = id, enabled = enabled }
            loading = request
            S.Notify("Loading item #" .. id .. "…")
            C_Item.RequestLoadItemDataByID(id)
            C_Timer.After(8, function()
                if loading == request then loading = nil; S.Notify("Item not found. Check the ID.") end
            end)
            return
        end
        index = #rows + 1
        rows[index] = { id = id, name = name, icon = icon, enabled = enabled == true }
    end
    selected = rows[index]
    input:SetText("")
    S.DrawRows()
    focus(index, "price")
end

function S.ItemLoaded(id, success)
    local request = loading
    if not request or request.id ~= id then return end
    loading = nil
    if not success or not C_Item.GetItemInfo(id) then S.Notify("Item not found. Check the ID."); return end
    add(id, request.enabled)
end

function S.AddAuctionWatch(id)
    if not S.auctionOpen then return end
    if S.scan.pending or S.scan.post then return S.Notify("Finish the current transaction first.") end
    if not S.panel or not S.panel:IsVisible() then S.Show() end
    if not S.panel or not S.panel:IsVisible() then return end
    add(id, true)
    S.panel:Raise()
end

local function drop()
    local kind, id = GetCursorInfo()
    if kind == "item" and not S.scan.pending and not S.scan.post then
        ClearCursor()
        add(id)
        return true
    end
end

local function itemID(text)
    return tonumber(text:match("item:(%d+)") or text:match("^%s*(%d+)%s*$"))
end

local function choose(index)
    choice = index
    for i, button in ipairs(suggestionButtons) do button.selected:SetShown(i == choice) end
end

local function showLookupStatus(request, message)
    if request ~= lookup or not input:HasFocus() or not input:IsEnabled() then return end
    for _, button in ipairs(suggestionButtons) do button:Hide() end
    lookupStatus:SetText(message)
    lookupStatus:Show()
    dropdown:SetHeight(SUGGESTION_HEIGHT + 6)
    dropdown:Show()
end

local function failLookup(request, message)
    request.failed = true
    showLookupStatus(request, message)
end

local function refreshSuggestions()
    if not lookup or not lookup.results or not input:HasFocus() or not input:IsEnabled() then return end
    local items, seen = {}, {}
    local waitingForNames = false
    local previous = suggestions[choice]
    for _, result in ipairs(lookup.results) do
        local key = result.itemKey
        if key and key.itemID > 0 and not seen[key.itemID] and (key.battlePetSpeciesID or 0) == 0 then
            local info = AH.GetItemKeyInfo(key)
            local name = info and info.itemName and lower(info.itemName)
            if not name then waitingForNames = true end
            local start = name and name:find(lookup.term, 1, true)
            if start then
                seen[key.itemID] = true
                local rank = name == lookup.term and 0 or (start == 1 and 1 or 2)
                items[#items + 1] = { id = key.itemID, name = info.itemName, icon = info.iconFileID, rank = rank }
            end
        end
    end
    table.sort(items, function(a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        if a.name ~= b.name then return a.name < b.name end
        return a.id < b.id
    end)

    suggestions = items
    local selectedIndex = 1
    for i, button in ipairs(suggestionButtons) do
        local item = items[i]
        button:SetShown(item ~= nil)
        if item then
            button.icon:SetTexture(item.icon)
            button.name:SetText(item.name)
            button.id:SetText(tostring(item.id))
            if previous and previous.id == item.id then selectedIndex = i end
        end
    end
    choose(selectedIndex)
    if #items == 0 then
        return showLookupStatus(lookup, waitingForNames and "Loading item names…" or "No matching auctions.")
    end
    lookupStatus:Hide()
    dropdown:SetHeight(math.min(#items, SUGGESTION_COUNT) * SUGGESTION_HEIGHT + 6)
    dropdown:Show()
end

local function scheduleLookup()
    local text = input:GetText():match("^%s*(.-)%s*$")
    hint:SetShown(text == "")
    lookup, suggestions, choice = nil, {}, nil
    dropdown:Hide()
    if input:HasFocus() and characterCount(text) >= 3 and not itemID(text) then
        lookup = { term = lower(text), text = text, due = GetTime() + LOOKUP_DELAY }
        showLookupStatus(lookup, "Searching auctions…")
    end
end

function S.TickItemLookup()
    if not S.auctionOpen then inFlight = nil; return end
    local now = GetTime()
    if inFlight then
        if now < inFlight.deadline then return true end
        failLookup(inFlight, "Item search timed out. Press Enter to retry.")
        inFlight = nil
    end
    local request = lookup
    if not request or request.sent or request.failed or not input:HasFocus() or not input:IsVisible() or now < request.due then return end
    if S.scan.query or S.scan.queuedLure or S.scan.readyLure or not AH.IsThrottledMessageSystemReady() then
        if now >= request.due + LOOKUP_TIMEOUT then
            failLookup(request, "Auction House is busy. Press Enter to retry.")
        end
        return
    end
    -- Match the stock Forever Browse query. It supplies both sorts and a filter list.
    local sort = Enum.AuctionHouseSortOrder
    local payload = {
        searchString = request.text,
        filters = {},
        sorts = {
            { sortOrder = sort.Price, reverseSort = false },
            { sortOrder = sort.Name, reverseSort = false },
        },
    }
    request.sent, request.deadline = true, now + LOOKUP_TIMEOUT
    inFlight, sendingLookup = request, true
    local ok = pcall(AH.SendBrowseQuery, payload)
    sendingLookup = false
    if not ok and inFlight == request then
        inFlight = nil
        failLookup(request, "Item search failed. Press Enter to retry.")
    end
    return inFlight ~= nil
end

function S.OtherBrowseQuery()
    -- Browse responses do not identify their request. Ignore results after
    -- a stock search or another addon replaces ours.
    if inFlight and not sendingLookup then inFlight.superseded = true end
end

function S.ItemLookupEvent(event, added)
    if event == "ITEM_KEY_ITEM_INFO_RECEIVED" then return refreshSuggestions() end
    local request = inFlight
    inFlight = nil
    if not request or request ~= lookup or event == "AUCTION_HOUSE_CLOSED" then return end
    if request.superseded then return failLookup(request, "Item search was interrupted. Press Enter to retry.") end
    if event == "AUCTION_HOUSE_BROWSE_FAILURE" then return failLookup(request, "Item search failed. Press Enter to retry.") end
    request.results = (event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" and added) or AH.GetBrowseResults()
    refreshSuggestions()
end

local function submit()
    local text = input:GetText()
    local id = itemID(text)
    local candidate = suggestions[choice]
    if id or candidate then return add(id or candidate.id) end
    if lookup and lookup == inFlight then return end
    if lookup and (lookup.failed or not lookup.sent) then
        if not input:HasFocus() then input:SetFocus() end
        if lookup.failed then scheduleLookup() end
        lookup.due = GetTime()
        return
    end
    S.Notify("Choose an item suggestion, or enter an item ID or link.")
end

local function insertLink(link)
    if input:HasFocus() and link and link:find("item:", 1, true) then input:SetText(link) end
end

local function createSuggestions(group)
    local width = input:GetWidth()
    dropdown = CreateFrame("Frame", nil, group, "BackdropTemplate")
    dropdown:SetPoint("TOPLEFT", input, "BOTTOMLEFT", -4, -2)
    dropdown:SetWidth(width + 4)
    dropdown:SetFrameLevel(group:GetFrameLevel() + 5)
    dropdown:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10 })
    dropdown:SetBackdropColor(0.07, 0.06, 0.05, 1)
    dropdown:SetBackdropBorderColor(0.72, 0.66, 0.52)
    dropdown:Hide()
    lookupStatus = S.Label(dropdown, "", 8, -6, width - 12, "LEFT", "GameFontHighlightSmall")
    lookupStatus:Hide()
    for i = 1, SUGGESTION_COUNT do
        local button = CreateFrame("Button", nil, dropdown)
        suggestionButtons[i] = button
        button:SetPoint("TOPLEFT", 3, -3 - (i - 1) * SUGGESTION_HEIGHT)
        button:SetSize(width - 2, SUGGESTION_HEIGHT)
        button.selected = button:CreateTexture(nil, "BACKGROUND")
        button.selected:SetAllPoints()
        button.selected:SetColorTexture(1, 0.78, 0.15, 0.24)
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetSize(17, 17)
        button.icon:SetPoint("LEFT", 4, 0)
        button.name = S.Label(button, "", 25, -3, width - 89, "LEFT")
        button.id = S.Label(button, "", width - 59, -3, 51, "RIGHT", "GameFontHighlightSmall")
        button:RegisterForClicks("LeftButtonDown")
        button:SetScript("OnEnter", function() choose(i) end)
        button:SetScript("OnClick", function()
            local item = suggestions[i]
            if item then add(item.id) end
        end)
    end
end

local function makeRow(i)
    local cell = CreateFrame("Button", nil, list)
    cells[i] = cell
    cell:SetPoint("TOPLEFT", 0, -(i - 1) * HEIGHT)
    cell:SetHeight(HEIGHT)
    cell.scanning = cell:CreateTexture(nil, "BACKGROUND")
    cell.scanning:SetAllPoints()
    cell.scanning:SetColorTexture(1, 0.78, 0.15, 0.14)
    cell.selection = cell:CreateTexture(nil, "BACKGROUND", nil, 1)
    cell.selection:SetAllPoints()
    cell.selection:SetColorTexture(1, 0.78, 0.15, 0.34)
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
    S.Tooltip(cell.check, "Watch Item", "Include this item in scans. With Max Price blank, Auto Scan updates Price.")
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
    cell.price = edit(cell, i, "price", 166, 65, S.Price, "Max Price", "Most you'll pay per item (e.g. 4g 50s, 4.5g, or 30c). Leave blank to track prices in Auto Scan. Set a price to enable BUY offers.")
    cell.limit = edit(cell, i, "limit", TOTAL_X + TOTAL_WIDTH - 60, 60, S.Quantity, "Max Total Quantity", "How many more to buy (counts down as you purchase). Leave blank for unlimited, or 0 to pause.")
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
    list:SetScript("OnMouseWheel", function(_, delta) scroll(offset - delta) end)
    list:SetScript("OnReceiveDrag", drop)
    list:SetScript("OnMouseDown", drop)
    S.Label(list, "Item", 25, 20, 120, "LEFT")
    S.Label(list, "Max Price", 160, 20, 71, "RIGHT")
    S.Label(list, "Max Total Quantity", TOTAL_X, 20, TOTAL_WIDTH, "RIGHT")
    local priceHeader = S.Label(list, "Price", MARKET_X, 20, MARKET_WIDTH, "RIGHT")
    S.LabelTooltip(list, priceHeader, "Price", "Lowest buyout seen on the last scan (even if above Max Price).")
    boughtHeader = S.Label(list, "Bought", BOUGHT_X, 20, TABLE_WIDTH - BOUGHT_X, "RIGHT")
    S.LabelTooltip(list, boughtHeader, "Bought", "Quantity and average unit price bought this session. Resets on reload or login.")
    empty = S.Label(list, "Drop an item here or add one above.", 0, -55, TABLE_WIDTH, "CENTER", "GameFontHighlight")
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
    input = inputBox(group, 13, -7, S.LIST_WIDTH - 187)
    hint = S.Label(input, "Item name, ID, Shift-click link, or drop", 4, -3, input:GetWidth() - 15, "LEFT", "GameFontDisableSmall")
    createSuggestions(group)
    input:SetAltArrowKeyMode(false)
    input:SetScript("OnTextChanged", scheduleLookup)
    input:SetScript("OnEditFocusGained", scheduleLookup)
    input:SetScript("OnEditFocusLost", function() dropdown:Hide() end)
    input:SetScript("OnArrowPressed", function(_, key)
        if not dropdown:IsShown() or #suggestions == 0 then return end
        local last = math.min(#suggestions, SUGGESTION_COUNT)
        if key == "UP" then choose(math.max(1, choice - 1))
        elseif key == "DOWN" then choose(math.min(last, choice + 1)) end
    end)
    input:SetScript("OnEnterPressed", submit)
    input:SetScript("OnReceiveDrag", drop)
    input:HookScript("OnMouseDown", drop)
    if ChatFrameUtil and ChatFrameUtil.InsertLink then hooksecurefunc(ChatFrameUtil, "InsertLink", insertLink) end
    if ChatEdit_InsertLink then hooksecurefunc("ChatEdit_InsertLink", insertLink) end
    addButton = S.Button(group, "Add", S.LIST_WIDTH - 164, -6, 66, submit)
    remove = S.Button(group, "Remove", S.LIST_WIDTH - 93, -6, 87, function()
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
