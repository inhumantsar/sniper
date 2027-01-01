local _, S = ...
local scan = S.scan
local panel, found, errorLabel, buy, glow, auto, manual, showBuyTip, showAutoTip
local MARGIN, GAP = 9, 8
local BUY_HEIGHT, SCAN_HEIGHT = 64, 31
local MATCH_HEIGHT, ERROR_LINE = 48, 17
local HOLD_SECONDS, FADE_SECONDS = 2, 2
local BUY_TOP = S.LIST_HEIGHT + MATCH_HEIGHT
local LURE_TOP = BUY_TOP + BUY_HEIGHT + GAP
local SCAN_TOP = LURE_TOP + SCAN_HEIGHT + GAP
local SCAN_WIDTH = (S.LIST_WIDTH - GAP) / 2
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
    S.RefreshMinimum()
    if errorMessage then
        -- A purchase or lure can fail after the Auction House closes.
        if not panel or not panel:IsVisible() then S.Notify(errorMessage); return end
        scan.matchError = { message = errorMessage, started = GetTime() }
    end
    if not panel then return end
    local ready = scan.status == "Match Found" and not scan.post
    local order = scan.pending and scan.pending.order or scan.match
    local text = S.auctionOpen and "" or "Open the Auction House to scan."
    if scan.recheck then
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
    local canScan = S.auctionOpen == true and not scan.pending and not scan.post
    auto:SetEnabled(canScan)
    manual:SetEnabled(canScan and not scan.auto and not scan.pass)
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

function S.CreateWindow(name, caption, width, height)
    local frame = CreateFrame("Frame", name, UIParent, "BasicFrameTemplateWithInset")
    frame:Hide()
    frame:SetSize(width, height)
    -- Let the client bring the whole window forward when any child is clicked.
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    local title = CreateFrame("Frame", nil, frame)
    title:SetPoint("TOPLEFT", 0, 0)
    title:SetSize(width - 30, 24)
    S.Label(title, caption, 15, -4, 220, "LEFT")
    return frame, title
end

local function create()
    local title
    panel, title = S.CreateWindow("SniperFrame", "Sniper", WIDTH, HEIGHT)
    S.panel = panel
    panel:SetScript("OnMouseDown", S.ClearFocus)
    panel:SetScript("OnHide", function()
        S.CloseSettings()
        scan.prices = {}
        S.Stop()
    end)
    local cog = CreateFrame("Button", "SniperSettingsButton", title)
    cog:SetSize(22, 22)
    cog:SetPoint("RIGHT", title, "RIGHT", 0, 0)
    local gear = "Interface\\WorldMap\\GEAR_64GREY"
    cog:SetNormalTexture(gear)
    cog:GetNormalTexture():SetVertexColor(1, 0.82, 0.35)
    cog:SetPushedTexture(gear)
    cog:GetPushedTexture():SetVertexColor(0.8, 0.6, 0.2)
    cog:SetHighlightTexture(gear, "ADD")
    cog:SetScript("OnClick", S.OpenSettings)
    S.Tooltip(cog, "Sniper Settings", "Adjust how much Sniper buys.")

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
    S.CreateLure(content, -LURE_TOP, SCAN_WIDTH, SCAN_HEIGHT)
    S.CreateLurePrice(content, SCAN_WIDTH + GAP, -LURE_TOP, SCAN_WIDTH, SCAN_HEIGHT)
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
        return "Auto Scan", "Keep checking prices. Only watches with a Max Price can show BUY offers. Never buys automatically."
    end)
    S.Tooltip(manual, "Manual Scan", "Check each enabled watch with a Max Price once.")
    panel:SetScript("OnUpdate", animate)
end

function S.CreateLaunchers()
    SLASH_SNIPER1 = "/sniper"
    SlashCmdList.SNIPER = function()
        if panel and panel:IsVisible() then panel:Raise() else S.Show() end
    end

    local button = CreateFrame("Button", "SniperMinimapButton", Minimap)
    button:SetSize(32, 32)
    button:SetFrameStrata("MEDIUM")
    -- Place the center on the lower-left rim of the minimap.
    local offset = Minimap:GetWidth() / math.sqrt(8)
    button:SetPoint("CENTER", Minimap, "CENTER", -offset, -offset)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", 0, 0)
    icon:SetTexture("Interface\\Icons\\Ability_Hunter_SniperShot")
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetSize(54, 54)
    border:SetPoint("TOPLEFT", 0, 0)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")
    button:SetScript("OnClick", function()
        if panel and panel:IsVisible() then panel:Hide() else S.Show() end
    end)
    S.Tooltip(button, "Sniper", "Click to open or close Sniper.")
end

local function dock(anchor)
    panel:SetFrameStrata(anchor:GetFrameStrata())
    local scale = anchor:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local right = (anchor:GetRight() or 0) * scale
    local room = UIParent:GetWidth() - right - 6
    local left = (anchor:GetLeft() or 0) * scale - 6
    panel:SetScale(math.min(1, (UIParent:GetHeight() - 12) / HEIGHT, math.max(0.74, math.max(room, left) / WIDTH)))
    panel:ClearAllPoints()
    if room >= left then panel:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 5, 0)
    else panel:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -5, 0) end
end

function S.Show()
    if not panel then create() end
    if S.auctionOpen and AuctionHouseFrame and AuctionHouseFrame:IsShown() then
        dock(AuctionHouseFrame)
    else
        panel:ClearAllPoints()
        panel:SetFrameStrata("DIALOG")
        panel:SetScale(math.min(1, (UIParent:GetHeight() - 12) / HEIGHT))
        panel:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
    panel:Show()
    S.Render()
end
