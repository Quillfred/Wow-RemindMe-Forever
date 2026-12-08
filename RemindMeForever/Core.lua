-- RemindMe Forever: shows an icon on screen when something needs your attention.
-- Core: saved settings, the icon display, event dispatch and slash commands.
-- Individual alerts live in Alerts.lua and register themselves via ns.RegisterAlert.

local ADDON, ns = ...

local PREFIX = "|cff8888ffRemindMe|r: "

local defaults = {
    point = { "CENTER", "CENTER", 0, 150 },
    iconSize = 64,      -- used when not matching the Cooldown Manager
    matchCooldownManager = true,
    minimap = { hide = false, angle = 215 },
    -- Damage numbers added to spell tooltips (Tooltips.lua).
    tooltips = { enabled = true, dps = true, perCast = true, perMana = true },
    alerts = {}, -- per-alert settings, filled from each alert's own defaults
}

ns.alerts = {}       -- ordered list of registered alerts
ns.alertsByKey = {}

local db
local unlocked = false
local testMode = false

local function Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. msg)
end
ns.Print = Print

local function CopyDefaults(src, dst)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            CopyDefaults(v, dst[k])
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
    return dst
end

---------------------------------------------------------------------------
-- Compatibility: this client mixes Classic and modern APIs, and some old
-- globals have moved into C_ namespaces. Always go through these helpers.
---------------------------------------------------------------------------
function ns.GetItemCount(itemID)
    if C_Item and C_Item.GetItemCount then
        local ok, n = pcall(C_Item.GetItemCount, itemID)
        if ok and n then return n end
    end
    if GetItemCount then
        local ok, n = pcall(GetItemCount, itemID)
        if ok and n then return n end
    end
    return 0
end

-- Does the player (or with isPet, the current pet) know this spell?
function ns.IsSpellKnown(spellID, isPet)
    local banks = Enum and Enum.SpellBookSpellBank
    if C_SpellBook and C_SpellBook.IsSpellKnown then
        local bank = banks and (isPet and banks.Pet or banks.Player)
        local ok, known = pcall(C_SpellBook.IsSpellKnown, spellID, bank)
        if ok and known then return true end
    end
    if IsSpellKnown then
        local ok, known = pcall(IsSpellKnown, spellID, isPet and true or false)
        if ok and known then return true end
    end
    if not isPet then
        if IsPlayerSpell then
            local ok, known = pcall(IsPlayerSpell, spellID)
            if ok and known then return true end
        end
        if C_SpellBook and C_SpellBook.IsSpellInSpellBook then
            local ok, known = pcall(C_SpellBook.IsSpellInSpellBook, spellID)
            if ok and known then return true end
        end
    end
    return false
end

---------------------------------------------------------------------------
-- Spell helpers (work on both old GetSpellInfo and newer C_Spell APIs)
---------------------------------------------------------------------------
function ns.SpellNameAndIcon(spellID)
    if C_Spell and C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(spellID)
        if info then return info.name, info.iconID end
    end
    if GetSpellInfo then
        local name, _, icon = GetSpellInfo(spellID)
        return name, icon
    end
end

-- A spell's description text ("Corrupts the target, causing 309 Shadow damage...").
function ns.SpellDescription(spellID)
    if C_Spell and C_Spell.GetSpellDescription then
        local ok, desc = pcall(C_Spell.GetSpellDescription, spellID)
        if ok and desc ~= nil then return desc end
    end
    if GetSpellDescription then
        local ok, desc = pcall(GetSpellDescription, spellID)
        if ok then return desc end
    end
end

-- Cast time in milliseconds (0 for instants and channels). Includes talents.
function ns.SpellCastTimeMs(spellID)
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, spellID)
        if ok and info then return info.castTime end
    end
    if GetSpellInfo then
        local ok, _, _, _, castTime = pcall(GetSpellInfo, spellID)
        if ok then return castTime end
    end
end

-- Mana cost, or nil when the spell costs no mana (health, nothing, unknown).
-- Returns false instead when the game hides the value (secret).
function ns.SpellManaCost(spellID)
    local getCost = (C_Spell and C_Spell.GetSpellPowerCost) or GetSpellPowerCost
    if not getCost then return nil end
    local ok, costs = pcall(getCost, spellID)
    if not ok or type(costs) ~= "table" then return nil end
    local MANA = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0
    for _, c in ipairs(costs) do
        if ns.IsSecret(c) or ns.IsSecret(c.type) or ns.IsSecret(c.cost) then return false end
        if c.type == MANA or c.name == "MANA" then return c.cost end
    end
    return nil
end

-- Finds the given spell (any rank) on the pet action bar.
-- Returns slot index and the texture the game itself uses for that button.
function ns.FindPetActionSlot(spellIDs)
    if not UnitExists("pet") or not GetPetActionInfo then return nil end
    local ids = {}
    for _, id in ipairs(spellIDs) do ids[id] = true end
    local wantName = ns.SpellNameAndIcon(spellIDs[1])
    for i = 1, (NUM_PET_ACTION_SLOTS or 10) do
        local r = { GetPetActionInfo(i) }
        local name = r[1]
        -- Classic returns (name, texture, isToken, ..., spellID); very old clients
        -- had (name, subtext, texture, ...). Pick whichever looks like a texture.
        local tex, spellID
        if type(r[2]) == "number" or (type(r[2]) == "string" and r[2]:find("[\\/]")) then
            tex, spellID = r[2], r[7]
        else
            tex, spellID = r[3], r[8]
        end
        if (spellID and ids[spellID]) or (name and name == wantName) then
            return i, tex
        end
    end
end

-- Short key text like the action bars show: CTRL-6 -> C6, SHIFT-BUTTON4 -> SM4.
function ns.ShortKey(key)
    if not key then return nil end
    key = key:upper()
    key = key:gsub("CTRL%-", "C"):gsub("SHIFT%-", "S"):gsub("ALT%-", "A"):gsub("META%-", "M")
    key = key:gsub("MOUSEWHEELUP", "MWU"):gsub("MOUSEWHEELDOWN", "MWD")
    key = key:gsub("MIDDLEMOUSE", "M3"):gsub("BUTTON", "M")
    key = key:gsub("NUMPADPLUS", "N+"):gsub("NUMPADMINUS", "N-"):gsub("NUMPAD", "N")
    key = key:gsub("SPACE", "Sp"):gsub("CAPSLOCK", "Caps")
    return key
end

-- Key bound to pet action bar slot i (Blizzard bars, plus Bartender / ElvUI pet bars).
function ns.PetSlotHotkey(slot)
    if not slot or not GetBindingKey then return nil end
    local key = GetBindingKey("BONUSACTIONBUTTON" .. slot)
        or GetBindingKey("CLICK BT4PetButton" .. slot .. ":LeftButton")
        or GetBindingKey("CLICK ElvUI_BarPetButton" .. slot .. ":LeftButton")
    return ns.ShortKey(key)
end

---------------------------------------------------------------------------
-- Player action bars: find a spell (placed directly or via a macro) and
-- read the key bound to that button.
---------------------------------------------------------------------------
local MAX_ACTION_SLOT = 180

-- Action bar API: old globals on Classic, C_ActionBar on modern clients.
local function ActionAPI(name)
    return _G[name] or (C_ActionBar and C_ActionBar[name])
end
local function A_GetActionInfo(slot)
    local f = ActionAPI("GetActionInfo")
    if not f then return nil end
    local ok, a, b, c = pcall(f, slot)
    if ok then return a, b, c end
end
local function A_HasAction(slot)
    local f = ActionAPI("HasAction")
    if f then
        local ok, r = pcall(f, slot)
        if ok then return r end
    end
    return A_GetActionInfo(slot) ~= nil
end
local function A_GetActionTexture(slot)
    local f = ActionAPI("GetActionTexture")
    if not f then return nil end
    local ok, t = pcall(f, slot)
    if ok then return t end
end
ns.A_GetActionInfo, ns.A_HasAction, ns.A_GetActionTexture = A_GetActionInfo, A_HasAction, A_GetActionTexture
function ns.ActionAPIStatus()
    local function where(name)
        if _G[name] then return "global" end
        if C_ActionBar and C_ActionBar[name] then return "C_ActionBar" end
        return "MISSING"
    end
    return ("HasAction=%s GetActionInfo=%s GetActionTexture=%s GetMacroSpell=%s"):format(
        where("HasAction"), where("GetActionInfo"), where("GetActionTexture"),
        GetMacroSpell and "global" or "MISSING")
end

local function SpellMatches(spellID, ids, wantName)
    if type(spellID) ~= "number" or ns.IsSecret(spellID) then return false end
    if ids[spellID] then return true end
    return wantName ~= nil and ns.SpellNameAndIcon(spellID) == wantName
end

-- Does action slot `slot` cast one of our spells? Handles both macro formats:
--   modern clients: GetActionInfo returns ("macro", <spell the macro casts now>, "spell")
--   classic clients: GetActionInfo returns ("macro", <macro index>)
-- and, as a last resort, a macro whose icon is the spell's icon (#showtooltip).
local function ActionMatches(slot, ids, wantName, icons)
    if not A_HasAction(slot) then return false end
    local kind, id, subType = A_GetActionInfo(slot)
    if kind == "spell" then
        return SpellMatches(id, ids, wantName)
    elseif kind == "macro" then
        if subType ~= "item" and SpellMatches(id, ids, wantName) then return true end
        if GetMacroSpell then
            local ok, spellID = pcall(GetMacroSpell, id)
            if ok and SpellMatches(spellID, ids, wantName) then return true end
        end
        if icons then
            local tex = A_GetActionTexture(slot)
            if tex and not ns.IsSecret(tex) and icons[tex] then return true end
        end
    end
    return false
end

-- Icons of the given spells, for matching macros by icon.
local function SpellIcons(spellIDs)
    local icons = {}
    for _, id in ipairs(spellIDs) do
        local _, icon = ns.SpellNameAndIcon(id)
        if icon then icons[icon] = true end
    end
    return icons
end

-- Binding commands that can trigger action slot `slot`: Blizzard bars
-- first, then Bartender4, ElvUI and Dominos.
local function ActionSlotBindings(slot)
    local list = {}
    local function add(cmd) list[#list + 1] = cmd end
    local n = (slot - 1) % 12 + 1
    if slot <= 12 then add("ACTIONBUTTON" .. slot)
    elseif slot <= 24 then -- page 2 of the main bar has no keys of its own
    elseif slot <= 36 then add("MULTIACTIONBAR3BUTTON" .. n)  -- right bar
    elseif slot <= 48 then add("MULTIACTIONBAR4BUTTON" .. n)  -- right bar 2
    elseif slot <= 60 then add("MULTIACTIONBAR2BUTTON" .. n)  -- bottom right
    elseif slot <= 72 then add("MULTIACTIONBAR1BUTTON" .. n)  -- bottom left
    elseif slot >= 145 and slot <= 156 then add("MULTIACTIONBAR5BUTTON" .. n)
    elseif slot >= 157 and slot <= 168 then add("MULTIACTIONBAR6BUTTON" .. n)
    elseif slot >= 169 and slot <= 180 then add("MULTIACTIONBAR7BUTTON" .. n)
    end
    add("CLICK BT4Button" .. slot .. ":Keybind")
    add("CLICK BT4Button" .. slot .. ":LeftButton")
    add("ELVUIBAR" .. math.ceil(slot / 12) .. "BUTTON" .. n)
    add("CLICK DominosActionButton" .. slot .. ":HOTKEY")
    return list
end

function ns.ActionSlotHotkey(slot)
    if not GetBindingKey then return nil end
    for _, cmd in ipairs(ActionSlotBindings(slot)) do
        local key = GetBindingKey(cmd)
        if key then return ns.ShortKey(key) end
    end
end

---------------------------------------------------------------------------
-- Finding the on-screen button for a spell, from any action bar addon
-- (Blizzard, Bartender4, ElvUI, Dominos, EllesmereUI, ...). Rather than
-- knowing every addon, we walk all visible buttons, work out what each one
-- casts, and read the keybind text the button itself displays.
---------------------------------------------------------------------------
local RANGE_DOT = RANGE_INDICATOR or "\226\151\143" -- the grey dot shown when unbound

local function ButtonHotkeyText(btn)
    local hk = btn.HotKey or btn.hotKey or btn.Hotkey
    if not hk then
        local name = btn:GetName()
        hk = name and _G[name .. "HotKey"]
    end
    if hk and hk.GetText then
        local shown = hk:IsShown()
        if ns.IsSecret(shown) or not shown then return nil end
        local t = hk:GetText()
        if t and not ns.IsSecret(t) and t ~= "" and t ~= RANGE_DOT then return t end
    end
end

local function ButtonHasHotkeyRegion(btn)
    if btn.HotKey or btn.hotKey or btn.Hotkey then return true end
    local name = btn:GetName()
    return name ~= nil and _G[name .. "HotKey"] ~= nil
end

local function ButtonBindingKey(btn)
    if not GetBindingKey then return nil end
    local name = btn:GetName()
    if name then
        for _, suffix in ipairs({ ":LeftButton", ":Keybind", ":HOTKEY", "" }) do
            local key = GetBindingKey("CLICK " .. name .. suffix)
            if key then return ns.ShortKey(key) end
        end
    end
    local cmd = btn.commandName or btn.bindingAction or (btn.config and btn.config.keyBoundTarget)
    if type(cmd) == "string" then
        local key = GetBindingKey(cmd)
        if key then return ns.ShortKey(key) end
    end
end

-- What a button casts: "action", slot | "spell", spellID | "macro", id | "pet", index
local function ButtonAction(btn)
    -- LibActionButton (used by Bartender4, ElvUI and many UI suites)
    local S = ns.IsSecret
    local st, sa = btn._state_type, btn._state_action
    if st and sa and not S(st) and not S(sa) then
        return st, sa
    end
    local name = btn:GetName()
    if S(name) then return nil end
    local petIndex = name and name:match("Pet.-Button(%d+)$")
    if petIndex then return "pet", tonumber(petIndex) end
    local action = btn.action
    if not S(action) and type(action) == "number" then return "action", action end
    local ok, attr = pcall(btn.GetAttribute, btn, "action")
    if ok and not S(attr) and type(attr) == "number" then return "action", attr end
end

local function ButtonTexture(btn)
    local icon = btn.icon or btn.Icon
    if not icon then
        local name = btn:GetName()
        icon = name and _G[name .. "Icon"]
    end
    return icon and icon.GetTexture and icon:GetTexture()
end

-- Calls fn(btn) for every visible button on screen; stops when fn returns true.
local function ForEachVisibleButton(fn)
    if not EnumerateFrames then return end
    local f = EnumerateFrames()
    while f do
        local ok, stop = pcall(function()
            -- Some frames (protected/forbidden ones) give secret answers in
            -- Forever; testing those is blocked and logged as taint, so skip them.
            if f.IsForbidden then
                local forbidden = f:IsForbidden()
                if ns.IsSecret(forbidden) or forbidden then return end
            end
            local t = f:GetObjectType()
            if ns.IsSecret(t) or (t ~= "CheckButton" and t ~= "Button") then return end
            local visible = f:IsVisible()
            if ns.IsSecret(visible) or not visible then return end
            return fn(f)
        end)
        if ok and stop then return end
        f = EnumerateFrames(f)
    end
end

-- Texture and keybind for a spell. A visible button showing a keybind wins;
-- otherwise fall back to binding lookups by action slot and the pet bar.
-- Cached until bars or bindings change (see BUTTON_EVENTS below).
local buttonCache = {}
function ns.SpellButtonInfo(spellIDs)
    local cached = buttonCache[spellIDs]
    if cached and (cached.key or GetTime() < cached.retryAt) then
        return cached.tex, cached.key
    end

    local ids = {}
    for _, id in ipairs(spellIDs) do ids[id] = true end
    local wantName = ns.SpellNameAndIcon(spellIDs[1])
    local icons = SpellIcons(spellIDs)
    local function isOurSpell(spellID)
        return SpellMatches(spellID, ids, wantName)
    end
    local petSlot, petTex = ns.FindPetActionSlot(spellIDs)
    local tex, key

    -- 1) Visible buttons from any bar addon.
    ForEachVisibleButton(function(btn)
        local kind, value = ButtonAction(btn)
        local match = false
        if kind == "action" then
            match = ActionMatches(value, ids, wantName, icons)
        elseif kind == "spell" then
            match = isOurSpell(value)
        elseif kind == "macro" then
            match = isOurSpell(value)
            if not match and GetMacroSpell then
                local ok, spellID = pcall(GetMacroSpell, value)
                match = ok and isOurSpell(spellID) or false
            end
        elseif kind == "pet" then
            match = petSlot ~= nil and value == petSlot
        end
        -- Fallback: an action-style button (it has a keybind label) showing
        -- the spell's icon, e.g. a macro using #showtooltip.
        if not match and kind ~= "pet" then
            local bt = ButtonTexture(btn)
            if bt and not ns.IsSecret(bt) and icons[bt] and ButtonHasHotkeyRegion(btn) then
                match = true
            end
        end
        if not match then return false end
        tex = tex or ButtonTexture(btn) or (kind == "pet" and petTex) or nil
        key = ButtonHotkeyText(btn) or ButtonBindingKey(btn)
            or (kind == "action" and ns.ActionSlotHotkey(value))
            or (kind == "pet" and ns.PetSlotHotkey(value)) or nil
        if key then
            tex = ButtonTexture(btn) or tex
            return true
        end
    end)

    -- 2) Action slots on bars that aren't visible (binding lookup only).
    if not key and ActionAPI("GetActionInfo") then
        for slot = 1, MAX_ACTION_SLOT do
            if ActionMatches(slot, ids, wantName, icons) then
                tex = tex or A_GetActionTexture(slot)
                key = ns.ActionSlotHotkey(slot)
                if key then break end
            end
        end
    end

    -- 3) The pet bar.
    if not key and petSlot then
        tex = tex or petTex
        key = ns.PetSlotHotkey(petSlot)
    end

    -- If nothing was found, bar addons may not have drawn their keybinds
    -- yet, so look again in a few seconds.
    buttonCache[spellIDs] = { tex = tex, key = key, retryAt = GetTime() + 5 }
    return tex, key
end

---------------------------------------------------------------------------
-- Items on action bars (e.g. a Spellstone), found the same way as spells.
---------------------------------------------------------------------------
function ns.ItemIcon(itemID)
    if C_Item and C_Item.GetItemIconByID then
        local ok, icon = pcall(C_Item.GetItemIconByID, itemID)
        if ok and icon then return icon end
    end
    if GetItemIcon then
        local ok, icon = pcall(GetItemIcon, itemID)
        if ok then return icon end
    end
end

function ns.ItemName(itemID)
    if C_Item and C_Item.GetItemNameByID then
        local ok, name = pcall(C_Item.GetItemNameByID, itemID)
        if ok and name then return name end
    end
    if GetItemInfo then
        local ok, name = pcall(GetItemInfo, itemID)
        if ok then return name end
    end
end

local function ItemIDFrom(v)
    if ns.IsSecret(v) then return nil end
    if type(v) == "number" then return v end
    if type(v) == "string" then return tonumber(v:match("item:(%d+)") or v) end
end

-- Does action slot `slot` hold one of these items (directly or via a macro)?
local function ItemActionMatches(slot, ids, names, icons)
    if not A_HasAction(slot) then return false end
    local kind, id = A_GetActionInfo(slot)
    if ns.IsSecret(kind) or ns.IsSecret(id) then return false end
    if kind == "item" then
        local itemID = ItemIDFrom(id)
        return itemID ~= nil and ids[itemID] == true
    elseif kind == "macro" then
        if GetMacroItem then
            local ok, name, link = pcall(GetMacroItem, id)
            if ok then
                if name and not ns.IsSecret(name) and names[name] then return true end
                local itemID = link and ItemIDFrom(link)
                if itemID and ids[itemID] then return true end
            end
        end
        local tex = A_GetActionTexture(slot)
        if tex and not ns.IsSecret(tex) and icons[tex] then return true end
    end
    return false
end

-- Texture and keybind for an item on your bars (any bar addon). Same rules and
-- cache as ns.SpellButtonInfo; pass the same table each time.
function ns.ItemButtonInfo(itemIDs)
    local cached = buttonCache[itemIDs]
    if cached and (cached.key or GetTime() < cached.retryAt) then
        return cached.tex, cached.key
    end
    local ids, names, icons = {}, {}, {}
    for _, id in ipairs(itemIDs) do
        ids[id] = true
        local n = ns.ItemName(id)
        if n then names[n] = true end
        local icon = ns.ItemIcon(id)
        if icon then icons[icon] = true end
    end
    local tex, key

    -- 1) Visible buttons from any bar addon.
    ForEachVisibleButton(function(btn)
        local kind, value = ButtonAction(btn)
        local match = false
        if kind == "action" then
            match = ItemActionMatches(value, ids, names, icons)
        elseif kind == "item" then
            local itemID = ItemIDFrom(value)
            match = itemID ~= nil and ids[itemID] == true
        end
        if not match and kind ~= "pet" then
            local bt = ButtonTexture(btn)
            if bt and not ns.IsSecret(bt) and icons[bt] and ButtonHasHotkeyRegion(btn) then
                match = true
            end
        end
        if not match then return false end
        tex = tex or ButtonTexture(btn)
        key = ButtonHotkeyText(btn) or ButtonBindingKey(btn)
            or (kind == "action" and ns.ActionSlotHotkey(value)) or nil
        if key then
            tex = ButtonTexture(btn) or tex
            return true
        end
    end)

    -- 2) Action slots on bars that aren't visible (binding lookup only).
    if not key and ActionAPI("GetActionInfo") then
        for slot = 1, MAX_ACTION_SLOT do
            if ItemActionMatches(slot, ids, names, icons) then
                tex = tex or A_GetActionTexture(slot)
                key = ns.ActionSlotHotkey(slot)
                if key then break end
            end
        end
    end

    buttonCache[itemIDs] = { tex = tex, key = key, retryAt = GetTime() + 5 }
    return tex, key
end

---------------------------------------------------------------------------
-- Temporary weapon enchant on the main hand (oils, stones, Spellstone).
-- Returns { has, msLeft, id, tooltipName } or nil when the game won't say.
-- tooltipName is only read when there is an enchant but no enchant ID: the
-- weapon tooltip's line starting with "Spellstone", or "" when there's none.
---------------------------------------------------------------------------
local function EnchantFromTooltip()
    if not (C_TooltipInfo and C_TooltipInfo.GetInventoryItem) then return nil end
    local ok, data = pcall(C_TooltipInfo.GetInventoryItem, "player", 16)
    if not ok or type(data) ~= "table" or type(data.lines) ~= "table" then return nil end
    for _, line in ipairs(data.lines) do
        local txt = line.leftText
        if ns.IsSecret(txt) then return nil end
        if type(txt) == "string" and txt:find("^Spellstone") then return txt end
    end
    return ""
end

function ns.MainHandEnchant()
    local has, ms, charges, id
    local done = false
    if C_PaperDollInfo and C_PaperDollInfo.GetTemporaryEnchantmentInfo then
        local r = { pcall(C_PaperDollInfo.GetTemporaryEnchantmentInfo) }
        if r[1] then
            local t = r[2]
            if type(t) == "table" and not ns.IsSecret(t) then
                has, ms, charges, id = t.hasMainHandEnchant, t.mainHandExpiration,
                    t.mainHandCharges, t.mainHandEnchantID
            else
                has, ms, charges, id = r[2], r[3], r[4], r[5]
            end
            done = true
        end
    end
    if not done and GetWeaponEnchantInfo then
        local r = { pcall(GetWeaponEnchantInfo) }
        if r[1] then
            has, ms, charges, id = r[2], r[3], r[4], r[5]
            done = true
        end
    end
    if not done then return nil end
    if ns.IsSecret(has) or ns.IsSecret(ms) or ns.IsSecret(id) then return nil end
    local info = { has = has and true or false, msLeft = ms, id = id }
    if info.has and type(id) ~= "number" then info.tooltipName = EnchantFromTooltip() end
    return info
end

-- /rmf debug: print what the addon sees for these spells.
function ns.DebugSpellButtons(label, spellIDs)
    local P = ns.Print
    local ids = {}
    for _, id in ipairs(spellIDs) do ids[id] = true end
    local wantName, wantIcon = ns.SpellNameAndIcon(spellIDs[1])
    local icons = SpellIcons(spellIDs)
    P(("|cffffff00%s|r: spell %s name=%s icon=%s"):format(label, tostring(spellIDs[1]), tostring(wantName), tostring(wantIcon)))
    local found = 0
    for slot = 1, MAX_ACTION_SLOT do
        if A_HasAction(slot) then
            local kind, id, subType = A_GetActionInfo(slot)
            local tex = A_GetActionTexture(slot)
            local macroSpell
            if kind == "macro" and GetMacroSpell then
                local ok, sid = pcall(GetMacroSpell, id)
                macroSpell = ok and sid or "err"
            end
            local hit = ActionMatches(slot, ids, wantName, icons)
            if hit or (tex and icons[tex]) or (kind == "macro") then
                found = found + 1
                if found <= 12 then
                    P(("  slot %d: %s id=%s sub=%s macroSpell=%s tex=%s match=%s key=%s"):format(
                        slot, tostring(kind), tostring(id), tostring(subType), tostring(macroSpell),
                        tostring(tex), tostring(hit), tostring((ns.ActionSlotHotkey(slot)))))
                end
            end
        end
    end
    if found == 0 then P("  no action slots with this spell or any macro") end
    local shown = 0
    ForEachVisibleButton(function(btn)
        local bt = ButtonTexture(btn)
        if bt and icons[bt] and shown < 6 then
            shown = shown + 1
            local kind, value = ButtonAction(btn)
            P(("  button %s: kind=%s value=%s hotkey=%s binding=%s"):format(
                tostring(btn:GetName()), tostring(kind), tostring(value),
                tostring((ButtonHotkeyText(btn))), tostring((ButtonBindingKey(btn)))))
        end
    end)
    if shown == 0 then P("  no visible button shows this spell's icon") end
    buttonCache[spellIDs] = nil
    local tex, key = ns.SpellButtonInfo(spellIDs)
    P(("  result: key=%s tex=%s"):format(tostring(key), tostring(tex)))
end

local BUTTON_EVENTS = {
    ACTIONBAR_SLOT_CHANGED = true, ACTIONBAR_PAGE_CHANGED = true, UPDATE_BINDINGS = true,
    PET_BAR_UPDATE = true, UNIT_PET = true, SPELLS_CHANGED = true, PLAYER_ENTERING_WORLD = true,
}

-- Does `unit` have a buff with one of these spell IDs (or this name)?
-- Returns true / false, or nil when the game hides the answer (secret values).
-- name may be one name or a list of names.
function ns.UnitHasBuff(unit, spellIDs, name)
    local ids = {}
    for _, id in ipairs(spellIDs) do ids[id] = true end
    local names = {}
    if type(name) == "table" then
        for _, n in ipairs(name) do names[n] = true end
    elseif name then
        names[name] = true
    end
    local unknown = false

    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        for i = 1, 40 do
            local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL")
            if not ok then unknown = true break end
            if aura == nil then break end
            if ns.IsSecret(aura) then unknown = true break end
            local sid, aname = aura.spellId, aura.name
            if ns.IsSecret(sid) or ns.IsSecret(aname) then
                unknown = true
            elseif ids[sid] or names[aname] then
                return true
            end
        end
        if unknown then return nil end
        return false
    end

    if UnitBuff then
        for i = 1, 40 do
            local ok, aname, _, _, _, _, _, _, _, _, sid = pcall(UnitBuff, unit, i)
            if not ok then return nil end
            if not aname then break end
            if ns.IsSecret(aname) or ns.IsSecret(sid) then
                unknown = true
            elseif ids[sid] or names[aname] then
                return true
            end
        end
        if unknown then return nil end
        return false
    end
    return nil
end

-- Spell ID for a spell name the player has (nil if unknown on this client).
function ns.SpellIDByName(name)
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, name)
        if ok and info and info.spellID then return info.spellID end
    end
    if GetSpellInfo then
        local ok, _, _, _, _, _, _, id = pcall(GetSpellInfo, name)
        if ok and id then return id end
    end
end

-- True if the player knows any of the given spell IDs.
function ns.PlayerKnowsSpell(spellIDs)
    for _, id in ipairs(spellIDs) do
        if ns.IsSpellKnown(id, false) then
            return true
        end
    end
    return false
end

-- True if the player has the talent (or spell) with this name, plus how it was
-- found. Tries the spellbook first, then the talent tree, since passive talents
-- aren't always findable by name as spells.
function ns.KnowsTalentByName(name)
    local id = ns.SpellIDByName(name)
    if id and ns.PlayerKnowsSpell({ id }) then return true, "spell " .. id end
    if GetNumTalentTabs and GetNumTalents and GetTalentInfo then
        local okTabs, tabs = pcall(GetNumTalentTabs)
        if okTabs and type(tabs) == "number" and not ns.IsSecret(tabs) then
            for tab = 1, tabs do
                local okN, n = pcall(GetNumTalents, tab)
                if okN and type(n) == "number" and not ns.IsSecret(n) then
                    for i = 1, n do
                        local ok, tname, _, _, _, rank = pcall(GetTalentInfo, tab, i)
                        if ok and tname == name and not ns.IsSecret(rank) and type(rank) == "number" then
                            if rank > 0 then return true, "talent tree, rank " .. rank end
                            return false, "talent tree, not taken"
                        end
                    end
                end
            end
        end
    end
    if id then return false, "spell " .. id .. " not known" end
    return false, "not found by name"
end

-- "Name-Realm" for per-character settings.
function ns.CharacterKey()
    return (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?")
end

-- True if the current pet has the given spell (any of the listed rank IDs).
function ns.PetHasSpell(spellIDs)
    if not UnitExists("pet") then return false end
    for _, id in ipairs(spellIDs) do
        if ns.IsSpellKnown(id, true) then return true end
    end
    -- Fallback: look for the spell on the pet action bar.
    return ns.FindPetActionSlot(spellIDs) ~= nil
end

-- Secret values: in combat the game hides some numbers (like health) from addons.
-- Addons may not compare or do math on them, only hand them to widgets.
function ns.IsSecret(v)
    return issecretvalue ~= nil and issecretvalue(v) == true
end

-- Health % (0-100) as a plain number, or nil if the game is hiding it right now.
function ns.UnitHealthPercent(unit)
    local cur, max = UnitHealth(unit), UnitHealthMax(unit)
    if ns.IsSecret(cur) or ns.IsSecret(max) then return nil end
    if not max or max <= 0 then return nil end
    return cur / max * 100
end

-- A curve that maps health fraction (0-1) to alpha: 1 at or below pct%, 0 above.
local thresholdCurves = {}
function ns.ThresholdAlphaCurve(pct)
    if not (C_CurveUtil and C_CurveUtil.CreateCurve) then return nil end
    local curve = thresholdCurves[pct]
    if not curve then
        curve = C_CurveUtil.CreateCurve()
        if Enum and Enum.LuaCurveType and Enum.LuaCurveType.Linear then
            curve:SetType(Enum.LuaCurveType.Linear)
        end
        local x = pct / 100
        curve:AddPoint(0, 1)
        curve:AddPoint(x, 1)
        curve:AddPoint(x + 0.001, 0)
        curve:AddPoint(1, 0)
        thresholdCurves[pct] = curve
    end
    return curve
end

-- Secret-safe low-health check. Returns:
--   "plain", pct          when health is readable (pct may be nil if unknown)
--   "curve", alpha, text  when hidden: alpha (usually secret) is 1 below the threshold
--                          and 0 above, text is a secret "NN%" string or nil
function ns.LowHealthState(unit, threshold)
    local pct = ns.UnitHealthPercent(unit)
    if pct then return "plain", pct end
    if not UnitHealthPercent then return "plain", nil end
    local curve = ns.ThresholdAlphaCurve(threshold)
    if not curve then return "plain", nil end
    local ok, alpha = pcall(UnitHealthPercent, unit, false, curve)
    if not ok or alpha == nil then return "plain", nil end
    local text
    local scale = CurveConstants and CurveConstants.ScaleTo100
    if scale then
        local ok2, p = pcall(UnitHealthPercent, unit, false, scale)
        if ok2 and p ~= nil then
            local ok3, t = pcall(string.format, "%d%%", p)
            if ok3 then text = t end
        end
    end
    return "curve", alpha, text
end

---------------------------------------------------------------------------
-- Display
---------------------------------------------------------------------------
local anchor = CreateFrame("Frame", "RemindMeForeverAnchor", UIParent)
anchor:SetMovable(true)
anchor:SetClampedToScreen(true)
anchor:RegisterForDrag("LeftButton")
anchor:SetScript("OnDragStart", anchor.StartMoving)
anchor:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint()
    db.point = { point, relPoint, x, y }
end)

anchor.bg = anchor:CreateTexture(nil, "BACKGROUND")
anchor.bg:SetAllPoints()
anchor.bg:SetColorTexture(0, 0.6, 1, 0.3)
anchor.label = anchor:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
anchor.label:SetPoint("BOTTOM", anchor, "TOP", 0, 2)
anchor.label:SetText("RemindMe: drag me, then /rmf lock")

-- Size of one Cooldown Manager icon, in UIParent units, or nil if there is none.
local VIEWERS = { "EssentialCooldownViewer", "UtilityCooldownViewer", "BuffIconCooldownViewer" }
local function CooldownManagerIconSize()
    local parentScale = UIParent:GetEffectiveScale()
    for _, name in ipairs(VIEWERS) do
        local viewer = _G[name]
        if viewer and viewer.GetChildren then
            for _, child in ipairs({ viewer:GetChildren() }) do
                local w = child.Icon and child:GetWidth()
                if w and not ns.IsSecret(w) and w > 1 then
                    return math.floor(w * child:GetEffectiveScale() / parentScale + 0.5)
                end
            end
        end
    end
end

local currentSize = 64
local function IconSize()
    if db.matchCooldownManager then
        local s = CooldownManagerIconSize()
        if s then return s end
    end
    return db.iconSize
end

local function ApplyLayout()
    currentSize = IconSize()
    local size = currentSize
    anchor:SetSize(size, size)
    anchor:ClearAllPoints()
    local p = db.point
    anchor:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    for _, alert in ipairs(ns.alerts) do
        if alert.icon then
            alert.icon:SetSize(size, size)
            ns.StyleIconText(alert.icon, size)
        end
    end
end

-- Fonts scale with the icon size.
function ns.StyleIconText(icon, size)
    icon.hotkey:SetFont(STANDARD_TEXT_FONT, math.max(10, math.floor(size * 0.28)), "OUTLINE")
    icon.text:SetFont(STANDARD_TEXT_FONT, math.max(9, math.floor(size * 0.24)), "OUTLINE")
    icon.text:SetWidth(size + 4)
end

-- Cooldown Manager artwork (modern clients). If the game doesn't have these
-- atlases we fall back to a plain thin dark outline.
local CDM_MASK_ATLAS = "UI-HUD-CoolDownManager-Mask"
local CDM_OVERLAY_ATLAS = "UI-HUD-CoolDownManager-IconOverlay"
local function AtlasExists(name)
    return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) ~= nil
end

local function CreateIcon(alert)
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetFrameStrata("HIGH")
    f:EnableMouse(false) -- never eats clicks
    f:Hide()

    f.tex = f:CreateTexture(nil, "ARTWORK")
    f.tex:SetAllPoints()

    if AtlasExists(CDM_MASK_ATLAS) and AtlasExists(CDM_OVERLAY_ATLAS) and f.CreateMaskTexture then
        -- Same shape and frame as the Cooldown Manager icons.
        local mask = f:CreateMaskTexture()
        mask:SetAtlas(CDM_MASK_ATLAS)
        mask:SetAllPoints(f.tex)
        f.tex:AddMaskTexture(mask)
        f.overlay = f:CreateTexture(nil, "OVERLAY")
        f.overlay:SetAtlas(CDM_OVERLAY_ATLAS)
        f.overlay:SetAllPoints()
    else
        -- Fallback: cropped icon with a 1px dark outline.
        f.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        f.border = f:CreateTexture(nil, "BACKGROUND")
        f.border:SetPoint("TOPLEFT", -1, 1)
        f.border:SetPoint("BOTTOMRIGHT", 1, -1)
        f.border:SetColorTexture(0, 0, 0, 1)
    end

    -- Keybind in the top-left corner, like the Cooldown Manager.
    f.hotkey = f:CreateFontString(nil, "OVERLAY", nil, 7)
    f.hotkey:SetPoint("TOPLEFT", f, "TOPLEFT", 3, -3)
    f.hotkey:SetJustifyH("LEFT")
    f.hotkey:SetTextColor(1, 1, 1)

    -- Short label under the icon, clipped to the icon's width so labels on
    -- neighbouring icons never overlap.
    f.text = f:CreateFontString(nil, "OVERLAY")
    f.text:SetPoint("TOP", f, "BOTTOM", 0, -2)
    f.text:SetWordWrap(false)
    f.text:SetJustifyH("CENTER")
    f.text:SetTextColor(1, 1, 1)

    f:SetSize(currentSize, currentSize)
    ns.StyleIconText(f, currentSize)
    alert.icon = f
    return f
end

-- Re-checks every alert and lays out the visible icons left-to-right.
local function Evaluate()
    if not db then return end
    local now = GetTime()
    local testing = unlocked or testMode
    local shown = 0
    if IconSize() ~= currentSize then ApplyLayout() end
    local size = currentSize
    local gap = math.max(2, math.floor(size * 0.1 + 0.5))

    -- Active icons fill slots from the left with no gaps. Icons whose visibility
    -- the game decides (secret alpha, e.g. pet HP in combat) go last, so one that
    -- is armed but invisible never leaves a hole in front of the others.
    local visible, hidden = {}, {}
    for _, alert in ipairs(ns.alerts) do
        local settings = db.alerts[alert.key]
        -- check() returns: active, label, alpha. alpha may be a secret value
        -- (game-hidden); the icon is then kept "armed" and the game decides
        -- whether it is visible.
        local active, label, alpha = false, nil, nil
        if testing then
            active = true
            label = type(alert.testLabel) == "function" and alert.testLabel(settings) or alert.testLabel
        elseif settings.enabled and (not alert.class or alert.class == ns.playerClass) then
            active, label, alpha = alert.check(settings)
        end
        local secret = alpha ~= nil and ns.IsSecret(alpha)
        if active and alpha ~= nil and not secret and alpha <= 0 then active = false end

        local icon = alert.icon or CreateIcon(alert)
        if active then
            local tex, hotkey
            if alert.display then tex, hotkey = alert.display(settings) end
            if not tex and alert.iconSpellID then
                local _
                _, tex = ns.SpellNameAndIcon(alert.iconSpellID)
            end
            icon.tex:SetTexture(tex or alert.iconTexture or 134400) -- 134400 = question mark
            icon.hotkey:SetText(hotkey or "")
            if not pcall(icon.text.SetText, icon.text, label or "") then icon.text:SetText("") end
            if secret then
                if not pcall(icon.SetAlpha, icon, alpha) then icon:SetAlpha(0) end
            else
                icon:SetAlpha(1)
            end
            if secret then
                hidden[#hidden + 1] = icon
            else
                visible[#visible + 1] = icon
            end
        else
            if icon:IsShown() then
                icon:Hide()
            end
        end
    end
    for _, list in ipairs({ visible, hidden }) do
        for _, icon in ipairs(list) do
            icon:ClearAllPoints()
            icon:SetPoint("LEFT", anchor, "LEFT", shown * (size + gap), 0)
            if not icon:IsShown() then icon:Show() end
            shown = shown + 1
        end
    end
end
ns.Evaluate = Evaluate

local function SetUnlocked(state)
    unlocked = state
    anchor:EnableMouse(state)
    if state then anchor:Show() else anchor:Hide() end
    Evaluate()
end

---------------------------------------------------------------------------
-- Alert registration
---------------------------------------------------------------------------
-- alert = {
--   key = "uniqueKey", name = "Shown in /rmf list",
--   class = "WARLOCK" (optional),
--   iconSpellID = 7812 (or iconTexture = fileID/path),
--   events = { "UNIT_HEALTH", ... }, unitEvents = { pet = { "UNIT_HEALTH" } },
--   defaults = { enabled = true, ... },
--   check = function(settings) return isActive, labelText end,  (keep labels short)
--   testLabel = "text" or function(settings) (optional, label shown in test mode),
--   display = function(settings) return texture, hotkeyText end (optional),
--   options = { { type = "toggle"|"slider", key = "settingKey", label = "...",
--                 min = 1, max = 99 }, ... } (optional, shown in the options window)
--   command = function(settings, args) ... end (optional, for /rmf <key> ...)
-- }
local eventFrame = CreateFrame("Frame")

local function SafeRegister(event, unit)
    if unit and eventFrame.RegisterUnitEvent then
        pcall(eventFrame.RegisterUnitEvent, eventFrame, event, unit)
    else
        pcall(eventFrame.RegisterEvent, eventFrame, event)
    end
end

function ns.RegisterAlert(alert)
    table.insert(ns.alerts, alert)
    ns.alertsByKey[alert.key:lower()] = alert
    if alert.slash then ns.alertsByKey[alert.slash:lower()] = alert end
    defaults.alerts[alert.key] = alert.defaults or { enabled = true }
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        RemindMeForeverDB = CopyDefaults(defaults, RemindMeForeverDB or {})
        db = RemindMeForeverDB
        db.sound = nil -- old setting, no longer used
        for _, alert in ipairs(ns.alerts) do
            if alert.migrate then alert.migrate(db.alerts[alert.key]) end
        end
        ns.db = db
        self:UnregisterEvent("ADDON_LOADED")
    elseif event == "PLAYER_LOGIN" then
        ns.playerClass = select(2, UnitClass("player"))
        ApplyLayout()
        SetUnlocked(false)
        for e in pairs(BUTTON_EVENTS) do SafeRegister(e) end
        for _, alert in ipairs(ns.alerts) do
            if not alert.class or alert.class == ns.playerClass then
                for _, e in ipairs(alert.events or {}) do SafeRegister(e) end
                for unit, list in pairs(alert.unitEvents or {}) do
                    for _, e in ipairs(list) do SafeRegister(e, unit) end
                end
            end
        end
        Evaluate()
        if ns.CreateMinimapButton then ns.CreateMinimapButton() end
        if ns.RegisterSettingsPanel then pcall(ns.RegisterSettingsPanel) end
    else
        if event == "SPELLS_CHANGED" and ns.RefreshOptions then ns.RefreshOptions() end
        if BUTTON_EVENTS[event] then
            wipe(buttonCache)
            if not self.recheckPending and C_Timer then
                self.recheckPending = true
                C_Timer.After(1, function()
                    self.recheckPending = false
                    wipe(buttonCache)
                    Evaluate()
                end)
            end
        end
        Evaluate()
    end
end)

---------------------------------------------------------------------------
-- Settings API (shared by slash commands and the options window)
---------------------------------------------------------------------------
local function Changed()
    Evaluate()
    if ns.RefreshOptions then ns.RefreshOptions() end
end
ns.NotifyChanged = Changed

function ns.IsUnlocked() return unlocked end
function ns.IsTestMode() return testMode end
function ns.CurrentIconSize() return currentSize end
function ns.CooldownManagerFound() return CooldownManagerIconSize() ~= nil end

function ns.SetUnlocked(state)
    SetUnlocked(state and true or false)
    Changed()
end

function ns.SetTestMode(state)
    testMode = state and true or false
    Changed()
end

function ns.SetMatchCooldownManager(state)
    db.matchCooldownManager = state and true or false
    ApplyLayout()
    Changed()
end

function ns.SetIconSize(n)
    db.iconSize = math.max(16, math.min(200, math.floor(n)))
    db.matchCooldownManager = false
    ApplyLayout()
    Changed()
end

function ns.SetAlertSetting(alert, key, value)
    db.alerts[alert.key][key] = value
    Changed()
end

function ns.ResetLayout()
    db.point = { unpack(defaults.point) }
    db.iconSize = defaults.iconSize
    db.matchCooldownManager = true
    ApplyLayout()
    Changed()
end

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
local function OnOff(rest, current)
    rest = (rest or ""):lower()
    if rest == "on" then return true elseif rest == "off" then return false end
    return not current
end

local function Help()
    Print("commands (/rmf or /remindme):")
    Print("  (no command)   - open the options window")
    Print("  unlock | lock  - move the icon position")
    Print("  test [on|off]  - show every alert icon until turned off")
    Print("  size match     - same size as Cooldown Manager icons (default)")
    Print("  size <16-200>  - fixed icon size")
    Print("  minimap on|off - show or hide the minimap button")
    Print("  reset          - reset position and size")
    Print("  list           - list alerts and their settings")
    Print("  why [alert]    - show why Demonic Sacrifice / Spellstone is or isn't up")
    for _, alert in ipairs(ns.alerts) do
        if alert.help then Print("  " .. alert.help) end
    end
end

SLASH_REMINDMEFOREVER1 = "/rmf"
SLASH_REMINDMEFOREVER2 = "/remindme"
SlashCmdList.REMINDMEFOREVER = function(msg)
    local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = (cmd or ""):lower()

    if cmd == "" or cmd == "options" or cmd == "config" then
        if ns.ToggleOptions then ns.ToggleOptions() else Help() end
    elseif cmd == "unlock" then
        ns.SetUnlocked(true)
        Print("unlocked. Drag the blue box, then type /rmf lock.")
    elseif cmd == "lock" then
        ns.SetUnlocked(false)
        Print("locked.")
    elseif cmd == "test" then
        ns.SetTestMode(OnOff(rest, testMode))
        Print("test mode " .. (testMode and "on" or "off") .. ".")
    elseif cmd == "size" then
        local n = tonumber(rest)
        if rest:lower() == "match" then
            ns.SetMatchCooldownManager(true)
            if ns.CooldownManagerFound() then
                Print("matching Cooldown Manager icon size (" .. currentSize .. ").")
            else
                Print("will match the Cooldown Manager once its icons exist; using " .. currentSize .. " for now.")
            end
        elseif n and n >= 16 and n <= 200 then
            ns.SetIconSize(n)
            Print("icon size " .. db.iconSize .. " (no longer matching Cooldown Manager).")
        else
            Print("usage: /rmf size <16-200> | match")
        end
    elseif cmd == "minimap" then
        local show = OnOff(rest, not db.minimap.hide)
        if ns.SetMinimapShown then ns.SetMinimapShown(show) end
        Print("minimap button " .. (show and "shown" or "hidden") .. ".")
    elseif cmd == "debug" then
        Print(ns.ActionAPIStatus())
        for _, alert in ipairs(ns.alerts) do
            if alert.buttonSpells and (not alert.class or alert.class == ns.playerClass) then
                ns.DebugSpellButtons(alert.name, alert.buttonSpells(db.alerts[alert.key]))
            end
        end
    elseif cmd == "why" then
        local any = false
        for _, alert in ipairs(ns.alerts) do
            if alert.explain and (not alert.class or alert.class == ns.playerClass)
                and (rest == "" or rest:lower() == alert.key:lower() or rest:lower() == (alert.slash or ""):lower()) then
                any = true
                Print(alert.name .. ":")
                for _, line in ipairs(alert.explain(db.alerts[alert.key])) do Print("  " .. line) end
            end
        end
        if not any then Print("nothing to explain.") end
    elseif cmd == "reset" then
        ns.ResetLayout()
        Print("position and size reset.")
    elseif cmd == "list" then
        for _, alert in ipairs(ns.alerts) do
            local s = db.alerts[alert.key]
            local extra = alert.describe and (" - " .. alert.describe(s)) or ""
            Print(("%s: %s%s"):format(alert.name, s.enabled and "|cff00ff00on|r" or "|cffff0000off|r", extra))
        end
    elseif ns.alertsByKey[cmd] and ns.alertsByKey[cmd].command then
        local alert = ns.alertsByKey[cmd]
        alert.command(db.alerts[alert.key], rest)
        Changed()
    else
        Help()
    end
end
