local _, S = ...
local scan = S.scan
local panel, found, errorLabel, buy, glow, auto, manual, showBuyTip, showAutoTip
local auctionSnipes = {}
local MARGIN, GAP = 9, 8
local BUY_HEIGHT, SCAN_HEIGHT = 64, 31
local SETTINGS_HEIGHT = 41
local MATCH_HEIGHT, ERROR_LINE = 48, 17
local HOLD_SECONDS, FADE_SECONDS = 2, 2
local BUY_TOP = S.LIST_HEIGHT + MATCH_HEIGHT
local LURE_TOP = BUY_TOP + BUY_HEIGHT + GAP
local SCAN_TOP = LURE_TOP + SETTINGS_HEIGHT + GAP
local SCAN_WIDTH = (S.LIST_WIDTH - GAP) / 2
local SETTINGS_WIDTH = (S.LIST_WIDTH - 3 * GAP) / 4
-- Forever's InsetBg starts at (4, -24) and ends at (-6, 4).
local WIDTH = 4 + MARGIN + S.LIST_WIDTH + MARGIN + 6
local HEIGHT = 24 + MARGIN + SCAN_TOP + SCAN_HEIGHT + MARGIN + 4

function S.Label(parent, text, x, y, width, justify, font)
    local label = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormal")
    label:SetPoint("TOPLEFT", x, y)
    label:SetSize(width, 17)
    label:SetJustifyH(justify)
    label:SetWordWrap(false)
    label:SetText(text)
    return label
end

function S.Button(parent, text, x, y, width, action)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, 24)
    button:SetPoint("TOPLEFT", x, y)
    button:SetText(text)
    button:SetScript("OnClick", action)
    return button
end

function S.Tooltip(widget, title, body, extra, r, g, b)
    local function show(self)
        local heading, text, note, nr, ng, nb = title, body, extra, r, g, b
        if type(title) == "function" then heading, text, note, nr, ng, nb = title(self) end
        if not heading then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(heading)
        if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
        if note then GameTooltip:AddLine(note, nr or 1, ng or 0.82, nb or 0, true) end
        GameTooltip:Show()
    end
    widget:HookScript("OnEnter", function(self) self.hovering = true; show(self) end)
    widget:HookScript("OnLeave", function(self) self.hovering = false; GameTooltip:Hide() end)
    return show
end

function S.LabelTooltip(parent, label, title, body)
    local hit = CreateFrame("Frame", nil, parent)
    hit:SetAllPoints(label)
    hit:EnableMouse(true)
    S.Tooltip(hit, title, body)
    return hit
end

function S.Notify(message)
    UIErrorsFrame:AddMessage("Sniper: " .. message, 1, 0.75, 0.25)
end

local function animate()
    if scan.status == "Match Found" then
        glow:SetAlpha(0.24 + 0.35 * (1 + math.sin(GetTime() * 4)) / 2)
    end
    local err = scan.matchError
    if err then
        local fadeTime = math.max(0, GetTime() - err.started - HOLD_SECONDS)
        local alpha = math.max(0, 1 - fadeTime / FADE_SECONDS)
        errorLabel:SetAlpha(alpha)
        if alpha == 0 then
            scan.matchError = nil
            errorLabel:SetText("")
            found:SetHeight(MATCH_HEIGHT)
        end
    end
end

function S.Render(errorMessage)
    if errorMessage then
        -- A purchase or lure can fail after the Auction House closes.
        if not panel or not panel:IsVisible() then S.Notify(errorMessage); return end
        scan.matchError = { message = errorMessage, started = GetTime() }
    end
    if not panel then return end
    local lure = scan.readyLure
    local ready = scan.status == "Match Found" and not scan.post and not lure
    local order = scan.pending and scan.pending.order or scan.match
    local text = ""
    if lure then
        text = "|cffffd100Ready: 1x " .. lure.row.name .. " @ " .. S.Money(lure.price, true)
            .. "|r  —  Post Lure or right-click to cancel"
    elseif scan.recheck then
        local row = scan.recheck.row
        text = "|cffffd100Rechecking |T" .. row.icon .. ":18:18:0:0|t " .. row.name .. " for a smaller order...|r"
    elseif order then
        local row = order.row
        local icon = "|T" .. row.icon .. ":18:18:0:0|t"
        local prefix = order.retry and "Retry " or "Found "
        text = prefix .. icon .. " |cffffd100" .. row.name .. "|r   "
            .. order.quantity .. " @ " .. S.Money(S.Average(order.total, order.quantity), true)
            .. "   (" .. S.Money(order.total, true) .. " total)"
        if order.retry and order.retry.reducedFrom then
            text = text .. " |cffffd100(reduced from " .. order.retry.reducedFrom .. ")|r"
        end
    end
    found:SetText(text)
    -- Fade only the error, never the offer the BUY button will act on.
    local err = scan.matchError
    found:SetHeight(text ~= "" and err and MATCH_HEIGHT - ERROR_LINE or MATCH_HEIGHT)
    errorLabel:SetHeight(text ~= "" and ERROR_LINE or MATCH_HEIGHT)
    errorLabel:SetText(err and err.message or "")
    buy:SetEnabled(ready)
    auto:SetText((scan.auto or scan.recheck) and "Stop" or "Auto Scan")
    glow:SetShown(ready)
    auto:SetEnabled(not scan.pending and not scan.post)
    manual:SetEnabled(not scan.pending and not scan.post and not scan.auto and not scan.pass)
    if buy.hovering then showBuyTip(buy) end
    if auto.hovering then showAutoTip(auto) end
    S.RefreshLure()
    S.DrawRows()
    animate()
end

-- The stock button art occupies 80 x 22 pixels of a 128 x 32 texture.
-- Stretch the face while keeping the corners fixed and the bevels the same thickness.
local function sliceButtonArt(texture)
    texture:SetTexCoord(0, 80 / 128, 0, 22 / 32)
    texture:SetTextureSliceMargins(12, 6, 12, 6)
    texture:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
end

local function makeBuy(content)
    buy = CreateFrame("Button", "SniperBuyButton", content, "UIPanelButtonTemplate")
    buy:SetPoint("TOPLEFT", 0, -BUY_TOP)
    buy:SetSize(S.LIST_WIDTH, BUY_HEIGHT)
    buy.Text:SetFont(STANDARD_TEXT_FONT, 16, "OUTLINE")
    buy:SetText("BUY")

    -- UIPanelButtonTemplate's three strips scale vertically. Replace just those
    -- layers with native button states so presses don't reset the slicing.
    buy.Left:Hide()
    buy.Middle:Hide()
    buy.Right:Hide()
    local up = "Interface\\Buttons\\UI-Panel-Button-Up"
    buy:SetNormalTexture(up)
    buy:SetPushedTexture("Interface\\Buttons\\UI-Panel-Button-Down")
    buy:SetDisabledTexture(up)
    sliceButtonArt(buy:GetNormalTexture())
    sliceButtonArt(buy:GetPushedTexture())
    sliceButtonArt(buy:GetDisabledTexture())
    sliceButtonArt(buy:GetHighlightTexture())
    buy:GetDisabledTexture():SetDesaturated(true)
    glow = buy:CreateTexture(nil, "ARTWORK")
    glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    glow:SetAllPoints(buy)
    glow:SetTexCoord(0.115, 0.885, 0.115, 0.885)
    glow:SetTextureSliceMargins(14, 14, 14, 14)
    glow:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
    glow:SetVertexColor(1, 0.44, 0.05)
    glow:SetBlendMode("ADD")
    buy:SetMotionScriptsWhileDisabled(true)
    showBuyTip = S.Tooltip(buy, function(self)
        if self:IsEnabled() then
            return "Click to Buy", "Buys the shown match (or press your Sniper keybind). Cancels automatically if the price jumps above Max Price."
        end
        return "Buy Current Match", "Lights up when a scan finds a deal at or below your Max Price. You can also bind a key under Key Bindings > Sniper."
    end)
    -- Accept a refreshed price or quantity, never a different watch or auction.
    buy:HookScript("OnMouseDown", function(self) if self:IsEnabled() then self.pressed = scan.match end end)
    buy:SetScript("OnClick", function(self)
        local pressed = self.pressed
        self.pressed = nil
        S.Buy(pressed)
    end)
end

local function create()
    panel = CreateFrame("Frame", "SniperFrame", UIParent, "BasicFrameTemplateWithInset")
    S.panel = panel
    panel:Hide()
    panel:SetSize(WIDTH, HEIGHT)
    -- Let the client bring the whole window forward when any child is clicked.
    panel:SetToplevel(true)
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel:SetMovable(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", panel.StartMoving)
    panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
    panel:SetScript("OnMouseDown", S.ClearFocus)
    panel:SetScript("OnHide", function()
        scan.prices = {}
        S.Stop()
    end)
    local title = CreateFrame("Frame", nil, panel)
    title:SetPoint("TOPLEFT", 0, 0)
    title:SetSize(WIDTH - 30, 24)
    S.Label(title, "Sniper", 15, -4, 140, "LEFT")

    local content = CreateFrame("Frame", nil, panel)
    content:SetPoint("TOPLEFT", panel.InsetBg, "TOPLEFT", MARGIN, -MARGIN)
    content:SetPoint("BOTTOMRIGHT", panel.InsetBg, "BOTTOMRIGHT", -MARGIN, MARGIN)
    S.CreateList(content)

    found = S.Label(content, "", 0, -S.LIST_HEIGHT, S.LIST_WIDTH, "CENTER")
    found:SetWordWrap(true)
    found:SetTextColor(0.16, 1, 0.24)
    errorLabel = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    errorLabel:SetPoint("BOTTOM", content, "TOP", 0, -BUY_TOP)
    errorLabel:SetWidth(S.LIST_WIDTH)
    errorLabel:SetJustifyH("CENTER")
    errorLabel:SetWordWrap(true)
    errorLabel:SetTextColor(1, 0.2, 0.2)
    makeBuy(content)
    S.CreateLure(content, -LURE_TOP - (SETTINGS_HEIGHT - SCAN_HEIGHT) / 2, SETTINGS_WIDTH, SCAN_HEIGHT)
    S.CreateSettings(content, -LURE_TOP, SETTINGS_WIDTH, GAP)
    auto = S.Button(content, "Auto Scan", 0, -SCAN_TOP, SCAN_WIDTH, function()
        S.ClearFocus()
        if scan.auto or scan.recheck then S.Stop() else S.Start(true) end
    end)
    manual = S.Button(content, "Manual Scan", SCAN_WIDTH + GAP, -SCAN_TOP, SCAN_WIDTH, function()
        S.ClearFocus()
        S.Start(false)
    end)
    auto:SetHeight(SCAN_HEIGHT)
    manual:SetHeight(SCAN_HEIGHT)
    auto:SetMotionScriptsWhileDisabled(true)
    manual:SetMotionScriptsWhileDisabled(true)
    showAutoTip = S.Tooltip(auto, function()
        if scan.auto or scan.recheck then return "Stop Scanning", "Stop the active scan." end
        return "Auto Scan", "Continuously scan enabled items, including items with a blank Max Price. Never buys automatically."
    end)
    S.Tooltip(manual, "Manual Scan", "Run a single scan pass across enabled items with a Max Price.")
    panel:SetScript("OnUpdate", animate)
end

local function auctionSnipe(parent, stockButton, itemID, below)
    if not stockButton or auctionSnipes[parent] then return end
    local button = S.Button(parent, "Snipe", 0, 0, below and stockButton:GetWidth() or 54, function()
        local id = itemID()
        if id and id > 0 then S.AddAuctionWatch(id)
        else S.Notify("Choose an auction item to watch.") end
    end)
    button.ignoreInLayout = true
    button:SetHeight(stockButton:GetHeight())
    button:ClearAllPoints()
    if below then
        button:SetPoint("TOP", stockButton, "BOTTOM", 0, -4)
    else
        -- The Buyout button sits at the bottom of the individual item screen.
        button:SetPoint("RIGHT", stockButton, "LEFT", -4, 0)
    end
    S.Tooltip(button, "Snipe", "Add the displayed item to your Sniper watchlist. Set a Max Price in Sniper to get BUY offers.")
    auctionSnipes[parent] = button
end

local function attachAuctionSnipes(auction)
    local commodities = auction.CommoditiesBuyFrame
    local display = commodities and commodities.BuyDisplay
    if display and display.GetItemID then
        auctionSnipe(display, display.BuyButton, function() return display:GetItemID() end, true)
    end
    local items = auction.ItemBuyFrame
    local buyout = items and items.BuyoutFrame
    if buyout then
        auctionSnipe(buyout, buyout.BuyoutButton, function()
            local key = items.itemKey
            if key and (key.battlePetSpeciesID or 0) == 0 then return key.itemID end
        end)
    end
end

function S.Show()
    if not AuctionHouseFrame or not AuctionHouseFrame:IsShown() then return end
    if not panel then create() end
    local anchor = AuctionHouseFrame
    attachAuctionSnipes(anchor)
    panel:SetFrameStrata(anchor:GetFrameStrata())
    local scale = anchor:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local right = (anchor:GetRight() or 0) * scale
    local room = UIParent:GetWidth() - right - 6
    local left = (anchor:GetLeft() or 0) * scale - 6
    panel:SetScale(math.min(1, (UIParent:GetHeight() - 12) / HEIGHT, math.max(0.74, math.max(room, left) / WIDTH)))
    panel:ClearAllPoints()
    if room >= left then panel:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 5, 0)
    else panel:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -5, 0) end
    panel:Show()
    S.Render()
end
