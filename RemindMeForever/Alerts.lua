-- RemindMe Forever: alert definitions. Add new alerts here with ns.RegisterAlert.

local ADDON, ns = ...

---------------------------------------------------------------------------
-- Warlock: Voidwalker low HP -> Sacrifice
---------------------------------------------------------------------------
-- All ranks of the Voidwalker's Sacrifice (Classic).
local SACRIFICE_IDS = { 7812, 19438, 19440, 19441, 19442, 19443 }

-- NPC ID of the Warlock's summoned Voidwalker.
local VOIDWALKER_NPC_IDS = { [1860] = true }

-- True only when the current pet is the player's Voidwalker (not an Imp,
-- Felhunter, Succubus, enslaved demon, etc.).
local function PetIsVoidwalker()
    if not UnitExists("pet") then return false end
    local guid = UnitGUID("pet")
    if guid and not ns.IsSecret(guid) then
        local npcID = tonumber((select(6, strsplit("-", guid))))
        if npcID and VOIDWALKER_NPC_IDS[npcID] then return true end
    end
    local family = UnitCreatureFamily and UnitCreatureFamily("pet")
    if family and not ns.IsSecret(family) and family == "Voidwalker" then return true end
    return false
end

ns.RegisterAlert({
    key = "sacrifice",
    testLabel = function(s) return s.threshold .. "%" end,
    name = "Voidwalker Sacrifice",
    description = "Shows your Sacrifice button when your Voidwalker is about to die, so you can cash it in for the shield.",
    class = "WARLOCK",
    iconSpellID = 7812,
    defaults = { enabled = true, threshold = 10 },
    -- The default used to be 5%; move anyone still on the old default to 10% (once).
    migrate = function(s)
        if not s.threshold10 then
            if s.threshold == 5 then s.threshold = 10 end
            s.threshold10 = true
        end
    end,
    events = { "UNIT_PET", "PET_BAR_UPDATE", "SPELLS_CHANGED" },
    unitEvents = { pet = { "UNIT_HEALTH", "UNIT_HEALTH_FREQUENT", "UNIT_MAXHEALTH" } },
    help = "sacrifice <1-99> | on | off - Voidwalker HP % that shows Sacrifice",
    options = {
        { type = "toggle", key = "enabled", label = "Enable",
          desc = "Only for your own summoned Voidwalker, once it has learned Sacrifice." },
        { type = "slider", key = "threshold", label = "Show at Voidwalker health", min = 1, max = 99, suffix = "%" },
    },

    check = function(s)
        -- Only for your summoned Voidwalker, and only once it has learned Sacrifice.
        if not PetIsVoidwalker() then return false end
        local dead = UnitIsDead("pet")
        if not ns.IsSecret(dead) and dead then return false end
        if not ns.PetHasSpell(SACRIFICE_IDS) then return false end
        local mode, value, text = ns.LowHealthState("pet", s.threshold)
        if mode == "curve" then
            -- In combat: the game hides pet HP, so let it drive the icon's alpha.
            return true, text, value
        end
        if value and value <= s.threshold then
            return true, ("%d%%"):format(math.floor(value + 0.5))
        end
        return false
    end,

    -- Use your own Sacrifice button (action bar or pet bar): same icon and its keybinding.
    display = function(s)
        return ns.SpellButtonInfo(SACRIFICE_IDS)
    end,
    buttonSpells = function() return SACRIFICE_IDS end,

    describe = function(s)
        return ("shows at %d%% pet HP or less"):format(s.threshold)
    end,

    command = function(s, args)
        args = (args or ""):lower()
        local n = tonumber(args)
        if args == "on" or args == "off" then
            s.enabled = (args == "on")
            ns.Print("Sacrifice alert " .. args .. ".")
        elseif n and n >= 1 and n <= 99 then
            s.threshold = math.floor(n)
            ns.Print(("Sacrifice alert at %d%% Voidwalker HP."):format(s.threshold))
        else
            ns.Print("usage: /rmf sacrifice <1-99> | on | off")
        end
    end,
})

---------------------------------------------------------------------------
-- Warlock: pet (not the Voidwalker) low HP -> Health Funnel
---------------------------------------------------------------------------
-- All ranks of Health Funnel (Classic).
local HEALTH_FUNNEL_IDS = { 755, 3698, 3699, 3700, 11693, 11694, 11695 }

ns.RegisterAlert({
    key = "healthFunnel",
    slash = "funnel",
    testLabel = function(s) return s.threshold .. "%" end,
    name = "Health Funnel",
    description = "Shows Health Funnel when your pet is low on health. The Voidwalker is left to the Sacrifice alert.",
    class = "WARLOCK",
    iconSpellID = 755,
    defaults = { enabled = true, threshold = 20 },
    events = { "UNIT_PET", "SPELLS_CHANGED" },
    unitEvents = { pet = { "UNIT_HEALTH", "UNIT_HEALTH_FREQUENT", "UNIT_MAXHEALTH" } },
    help = "funnel <1-99> | on | off - pet HP % that shows Health Funnel (not for the Voidwalker)",
    options = {
        { type = "toggle", key = "enabled", label = "Enable",
          desc = "Any pet except the Voidwalker, including enslaved demons." },
        { type = "slider", key = "threshold", label = "Show at pet health", min = 1, max = 99, suffix = "%" },
    },

    check = function(s)
        if not UnitExists("pet") then return false end
        -- The Voidwalker has its own alert (Sacrifice).
        if PetIsVoidwalker() then return false end
        local dead = UnitIsDead("pet")
        if not ns.IsSecret(dead) and dead then return false end
        if not ns.PlayerKnowsSpell(HEALTH_FUNNEL_IDS) then return false end
        local mode, value, text = ns.LowHealthState("pet", s.threshold)
        if mode == "curve" then
            -- In combat: the game hides pet HP, so let it drive the icon's alpha.
            return true, text, value
        end
        if value and value <= s.threshold then
            return true, ("%d%%"):format(math.floor(value + 0.5))
        end
        return false
    end,

    display = function(s)
        return ns.SpellButtonInfo(HEALTH_FUNNEL_IDS)
    end,
    buttonSpells = function() return HEALTH_FUNNEL_IDS end,

    describe = function(s)
        return ("shows at %d%% pet HP or less (not the Voidwalker)"):format(s.threshold)
    end,

    command = function(s, args)
        args = (args or ""):lower()
        local n = tonumber(args)
        if args == "on" or args == "off" then
            s.enabled = (args == "on")
            ns.Print("Health Funnel alert " .. args .. ".")
        elseif n and n >= 1 and n <= 99 then
            s.threshold = math.floor(n)
            ns.Print(("Health Funnel alert at %d%% pet HP."):format(s.threshold))
        else
            ns.Print("usage: /rmf funnel <1-99> | on | off")
        end
    end,
})

---------------------------------------------------------------------------
-- Warlock: no pet summoned -> show the pet you want summoned
---------------------------------------------------------------------------
local SOUL_SHARD_ITEM = 6265

-- Summon spells. Felguard only exists on some clients (TBC, Season of Discovery).
local WARLOCK_PETS = {
    { value = "imp",       label = "Imp",       ids = { 688 } },
    { value = "voidwalker", label = "Voidwalker", ids = { 697 } },
    { value = "succubus",  label = "Succubus",  ids = { 712 }, names = { "Summon Succubus" } },
    -- Forever's own Summon Incubus is 713. (Other "Summon Incubus" spells in the
    -- game files are quest/helper spells, so no lookup by name here.)
    { value = "incubus",   label = "Incubus",   ids = { 713 }, sameLine = true },
    { value = "felhunter", label = "Felhunter", ids = { 691 } },
    { value = "felguard",  label = "Felguard",  ids = { 30146, 427733 } },
}
local PET_BY_VALUE = {}
for _, pet in ipairs(WARLOCK_PETS) do PET_BY_VALUE[pet.value] = pet end

-- Add the client's own IDs for the summon spells, looked up by name, in case
-- they differ from the Classic IDs above.
local function ResolvedIDs(pet)
    for _, name in ipairs(pet.names or {}) do
        local id = ns.SpellIDByName(name)
        if id and not tContains(pet.ids, id) then table.insert(pet.ids, id) end
    end
    return pet.ids
end

local function PetExistsInGame(pet)
    if pet.alwaysListed then return true end
    for _, id in ipairs(ResolvedIDs(pet)) do
        if ns.SpellNameAndIcon(id) then return true end
    end
    return false
end

local function PetKnown(pet)
    return ns.PlayerKnowsSpell(ResolvedIDs(pet))
end

-- Icon for a pet: its own icon spell if the client has it, else its summon spell's.
local function PetIcon(pet)
    if pet.iconSpell then
        local _, icon = ns.SpellNameAndIcon(pet.iconSpell)
        if icon then return icon end
    end
    for _, id in ipairs(ResolvedIDs(pet)) do
        local _, icon = ns.SpellNameAndIcon(id)
        if icon then return icon end
    end
end

-- The chosen pet is saved per character, since each Warlock knows different pets.
-- Automatic defaults until the player picks something themselves:
--   * once Summon Imp is learned, the Imp is checked;
--   * once Summon Voidwalker is learned, it switches to the Voidwalker (once).
-- After that, or as soon as the player changes the selection (including
-- unchecking everything, which turns the reminder off), it's all manual.
local function GetChosenPet(s)
    s.chosen = s.chosen or {}
    s.manual = s.manual or {}
    local key = ns.CharacterKey()
    local cur = s.chosen[key]
    if not s.manual[key] then
        if cur ~= nil and cur ~= "imp" then
            s.manual[key] = true -- chosen by hand in an earlier version
        elseif PetKnown(PET_BY_VALUE.voidwalker) then
            s.chosen[key] = "voidwalker"
            s.manual[key] = true
        elseif cur == nil and PetKnown(PET_BY_VALUE.imp) then
            s.chosen[key] = "imp"
        end
    end
    return s.chosen[key] or nil
end
local function SetChosenPet(s, value)
    s.chosen = s.chosen or {}
    s.manual = s.manual or {}
    local key = ns.CharacterKey()
    s.chosen[key] = value or false
    s.manual[key] = true
end

-- Which pet to show right now: the Imp when out of Soul Shards (it's the only
-- one that doesn't need a shard), otherwise the checked pet if it's learned.
-- Returns nil if the right pet can't be summoned (e.g. Imp not learned).
local function PetToShow(s)
    local chosen = PET_BY_VALUE[GetChosenPet(s) or ""]
    if not chosen then return nil end
    local imp = PET_BY_VALUE.imp
    local impKnown = PetKnown(imp)
    -- Never suggest a pet that can't be summoned.
    if ns.GetItemCount(SOUL_SHARD_ITEM) == 0 then
        if impKnown then return imp, true end
        return nil
    end
    if PetKnown(chosen) then return chosen, false end
    if impKnown then return imp, false end
    return nil
end

local function HasLivePet()
    if not UnitExists("pet") then return false end
    local dead = UnitIsDead("pet")
    if ns.IsSecret(dead) then return true end
    return not dead
end

local petChoices = {}
for _, pet in ipairs(WARLOCK_PETS) do
    table.insert(petChoices, {
        value = pet.value,
        label = pet.label,
        sameLine = pet.sameLine,
        exists = function() return PetExistsInGame(pet) end,
        icon = function() return PetIcon(pet) end,
        available = function() return PetKnown(pet) end,
    })
end

ns.RegisterAlert({
    key = "missingPet",
    name = "Missing pet",
    description = "Shows the pet you want summoned whenever you have no pet out. Hidden while mounted, on a flight path or dead.",
    class = "WARLOCK",
    iconSpellID = 688,
    defaults = { enabled = true },
    events = { "UNIT_PET", "SPELLS_CHANGED", "BAG_UPDATE", "BAG_UPDATE_DELAYED",
               "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST",
               "PLAYER_CONTROL_LOST", "PLAYER_CONTROL_GAINED", "PLAYER_MOUNT_DISPLAY_CHANGED" },
    unitEvents = { player = { "UNIT_AURA" } },
    options = {
        { type = "toggle", key = "enabled", label = "Enable" },
        { type = "radio", label = "Pet to summon",
          desc = "Saved per character. With no Soul Shards the Imp is shown instead.",
          choices = petChoices, get = GetChosenPet, set = SetChosenPet },
    },

    check = function(s)
        if HasLivePet() then return false end
        -- Nothing to do while you can't summon anyway.
        if UnitIsDeadOrGhost("player") then return false end
        if (IsMounted and IsMounted()) or (UnitOnTaxi and UnitOnTaxi("player")) then return false end
        local pet, noShards = PetToShow(s)
        if not pet then return false end
        -- The icon shows which pet; only explain when it's the Imp for lack of shards.
        return true, noShards and "0 shards" or nil
    end,

    buttonSpells = function(s) return ResolvedIDs(PetToShow(s) or PET_BY_VALUE.imp) end,

    display = function(s)
        local pet = PetToShow(s) or PET_BY_VALUE.imp
        local tex, key = ns.SpellButtonInfo(ResolvedIDs(pet))
        -- A pet with its own icon (the Incubus) always shows that icon,
        -- whichever summon button the keybind came from.
        if pet.iconSpell then
            local _, icon = ns.SpellNameAndIcon(pet.iconSpell)
            if icon then tex = icon end
        end
        return tex or PetIcon(pet), key
    end,

    describe = function(s)
        local pet = PET_BY_VALUE[GetChosenPet(s) or ""]
        return pet and ("summon " .. pet.label .. " (Imp when out of shards)") or "no pet chosen"
    end,
})

---------------------------------------------------------------------------
-- Warlock: pet out but no Soul Link -> Soul Link
---------------------------------------------------------------------------
local SOUL_LINK_IDS = { 19028 }           -- the spell you cast (confirmed in Forever)
local SOUL_LINK_AURAS = { 19028, 25228 }  -- buff on you / on the pet (Classic IDs)

ns.RegisterAlert({
    key = "soulLink",
    name = "Soul Link",
    description = "Shows Soul Link when you have a pet out but no Soul Link, e.g. after resummoning. Checked out of combat, since buffs can be hidden from addons in combat.",
    class = "WARLOCK",
    iconSpellID = 19028,
    defaults = { enabled = true },
    events = { "UNIT_PET", "SPELLS_CHANGED", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
               "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST" },
    unitEvents = { player = { "UNIT_AURA" }, pet = { "UNIT_AURA" } },
    options = {
        { type = "toggle", key = "enabled", label = "Enable",
          desc = "Only once you've learned the Soul Link talent." },
    },

    check = function(s)
        if InCombatLockdown() then return false end
        if UnitIsDeadOrGhost("player") then return false end
        if not HasLivePet() then return false end
        if not ns.PlayerKnowsSpell(SOUL_LINK_IDS) then return false end
        local name = ns.SpellNameAndIcon(19028)
        local onPlayer = ns.UnitHasBuff("player", SOUL_LINK_AURAS, name)
        local onPet = ns.UnitHasBuff("pet", SOUL_LINK_AURAS, name)
        -- Only remind when we're sure it's missing on both.
        if onPlayer == false and onPet == false then return true end
        return false
    end,

    display = function(s)
        return ns.SpellButtonInfo(SOUL_LINK_IDS)
    end,
    buttonSpells = function() return SOUL_LINK_IDS end,

    describe = function(s)
        return "pet out without Soul Link (out of combat)"
    end,
})

---------------------------------------------------------------------------
-- Warlock: Demonic Pact known, Demonic Sacrifice buff gone -> Demonic Sacrifice
---------------------------------------------------------------------------
-- Forever reworked the sacrifice buffs, so their IDs/names may differ from
-- Classic. We match the Classic ones, plus any long buff that Demonic Sacrifice
-- gives you here (recorded the first time you cast it, saved for later).
local DEMONIC_SACRIFICE_IDS = { 18788 }
local SACRIFICE_BUFF_IDS = { 18789, 18790, 18791, 18792, 35701, 35702 }
local SACRIFICE_BUFF_NAMES = { "Burning Wish", "Fel Stamina", "Touch of Shadow", "Fel Energy" }

local function DemonicSacrificeIDs()
    local ids = { unpack(DEMONIC_SACRIFICE_IDS) }
    local byName = ns.SpellIDByName("Demonic Sacrifice")
    if byName then table.insert(ids, byName) end
    return ids
end

local function KnowsDemonicSacrifice()
    if ns.PlayerKnowsSpell(DemonicSacrificeIDs()) then return true, "spell known" end
    return ns.KnowsTalentByName("Demonic Sacrifice")
end

local function KnowsDemonicPact()
    return ns.KnowsTalentByName("Demonic Pact")
end

local function SacrificeBuffLists(s)
    local ids, names = { unpack(SACRIFICE_BUFF_IDS) }, { unpack(SACRIFICE_BUFF_NAMES) }
    for sid, bname in pairs(s.buffs or {}) do
        table.insert(ids, sid)
        if type(bname) == "string" then table.insert(names, bname) end
    end
    return ids, names
end

-- Player buffs as "Name (id, 87 m)" strings, for /rmf why.
local function DescribePlayerBuffs()
    local out = {}
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return out end
    local now = GetTime()
    for i = 1, 40 do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
        if not ok or aura == nil then break end
        if ns.IsSecret(aura) or ns.IsSecret(aura.name) or ns.IsSecret(aura.spellId) then
            out[#out + 1] = "(hidden)"
        else
            local left = ""
            local exp = aura.expirationTime
            if not ns.IsSecret(exp) and type(exp) == "number" and exp > 0 then
                left = ", " .. math.floor((exp - now) / 60 + 0.5) .. " m"
            end
            out[#out + 1] = string.format("%s (%s%s)", tostring(aura.name), tostring(aura.spellId), left)
        end
    end
    return out
end

local function SacrificeSettings()
    return ns.db and ns.db.alerts and ns.db.alerts.demonicSacrifice
end

-- After casting Demonic Sacrifice, remember the long buff (about 2 hrs) it just gave you.
local function LearnSacrificeBuff()
    local s = SacrificeSettings()
    if not s or not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return end
    local now = GetTime()
    for i = 1, 40 do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
        if not ok or aura == nil or ns.IsSecret(aura) then break end
        local sid, dur, exp = aura.spellId, aura.duration, aura.expirationTime
        if not (ns.IsSecret(sid) or ns.IsSecret(dur) or ns.IsSecret(exp))
            and type(sid) == "number" and type(dur) == "number" and type(exp) == "number"
            and dur >= 1800 and (exp - now) >= dur - 5 then
            s.buffs = s.buffs or {}
            s.buffs[sid] = aura.name or true
        end
    end
    ns.NotifyChanged()
end

local castWatcher = CreateFrame("Frame")
castWatcher:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
castWatcher:SetScript("OnEvent", function(_, _, _, _, spellID)
    if ns.IsSecret(spellID) then return end
    for _, id in ipairs(DemonicSacrificeIDs()) do
        if spellID == id then
            C_Timer.After(0.3, LearnSacrificeBuff)
            return
        end
    end
end)

ns.RegisterAlert({
    key = "demonicSacrifice",
    name = "Demonic Sacrifice",
    description = "With Demonic Pact, shows Demonic Sacrifice when its buff has worn off and you have a demon out to sacrifice. Checked out of combat, since buffs can be hidden from addons in combat.",
    class = "WARLOCK",
    iconSpellID = 18788,
    defaults = { enabled = true },
    events = { "UNIT_PET", "SPELLS_CHANGED", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
               "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST" },
    unitEvents = { player = { "UNIT_AURA" } },
    options = {
        { type = "toggle", key = "enabled", label = "Enable",
          desc = "Only once you've learned Demonic Pact and Demonic Sacrifice." },
    },

    check = function(s)
        if InCombatLockdown() then return false end
        if UnitIsDeadOrGhost("player") then return false end
        if not HasLivePet() then return false end
        if not KnowsDemonicSacrifice() then return false end
        if not KnowsDemonicPact() then return false end
        local ids, names = SacrificeBuffLists(s)
        return ns.UnitHasBuff("player", ids, names) == false
    end,

    explain = function(s)
        local function yn(v) return v and "|cff00ff00yes|r" or "|cffff0000no|r" end
        local lines = {}
        lines[#lines + 1] = "enabled: " .. yn(s.enabled)
        lines[#lines + 1] = "out of combat: " .. yn(not InCombatLockdown())
        lines[#lines + 1] = "alive: " .. yn(not UnitIsDeadOrGhost("player"))
        lines[#lines + 1] = "demon out: " .. yn(HasLivePet())
        local ds, dsHow = KnowsDemonicSacrifice()
        lines[#lines + 1] = "knows Demonic Sacrifice: " .. yn(ds) .. " (" .. tostring(dsHow) .. ")"
        local dp, dpHow = KnowsDemonicPact()
        lines[#lines + 1] = "knows Demonic Pact: " .. yn(dp) .. " (" .. tostring(dpHow) .. ")"
        local ids, names = SacrificeBuffLists(s)
        local has = ns.UnitHasBuff("player", ids, names)
        lines[#lines + 1] = "sacrifice buff on you: " .. (has == nil and "can't tell (hidden)" or yn(has))
        local learned = {}
        for sid, bname in pairs(s.buffs or {}) do
            learned[#learned + 1] = (type(bname) == "string" and bname or "?") .. " (" .. sid .. ")"
        end
        lines[#lines + 1] = "recorded sacrifice buffs: " .. (#learned > 0 and table.concat(learned, ", ") or "none yet")
        local buffs = DescribePlayerBuffs()
        lines[#lines + 1] = "your buffs: " .. (#buffs > 0 and table.concat(buffs, ", ") or "none")
        return lines
    end,

    display = function(s)
        return ns.SpellButtonInfo(DemonicSacrificeIDs())
    end,
    buttonSpells = function() return DemonicSacrificeIDs() end,

    describe = function(s)
        return "Demonic Pact known, sacrifice buff gone, demon out (out of combat)"
    end,
})

---------------------------------------------------------------------------
-- Warlock: out of Soul Shards in combat -> Drain Soul
---------------------------------------------------------------------------
-- All ranks of Drain Soul (Classic).
local DRAIN_SOUL_IDS = { 1120, 8288, 8289, 11675 }

-- Highest level that is grey (no experience) for a player of level p (Classic rules).
local function GreyLevel(p)
    if p <= 5 then return 0 end
    if p <= 39 then return p - math.floor(p / 10) - 5 end
    if p <= 59 then return p - math.floor(p / 5) - 1 end
    return p - 9 -- level 60: 51 and below is grey
end

-- Drain Soul only gives a shard if the target dies while drained AND the kill
-- would give experience or honor. Where the game hides a value (secret), we
-- assume it counts rather than miss a reminder.
local function TargetGivesShard()
    if not UnitExists("target") then return false end
    local function known(v) return not ns.IsSecret(v) end

    local dead = UnitIsDead("target")
    if known(dead) and dead then return false end
    local canAttack = UnitCanAttack("player", "target")
    if known(canAttack) and not canAttack then return false end
    -- Tagged by someone else: no experience for you.
    if UnitIsTapDenied then
        local denied = UnitIsTapDenied("target")
        if known(denied) and denied then return false end
    end

    local isPlayer = UnitIsPlayer("target")
    if known(isPlayer) and not isPlayer then
        -- Pets, guardians and totems give nothing.
        local controlled = UnitPlayerControlled("target")
        if known(controlled) and controlled then return false end
        local ctype = UnitCreatureType and UnitCreatureType("target")
        if ctype and known(ctype) and (ctype == "Critter" or ctype == "Totem") then return false end
    end
    -- Players count when the kill gives honor, which uses the same grey rule.

    local level, myLevel = UnitLevel("target"), UnitLevel("player")
    if not known(level) or not known(myLevel) then return true end
    if level < 0 then return true end -- "??" (far higher level / boss)
    return level > GreyLevel(myLevel)
end

ns.RegisterAlert({
    key = "drainSoul",
    testLabel = "0 shards",
    name = "Drain Soul",
    description = "In combat with no Soul Shards, shows Drain Soul when your target will give a shard (not grey, not tapped by someone else).",
    class = "WARLOCK",
    iconSpellID = 1120,
    defaults = { enabled = true },
    events = { "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "BAG_UPDATE",
               "BAG_UPDATE_DELAYED", "SPELLS_CHANGED", "PLAYER_TARGET_CHANGED", "PLAYER_LEVEL_UP" },
    unitEvents = { target = { "UNIT_HEALTH", "UNIT_FLAGS", "UNIT_LEVEL", "UNIT_FACTION" } },
    options = {
        { type = "toggle", key = "enabled", label = "Enable" },
    },

    check = function(s)
        if not InCombatLockdown() then return false end
        if ns.GetItemCount(SOUL_SHARD_ITEM) > 0 then return false end
        if not ns.PlayerKnowsSpell(DRAIN_SOUL_IDS) then return false end
        if not TargetGivesShard() then return false end
        return true, "0 shards"
    end,

    display = function(s)
        return ns.SpellButtonInfo(DRAIN_SOUL_IDS)
    end,
    buttonSpells = function() return DRAIN_SOUL_IDS end,

    describe = function(s)
        return "in combat with 0 Soul Shards, on a target that gives a shard"
    end,
})
