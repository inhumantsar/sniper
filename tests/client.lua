-- Minimal, synchronous Forever client for exercising the actual TOC and scripts.
local M = { now = 0, sent = {}, bids = {}, quotes = {}, confirms = {}, cancels = 0,
    items = {}, commodities = {}, frames = {}, timers = {}, money = 1000000 }
local unsupportedEvents = ... or {}
local widget, focus = {}, nil
local function noop() end
function widget:SetWordWrap(enabled) self.wordWrap = enabled end
function widget:SetMotionScriptsWhileDisabled(enabled) self.disabledMotion = enabled end
function widget:SetAlpha(alpha) self.alpha = alpha end
function widget:SetTextColor(r, g, b) self.color = { r, g, b } end
for method in ("SetJustifyH SetClampedToScreen SetMovable RegisterForDrag SetBlendMode SetVertexColor SetBackdrop SetBackdropColor SetBackdropBorderColor SetColorTexture AddMaskTexture SetAllPoints SetHighlightFontObject SetScale ClearAllPoints SetAutoFocus SetCursorPosition HighlightText EnableMouseWheel SetOrientation SetValueStep SetObeyStepOnDrag SetThumbTexture SetMinMaxValues StartMoving StopMovingOrSizing"):gmatch("%S+") do
    widget[method] = noop
end
function widget:SetPoint(point, relative, target, x, y)
    if type(relative) == "number" then relative, target, x, y = self.parent, point, relative, target end
    self.points = self.points or {}
    self.points[point] = { relative = relative, x = x, y = y }
end
function widget:SetSize(w, h) self.width, self.height = w, h end
function widget:SetWidth(w) self.width = w end
function widget:SetTextInsets(left, right, top, bottom) self.insets = { left, right, top, bottom } end
function widget:SetHeight(h) self.height = h end
function widget:SetFont(_, size) self.fontSize = size end
function widget:SetTextScale(scale) self.textScale = scale end
function widget:SetTexture(texture) self.texture = texture end
function widget:SetTexCoord(...) self.coords = { ... } end
function widget:SetTextureSliceMargins(...) self.margins = { ... } end
function widget:SetTextureSliceMode(mode) self.sliceMode = mode end
for _, state in ipairs({ "Normal", "Pushed", "Disabled", "Highlight" }) do
    widget["Set" .. state .. "Texture"] = function(self, path)
        self[state] = self:CreateTexture()
        self[state]:SetTexture(path)
    end
    widget["Get" .. state .. "Texture"] = function(self) return self[state] end
end
function widget:SetDesaturated(value) self.desaturated = value end
function widget:EnableMouse(value) self.mouse = value end
function widget:SetScript(k, fn) self.scripts[k] = fn end
function widget:HookScript(k, fn)
    local old = self.scripts[k]
    self.scripts[k] = function(...) if old then old(...) end; fn(...) end
end
function widget:fire(k, ...)
    if self.scripts[k] then self.scripts[k](self, ...) end
end
function widget:RegisterEvent(event)
    if unsupportedEvents[event] == "error" then error("Unknown event: " .. event) end
    if unsupportedEvents[event] == "false" then return false end
    self.events[event] = true
end
function widget:UnregisterEvent(event) self.events[event] = nil end
function widget:SetText(text) self.text = tostring(text); self:fire("OnTextChanged") end
widget.SetTextToFit = widget.SetText
function widget:GetText() return self.text or "" end
function widget:SetValue(v) if self.value ~= v then self.value = v; self:fire("OnValueChanged", v) end end
function widget:SetChecked(v) self.checked = v end
function widget:GetChecked() return self.checked end
function widget:HasFocus() return focus == self end
function widget:ClearFocus()
    if focus == self then focus = nil; self:fire("OnEditFocusLost") end
end
function widget:SetFocus()
    if focus then focus:ClearFocus() end
    focus = self
    self:fire("OnEditFocusGained")
end
function widget:SetEnabled(v) self.enabled = not not v end
function widget:IsEnabled() return self.enabled end
function widget:IsShown() return self.shown end
function widget:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function widget:SetShown(v) if v then self:Show() else self:Hide() end end
function widget:SetToplevel(value) self.toplevel = value end
function widget:SetParent(parent) self.parent = parent end
function widget:SetFrameStrata(strata) self.strata = strata end
function widget:GetFrameStrata() return self.strata end
function widget:Raise() self.raised = true end
function widget:Show() if not self.shown then self.shown = true; self:fire("OnShow") end end
function widget:Hide() if self.shown then self.shown = false; self:fire("OnHide") end end
function widget:RegisterForClicks(left, right) self.rightClick = right == "RightButtonUp" end
function widget:Click(mouse)
    if mouse == "RightButton" and not self.rightClick then return end
    if self.enabled and self:IsVisible() then
        if self.kind == "CheckButton" then self.checked = not self.checked end
        M.inClick = true
        self:fire("OnClick", mouse or "LeftButton")
        M.inClick = false
    end
end
function widget:GetNormalFontObject() return {} end
function widget:GetThumbTexture() return self end
function widget:GetEffectiveScale() return 1 end
function widget:GetRight() return 900 end
function widget:GetLeft() return 10 end
function widget:GetHeight() return 900 end
function widget:GetWidth() return 1600 end
function widget:CreateTexture() return CreateFrame("Texture", nil, self) end
widget.CreateMaskTexture = widget.CreateTexture
widget.CreateFontString = widget.CreateTexture
function CreateFrame(kind, name, parent, template)
    local f = setmetatable({ kind = kind, parent = parent, shown = true, enabled = true,
        events = {}, scripts = {} }, { __index = widget })
    M.frames[#M.frames + 1] = f
    if name then _G[name] = f end
    if template == "BasicFrameTemplateWithInset" then f.InsetBg = f:CreateTexture() end
    if template == "UIPanelButtonTemplate" then
        f.Left, f.Middle, f.Right = f:CreateTexture(), f:CreateTexture(), f:CreateTexture()
        f.Text = f:CreateFontString()
        f:SetHighlightTexture("Interface\\Buttons\\UI-Panel-Button-Highlight")
    end
    return f
end
function M.find(kind, text, n, parent)
    n = n or 1
    for _, f in ipairs(M.frames) do
        if f.kind == kind and (not text or f.text == text) and (not parent or f.parent == parent) then
            n = n - 1
            if n == 0 then return f end
        end
    end
    error("Missing " .. kind .. " " .. tostring(text))
end
function M.event(event, ...)
    for _, f in ipairs(M.frames) do if f.events[event] then f:fire("OnEvent", event, ...) end end
end
function M.wait(seconds)
    M.now = M.now + seconds
    for i = #M.timers, 1, -1 do
        if M.timers[i].at <= M.now then table.remove(M.timers, i).fn() end
    end
    for _, f in ipairs(M.frames) do if f:IsVisible() then f:fire("OnUpdate", seconds) end end
end
function GetCurrentKeyBoardFocus() return focus end
function GetBuildInfo() return nil, nil, nil, 16001 end
function GetTime() return M.now end
function GetTimePreciseSec() return M.now end
function GetServerTime() return 12345 end
function GetMoney() return M.money end
function GetCursorInfo() if M.cursor then return "item", M.cursor end end
function ClearCursor() M.cursor = nil end
function IsShiftKeyDown() return false end
function hooksecurefunc(t, key, post)
    local fn = assert(t[key])
    t[key] = function(...) fn(...); post(...) end
end
Settings = {
    RegisterCanvasLayoutCategory = function(panel, name) return { panel = panel, name = name } end,
    RegisterAddOnCategory = function(category) M.settings = category end,
}
function widget:SetupMenu(build)
    self.options = {}
    local options = self.options
    build(self, { CreateRadio = function(_, label, selected, choose, value)
        options[#options + 1] = { label = label, selected = function() return selected(value) end,
            choose = function() choose(value) end }
    end })
end
UISpecialFrames = {}
UIParent = CreateFrame("Frame")
Minimap = CreateFrame("Frame", nil, UIParent)
SlashCmdList = {}
AuctionHouseFrame = CreateFrame("Frame")
AuctionHouseFrame:SetFrameStrata("HIGH")
UIErrorsFrame = { AddMessage = function(_, msg) M.notice = msg end }
GameTooltip = { SetOwner = noop, Show = noop, Hide = noop,
    SetText = function(_, text) M.tooltip, M.tooltipLines = text, {} end,
    AddLine = function(_, text) M.tooltipLines = M.tooltipLines or {}; table.insert(M.tooltipLines, text) end }
ChatFrameUtil = { InsertLink = noop }
C_Timer = { After = function(delay, fn) table.insert(M.timers, { at = M.now + delay, fn = fn }) end }
M.stacks = {}
INVSLOT_FIRST_EQUIPPED, INVSLOT_LAST_EQUIPPED = 1, 19
function GetInventoryItemID(_, slot) if slot == 1 then return M.equipped end end
C_Item = { RequestLoadItemDataByID = noop,
    IsEquippableItem = function(id) return id == 12 end,
    GetItemCount = function(id)
        local count = M.equipped == id and 1 or 0
        for _, item in ipairs(M.bag) do
            if item.itemID == id then count = count + (item.stackCount or 1) end
        end
        return count
    end,
    GetItemMaxStackSizeByID = function(id) return M.stacks[id] end,
    GetItemInfo = function(id)
        if id ~= M.uncached then return "Item " .. id, nil, nil, nil, nil, nil, nil, M.stacks[id], nil, id + 200 end
    end,
}
Enum = { AuctionHouseSortOrder = { Price = 1, Buyout = 2 }, UITextureSliceMode = { Stretched = 0, Tiled = 1 } }
local function send(key, sorts, separate)
    assert(sorts[1].sortOrder and sorts[1].reverseSort == false and separate)
    table.insert(M.sent, key.itemID)
end
M.bag, M.posts, M.deposit = {}, {}, 25
NUM_TOTAL_EQUIPPED_BAG_SLOTS = 4
Enum.ItemCommodityStatus = { Unknown = 0, Item = 1, Commodity = 2 }
Enum.AuctionHouseError = { DatabaseError = 10 }
function GetCVar(name) if name == "auctionHouseDurationDropdown" then return M.duration or "2" end end
function StaticPopup_Visible() return M.warning end
function StaticPopup_Hide() M.warning = false end
ItemLocation = {}
function ItemLocation:SetBagAndSlot(bag, slot) self.bag, self.slot = bag, slot end
function ItemLocation:CreateEmpty() return setmetatable({}, { __index = ItemLocation }) end
C_Container = {
    GetContainerNumSlots = function(bag)
        M.bagReads = (M.bagReads or 0) + 1
        return bag == (M.bagIndex or 2) and #M.bag or 0
    end,
    GetContainerItemID = function(_, slot) if not M.coldContainer then return M.bag[slot].itemID end end,
    GetContainerItemInfo = function(_, slot) if not M.coldContainer then return M.bag[slot] end end,
}
C_Item.DoesItemExist = function(loc) return M.bag[loc.slot] ~= nil end
C_Item.GetItemGUID = function(loc) return M.bag[loc.slot].guid end
C_Item.GetItemID = function(loc) return M.bag[loc.slot].itemID end
C_Item.GetItemLink = function(loc) return M.bag[loc.slot].hyperlink end
C_Item.IsBound = function(loc) return M.bag[loc.slot].isBound end
C_Item.IsLocked = function(loc) return M.bag[loc.slot].isLocked end
local function cache(self, ...) self.pendingPost = { ... } end
AuctionHouseFrame.ItemSellFrame = { CachePendingPost = cache }
AuctionHouseFrame.CommoditiesSellFrame = { CachePendingPost = cache }
local function post(kind, loc, duration, quantity, price, bid)
    -- Simulate a restricted post silently ignored outside a player click.
    if not M.inClick then return false end
    M.posts[#M.posts + 1] = { kind = kind, item = M.bag[loc.slot], duration = duration,
        quantity = quantity, price = price, bid = bid }
    if M.postEvent then M.event(M.postEvent, 123) end
    return M.warning == true
end
C_AuctionHouse = {
    IsSellItemValid = function(loc, displayError)
        assert(displayError == false, "Background bag checks must not display errors")
        return not M.bag[loc.slot].invalid
    end,
    GetItemCommodityStatus = function(loc) return M.bag[loc.slot].kind end,
    SupportsCopperValues = function() return not M.silverOnly end,
    CalculateItemDeposit = function() return M.deposit end,
    CalculateCommodityDeposit = function() return M.deposit end,
    PostCommodity = function(...) return post("commodity", ...) end,
    PostItem = function(loc, duration, quantity, bid, price) return post("item", loc, duration, quantity, price, bid) end,
    MakeItemKey = function(id) return { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 } end,
    GetItemKeyInfo = function(key)
        if key.itemID ~= M.missingKey then return { isCommodity = not M.items[key.itemID] } end
    end,
    IsThrottledMessageSystemReady = function() return not M.throttled end,
    SendSearchQuery = send, SendSellSearchQuery = send,
    HasFullCommoditySearchResults = function() return not M.partial end,
    RequestMoreCommoditySearchResults = function(id) M.more = id; return false end,
    GetNumCommoditySearchResults = function(id) return #(M.commodities[id] or {}) end,
    GetCommoditySearchResultInfo = function(id, i) return M.commodities[id][i] end,
    HasFullItemSearchResults = function() return not M.partial end,
    RequestMoreItemSearchResults = function(key) M.more = key.itemID; return false end,
    GetNumItemSearchResults = function(key) return #M.items[key.itemID] end,
    GetItemSearchResultInfo = function(key, i) return M.items[key.itemID][i] end,
    PlaceBid = function(id, total) table.insert(M.bids, { id, total }) end,
    StartCommoditiesPurchase = function(id, qty) table.insert(M.quotes, { id, qty }) end,
    CancelCommoditiesPurchase = function() M.cancels = M.cancels + 1 end,
    ConfirmCommoditiesPurchase = function(id, qty) table.insert(M.confirms, { id, qty }) end,
}
local S = {}
for line in io.lines("Sniper/Sniper.toc") do
    if line:match("%.lua$") then assert(loadfile("Sniper/" .. line))("Sniper", S) end
end
local binding = assert(io.open("Sniper/Bindings.xml"))
M.key = assert(loadstring(binding:read("*a"):match('<Binding .->(.-)</Binding>')))
binding:close()
M.event("ADDON_LOADED", "Sniper")
M.event("AUCTION_HOUSE_SHOW")
M.wait(0)
return M, S
