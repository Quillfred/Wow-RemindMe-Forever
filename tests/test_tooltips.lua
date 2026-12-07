-- Tests for the spell tooltip damage numbers (pure functions, no game API).
-- Run from the repository root:  lua5.1 tests/test_tooltips.lua

local ns = { IsSecret = function() return false end }
local chunk = assert(loadfile("RemindMeForever/Tooltips.lua"))
chunk("RemindMeForever", ns)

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
local function near(a, b, eps) return a ~= nil and b ~= nil and math.abs(a - b) <= (eps or 1e-6) end
local function show(v) return v == nil and "nil" or tostring(v) end

local function rowsText(rows)
    if not rows then return "nil" end
    local out = {}
    for _, r in ipairs(rows) do out[#out + 1] = r[1] .. "=" .. r[2] end
    return table.concat(out, " | ")
end

---------------------------------------------------------------------------
-- Parsing
---------------------------------------------------------------------------
local p

p = ns.ParseSpellDamage("Sends a shadowy bolt at the enemy, causing 13 to 18 Shadow damage.")
check("direct: Shadow Bolt range averages", p and near(p.direct, 15.5) and p.dot == nil, p and show(p.direct))

p = ns.ParseSpellDamage("Corrupts the target, causing 309 Shadow damage over 18 sec.")
check("DoT: Corruption", p and p.direct == nil and near(p.dot, 309) and near(p.dotDur, 18))

p = ns.ParseSpellDamage("Burns the enemy for 11 Fire damage and then an additional 20 Fire damage over 15 sec.")
check("direct + DoT: Immolate (single direct number)", p and near(p.direct, 11) and near(p.dot, 20) and near(p.dotDur, 15),
    p and (show(p.direct) .. "/" .. show(p.dot)))

p = ns.ParseSpellDamage("Burns the enemy for 258 to 282 Fire damage and then an additional 510 Fire damage over 15 sec.")
check("direct + DoT: Immolate (range)", p and near(p.direct, 270) and near(p.dot, 510) and near(p.dotDur, 15))

p = ns.ParseSpellDamage("Transfers 10 health every 1 sec from the target to the caster. Lasts 5 sec.")
check("channel drain: Drain Life", p and near(p.dot, 50) and near(p.dotDur, 5) and p.direct == nil,
    p and (show(p.dot) .. "/" .. show(p.dotDur)))

p = ns.ParseSpellDamage("Transfers 15 health from the target to the caster every 3 sec. Lasts 30 sec.")
check("drain DoT: Siphon Life", p and near(p.dot, 150) and near(p.dotDur, 30))

p = ns.ParseSpellDamage("Drains the soul of the target, causing 55 Shadow damage over 15 sec. If the target dies while being drained, the caster gains a Soul Shard.")
check("channel: Drain Soul", p and near(p.dot, 55) and near(p.dotDur, 15) and p.direct == nil)

p = ns.ParseSpellDamage("Ignites the area surrounding the caster, causing 83 Fire damage to herself and 83 Fire damage to all nearby enemies every 1 sec. Lasts 15 sec.")
check("channel ticks: Hellfire ignores self-damage", p and near(p.dot, 1245) and near(p.dotDur, 15) and p.direct == nil,
    p and (show(p.direct) .. "/" .. show(p.dot)))

p = ns.ParseSpellDamage("Calls down a fiery rain to burn enemies in the area of effect for 240 Fire damage over 8 sec.")
check("channel: Rain of Fire", p and near(p.dot, 240) and near(p.dotDur, 8))

p = ns.ParseSpellDamage("Causes the enemy target to run in horror for 3 sec and causes 301 Shadow damage. The caster gains 100% of the damage caused in health.")
check("direct single: Death Coil", p and near(p.direct, 301) and p.dot == nil, p and show(p.direct))

p = ns.ParseSpellDamage("Corrupts the target, causing 1,309 Shadow damage over 18 sec.")
check("thousands separator (DoT)", p and near(p.dot, 1309))

p = ns.ParseSpellDamage("Blasts the enemy for 1,020 to 1,180 Fire damage.")
check("thousands separator (direct range)", p and near(p.direct, 1100))

check("no damage: Demon Skin", ns.ParseSpellDamage("Protects the caster, increasing armor by 30 and increasing health regeneration by 2. Lasts 30 min.") == nil)
check("no damage: Summon Imp", ns.ParseSpellDamage("Summons an Imp under the command of the Warlock.") == nil)
check("no damage: Life Tap", ns.ParseSpellDamage("Converts 38 health into 30 mana.") == nil)
check("no damage: Health Funnel (gives your health away)",
    ns.ParseSpellDamage("Transfers 12 health every 1 sec from the caster to the demon. Lasts 10 sec.") == nil)
check("no damage: Consume Shadows (heal)", ns.ParseSpellDamage("Restores 4 health every 2 sec to the Voidwalker. Lasts 10 sec.") == nil)
check("no damage: Shadow Ward (absorb)", ns.ParseSpellDamage("Absorbs 290 Shadow damage. Lasts 30 sec.") == nil)
check("no damage: Demonic Sacrifice (percent buff)",
    ns.ParseSpellDamage("Imp: Increases your Shadow damage by 15%. Succubus/Incubus: Increases your Fire damage by 15%.") == nil)
check("no damage: empty / nil", ns.ParseSpellDamage("") == nil and ns.ParseSpellDamage(nil) == nil)

---------------------------------------------------------------------------
-- Maths
---------------------------------------------------------------------------
local n

-- Corruption example: 309 over 18 sec, 1.7 sec cast, 160 mana -> 17.2 / 182 / 1.93
n = ns.SpellDamageNumbers({ dot = 309, dotDur = 18 }, 1700, false, 160)
check("Corruption DoT DPS 17.2", n and string.format("%.1f", n.dps) == "17.2", n and show(n.dps))
check("Corruption per cast sec 182", n and math.floor(n.perCast + 0.5) == 182, n and show(n.perCast))
check("Corruption per mana 1.93", n and string.format("%.2f", n.perMana) == "1.93", n and show(n.perMana))
local rows = rowsText(ns.FormatSpellDamageRows(n))
check("Corruption rows", rows == "DPS (over 18 sec)=17.2 | Damage per cast second=182 | Damage per mana=1.93", rows)

-- In-game Corruption Rank 4: 424 over 18 sec, 160 mana. 246 per cast second
-- matches a cast time of about 1724 ms that the tooltip rounds to "1.7 sec".
n = ns.SpellDamageNumbers({ dot = 424, dotDur = 18 }, 1724, false, 160)
rows = rowsText(ns.FormatSpellDamageRows(n))
check("Corruption Rank 4 rows (23.6 / 246 / 2.65)",
    rows == "DPS (over 18 sec)=23.6 | Damage per cast second=246 | Damage per mana=2.65", rows)

-- Instant DoT (Improved Corruption 5/5): castTime 0, not channeled -> 1.5 s floor
n = ns.SpellDamageNumbers({ dot = 309, dotDur = 18 }, 0, false, 160)
check("instant uses 1.5 s GCD floor", n and near(n.perCast, 206), n and show(n.perCast))

-- Direct: Shadow Bolt 13-18, 1.7 s, 25 mana
n = ns.SpellDamageNumbers({ direct = 15.5 }, 1700, false, 25)
check("direct: no DoT DPS", n and n.dps == nil)
check("direct: per cast sec", n and near(n.perCast, 15.5 / 1.7))
check("direct: per mana", n and near(n.perMana, 0.62))
rows = rowsText(ns.FormatSpellDamageRows(n))
check("direct rows: no DPS row", rows == "Damage per cast second=9 | Damage per mana=0.62", rows)

-- Direct + DoT: Immolate 11 + 20 over 15, 2 s cast, 25 mana
n = ns.SpellDamageNumbers({ direct = 11, dot = 20, dotDur = 15 }, 2000, false, 25)
check("direct+DoT: DPS uses DoT only", n and near(n.dps, 20 / 15))
check("direct+DoT: per cast uses total", n and near(n.perCast, 31 / 2))
check("direct+DoT: per mana uses total", n and near(n.perMana, 31 / 25))

-- Channel: Drain Life 50 over 5, castTime 0, 55 mana
n = ns.SpellDamageNumbers({ dot = 50, dotDur = 5 }, 0, true, 55)
check("channel: per cast = total / channel time", n and near(n.perCast, 10))
check("channel: no separate DoT DPS", n and n.dps == nil)
rows = rowsText(ns.FormatSpellDamageRows(n))
check("channel rows: Drain Life has no DPS row", rows == "Damage per cast second=10 | Damage per mana=0.91", rows)

-- Non-mana cost: skip per mana
n = ns.SpellDamageNumbers({ direct = 100 }, 0, false, nil)
check("no mana cost: per mana skipped", n and n.perMana == nil and near(n.perCast, 100 / 1.5))
rows = rowsText(ns.FormatSpellDamageRows(n))
check("no mana cost: no per-mana row", rows == "Damage per cast second=67", rows)

-- Options: hide some numbers
n = ns.SpellDamageNumbers({ dot = 309, dotDur = 18 }, 1700, false, 160)
rows = rowsText(ns.FormatSpellDamageRows(n, { dps = false, perCast = false, perMana = true }))
check("only per mana shown", rows == "Damage per mana=1.93", rows)
check("all hidden -> no rows", ns.FormatSpellDamageRows(n, { dps = false, perCast = false, perMana = false }) == nil)
rows = rowsText(ns.FormatSpellDamageRows(ns.SpellDamageNumbers({ dot = 30, dotDur = 4.5 }, 0, false, nil)))
check("fractional duration in label", rows:find("DPS (over 4.5 sec)=6.7", 1, true) ~= nil, rows)
check("nil numbers -> no rows", ns.FormatSpellDamageRows(nil) == nil)
check("nil parse -> nil numbers", ns.SpellDamageNumbers(nil, 1500, false, 10) == nil)

print(string.format("\n%d/%d passed", count - failures, count))
os.exit(failures == 0 and 0 or 1)
