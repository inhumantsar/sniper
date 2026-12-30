local addon, S = ...
local form, button
local prices = {}
local auctionatorAtScan = {}
local refreshPending = false

-- Do not call Auctionator or touch the UI in the search-result handler.
-- The next visible refresh snapshots the cache alongside the new scan price.
local newScan = {}
function S.RecipeScanResult(id)
    auctionatorAtScan[id] = newScan
    refreshPending = true
end

local function recipePrice(lookup, id)
    local cached = lookup(addon, id) or false
    local live = S.auctionOpen and S.scan.prices[id]
    if live then
        if auctionatorAtScan[id] == newScan then auctionatorAtScan[id] = cached end
        -- An external search need not update Auctionator's public database.
        -- Prefer the scan until we observe a newer value from Auctionator.
        if auctionatorAtScan[id] == cached then return live end
    end
    auctionatorAtScan[id] = nil
    return cached
end

local function slots()
    if form.Reagents:IsVisible() and form:GetRecipeInfo() then
        return form:GetSlotsByReagentType(Enum.CraftingReagentType.Basic)
    end
end

-- Match Forever's UpdateAllocationText: use the allocated material, then the
-- inventory choice, then the schematic default. Never import all alternatives.
local function material(slot)
    if not slot:IsVisible() then return end
    local schematic = slot:GetReagentSlotSchematic()
    local reagent
    if schematic.reagentType == Enum.CraftingReagentType.Basic then
        local choices = schematic.reagents
        local index
        if #choices > 1 then
            local multiple, allocation = slot:GetAllocationDetails()
            index = allocation
            if not multiple and not index then index = select(2, slot:GetInventoryDetails()) end
        end
        reagent = choices[index or 1]
    else
        reagent = slot:GetReagent()
    end
    if reagent then return reagent.itemID end
end

local function atAuctionHouse()
    return S.auctionOpen == true and AuctionHouseFrame ~= nil and AuctionHouseFrame:IsVisible()
end

local function importRecipe()
    if not atAuctionHouse() then return end
    if S.scan.pending or S.scan.post then return S.Notify("Finish the current transaction first.") end
    local rows, seen, loading = {}, {}
    for _, slot in ipairs(slots() or {}) do
        local id = material(slot)
        if id and id > 0 and not seen[id] then
            seen[id] = true
            local name, _, _, _, _, _, _, _, _, icon = C_Item.GetItemInfo(id)
            if name and icon then
                rows[#rows + 1] = { id = id, name = name, icon = icon, enabled = true }
            else
                C_Item.RequestLoadItemDataByID(id)
                loading = true
            end
        end
    end
    if loading then return S.Notify("Materials are loading. Click Snipe when ready.") end
    if #rows == 0 then return S.Notify("No item materials in this recipe.") end
    S.ReplaceWatches(rows)
end

local caption = "|cffffd100Auction:|r"
-- Forever uses 160 x 50 slots on a 45-unit row pitch. Never grow the grid:
-- the optional target and crafting controls share the same fixed-height form.
local PRICE_HEIGHT = 12

local function showPrice(slot, price, vendorPrice, narrow)
    local label = prices[slot]
    if not label then
        label = S.Label(slot, "", 46, -32, 270, "LEFT", "GameFontHighlightSmall")
        label:SetHeight(PRICE_HEIGHT)
        label:SetTextColor(1, 1, 1)
        prices[slot] = label
    end
    if not price or price <= 0 then price = false end
    local width = narrow and 112 or 270
    if not label.active or label.narrow ~= narrow or label.vendorPrice ~= vendorPrice then
        -- Both prices fit beside the icon. Keep room for a wrapped material
        -- name even with two prices in a two-column recipe.
        slot.Name:SetPoint("LEFT", 46, vendorPrice and 13 or 7)
        slot.Name:SetSize(width, vendorPrice and 20 or 27)
        slot.Name:SetTextScale(narrow and vendorPrice and 0.8 or 1)
        label:SetPoint("TOPLEFT", 46, vendorPrice and -22 or -32)
        label:SetWidth(width)
        label:Show()
        label.active, label.narrow = true, narrow
    elseif label.price == price then
        return
    end
    label.price, label.vendorPrice = price, vendorPrice
    label:SetTextToFit(caption .. " " .. (price and S.Money(price, true) or "|cff999999—|r"))
    if vendorPrice then
        if not label.vendor then
            local vendor = slot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            vendor:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -1)
            vendor:SetJustifyH("LEFT")
            vendor:SetWordWrap(false)
            vendor:SetTextColor(1, 1, 1)
            label.vendor = vendor
        end
        label.vendor:SetSize(width, PRICE_HEIGHT)
        label.vendor:SetTextToFit("|cffffd100Vendor:|r " .. S.Money(vendorPrice, true))
        label.vendor:Show()
    elseif label.vendor then
        label.vendor:Hide()
    end
end

local function hidePrice(slot)
    local label = prices[slot]
    if label and label.active then
        label:Hide()
        if label.vendor then label.vendor:Hide() end
        label.active = false
        slot.Name:SetPoint("LEFT", 46, 0)
        slot.Name:SetSize(108, 36)
        slot.Name:SetTextScale(1)
    end
end

local function resetPrices()
    -- Blizzard pools these slots and may reuse them for a different section.
    for slot in pairs(prices) do hidePrice(slot) end
end

function S.RefreshRecipe()
    if not form then return end
    local materials = slots()
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    local lookup = api and api.GetAuctionPriceByItemID
    local vendorLookup = api and api.GetVendorPriceByItemID
    local hasItems = false
    local stride = form.isRecraft and 3 or 4
    local salvage = form.salvageSlot and form.salvageSlot:IsShown()
    local narrow = materials ~= nil and #materials + (salvage and 1 or 0) > stride
    for _, slot in ipairs(materials or {}) do
        local id = material(slot)
        local item = id and id > 0
        if item then hasItems = true end
        if item and lookup and slot.Name:IsShown() then
            local vendor = vendorLookup and vendorLookup(addon, id)
            if vendor and vendor > 0 then
                -- Auctionator divides the merchant stack price by its quantity.
                vendor = math.floor(vendor + 0.5)
            else
                vendor = nil
            end
            showPrice(slot, recipePrice(lookup, id), vendor, narrow)
        else
            hidePrice(slot)
        end
    end
    local show = hasItems and atAuctionHouse()
    if show then
        local header = form.Reagents.Label
        local width = header:GetStringWidth()
        if width ~= button.headerWidth then
            button.headerWidth = width
            button:SetPoint("LEFT", header, "LEFT", (width > 0 and width or 180) + 10, 0)
        end
    end
    button:SetShown(show)
end

function S.AttachProfessions()
    if form then return end
    form = ProfessionsFrame.CraftingPage.SchematicForm
    button = S.Button(form.Reagents, "Snipe", 0, 0, 68, importRecipe)
    button.ignoreInLayout = true -- Reagents sizes itself to its children.
    button:SetHeight(20)
    button:ClearAllPoints()
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Snipe Recipe Materials")
        GameTooltip:AddLine("Replaces your current Sniper watchlist (purchase history is kept).", 1, 0.55, 0.1, true)
        GameTooltip:AddLine("Start Auto Scan to compare material prices. Enter a Max Price for any material you want to buy.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    hooksecurefunc(form, "Init", function()
        resetPrices()
        S.RefreshRecipe()
    end)
    form:HookScript("OnHide", resetPrices)
    form:HookScript("OnShow", S.RefreshRecipe)
    -- Auctionator v1 has no price-change callback. Only check visible recipes.
    local elapsed = 0
    -- Own the update script so replacing a Blizzard frame's scripts cannot
    -- stop refreshes. The child automatically sleeps while the form is hidden.
    local updater = CreateFrame("Frame", nil, form)
    updater:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        if refreshPending or elapsed >= 1 then
            refreshPending = false
            elapsed = 0
            S.RefreshRecipe()
        end
    end)
    S.RefreshRecipe()
end
