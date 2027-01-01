local addonName, S = ...

local choices = { "Maximum", "High", "Medium", "Low" }
local defaults = {
    Maximum = { percent = 100, stacks = 0 },
    High = { percent = 90, stacks = 3 },
    Medium = { percent = 70, stacks = 1 },
    Low = { percent = 50, stacks = 0.5 },
}

local function valid(key, value)
    if type(value) ~= "number" then return false end
    if key == "percent" then return value >= 1 and value <= 100 and value % 1 == 0 end
    return value >= 0 and value < math.huge
end

function S.QuantityRule()
    local settings = SniperDB.aggression
    local mode = settings.quantity
    local rule = settings[mode] or defaults[mode]
    return mode, rule.percent, rule.stacks
end

-- Create these controls only after the label has been clicked five times.
local function createEditor(panel, dropdown, changed)
    local editor = CreateFrame("Frame", nil, panel)
    editor:SetPoint("LEFT", dropdown, "RIGHT", 18, 0)
    editor:SetSize(324, 24)
    local labels = {
        S.Label(editor, "Buy", 0, -4, 30, "LEFT"),
        S.Label(editor, "% when >", 84, -4, 68, "LEFT"),
        S.Label(editor, "stacks match.", 212, -4, 112, "LEFT"),
    }
    local fields = {}
    local function refresh()
        local mode, percent, stacks = S.QuantityRule()
        local enabled = mode ~= "Maximum"
        fields.percent:SetText(tostring(percent))
        fields.stacks:SetText(tostring(stacks))
        for _, box in pairs(fields) do
            box:SetEnabled(enabled)
            box:SetCursorPosition(0)
            local color = enabled and 1 or 0.5
            box:SetTextColor(color, color, color)
        end
        for _, label in ipairs(labels) do
            if enabled then label:SetTextColor(1, 0.82, 0) else label:SetTextColor(0.5, 0.5, 0.5) end
        end
    end
    local function field(key, x, width)
        local box = CreateFrame("EditBox", nil, editor, "InputBoxTemplate")
        fields[key] = box
        box:SetPoint("TOPLEFT", x, 0)
        box:SetSize(width, 24)
        box:SetAutoFocus(false)
        box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
        box:SetScript("OnEscapePressed", function(self) refresh(); self:ClearFocus() end)
        box:SetScript("OnEditFocusLost", function(self)
            local mode, percent, stacks = S.QuantityRule()
            if mode == "Maximum" then return end
            local value = tonumber(self:GetText())
            if not valid(key, value) then
                if key == "percent" then S.Notify("Enter a whole percentage from 1 to 100.")
                else S.Notify("Enter a non-negative stack count.") end
            else
                local rule = { percent = percent, stacks = stacks }
                if value ~= rule[key] then
                    rule[key] = value
                    SniperDB.aggression[mode] = rule
                    S.RefreshQuantities()
                    return changed()
                end
            end
            refresh()
        end)
    end
    field("percent", 36, 42)
    field("stacks", 158, 48)
    local function finishEditing()
        fields.percent:ClearFocus()
        fields.stacks:ClearFocus()
    end
    return refresh, finishEditing
end

local minimum

function S.RefreshMinimum(force)
    if not minimum then return end
    minimum:SetEnabled(not S.scan.pending and not S.scan.post)
    if not minimum:HasFocus() then
        local text = tostring(SniperDB.minQty or "")
        if force or minimum:GetText() ~= text then
            minimum:SetText(text)
            minimum:SetCursorPosition(0)
        end
    end
end

local function createMinimum(panel)
    local tip = "Smallest order to buy across all watches. Leave blank or enter 0 to accept any quantity."
    local label = S.Label(panel, "Min Qty", 16, -186, 80, "LEFT")
    S.LabelTooltip(panel, label, "Min Qty", tip)
    S.Label(panel, "Set this above 1 to avoid buying small amounts and potential lures.",
        16, -208, 580, "LEFT", "GameFontHighlight")
    minimum = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
    minimum:SetPoint("TOPLEFT", 21, -234)
    minimum:SetSize(145, 24)
    minimum:SetAutoFocus(false)
    minimum:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    minimum:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    minimum:SetScript("OnEscapePressed", function(self)
        self:SetText(tostring(SniperDB.minQty or ""))
        self:ClearFocus()
    end)
    minimum:SetScript("OnEditFocusLost", function(self)
        self:HighlightText(0, 0)
        local value, err = S.Quantity(self:GetText())
        if err then S.Notify("Min Qty must be a whole number, or blank for any quantity.")
        else S.SetMinimum(value ~= 0 and value or nil) end
        S.RefreshMinimum()
    end)
    S.Tooltip(minimum, "Min Qty", tip)
    S.RefreshMinimum()
end

local DEFAULT_CHECK_DELAY_MS = 1200

function S.CheckDelay()
    return (SniperDB.checkDelayMs or DEFAULT_CHECK_DELAY_MS) / 1000
end

local DEFAULT_WINDOW_MINUTES = 3
function S.SupplyWindow()
    return (SniperDB.supplyWindowMinutes or DEFAULT_WINDOW_MINUTES) * 60
end

local function debugNumber(panel, key, default, minimum, x, title, tip, errorText)
    -- Saving the delay also remembers the five-click unlock.
    local function parse(text)
        local value, err = S.Quantity(text)
        if not err and (not value or value >= minimum) then return value or default end
    end
    SniperDB[key] = parse(tostring(SniperDB[key] or "")) or default
    local label = S.Label(panel, title, x, -314, 130, "LEFT")
    S.LabelTooltip(panel, label, title, tip)
    local box = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
    box:SetPoint("TOPLEFT", x + 134, -310)
    box:SetSize(60, 24)
    box:SetAutoFocus(false)
    local function refresh()
        box:SetText(tostring(SniperDB[key]))
        box:SetCursorPosition(0)
    end
    box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEscapePressed", function(self) refresh(); self:ClearFocus() end)
    box:SetScript("OnEditFocusLost", function(self)
        self:HighlightText(0, 0)
        local value = parse(self:GetText())
        if value then SniperDB[key] = value else S.Notify(errorText) end
        refresh()
    end)
    S.Tooltip(box, title, tip)
    refresh()
    return box, refresh
end

local function revealOnFiveClicks(button, unlocked, reveal)
    if unlocked then return reveal() end
    button:SetScript("OnClick", function(self)
        self.clicks = (self.clicks or 0) + 1
        if self.clicks == 5 then
            self:SetScript("OnClick", nil)
            reveal()
        end
    end)
end

-- Keep the AddOns canvas registered in place. Only its controls move to the popup.
local canvas, panel, window
local function attach(parent, bounds)
    panel:ClearAllPoints()
    panel:SetParent(parent)
    panel:SetAllPoints(bounds or parent)
end

function S.CloseSettings()
    if window then window:Hide() end
end

function S.OpenSettings()
    S.ClearFocus()
    if not window then
        window = S.CreateWindow("SniperSettingsFrame", "Sniper Settings", 620, 400)
        window:SetFrameStrata("DIALOG")
        window:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        window:SetScript("OnHide", function()
            panel.FinishEditing()
            attach(canvas)
        end)
        table.insert(UISpecialFrames, "SniperSettingsFrame")
    end
    if not window:IsShown() then
        attach(window, window.InsetBg)
        window:Show()
        panel.RefreshFields()
    end
    window:Raise()
end

function S.RegisterSettings()
    local settings = SniperDB.aggression
    if type(settings) ~= "table" then settings = {}; SniperDB.aggression = settings end
    if not defaults[settings.quantity] then settings.quantity = "Maximum" end
    for name in pairs(defaults) do
        local rule = settings[name]
        if name == "Maximum" or type(rule) ~= "table" or not valid("percent", rule.percent)
            or not valid("stacks", rule.stacks) then settings[name] = nil end
    end

    canvas = CreateFrame("Frame")
    panel = CreateFrame("Frame", nil, canvas)
    panel:SetAllPoints(canvas)
    S.Label(panel, "Aggression", 16, -16, 300, "LEFT", "GameFontNormalLarge")
    local label = CreateFrame("Button", nil, panel)
    label:SetPoint("TOPLEFT", 16, -52)
    label:SetSize(150, 20)
    S.Label(label, "Maximum Quantity", 0, 0, 150, "LEFT")
    local description = S.Label(panel, "Smaller orders can still go through if another buyer gets some of the items first.",
        16, -74, 580, "LEFT", "GameFontHighlight")
    local dropdown = CreateFrame("DropdownButton", nil, panel, "WowStyle1DropdownTemplate")
    dropdown:SetPoint("TOPLEFT", description, "BOTTOMLEFT", 0, -8)
    dropdown:SetWidth(150)
    local summary = S.Label(panel, "", 16, -145, 580, "LEFT", "GameFontHighlightSmall")
    createMinimum(panel)
    local debugHeading = CreateFrame("Button", nil, panel)
    debugHeading:SetPoint("TOPLEFT", 16, -282)
    debugHeading:SetSize(70, 20)
    S.Label(debugHeading, "Debug", 0, 0, 70, "LEFT", "GameFontNormalLarge")
    local logging = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    logging:SetPoint("TOPLEFT", 13, -310)
    logging:SetSize(26, 26)
    logging:SetChecked(SniperDB.logging == true)
    S.Label(logging, "Enable logging", 29, -4, 150, "LEFT")
    S.Label(panel, "Save the last 1,000 matching checks, purchase events, and lure events for this character.",
        16, -340, 580, "LEFT", "GameFontHighlightSmall")
    logging:SetScript("OnClick", function(self) SniperDB.logging = not not self:GetChecked() end)
    local refreshEditor, finishEditing
    local delay, refreshDelay, supplyWindow, refreshWindow
    local function refresh()
        local mode, percent, stacks = S.QuantityRule()
        if mode == "Maximum" then
            summary:SetText("Buy as many matching items as Max Qty allows.")
        else
            local threshold = stacks .. (stacks == 1 and " stack" or " stacks")
            summary:SetText("Buy " .. percent .. "% above " .. threshold .. ". Otherwise buy the maximum.")
        end
        if refreshEditor then refreshEditor() end
    end
    local function choose(mode)
        if finishEditing then finishEditing() end
        settings.quantity = mode
        refresh()
        S.RefreshQuantities()
    end
    dropdown:SetupMenu(function(_, menu)
        local function selected(mode) return settings.quantity == mode end
        for _, mode in ipairs(choices) do menu:CreateRadio(mode, selected, choose, mode) end
    end)
    revealOnFiveClicks(label, SniperQuantityEditorUnlocked, function()
        SniperQuantityEditorUnlocked = true
        refreshEditor, finishEditing = createEditor(panel, dropdown, refresh)
        refreshEditor()
    end)
    revealOnFiveClicks(debugHeading, SniperDB.checkDelayMs ~= nil, function()
        delay, refreshDelay = debugNumber(panel, "checkDelayMs", DEFAULT_CHECK_DELAY_MS, 0, 182,
            "Check delay (ms)", "Wait between checks in milliseconds. Blank restores 1200 ms.",
            "Check delay must be a non-negative whole number of milliseconds.")
        supplyWindow, refreshWindow = debugNumber(panel, "supplyWindowMinutes", DEFAULT_WINDOW_MINUTES, 1, 392,
            "Supply window (min)", "Compare supply over this many minutes. Blank restores 3 minutes.",
            "Supply window must be a positive whole number of minutes.")
    end)
    function panel.FinishEditing()
        minimum:ClearFocus()
        label.clicks, debugHeading.clicks = 0, 0
        if delay then delay:ClearFocus(); supplyWindow:ClearFocus() end
        if finishEditing then finishEditing() end
    end
    -- Reapply text after the shared controls are visible in their new parent.
    function panel.RefreshFields()
        S.RefreshMinimum(true)
        if refreshDelay then refreshDelay(); refreshWindow() end
        refresh()
    end
    canvas:SetScript("OnShow", function()
        S.CloseSettings()
        panel.RefreshFields()
    end)
    canvas:SetScript("OnHide", panel.FinishEditing)
    refresh()
    local category = Settings.RegisterCanvasLayoutCategory(canvas, addonName)
    Settings.RegisterAddOnCategory(category)
end
