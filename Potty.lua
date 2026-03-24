-- Potty.lua
-- WoW Vanilla 1.12.1 Addon
-- Use healing or mana items from bags by priority list.

PottyDB = nil

local DEFAULTS = {
    healItems = { "Major Healthstone", "Major Healing Potion" },
    manaItems = { "Nordanaar Herbal Tea", "Major Mana Potion" },
}

local MAX_ROWS = 8

-- ===== Core Logic =====

local function Potty_Init()
    if not PottyDB then PottyDB = {} end
    if not PottyDB.healItems then
        PottyDB.healItems = {}
        for _, v in ipairs(DEFAULTS.healItems) do
            table.insert(PottyDB.healItems, v)
        end
    end
    if not PottyDB.manaItems then
        PottyDB.manaItems = {}
        for _, v in ipairs(DEFAULTS.manaItems) do
            table.insert(PottyDB.manaItems, v)
        end
    end
end

-- Scan bags for the first available, off-cooldown item from the priority list and use it.
-- Item name is parsed from the link to avoid GetItemInfo cache misses.
local function Potty_UseItem(itemList, label)
    if not itemList then return end
    for _, name in ipairs(itemList) do
        for bag = 0, 4 do
            for slot = 1, GetContainerNumSlots(bag) do
                local link = GetContainerItemLink(bag, slot)
                if link then
                    local _, _, itemName = string.find(link, "%[(.-)%]")
                    if itemName and string.lower(itemName) == string.lower(name) then
                        local _, duration, _ = GetContainerItemCooldown(bag, slot)
                        if duration == 0 then
                            UseContainerItem(bag, slot)
                            return
                        end
                    end
                end
            end
        end
    end
    DEFAULT_CHAT_FRAME:AddMessage("|cffff9900Potty:|r No " .. label .. " item found in bags (or all on cooldown).")
end

-- ===== Slash Commands =====

-- Declared here so slash command closures and the settings UI share the same upvalues.
-- Assigned after VARIABLES_LOADED once PottyDB is ready.
local refreshHeal = nil
local refreshMana = nil

local function Potty_RefreshSettings()
    if refreshHeal then refreshHeal() end
    if refreshMana then refreshMana() end
end

SLASH_POTTYHEAL1 = "/pottyheal"
SlashCmdList["POTTYHEAL"] = function()
    Potty_UseItem(PottyDB and PottyDB.healItems, "healing")
end

SLASH_POTTYMANA1 = "/pottymana"
SlashCmdList["POTTYMANA"] = function()
    Potty_UseItem(PottyDB and PottyDB.manaItems, "mana")
end

SLASH_POTTY1 = "/pottysettings"
SLASH_POTTY2 = "/pottyconfig"
SlashCmdList["POTTY"] = function()
    if PottySettingsFrame:IsShown() then
        PottySettingsFrame:Hide()
    else
        Potty_RefreshSettings()
        PottySettingsFrame:Show()
    end
end

-- ===== Settings UI =====

local sf = CreateFrame("Frame", "PottySettingsFrame", UIParent)
sf:Hide()
sf:SetWidth(500)
sf:SetHeight(340)
sf:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
sf:SetFrameStrata("HIGH")
sf:SetBackdrop({
    bgFile   = "Interface/DialogFrame/UI-DialogBox-Background",
    edgeFile = "Interface/DialogFrame/UI-DialogBox-Border",
    tile = true, tileSize = 32, edgeSize = 32,
    insets = { left = 11, right = 12, top = 12, bottom = 11 },
})
sf:SetMovable(true)
sf:EnableMouse(true)
sf:RegisterForDrag("LeftButton")
sf:SetScript("OnDragStart", function() this:StartMoving() end)
sf:SetScript("OnDragStop",  function() this:StopMovingOrSizing() end)

local titleText = sf:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
titleText:SetPoint("TOP", sf, "TOP", 0, -16)
titleText:SetText("Potty Settings")

local closeBtn = CreateFrame("Button", nil, sf, "UIPanelCloseButton")
closeBtn:SetPoint("TOPRIGHT", sf, "TOPRIGHT", 2, 2)
closeBtn:SetScript("OnClick", function() sf:Hide() end)

-- Trim whitespace from a string (Lua 5.0 compatible)
local function Trim(s)
    s = string.gsub(s, "^%s+", "")
    s = string.gsub(s, "%s+$", "")
    return s
end

-- Creates a labelled list panel with add/remove controls.
-- anchorX, anchorY: offset from parent TOPLEFT (y is positive = distance down).
-- getList: function returning the live table to read/mutate.
-- Returns a Refresh function to call when the data changes externally.
local function MakeListSection(parent, sectionTitle, anchorX, anchorY, getList)
    local sel = nil
    local rowBtns = {}
    local COL_W = 200
    local ROW_H = 20

    -- Section label
    local lbl = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    lbl:SetPoint("TOPLEFT", parent, "TOPLEFT", anchorX, -anchorY)
    lbl:SetText(sectionTitle)

    -- Item rows (Frame + FontString; avoids Button API differences in 1.12)
    for i = 1, MAX_ROWS do
        local row = CreateFrame("Frame", nil, parent)
        row:SetWidth(COL_W)
        row:SetHeight(ROW_H)
        row:SetPoint("TOPLEFT", parent, "TOPLEFT", anchorX, -(anchorY + 20 + (i - 1) * ROW_H))
        row:EnableMouse(true)

        local hlTex = row:CreateTexture(nil, "BACKGROUND")
        hlTex:SetAllPoints()
        hlTex:SetTexture("Interface/QuestFrame/UI-QuestTitleHighlight")
        hlTex:SetBlendMode("ADD")
        hlTex:SetAlpha(0.25)
        hlTex:Hide()
        row:SetScript("OnEnter", function() hlTex:Show() end)
        row:SetScript("OnLeave", function() hlTex:Hide() end)

        local selBg = row:CreateTexture(nil, "BACKGROUND")
        selBg:SetAllPoints()
        selBg:SetTexture("Interface/QuestFrame/UI-QuestTitleHighlight")
        selBg:SetBlendMode("ADD")
        selBg:SetAlpha(0.5)
        selBg:Hide()
        row.selBg = selBg

        local txt = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        txt:SetPoint("LEFT", row, "LEFT", 2, 0)
        txt:SetWidth(COL_W - 4)
        txt:SetJustifyH("LEFT")
        row.txt = txt

        rowBtns[i] = row
    end

    -- Edit box for typing a new item name
    local editBox = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    editBox:SetWidth(COL_W - 4)
    editBox:SetHeight(18)
    editBox:SetPoint("TOPLEFT", parent, "TOPLEFT", anchorX + 2, -(anchorY + 24 + MAX_ROWS * ROW_H))
    editBox:SetAutoFocus(false)
    editBox:SetMaxLetters(60)
    editBox:SetFontObject("GameFontHighlightSmall")

    -- Add button
    local addBtn = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    addBtn:SetWidth(70)
    addBtn:SetHeight(22)
    addBtn:SetPoint("TOPLEFT", parent, "TOPLEFT", anchorX, -(anchorY + 48 + MAX_ROWS * ROW_H))
    addBtn:SetText("Add")

    -- Remove button
    local remBtn = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    remBtn:SetWidth(70)
    remBtn:SetHeight(22)
    remBtn:SetPoint("TOPLEFT", parent, "TOPLEFT", anchorX + 74, -(anchorY + 48 + MAX_ROWS * ROW_H))
    remBtn:SetText("Remove")

    local function Refresh()
        local list = getList()
        local total = table.getn(list)
        -- Deselect if selection is now out of range
        if sel and sel > total then sel = nil end
        for i = 1, MAX_ROWS do
            if i <= total then
                rowBtns[i].txt:SetText(i .. ". " .. list[i])
                rowBtns[i]:Show()
                if i == sel then
                    rowBtns[i].selBg:Show()
                else
                    rowBtns[i].selBg:Hide()
                end
            else
                rowBtns[i].txt:SetText("")
                rowBtns[i]:Hide()
                rowBtns[i].selBg:Hide()
            end
        end
    end

    for i = 1, MAX_ROWS do
        local capturedI = i
        rowBtns[i]:SetScript("OnMouseDown", function()
            local list = getList()
            if capturedI <= table.getn(list) then
                -- Toggle selection
                if sel == capturedI then
                    sel = nil
                else
                    sel = capturedI
                end
                Refresh()
            end
        end)
    end

    addBtn:SetScript("OnClick", function()
        local text = Trim(editBox:GetText())
        if string.len(text) == 0 then return end
        local list = getList()
        if table.getn(list) >= MAX_ROWS then
            DEFAULT_CHAT_FRAME:AddMessage("|cffff9900Potty:|r List is full (max " .. MAX_ROWS .. " items).")
            return
        end
        table.insert(list, text)
        editBox:SetText("")
        editBox:ClearFocus()
        sel = nil
        Refresh()
    end)

    -- Also allow pressing Enter in the edit box to add
    editBox:SetScript("OnEnterPressed", function()
        addBtn:Click()
    end)

    remBtn:SetScript("OnClick", function()
        if not sel then return end
        local list = getList()
        table.remove(list, sel)
        sel = nil
        Refresh()
    end)

    return Refresh
end

-- ===== Initialization =====

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("VARIABLES_LOADED")
eventFrame:SetScript("OnEvent", function()
    Potty_Init()
    -- Build list sections now that PottyDB is available
    refreshHeal = MakeListSection(sf, "Heal Items", 16,  42, function() return PottyDB.healItems end)
    refreshMana = MakeListSection(sf, "Mana Items", 256, 42, function() return PottyDB.manaItems end)
end)
