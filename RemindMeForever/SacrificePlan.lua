-- RemindMe Forever: what the Demonic Sacrifice reminder should suggest.
-- Pure functions (no game API), so every case can be tested outside the game.
-- Alerts.lua gathers the game state and calls ns.SacrificePlan.
--
-- Demon kinds: "imp", "voidwalker", "succubus" (Succubus or Incubus), "felhunter".
-- Forever's sacrifice buffs (client 1.60.1):
--   Imp -> Burning Shadow 18789 (Shadow damage)   Succubus/Incubus -> Touch of Fire 18791 (Fire damage)
--   Voidwalker -> Fel Energy 18792 (mana)          Felhunter -> Fel Stamina 18790 (health)

local ADDON, ns = ...

ns.SACRIFICE_DEMONS = { "imp", "succubus", "voidwalker", "felhunter" }

ns.SACRIFICE_BUFFS = {
    imp        = { id = 18789, name = "Burning Shadow" },
    succubus   = { id = 18791, name = "Touch of Fire" },
    voidwalker = { id = 18792, name = "Fel Energy" },
    felhunter  = { id = 18790, name = "Fel Stamina" },
}

ns.DEMON_NAMES = {
    imp = "Imp", voidwalker = "Voidwalker", succubus = "Succubus", felhunter = "Felhunter",
}

-- state = {
--   keepUp     = "imp" | "succubus" | "voidwalker" | "felhunter" | "any",
--   keepOut    = "succubus" | "voidwalker" | "felhunter" | "imp" | "none",
--   buffs      = { [kind] = true } for each sacrifice buff on you (nil = can't tell),
--   pet        = kind of the demon out, "other" (unknown demon) or nil (none out),
--   master     = true if Master Demonologist is learned,
--   canSummon  = function(kind) -> true if you know that demon's Summon spell,
-- }
-- Returns nil (nothing to do) or
--   { action = "sacrifice" | "summon", demon = kind, reason = "keep" | "master", buff = kind }
-- where buff is the sacrifice buff being kept up.
function ns.SacrificePlan(state)
    local buffs = state.buffs
    if buffs == nil then return nil end -- the game is hiding buffs: don't guess
    local keepUp = state.keepUp or "imp"
    local pet = state.pet
    local canSummon = state.canSummon or function() return false end

    -- Which sacrifice buff counts, and is it up?
    local sacrificed
    if keepUp == "any" then
        for _, kind in ipairs(ns.SACRIFICE_DEMONS) do
            if buffs[kind] then sacrificed = kind break end
        end
        if not sacrificed then
            -- Any demon will do; only a known kind can be sacrificed for a buff.
            if pet and ns.SACRIFICE_BUFFS[pet] then
                return { action = "sacrifice", demon = pet, reason = "keep", buff = pet }
            end
            return nil
        end
    else
        if not buffs[keepUp] then
            -- a. Buff missing: sacrifice the right demon, or summon it first.
            if pet == keepUp then
                return { action = "sacrifice", demon = keepUp, reason = "keep", buff = keepUp }
            end
            if canSummon(keepUp) then
                return { action = "summon", demon = keepUp, reason = "keep", buff = keepUp }
            end
            return nil
        end
        sacrificed = keepUp
    end

    -- b. Buff is up: the pet to keep out for Master Demonologist. Never the
    -- sacrificed demon, since summoning it again cancels the buff.
    local keepOut = state.keepOut or "none"
    if not state.master or keepOut == "none" or keepOut == sacrificed then return nil end
    if pet == keepOut then return nil end
    if not canSummon(keepOut) then return nil end
    return { action = "summon", demon = keepOut, reason = "master", buff = sacrificed }
end

-- What to tell the player, e.g. "Burning Shadow missing: sacrifice your Imp".
-- demonName overrides the demon's name (e.g. "Incubus" for the succubus kind).
function ns.SacrificePlanText(plan, demonName)
    if not plan then return nil end
    local name = demonName or ns.DEMON_NAMES[plan.demon] or plan.demon
    if plan.reason == "master" then
        return "Summon your " .. name .. " for Master Demonologist"
    end
    local buff = ns.SACRIFICE_BUFFS[plan.buff]
    local what = buff and buff.name or "Sacrifice buff"
    if plan.action == "sacrifice" then
        return what .. " missing: sacrifice your " .. name
    end
    return what .. " missing: summon your " .. name
end

-- Short text for under the icon (it's only about 8 characters wide).
local SHORT = { imp = "Imp", voidwalker = "VW", succubus = "Succ", felhunter = "FH" }
function ns.SacrificePlanLabel(plan, demonName)
    if not plan then return nil end
    if plan.action == "sacrifice" then
        local short = (demonName == "Incubus") and "Incu" or SHORT[plan.demon]
        return "sac " .. (short or "")
    end
    if plan.reason == "master" then return "Master D" end
    return "then sac"
end
