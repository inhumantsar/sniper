local addonName, S = ...

local choices = { "Maximum", "High", "Medium", "Low" }
local defaults = {
    Maximum = { percent = 100, stacks = 0 },
    High = { percent = 90, stacks = 3 },
    Medium = { percent = 70, stacks = 1, through = 3 },
    Low = { percent = 50, stacks = 0.5, through = 1 },
}

local function valid(key, value, preset)
    if type(value) ~= "number" then return false end
    if key == "percent" then return value >= 1 and value <= 100 and value % 1 == 0 end
    return value >= 0 and value < (preset.through or math.huge)
end

function S.QuantityRule()
    local settings = SniperDB.aggression
    local mode = settings.quantity
    local preset = defaults[mode]
    local rule = settings[mode] or preset
    return mode, rule.percent, rule.stacks, preset.through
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
            local mode, percent, stacks, through = S.QuantityRule()
            if mode == "Maximum" then return end
            local value = tonumber(self:GetText())
            if not valid(key, value, defaults[mode]) then
                if key == "percent" then S.Notify("Enter a whole percentage from 1 to 100.")
                elseif through then S.Notify("Enter a stack count from 0 to less than " .. through .. ".")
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
    return editor, refresh, finishEditing
end

function S.RegisterSettings()
    local settings = SniperDB.aggression
    if type(settings) ~= "table" then settings = {}; SniperDB.aggression = settings end
    if not defaults[settings.quantity] then settings.quantity = "Maximum" end
    for name, preset in pairs(defaults) do
        local rule = settings[name]
        if name == "Maximum" or type(rule) ~= "table" or not valid("percent", rule.percent, preset)
            or not valid("stacks", rule.stacks, preset) then settings[name] = nil end
    end

    local panel = CreateFrame("Frame")
    S.Label(panel, "Aggression", 16, -16, 300, "LEFT", "GameFontNormalLarge")
    S.Label(panel, "Smaller orders can still go through if another buyer gets some of the items first.",
        16, -44, 580, "LEFT", "GameFontHighlight")
    local label = CreateFrame("Button", nil, panel)
    label:SetPoint("TOPLEFT", 16, -80)
    label:SetSize(80, 20)
    S.Label(label, "Quantity", 0, 0, 80, "LEFT")
    local dropdown = CreateFrame("DropdownButton", nil, panel, "WowStyle1DropdownTemplate")
    dropdown:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -4)
    dropdown:SetWidth(150)
    local summary = S.Label(panel, "", 16, -145, 580, "LEFT", "GameFontHighlightSmall")
    local editor, refreshEditor, finishEditing
    local clicks = 0
    local function refresh()
        local mode, percent, stacks, through = S.QuantityRule()
        if mode == "Maximum" then
            summary:SetText("Buy as many matching items as Max Qty allows.")
        else
            local range = "over " .. stacks .. (stacks == 1 and " stack" or " stacks")
            if through then range = range .. " and up to " .. through .. (through == 1 and " stack" or " stacks") end
            summary:SetText("Buy " .. percent .. "% for " .. range .. ". Otherwise buy the maximum.")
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
    label:SetScript("OnClick", function()
        clicks = clicks + 1
        if clicks ~= 5 then return end
        if not editor then editor, refreshEditor, finishEditing = createEditor(panel, dropdown, refresh) end
        editor:Show()
        refresh()
    end)
    panel:SetScript("OnHide", function()
        clicks = 0
        if editor then finishEditing(); editor:Hide() end
    end)
    refresh()
    local category = Settings.RegisterCanvasLayoutCategory(panel, addonName)
    Settings.RegisterAddOnCategory(category)
end
