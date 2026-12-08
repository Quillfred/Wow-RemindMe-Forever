-- RemindMe Forever: what the Spellstone reminder should suggest.
-- Pure functions (no game API), so every case can be tested outside the game.
-- Alerts.lua gathers the game state and calls ns.SpellstonePlan.
--
-- On Forever, using a Spellstone puts a temporary weapon enchant on the main
-- hand for 2 hours (not a buff on you). Client 1.60.1 data:
--   Create Spellstone 2362 / 17727 / 17728 (needs a Soul Shard)
--   Items: Spellstone 5522, Greater 13602, Major 13603
--   Weapon enchants: "Spellstone 1" 8059, "Spellstone 2" 8060, "Spellstone 3" 8061

local ADDON, ns = ...

ns.SPELLSTONE_CREATE_IDS = { 17728, 17727, 2362 }    -- highest rank first
ns.SPELLSTONE_ITEMS = { 13603, 13602, 5522 }         -- highest first
ns.SPELLSTONE_ENCHANTS = { [8059] = true, [8060] = true, [8061] = true }

-- True / false for an enchant, or nil when it can't be told (no ID and no name).
function ns.IsSpellstoneEnchant(enchantID, tooltipName)
    if type(enchantID) == "number" then return ns.SPELLSTONE_ENCHANTS[enchantID] == true end
    if type(tooltipName) == "string" then return tooltipName:find("^Spellstone") ~= nil end
    return nil
end

-- state = {
--   known        = true if you know any rank of Create Spellstone,
--   dead, mounted (mounted or on a taxi), hasWeapon (main hand equipped),
--   inCombat, inCombatToo (option),
--   enchant      = nil when the game won't say, else
--                  { has = bool, msLeft = number|nil, spellstone = true|false|nil },
--   warnMinutes  = 0-10 (0 = only when gone),
--   replaceOthers = option: also remind when another enchant is on the weapon,
--   stoneInBags  = item ID of the best Spellstone in your bags, or nil,
--   shards       = Soul Shards in your bags,
-- }
-- Returns plan, recheckSeconds:
--   plan = nil, or { action = "use" | "create", item = id, minutesLeft = n|nil, noShards = bool }
--   recheckSeconds = when the answer will change on its own (the enchant
--   running out fires no event), or nil.
function ns.SpellstonePlan(state)
    if not state.known then return nil end
    if state.dead or state.mounted or not state.hasWeapon then return nil end
    if state.inCombat and not state.inCombatToo then return nil end
    local e = state.enchant
    if e == nil then return nil end -- can't tell: don't guess

    local minutesLeft, recheck
    if e.has then
        if e.spellstone == nil then return nil end
        if e.spellstone then
            local left = (type(e.msLeft) == "number") and e.msLeft / 1000 or nil
            if not left then return nil end
            local warn = (state.warnMinutes or 0) * 60
            if left > warn then
                return nil, (left - warn) + 0.5
            end
            -- Inside the warning window: show, and refresh the minutes shown.
            minutesLeft = math.max(1, math.ceil(left / 60))
            recheck = math.min(left + 0.5, 60)
        elseif not state.replaceOthers then
            return nil -- an oil or another stone: leave it be
        end
    end

    local plan = { minutesLeft = minutesLeft }
    if state.stoneInBags then
        plan.action, plan.item = "use", state.stoneInBags
    else
        plan.action = "create"
        plan.noShards = (state.shards or 0) == 0
    end
    return plan, recheck
end

-- Short text under the icon (about 8 characters fit).
function ns.SpellstonePlanLabel(plan)
    if not plan then return nil end
    if plan.minutesLeft then return plan.minutesLeft .. "m left" end
    if plan.action == "create" and plan.noShards then return "0 shards" end
    return nil
end

-- What to tell the player.
function ns.SpellstonePlanText(plan)
    if not plan then return nil end
    local head = plan.minutesLeft and ("Spellstone ends in " .. plan.minutesLeft .. "m")
        or "Spellstone worn off"
    if plan.action == "use" then return head .. ": use your Spellstone" end
    if plan.noShards then return head .. ": create a Spellstone (you need a Soul Shard)" end
    return head .. ": create a Spellstone"
end
