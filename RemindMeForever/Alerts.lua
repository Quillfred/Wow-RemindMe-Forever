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
-- Warlock: Demonic Pact -> keep your chosen sacrifice buff up, then keep the
-- right demon out for Master Demonologist. The decisions are in SacrificePlan.lua.
---------------------------------------------------------------------------
local DEMONIC_SACRIFICE_IDS = { 18788 }
local DEMONIC_PACT_IDS = { 425464 } -- Forever

local function DemonicSacrificeIDs()
    local ids = { unpack(DEMONIC_SACRIFICE_IDS) }
    local byName = ns.SpellIDByName("Demonic Sacrifice")
    if byName and byName ~= ids[1] then table.insert(ids, byName) end
    return ids
end
local SACRIFICE_BUTTON_IDS = DemonicSacrificeIDs() -- stable table for the button cache

local function KnowsDemonicSacrifice()
    if ns.PlayerKnowsSpell(DemonicSacrificeIDs()) then return true, "spell known" end
    return ns.KnowsTalentByName("Demonic Sacrifice")
end

local function KnowsDemonicPact()
    if ns.PlayerKnowsSpell(DEMONIC_PACT_IDS) then return true, "spell " .. DEMONIC_PACT_IDS[1] end
    return ns.KnowsTalentByName("Demonic Pact")
end

local function KnowsMasterDemonologist()
    return ns.KnowsTalentByName("Master Demonologist")
end

-- What demon is out. NPC IDs first (exact), then the pet's own spells, then its
-- family (English only). Returns a kind, "other" for an unknown pet, or nil.
local DEMON_NPC_IDS = { [416] = "imp", [1860] = "voidwalker", [1863] = "succubus", [417] = "felhunter" }
local DEMON_FAMILIES = { Imp = "imp", Voidwalker = "voidwalker", Succubus = "succubus",
                         Incubus = "succubus", Felhunter = "felhunter" }
-- Pet spells by name (looked up on this client) plus their Classic rank-1 IDs.
local DEMON_SPELLS = {
    { kind = "imp",        names = { "Firebolt" },                   ids = { 3110 } },
    { kind = "voidwalker", names = { "Torment", "Sacrifice" },       ids = { 3716, 7812 } },
    { kind = "succubus",   names = { "Lash of Pain", "Seduction" },  ids = { 7814, 6358 } },
    { kind = "felhunter",  names = { "Devour Magic", "Spell Lock" }, ids = { 19505, 19244 } },
}

-- Names of the spells your pet has (pet spellbook and pet action bar).
local function PetSpellNames()
    local names = {}
    local function add(n) if type(n) == "string" and not ns.IsSecret(n) then names[n] = true end end
    local banks = Enum and Enum.SpellBookSpellBank
    if C_SpellBook and C_SpellBook.HasPetSpells and C_SpellBook.GetSpellBookItemName and banks then
        local ok, num = pcall(C_SpellBook.HasPetSpells)
        if ok and type(num) == "number" and not ns.IsSecret(num) then
            for i = 1, num do
                local ok2, n = pcall(C_SpellBook.GetSpellBookItemName, i, banks.Pet)
                if ok2 then add(n) end
            end
        end
    elseif HasPetSpells and GetSpellBookItemName then
        local ok, num = pcall(HasPetSpells)
        if ok and type(num) == "number" and not ns.IsSecret(num) then
            for i = 1, num do
                local ok2, n = pcall(GetSpellBookItemName, i, BOOKTYPE_PET or "pet")
                if ok2 then add(n) end
            end
        end
    end
    if GetPetActionInfo then
        for i = 1, (NUM_PET_ACTION_SLOTS or 10) do
            local ok, n = pcall(GetPetActionInfo, i)
            if ok then add(n) end
        end
    end
    return names
end

local function PetKind()
    if not UnitExists("pet") then return nil end
    local guid = UnitGUID("pet")
    if guid and not ns.IsSecret(guid) then
        local npcID = tonumber((select(6, strsplit("-", guid))))
        if npcID and DEMON_NPC_IDS[npcID] then return DEMON_NPC_IDS[npcID] end
    end
    local spells = PetSpellNames()
    for _, d in ipairs(DEMON_SPELLS) do
        for _, n in ipairs(d.names) do
            if spells[n] then return d.kind end
        end
        if ns.PetHasSpell(d.ids) then return d.kind end
    end
    local family = UnitCreatureFamily and UnitCreatureFamily("pet")
    if family and not ns.IsSecret(family) and DEMON_FAMILIES[family] then
        return DEMON_FAMILIES[family]
    end
    return "other"
end

-- The Summon spell for a demon kind. For Succubus/Incubus, whichever you know,
-- preferring the one picked on the Missing pet page.
local function SummonPet(kind)
    if kind ~= "succubus" then return PET_BY_VALUE[kind] end
    local succ, incu = PET_BY_VALUE.succubus, PET_BY_VALUE.incubus
    local mp = ns.db and ns.db.alerts and ns.db.alerts.missingPet
    local pick = mp and GetChosenPet(mp)
    if pick == "incubus" and PetKnown(incu) then return incu end
    if PetKnown(succ) then return succ end
    if PetKnown(incu) then return incu end
    return succ
end

-- Known, and affordable: every demon but the Imp costs a Soul Shard.
local function KnowsSummon(kind)
    local pet = SummonPet(kind)
    return pet ~= nil and PetKnown(pet)
end

local function CanSummon(kind)
    local pet = SummonPet(kind)
    if pet == nil or not PetKnown(pet) then return false end
    if kind ~= "imp" and (ns.GetItemCount(SOUL_SHARD_ITEM) or 0) == 0 then return false end
    return true
end

local function SacrificeSettings()
    return ns.db and ns.db.alerts and ns.db.alerts.demonicSacrifice
end

-- IDs and names that count as a demon's sacrifice buff: Forever's own, plus any
-- long buff recorded after you sacrificed that demon.
local function BuffMatchers(s, kind)
    local b = ns.SACRIFICE_BUFFS[kind]
    local ids, names = { b.id }, { b.name }
    for sid, bname in pairs((s.learned and s.learned[kind]) or {}) do
        table.insert(ids, sid)
        if type(bname) == "string" then table.insert(names, bname) end
    end
    return ids, names
end

-- { [kind] = true } for each sacrifice buff on you, or nil if the game hides buffs.
local function SacrificeBuffsUp(s)
    local up = {}
    for _, kind in ipairs(ns.SACRIFICE_DEMONS) do
        local ids, names = BuffMatchers(s, kind)
        local has = ns.UnitHasBuff("player", ids, names)
        if has == nil then return nil end
        if has then up[kind] = true end
    end
    return up
end

-- Record the long buff (about 2 hrs) that sacrificing a demon gave you, under
-- that demon, in case Forever's buff IDs/names ever differ from the table.
local sacrificingKind, lastPetKind
local function LearnSacrificeBuff(kind)
    local s = SacrificeSettings()
    if not s or not kind or not ns.SACRIFICE_BUFFS[kind] then return end
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return end
    local now = GetTime()
    for i = 1, 40 do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
        if not ok or aura == nil or ns.IsSecret(aura) then break end
        local sid, dur, exp = aura.spellId, aura.duration, aura.expirationTime
        if not (ns.IsSecret(sid) or ns.IsSecret(dur) or ns.IsSecret(exp))
            and type(sid) == "number" and type(dur) == "number" and type(exp) == "number"
            and dur >= 1800 and (exp - now) >= dur - 5 then
            s.learned = s.learned or {}
            s.learned[kind] = s.learned[kind] or {}
            s.learned[kind][sid] = aura.name or true
        end
    end
    ns.NotifyChanged()
end

local function IsDemonicSacrifice(spellID)
    if ns.IsSecret(spellID) then return false end
    for _, id in ipairs(DemonicSacrificeIDs()) do
        if spellID == id then return true end
    end
    return false
end

local castWatcher = CreateFrame("Frame")
castWatcher:RegisterEvent("UNIT_PET")
castWatcher:RegisterUnitEvent("UNIT_SPELLCAST_SENT", "player")
castWatcher:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
castWatcher:SetScript("OnEvent", function(_, event, unit, a2, a3, a4)
    if event == "UNIT_PET" then
        if unit == "player" and UnitExists("pet") then lastPetKind = PetKind() end
    elseif event == "UNIT_SPELLCAST_SENT" then
        -- (unit, target, castGUID, spellID): note the demon before it's gone.
        if IsDemonicSacrifice(a4) then sacrificingKind = PetKind() or lastPetKind end
    elseif IsDemonicSacrifice(a3) then -- SUCCEEDED: (unit, castGUID, spellID)
        local kind = sacrificingKind or lastPetKind
        sacrificingKind = nil
        C_Timer.After(0.3, function() LearnSacrificeBuff(kind) end)
    end
end)

-- The plan for right now (nil = nothing to show), plus the reason when nothing.
local function CurrentPlan(s)
    if InCombatLockdown() then return nil, "in combat" end
    if UnitIsDeadOrGhost("player") then return nil, "dead" end
    if not KnowsDemonicSacrifice() then return nil, "Demonic Sacrifice not learned" end
    if not KnowsDemonicPact() then return nil, "Demonic Pact not learned" end
    local buffs = SacrificeBuffsUp(s)
    if not buffs then return nil, "buffs hidden by the game" end
    local pet = HasLivePet() and PetKind() or nil
    return ns.SacrificePlan({
        keepUp = s.keepUp, keepOut = s.keepOut, buffs = buffs, pet = pet,
        master = KnowsMasterDemonologist(), canSummon = CanSummon, knowsSummon = KnowsSummon,
    })
end

local function PlanDemonName(plan)
    if plan and plan.action == "summon" and plan.demon == "succubus" then
        local pet = SummonPet("succubus")
        return pet and pet.label
    end
    if plan and plan.action == "sacrifice" and plan.demon == "succubus" then
        local family = UnitCreatureFamily and UnitCreatureFamily("pet")
        if family == "Incubus" then return "Incubus" end
    end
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

local lastPlan -- from the latest check, used by display()

local function BuffIcon(kind)
    local _, icon = ns.SpellNameAndIcon(ns.SACRIFICE_BUFFS[kind].id)
    return icon
end

local keepUpChoices = {}
for _, kind in ipairs(ns.SACRIFICE_DEMONS) do
    local b = ns.SACRIFICE_BUFFS[kind]
    local who = kind == "succubus" and "Succubus/Incubus" or ns.DEMON_NAMES[kind]
    table.insert(keepUpChoices, { value = kind, label = b.name .. " (" .. who .. ")",
        icon = function() return BuffIcon(kind) end })
end
table.insert(keepUpChoices, { value = "any", label = "Any sacrifice buff" })

-- The sacrificed demon can't be the one you keep out: summoning it cancels the buff.
local function KeepOutAvailable(kind)
    return function()
        local s = SacrificeSettings()
        return not (s and s.keepUp == kind)
    end
end
local keepOutChoices = {}
for _, kind in ipairs({ "succubus", "voidwalker", "felhunter", "imp" }) do
    local who = kind == "succubus" and "Succubus/Incubus" or ns.DEMON_NAMES[kind]
    table.insert(keepOutChoices, { value = kind, label = who,
        icon = function() return PetIcon(SummonPet(kind)) end,
        available = KeepOutAvailable(kind),
        unavailableText = "sacrificed: summoning it cancels the buff" })
end
table.insert(keepOutChoices, { value = "none", label = "Don't check" })

local function DescribeSacrifice(s)
    local plan, why, back = CurrentPlan(s)
    if plan then return ns.SacrificePlanText(plan, PlanDemonName(plan)) end
    if why == "noShard" then
        local pet = back and SummonPet(back)
        why = "waiting for a Soul Shard, so you can summon your "
            .. ((pet and pet.label) or ns.DEMON_NAMES[back] or "pet") .. " back afterwards"
    end
    local keep = ns.SACRIFICE_BUFFS[s.keepUp]
    return "keeping " .. (keep and keep.name or "any sacrifice buff") .. " up"
        .. (why and (" (nothing to do: " .. why .. ")") or " (nothing to do)")
end

ns.RegisterAlert({
    key = "demonicSacrifice",
    name = "Demonic Sacrifice",
    description = "With Demonic Pact: keeps your chosen sacrifice buff up. If it's missing, shows Demonic Sacrifice when the right demon is out, or that demon's Summon spell first (once you have a Soul Shard for it; the Imp needs none). With Master Demonologist, then shows the Summon spell for the demon you want out. Checked out of combat, since buffs can be hidden from addons in combat.",
    class = "WARLOCK",
    iconSpellID = 18788,
    testLabel = "sac Imp",
    defaults = { enabled = true, keepUp = "imp", keepOut = "succubus" },
    migrate = function(s)
        s.buffs = nil -- 0.12-0.14 recorded buffs without knowing which demon gave them
    end,
    events = { "UNIT_PET", "SPELLS_CHANGED", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
               "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "PET_BAR_UPDATE",
               "CHARACTER_POINTS_CHANGED", "PLAYER_TALENT_UPDATE", "BAG_UPDATE_DELAYED" },
    unitEvents = { player = { "UNIT_AURA" } },
    options = {
        { type = "toggle", key = "enabled", label = "Enable",
          desc = "Only once you've learned Demonic Pact and Demonic Sacrifice." },
        { type = "radio", label = "Keep up",
          desc = "Only one sacrifice buff can be up at a time.",
          choices = keepUpChoices,
          get = function(s) return s.keepUp end,
          set = function(s, v) if v then s.keepUp = v end end },
        { type = "radio", label = "Pet to keep out",
          desc = "For Master Demonologist, once the buff is up. Never the sacrificed demon: summoning it again cancels the buff.",
          choices = keepOutChoices,
          get = function(s) return s.keepOut end,
          set = function(s, v) if v then s.keepOut = v end end },
    },

    check = function(s)
        local plan = CurrentPlan(s)
        lastPlan = plan
        if not plan then return false end
        return true, ns.SacrificePlanLabel(plan, PlanDemonName(plan))
    end,

    display = function(s)
        local plan = lastPlan
        if plan and plan.action == "summon" then
            local pet = SummonPet(plan.demon)
            if pet then
                -- Not on a bar: still show the Summon spell's own icon.
                local tex, key = ns.SpellButtonInfo(ResolvedIDs(pet))
                return tex or PetIcon(pet), key
            end
        end
        return ns.SpellButtonInfo(SACRIFICE_BUTTON_IDS)
    end,
    buttonSpells = function() return SACRIFICE_BUTTON_IDS end,

    describe = function(s) return DescribeSacrifice(s) end,

    explain = function(s)
        local function yn(v) return v and "|cff00ff00yes|r" or "|cffff0000no|r" end
        local lines = {}
        lines[#lines + 1] = "enabled: " .. yn(s.enabled)
        lines[#lines + 1] = "out of combat: " .. yn(not InCombatLockdown())
        lines[#lines + 1] = "alive: " .. yn(not UnitIsDeadOrGhost("player"))
        local ds, dsHow = KnowsDemonicSacrifice()
        lines[#lines + 1] = "knows Demonic Sacrifice: " .. yn(ds) .. " (" .. tostring(dsHow) .. ")"
        local dp, dpHow = KnowsDemonicPact()
        lines[#lines + 1] = "knows Demonic Pact: " .. yn(dp) .. " (" .. tostring(dpHow) .. ")"
        local md, mdHow = KnowsMasterDemonologist()
        lines[#lines + 1] = "knows Master Demonologist: " .. yn(md) .. " (" .. tostring(mdHow) .. ")"
        local pet = HasLivePet() and PetKind() or nil
        lines[#lines + 1] = "demon out: " .. (pet and (ns.DEMON_NAMES[pet] or pet) or "none")
        local buffs = SacrificeBuffsUp(s)
        if not buffs then
            lines[#lines + 1] = "sacrifice buffs: can't tell (hidden)"
        else
            local up = {}
            for _, kind in ipairs(ns.SACRIFICE_DEMONS) do
                if buffs[kind] then up[#up + 1] = ns.SACRIFICE_BUFFS[kind].name end
            end
            lines[#lines + 1] = "sacrifice buffs on you: " .. (#up > 0 and table.concat(up, ", ") or "none")
        end
        lines[#lines + 1] = "settings: keep up " .. tostring(s.keepUp) .. ", pet to keep out " .. tostring(s.keepOut)
        lines[#lines + 1] = "now: " .. DescribeSacrifice(s)
        local recorded = {}
        for kind, list in pairs(s.learned or {}) do
            for sid, bname in pairs(list) do
                recorded[#recorded + 1] = (type(bname) == "string" and bname or "?") .. " (" .. sid .. ", " .. kind .. ")"
            end
        end
        if #recorded > 0 then lines[#lines + 1] = "recorded buffs: " .. table.concat(recorded, ", ") end
        local all = DescribePlayerBuffs()
        lines[#lines + 1] = "your buffs: " .. (#all > 0 and table.concat(all, ", ") or "none")
        return lines
    end,
})

---------------------------------------------------------------------------
-- Warlock: Spellstone gone from the main-hand weapon -> use one, or create one.
-- The decisions are in SpellstonePlan.lua.
---------------------------------------------------------------------------
-- One stable table per item, for the button cache.
local STONE_BUTTON_IDS = {}
for _, id in ipairs(ns.SPELLSTONE_ITEMS) do STONE_BUTTON_IDS[id] = { id } end

local function StoneInBags()
    for _, id in ipairs(ns.SPELLSTONE_ITEMS) do
        local n = ns.GetItemCount(id)
        if n and not ns.IsSecret(n) and n > 0 then return id end
    end
end

-- The enchant on the main hand in the shape SpellstonePlan wants, or nil.
local function SpellstoneEnchant()
    local e = ns.MainHandEnchant()
    if not e then return nil end
    if not e.has then return { has = false } end
    local name = e.tooltipName
    if name == "" then name = "not a spellstone" end
    return { has = true, msLeft = e.msLeft, spellstone = ns.IsSpellstoneEnchant(e.id, name) }
end

local function SpellstoneState(s)
    local weapon = GetInventoryItemID and GetInventoryItemID("player", 16)
    return {
        known = ns.PlayerKnowsSpell(ns.SPELLSTONE_CREATE_IDS),
        dead = UnitIsDeadOrGhost("player"),
        mounted = (IsMounted and IsMounted()) or (UnitOnTaxi and UnitOnTaxi("player")) or false,
        hasWeapon = weapon ~= nil and not ns.IsSecret(weapon),
        inCombat = InCombatLockdown(),
        inCombatToo = s.inCombat,
        enchant = SpellstoneEnchant(),
        warnMinutes = s.warnMinutes or 0,
        replaceOthers = s.replaceOthers,
        stoneInBags = StoneInBags(),
        shards = ns.GetItemCount(SOUL_SHARD_ITEM) or 0,
    }
end

-- The enchant running out fires no event, so check again right when it will.
-- Checks run on many events, so keep one timer and only move it when the
-- target time changes.
local stoneTimer, stoneTimerAt, stoneTimerToken = nil, nil, 0
local function ScheduleSpellstoneRecheck(seconds)
    if not C_Timer then return end
    local at = seconds and (GetTime() + seconds) or nil
    if at and stoneTimerAt and math.abs(at - stoneTimerAt) < 1 then return end
    if stoneTimer and stoneTimer.Cancel then stoneTimer:Cancel() end
    stoneTimer, stoneTimerAt = nil, at
    stoneTimerToken = stoneTimerToken + 1
    if not at then return end
    local mine = stoneTimerToken
    local function fire()
        if mine ~= stoneTimerToken then return end
        stoneTimer, stoneTimerAt = nil, nil
        ns.Evaluate()
    end
    if C_Timer.NewTimer then
        stoneTimer = C_Timer.NewTimer(seconds, fire)
    else
        C_Timer.After(seconds, fire)
    end
end

local lastStonePlan

local function HighestKnownCreate()
    for _, id in ipairs(ns.SPELLSTONE_CREATE_IDS) do
        if ns.PlayerKnowsSpell({ id }) then return id end
    end
    return ns.SPELLSTONE_CREATE_IDS[#ns.SPELLSTONE_CREATE_IDS]
end

ns.RegisterAlert({
    key = "spellstone",
    name = "Spellstone",
    description = "Shows your Spellstone when its enchant is gone from your main-hand weapon (or was never applied), or Create Spellstone when you have none in your bags and a Soul Shard to make one.",
    class = "WARLOCK",
    iconSpellID = 2362,
    testLabel = "3m left",
    defaults = { enabled = true, warnMinutes = 0, replaceOthers = false, inCombat = true },
    events = { "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED", "SPELLS_CHANGED",
               "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
               "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST",
               "PLAYER_MOUNT_DISPLAY_CHANGED", "PLAYER_CONTROL_LOST", "PLAYER_CONTROL_GAINED" },
    unitEvents = { player = { "UNIT_INVENTORY_CHANGED" } },
    options = {
        { type = "toggle", key = "enabled", label = "Enable",
          desc = "Only once you've learned Create Spellstone." },
        { type = "slider", key = "warnMinutes", label = "Warn before it ends", min = 0, max = 10, suffix = " min" },
        { type = "toggle", key = "replaceOthers", label = "Also replace other weapon enchants",
          desc = "Off: an oil or other stone on your weapon counts as fine." },
        { type = "toggle", key = "inCombat", label = "In combat too",
          desc = "Using the stone works in combat; creating one is a 5 sec cast." },
    },

    check = function(s)
        local plan, recheck = ns.SpellstonePlan(SpellstoneState(s))
        ScheduleSpellstoneRecheck(recheck)
        lastStonePlan = plan
        if not plan then return false end
        return true, ns.SpellstonePlanLabel(plan)
    end,

    display = function(s)
        local plan = lastStonePlan
        if plan and plan.action == "use" then
            local tex, key = ns.ItemButtonInfo(STONE_BUTTON_IDS[plan.item])
            return tex or ns.ItemIcon(plan.item), key
        end
        local tex, key = ns.SpellButtonInfo(ns.SPELLSTONE_CREATE_IDS)
        if not tex then
            local _
            _, tex = ns.SpellNameAndIcon(HighestKnownCreate())
        end
        return tex, key
    end,
    buttonSpells = function() return ns.SPELLSTONE_CREATE_IDS end,

    describe = function(s)
        local plan = ns.SpellstonePlan(SpellstoneState(s))
        if plan then return ns.SpellstonePlanText(plan) end
        return "Spellstone missing from your main-hand weapon (use it, or create one)"
    end,

    explain = function(s)
        local function yn(v) return v and "|cff00ff00yes|r" or "|cffff0000no|r" end
        local st = SpellstoneState(s)
        local lines = {}
        lines[#lines + 1] = "enabled: " .. yn(s.enabled)
        lines[#lines + 1] = "knows Create Spellstone: " .. yn(st.known)
        lines[#lines + 1] = "main-hand weapon: " .. yn(st.hasWeapon) .. ", dead: " .. yn(st.dead)
            .. ", mounted/taxi: " .. yn(st.mounted) .. ", in combat: " .. yn(st.inCombat)
        local raw = ns.MainHandEnchant()
        if not raw then
            lines[#lines + 1] = "main-hand enchant: can't tell (hidden or no API)"
        else
            lines[#lines + 1] = ("main-hand enchant: %s, id %s, %s left%s"):format(
                raw.has and "yes" or "none", tostring(raw.id),
                raw.msLeft and (math.floor(raw.msLeft / 60000) .. " min") or "?",
                raw.tooltipName and (", tooltip: " .. raw.tooltipName) or "")
        end
        lines[#lines + 1] = "Spellstone in bags: " .. (st.stoneInBags and tostring(ns.ItemName(st.stoneInBags) or st.stoneInBags) or "none")
            .. ", Soul Shards: " .. tostring(st.shards)
        local plan = ns.SpellstonePlan(st)
        lines[#lines + 1] = "now: " .. (plan and ns.SpellstonePlanText(plan) or "nothing to do")
        return lines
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
