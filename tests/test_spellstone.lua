-- Tests for the Spellstone planner (pure functions, no game API).
-- Run from the repository root:  lua5.1 tests/test_spellstone.lua

local ns = {}
assert(loadfile("RemindMeForever/SpellstonePlan.lua"))("RemindMeForever", ns)

local failures, count = 0, 0
local function check(name, cond, detail)
    count = count + 1
    if cond then
        print("ok   " .. name)
    else
        failures = failures + 1
        print("FAIL " .. name .. (detail and ("  (" .. detail .. ")") or ""))
    end
end

-- A ready-to-alert state; each test changes what it needs (NIL clears a field).
local NIL = {}
local function base(over)
    local s = {
        known = true, dead = false, mounted = false, hasWeapon = true,
        inCombat = false, inCombatToo = true,
        enchant = { has = false }, warnMinutes = 0, replaceOthers = false,
        stoneInBags = 13603, shards = 3,
    }
    for k, v in pairs(over or {}) do if v == NIL then s[k] = nil else s[k] = v end end
    return s
end
local function enchant(id, minutes)
    return { has = true, msLeft = minutes * 60000, spellstone = ns.IsSpellstoneEnchant(id) }
end
local function str(plan)
    if not plan then return "nothing" end
    return plan.action .. (plan.item and (" " .. plan.item) or "")
        .. (plan.minutesLeft and (" " .. plan.minutesLeft .. "m") or "")
        .. (plan.noShards and " noShards" or "")
end
local NONE = "nothing"

---------------------------------------------------------------------------
-- Spellstone on the main hand
---------------------------------------------------------------------------
for _, id in ipairs({ 8059, 8060, 8061 }) do
    local p, recheck = ns.SpellstonePlan(base({ enchant = enchant(id, 90) }))
    check(("enchant %d on main hand: nothing"):format(id), p == nil, str(p))
    check(("enchant %d: recheck when it ends (90 min + 0.5 s)"):format(id), recheck == 90 * 60 + 0.5, tostring(recheck))
end

local p, recheck = ns.SpellstonePlan(base({ enchant = enchant(8059, 3), warnMinutes = 5 }))
check("8059 with 3 min left, warn 5: alert with 3m left", str(p) == "use 13603 3m", str(p))
check("label '3m left'", ns.SpellstonePlanLabel(p) == "3m left", ns.SpellstonePlanLabel(p))
check("inside the warning: recheck within a minute", recheck == 60, tostring(recheck))

p, recheck = ns.SpellstonePlan(base({ enchant = enchant(8059, 8), warnMinutes = 5 }))
check("8 min left, warn 5: nothing yet", p == nil)
check("8 min left, warn 5: recheck in 3 min + 0.5 s", recheck == 3 * 60 + 0.5, tostring(recheck))

p = ns.SpellstonePlan(base({ enchant = { has = true, msLeft = 20000, spellstone = true }, warnMinutes = 1 }))
check("20 s left, warn 1: '1m left'", str(p) == "use 13603 1m", str(p))

p = ns.SpellstonePlan(base({ enchant = enchant(8061, 3), warnMinutes = 0 }))
check("3 min left, warn 0: nothing (only when gone)", p == nil)

---------------------------------------------------------------------------
-- No enchant: use or create
---------------------------------------------------------------------------
p = ns.SpellstonePlan(base())
check("no enchant, Major Spellstone in bags: use it", str(p) == "use 13603", str(p))
p = ns.SpellstonePlan(base({ stoneInBags = 5522 }))
check("no enchant, Spellstone (rank 1) in bags: use it", str(p) == "use 5522", str(p))
p = ns.SpellstonePlan(base({ stoneInBags = NIL }))
check("no enchant, none in bags: create", str(p) == "create", str(p))
check("create: no label with shards", ns.SpellstonePlanLabel(p) == nil)
p = ns.SpellstonePlan(base({ stoneInBags = NIL, shards = 0 }))
check("none in bags, 0 shards: nothing (can't pay for Create Spellstone)", p == nil, str(p))
p = ns.SpellstonePlan(base({ stoneInBags = 13603, shards = 0 }))
check("stone in bags, 0 shards: still use it (no shard needed)", str(p) == "use 13603", str(p))
p = ns.SpellstonePlan(base({ stoneInBags = NIL, shards = 0, enchant = enchant(8059, 3), warnMinutes = 5 }))
check("warning window, no stone, 0 shards: nothing", p == nil, str(p))

---------------------------------------------------------------------------
-- Another enchant on the main hand
---------------------------------------------------------------------------
p = ns.SpellstonePlan(base({ enchant = enchant(2629, 30) })) -- e.g. a wizard oil
check("other enchant: nothing by default", p == nil, str(p))
p = ns.SpellstonePlan(base({ enchant = enchant(2629, 30), replaceOthers = true }))
check("other enchant, option on: alert", str(p) == "use 13603", str(p))
check("tooltip fallback: 'Spellstone 1 (2 hours)'", ns.IsSpellstoneEnchant(nil, "Spellstone 1 (2 hours)") == true)
check("tooltip fallback: other line", ns.IsSpellstoneEnchant(nil, "Brilliant Wizard Oil (30 min)") == false)
check("no ID and no tooltip: unknown", ns.IsSpellstoneEnchant(nil, nil) == nil)
p = ns.SpellstonePlan(base({ enchant = { has = true, msLeft = 600000, spellstone = nil } }))
check("enchant of unknown kind: nothing", p == nil)

---------------------------------------------------------------------------
-- No alert
---------------------------------------------------------------------------
check("no weapon: nothing", ns.SpellstonePlan(base({ hasWeapon = false })) == nil)
check("dead: nothing", ns.SpellstonePlan(base({ dead = true })) == nil)
check("mounted: nothing", ns.SpellstonePlan(base({ mounted = true })) == nil)
check("Create Spellstone not known: nothing", ns.SpellstonePlan(base({ known = false })) == nil)
check("in combat, option off: nothing", ns.SpellstonePlan(base({ inCombat = true, inCombatToo = false })) == nil)
check("in combat, option on: alert", str(ns.SpellstonePlan(base({ inCombat = true }))) == "use 13603")
check("enchant API hidden / unknown (nil): nothing", ns.SpellstonePlan(base({ enchant = NIL })) == nil)
check("Spellstone up with no time left reported: nothing",
    ns.SpellstonePlan(base({ enchant = { has = true, msLeft = nil, spellstone = true } })) == nil)

---------------------------------------------------------------------------
-- Text
---------------------------------------------------------------------------
check("text: use", ns.SpellstonePlanText(ns.SpellstonePlan(base())) == "Spellstone worn off: use your Spellstone")
check("text: create", ns.SpellstonePlanText(ns.SpellstonePlan(base({ stoneInBags = NIL })))
    == "Spellstone worn off: create a Spellstone")
check("text: warning", ns.SpellstonePlanText(ns.SpellstonePlan(base({ enchant = enchant(8060, 3), warnMinutes = 5 })))
    == "Spellstone ends in 3m: use your Spellstone")

print(string.format("\n%d/%d passed", count - failures, count))
os.exit(failures == 0 and 0 or 1)
