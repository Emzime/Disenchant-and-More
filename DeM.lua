-- DeM: one key per spell, no macro, no action bar.
-- Hover an item in your bags (or in the trade window) and press:
--   * key 1 -> class spell on the item:
--              Mage  = Comprehend Scroll
--              Rogue = Pick Lock (for lockboxes)
--   * key 2 -> Disenchant on the item (profession, any class)
-- No modifier detection: works with mice that turn Shift+Numpad0 into Insert.

-- Spell names per client language (one secure button and one binding each).
-- An entry can be a plain spell name, or a table of spells by class
-- (class file names: MAGE, ROGUE, ...). Add your language if it is missing.
local SPELLS_BY_LOCALE = {
    enUS = {
        { MAGE = "Comprehend Scroll", ROGUE = "Pick Lock" },
        "Disenchant",
    },
    frFR = {
        { MAGE = "Compréhension de parchemin", ROGUE = "Crochetage" },
        "Désenchanter",
    },
}
SPELLS_BY_LOCALE.enGB = SPELLS_BY_LOCALE.enUS

local LOCALE = GetLocale and GetLocale() or "enUS"
local SPELLS = SPELLS_BY_LOCALE[LOCALE] or SPELLS_BY_LOCALE.enUS

-- Interface texts
local TEXTS = {
    enUS = { hovered = " on hovered item", combat = "not possible in combat" },
    frFR = { hovered = " sur l'objet survolé", combat = "impossible en combat" },
}
local T = TEXTS[LOCALE] or TEXTS.enUS

-- Returns the spell of entry i for the player's class, or nil
local function GetSpell(i)
    local entry = SPELLS[i]
    if type(entry) == "table" then
        local _, class = UnitClass("player")
        return class and entry[class]
    end
    return entry
end

-- Readable name of entry i (player's class spell, or all class spells)
local function GetSpellLabel(i)
    local spell = GetSpell(i)
    if spell then return spell end
    local names = {}
    for _, name in pairs(SPELLS[i]) do names[#names + 1] = name end
    table.sort(names)
    return table.concat(names, " / ")
end

-- Keybinding menu labels
BINDING_HEADER_DEM = "DeM"
for i in ipairs(SPELLS) do
    _G["BINDING_NAME_CLICK DeMKey" .. i .. ":LeftButton"] = GetSpellLabel(i) .. T.hovered
end

local debug = false
local function Print(...)
    if debug then print("|cff33ff99DeM:|r", ...) end
end

-- Returns the frame currently under the mouse cursor (new and old API)
local function GetFocus()
    if GetMouseFoci then
        return GetMouseFoci()[1]
    elseif GetMouseFocus then
        return GetMouseFocus()
    end
end

-- Returns bag, slot of a bag item button, or nil
local function GetBagSlot(b)
    if not b.GetID then return end
    local slot = b:GetID()
    local bag
    if b.GetBagID then
        bag = b:GetBagID()
    elseif b.GetParent then
        -- Fallback for old bag frames: only trust a parent that is a bag/container
        local parent = b:GetParent()
        local pname = parent and parent.GetName and parent:GetName()
        if pname and (pname:find("Container") or pname:find("Bag")) and parent.GetID then
            bag = parent:GetID()
        end
    end
    if bag and slot and slot > 0 then return bag, slot end
end

-- Returns the name of the trade window item button under the cursor, or nil
-- (e.g. the "Will not be traded" slot: TradeRecipientItem7ItemButton)
local function GetTradeButton(b)
    if not (TradeFrame and TradeFrame:IsShown() and b.GetName) then return end
    local name = b:GetName()
    if not name then return end
    local base = name:match("^(Trade%a+Item%d+)ItemButton$") or name:match("^(Trade%a+Item%d+)$")
    if base and _G[base .. "ItemButton"] then return base .. "ItemButton" end
end

-- Returns the macro line that targets the hovered item, or nil:
--   bag item   -> "/use <bag> <slot>"
--   trade slot -> "/click <trade item button>"
local function GetHoveredTarget()
    local b = GetFocus()
    if not b then return end
    local trade = GetTradeButton(b)
    if trade then return "/click " .. trade end
    local bag, slot = GetBagSlot(b)
    if bag then return "/use " .. bag .. " " .. slot end
end

-- Creates a hidden secure button that casts spell entry i on the hovered item
local function CreateKeyButton(name, i)
    local f = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
    f:SetAttribute("type", "macro")
    f:SetAttribute("macrotext", "")
    f:RegisterForClicks("AnyUp", "AnyDown")

    -- Runs (insecure) just before the secure action: builds the macro text
    f:SetScript("PreClick", function(self, button, down)
        if InCombatLockdown() then return end

        -- Only act once per key press, on the phase the game uses for actions
        if (down and true or false) ~= GetCVarBool("ActionButtonUseKeyDown") then
            self:SetAttribute("macrotext", "")
            return
        end

        local spell = GetSpell(i)
        if not spell then
            self:SetAttribute("macrotext", "")
            Print(name, "pressed, but your class has no spell for this key")
            return
        end

        local target = GetHoveredTarget()
        if not target then
            self:SetAttribute("macrotext", "")
            Print(name, "pressed, but no bag or trade item under the mouse")
            return
        end

        self:SetAttribute("macrotext", "/cast " .. spell .. "\n" .. target)
        Print(name, "->", spell, "|", target)
    end)
end

for i in ipairs(SPELLS) do
    CreateKeyButton("DeMKey" .. i, i)
end

-- Binds the given keys in order: 1st key -> entry 1, 2nd -> entry 2
local function BindKeys(keys)
    if InCombatLockdown() then
        print("|cff33ff99DeM:|r " .. T.combat)
        return
    end
    local report = {}
    for i, key in ipairs(keys) do
        if SPELLS[i] then
            key = key:upper()
            SetBinding(key, "CLICK DeMKey" .. i .. ":LeftButton")
            report[#report + 1] = key .. " = " .. GetSpellLabel(i)
        end
    end
    SaveBindings(GetCurrentBindingSet())
    print("|cff33ff99DeM:|r " .. table.concat(report, ", "))
end

-- Debug: prints the name of every key pressed (to find what the mouse sends)
local keyWatcher = CreateFrame("Frame")
keyWatcher:SetPropagateKeyboardInput(true)
keyWatcher:SetScript("OnKeyDown", function(_, key) Print("key pressed:", key) end)
keyWatcher:EnableKeyboard(false)

-- /dem                 : toggle debug messages (also shows pressed key names)
-- /dem bind K1 [K2]    : bind K1 (class spell) and K2 (Disenchant)
SLASH_DEM1 = "/dem"
SlashCmdList.DEM = function(msg)
    local cmd, rest = msg:match("^(%S*)%s*(.-)%s*$")
    if cmd == "bind" and rest ~= "" then
        local keys = {}
        for key in rest:gmatch("%S+") do keys[#keys + 1] = key end
        BindKeys(keys)
    else
        debug = not debug
        if not InCombatLockdown() then keyWatcher:EnableKeyboard(debug) end
        print("|cff33ff99DeM:|r debug " .. (debug and "ON" or "OFF"))
    end
end
