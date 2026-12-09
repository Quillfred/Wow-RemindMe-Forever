-- Tests for the Demonic Sacrifice planner (pure functions, no game API).
-- Run from the repository root:  lua5.1 tests/test_sacrifice.lua

local ns = {}
assert(loadfile("RemindMeForever/SacrificePlan.lua"))("RemindMeForever", ns)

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

local function str(plan)
    if not plan then return "nothing" end
    return plan.action .. " " .. plan.demon .. " (" .. plan.reason .. ")"
end
local function all() return true end
local function plan(keepUp, keepOut, buffs, pet, master, canSummon)
    return ns.SacrificePlan({ keepUp = keepUp, keepOut = keepOut, buffs = buffs, pet = pet,
        master = master ~= false, canSummon = canSummon or all })
end

local DEMONS = { "imp", "succubus", "voidwalker", "felhunter" }
local PETS = { "imp", "succubus", "voidwalker", "felhunter", "other", false } -- false = none out
local function petName(p) return p or "none" end

---------------------------------------------------------------------------
-- a. "Keep up" choice, buff missing, each demon out and none
---------------------------------------------------------------------------
for _, keep in ipairs(DEMONS) do
    for _, pet in ipairs(PETS) do
        local p = plan(keep, "none", {}, pet or nil)
        local want = (pet == keep) and ("sacrifice " .. keep .. " (keep)") or ("summon " .. keep .. " (keep)")
        check(("keep %s, buff missing, %s out -> %s"):format(keep, petName(pet), want), str(p) == want, str(p))
    end
end

-- Can't summon the right demon -> nothing (never suggest something you can't cast)
check("keep imp, buff missing, Imp not learned, VW out -> nothing",
    str(plan("imp", "none", {}, "voidwalker", true, function(k) return k ~= "imp" end)) == "nothing")

---------------------------------------------------------------------------
-- Another sacrifice buff doesn't satisfy the chosen one
---------------------------------------------------------------------------
for _, other in ipairs({ "succubus", "voidwalker", "felhunter" }) do
    local p = plan("imp", "succubus", { [other] = true }, "voidwalker")
    check(("keep imp: %s buff up instead -> summon imp"):format(other), str(p) == "summon imp (keep)", str(p))
end
check("keep imp: Fel Energy up, Imp out -> sacrifice imp",
    str(plan("imp", "succubus", { voidwalker = true }, "imp")) == "sacrifice imp (keep)")

---------------------------------------------------------------------------
-- "Any": any sacrifice buff counts; with none, sacrifice whatever demon is out
---------------------------------------------------------------------------
for _, pet in ipairs(PETS) do
    local p = plan("any", "none", {}, pet or nil)
    local known = pet and pet ~= "other"
    local want = known and ("sacrifice " .. pet .. " (keep)") or "nothing"
    check(("keep any, no buff, %s out -> %s"):format(petName(pet), want), str(p) == want, str(p))
end
for _, kind in ipairs(DEMONS) do
    check(("keep any, %s buff up, VW out, keep out none -> nothing"):format(kind),
        str(plan("any", "none", { [kind] = true }, "voidwalker")) == "nothing")
end

---------------------------------------------------------------------------
-- b. Burning Shadow up: each "Pet to keep out" choice, each demon out and none
---------------------------------------------------------------------------
for _, keepOut in ipairs({ "succubus", "voidwalker", "felhunter", "imp", "none" }) do
    for _, pet in ipairs(PETS) do
        local p = plan("imp", keepOut, { imp = true }, pet or nil)
        local want
        if keepOut == "none" or keepOut == "imp" or pet == keepOut then
            want = "nothing"
        else
            want = "summon " .. keepOut .. " (master)"
        end
        check(("Burning Shadow up, keep out %s, %s out -> %s"):format(keepOut, petName(pet), want), str(p) == want, str(p))
    end
end

-- The sacrificed demon is never suggested by step b, for every "Keep up" choice.
for _, keep in ipairs(DEMONS) do
    for _, pet in ipairs(PETS) do
        local p = plan(keep, keep, { [keep] = true }, pet or nil)
        check(("keep %s up, keep out %s (same), %s out -> nothing"):format(keep, keep, petName(pet)),
            p == nil, str(p))
    end
end
-- "Any" mode: the demon whose buff is up is never suggested either.
check("keep any, Touch of Fire up, keep out succubus, none out -> nothing",
    plan("any", "succubus", { succubus = true }, nil) == nil)
check("keep any, Burning Shadow up, keep out succubus, none out -> summon succubus",
    str(plan("any", "succubus", { imp = true }, nil)) == "summon succubus (master)")

-- Step b needs Master Demonologist, and a learned Summon spell.
check("no Master Demonologist -> nothing", plan("imp", "succubus", { imp = true }, nil, false) == nil)
check("Succubus not learned -> nothing",
    plan("imp", "succubus", { imp = true }, "voidwalker", true, function(k) return k ~= "succubus" end) == nil)
-- Step a wins over step b.
check("buff missing and Master Demonologist -> step a first",
    str(plan("imp", "succubus", {}, "succubus")) == "summon imp (keep)")

---------------------------------------------------------------------------
-- 0 Soul Shards: don't start the sacrifice if you couldn't summon your pet back
---------------------------------------------------------------------------
-- canSummon: known and affordable (Imp free, the rest need a shard); knowsSummon: known.
local function noShards(k) return k == "imp" end
local function plan0(keepUp, keepOut, buffs, pet, knows)
    return ns.SacrificePlan({ keepUp = keepUp, keepOut = keepOut, buffs = buffs, pet = pet,
        master = true, canSummon = noShards, knowsSummon = knows or all })
end
for _, pet in ipairs(PETS) do
    local p, why, back = plan0("imp", "succubus", {}, pet or nil)
    check(("0 shards, keep imp, keep out succubus, %s out -> nothing (noShard)"):format(petName(pet)),
        p == nil and why == "noShard" and back == "succubus", str(p) .. " " .. tostring(why))
end
local p0 = plan0("imp", "none", {}, "voidwalker")
check("0 shards, keep out 'none': summon Imp still shows", str(p0) == "summon imp (keep)", str(p0))
p0 = plan0("imp", "succubus", {}, "voidwalker", function(k) return k ~= "succubus" end)
check("0 shards, Succubus not learned yet: summon Imp still shows", str(p0) == "summon imp (keep)", str(p0))
p0 = plan0("succubus", "imp", {}, "imp")
check("0 shards, keep Touch of Fire, Succubus can't be summoned -> nothing",
    p0 == nil, str(p0))
p0 = plan0("succubus", "imp", {}, "succubus")
check("0 shards, Succubus out, keep out Imp (free): sacrifice Succubus", str(p0) == "sacrifice succubus (keep)", str(p0))
p0 = plan0("any", "succubus", {}, "imp")
check("0 shards, keep any, Imp out, keep out succubus -> nothing", p0 == nil, str(p0))
p0 = ns.SacrificePlan({ keepUp = "imp", keepOut = "succubus", buffs = {}, pet = "imp", master = true, canSummon = all })
check("with shards: sacrifice Imp as before", str(p0) == "sacrifice imp (keep)", str(p0))

---------------------------------------------------------------------------
-- Buffs hidden (in combat etc.): nothing
---------------------------------------------------------------------------
check("buffs unknown -> nothing", plan("imp", "succubus", nil, "imp") == nil)

---------------------------------------------------------------------------
-- Text
---------------------------------------------------------------------------
check("text: sacrifice", ns.SacrificePlanText(plan("imp", "none", {}, "imp")) == "Burning Shadow missing: sacrifice your Imp")
check("text: summon", ns.SacrificePlanText(plan("imp", "none", {}, "voidwalker")) == "Burning Shadow missing: summon your Imp")
check("text: master", ns.SacrificePlanText(plan("imp", "succubus", { imp = true }, nil)) == "Summon your Succubus for Master Demonologist")
check("text: Incubus name", ns.SacrificePlanText(plan("imp", "succubus", { imp = true }, nil), "Incubus")
    == "Summon your Incubus for Master Demonologist")
check("text: Touch of Fire", ns.SacrificePlanText(plan("succubus", "imp", {}, "succubus"))
    == "Touch of Fire missing: sacrifice your Succubus")
check("label: sacrifice", ns.SacrificePlanLabel(plan("imp", "none", {}, "imp")) == "sac Imp")

print(string.format("\n%d/%d passed", count - failures, count))
os.exit(failures == 0 and 0 or 1)
