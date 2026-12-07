-- RemindMe Forever: damage numbers on spell tooltips.
-- Adds a line like "17.2 DPS over 18s · 182 per cast sec · 1.93 per mana" to
-- damage spells, read from the game (description text, cast time, mana cost).
-- The parsing and maths below are pure functions (no game API) so they can be
-- tested outside the game; the tooltip hook is at the bottom.

local ADDON, ns = ...

local GCD = 1.5 -- seconds; the floor for instant casts
local DOT = "\194\183" -- middle dot separator

---------------------------------------------------------------------------
-- Description parsing (English descriptions)
---------------------------------------------------------------------------
local function Num(s)
    if not s then return nil end
    return tonumber((s:gsub(",", "")))
end

-- Words that may come right before a direct-damage number. Anything else
-- ("absorbs 290 Shadow damage", "adds 10 Fire damage") is not damage dealt.
local DIRECT_LEADS = {
    causing = true, causes = true, cause = true, ["for"] = true,
    dealing = true, deals = true, deal = true, inflicting = true,
    inflicts = true, inflict = true, doing = true, does = true,
}

-- "... 83 Fire damage to herself" (Hellfire) is damage to you, not the enemy.
local function HitsSelf(after)
    after = after:lower()
    return after:find("^ to %a*self") or after:find("^ to you") or after:find("^ to the caster")
end

local NUM = "(%d[%d,]*)"

-- Returns { direct = avg or nil, dot = total or nil, dotDur = sec or nil },
-- or nil when the description has no damage this understands.
function ns.ParseSpellDamage(desc)
    if type(desc) ~= "string" or desc == "" then return nil end
    local text = desc:gsub("\r?\n", " ")
    local dot, dotDur

    -- Drains: "Transfers 10 health every 1 sec from the target to the caster. Lasts 5 sec."
    -- Only health taken from the target counts (Health Funnel gives yours away).
    local lower = text:lower()
    if lower:find("from the target") then
        local hs, he, amount, tick = lower:find(NUM .. " health [^%d.]-every (%d[%d.]*) sec")
        local lasts = lower:match("lasts (%d[%d.]*) sec")
        if hs and lasts then
            local a, t, d = Num(amount), tonumber(tick), tonumber(lasts)
            if a and t and d and t > 0 then
                dot, dotDur = a * d / t, d
            end
            text = text:sub(1, hs - 1) .. text:sub(he + 1)
        end
    end

    -- Ticks: "83 Fire damage to all nearby enemies every 1 sec. Lasts 15 sec."
    if not dot then
        local ts, te, amount, _, tick = text:find(NUM .. " (%a+) damage [^%d.]-every (%d[%d.]*) sec")
        local lasts = text:lower():match("lasts (%d[%d.]*) sec")
        if ts and lasts then
            local a, t, d = Num(amount), tonumber(tick), tonumber(lasts)
            if a and t and d and t > 0 then
                dot, dotDur = a * d / t, d
            end
            text = text:sub(1, ts - 1) .. text:sub(te + 1)
        end
    end

    -- Over time: "causing 309 Shadow damage over 18 sec",
    -- "and then an additional 20 Fire damage over 15 sec"
    if not dot then
        local os_, oe, amount, _, dur = text:find(NUM .. " (%a+) damage over (%d[%d.]*) sec")
        if os_ then
            dot, dotDur = Num(amount), tonumber(dur)
            text = text:sub(1, os_ - 1) .. text:sub(oe + 1)
        end
    end

    -- Direct: "causing 13 to 18 Shadow damage", "Burns the enemy for 11 Fire damage"
    local direct
    local pos = 1
    while true do
        local s, e, lo, hi = text:find(NUM .. " to " .. NUM .. " %a+ damage", pos)
        local single = false
        if not s then
            s, e, lo = text:find(NUM .. " %a+ damage", pos)
            single = true
        end
        if not s then break end
        local lead = text:sub(1, s - 1):match("(%a+)%s+$")
        lead = lead and lead:lower()
        if lead and DIRECT_LEADS[lead] and not HitsSelf(text:sub(e + 1)) then
            local a = Num(lo)
            local b = single and a or Num(hi)
            if a and b then direct = (a + b) / 2 end
            break
        end
        pos = e + 1
    end

    if (not direct or direct <= 0) and (not dot or dot <= 0 or not dotDur or dotDur <= 0) then
        return nil
    end
    if dot and (dot <= 0 or not dotDur or dotDur <= 0) then dot, dotDur = nil, nil end
    return { direct = direct, dot = dot, dotDur = dotDur }
end

---------------------------------------------------------------------------
-- Maths
---------------------------------------------------------------------------
-- parsed: from ParseSpellDamage. castMs: cast time in ms (0 = instant/channel).
-- channeled: true for channels (the channel time is the cast time).
-- mana: mana cost, or nil when the spell costs no mana.
-- Returns { dps, dotDur, perCast, perMana } (any may be nil) or nil.
function ns.SpellDamageNumbers(parsed, castMs, channeled, mana)
    if not parsed then return nil end
    local total = (parsed.direct or 0) + (parsed.dot or 0)
    if total <= 0 then return nil end
    local out = {}

    local castSec
    if channeled then
        castSec = parsed.dotDur
        if (not castSec or castSec <= 0) and castMs and castMs > 0 then castSec = castMs / 1000 end
    else
        castSec = math.max((castMs or 0) / 1000, GCD)
        if parsed.dot and parsed.dotDur then
            out.dps = parsed.dot / parsed.dotDur
            out.dotDur = parsed.dotDur
        end
    end
    if castSec and castSec > 0 then out.perCast = total / castSec end
    if mana and mana > 0 then out.perMana = total / mana end
    if not (out.dps or out.perCast or out.perMana) then return nil end
    return out
end

local function Round(x) return math.floor(x + 0.5) end

local function Seconds(s)
    if s == math.floor(s) then return tostring(s) end
    return (string.format("%.1f", s))
end

-- show: { dps = bool, perCast = bool, perMana = bool } (nil = all on).
-- base: true to mark the numbers as not including spell power.
function ns.FormatSpellDamageLine(nums, show, base)
    if not nums then return nil end
    show = show or {}
    local parts = {}
    if nums.dps and show.dps ~= false then
        parts[#parts + 1] = string.format("%.1f DPS over %ss", nums.dps, Seconds(nums.dotDur))
    end
    if nums.perCast and show.perCast ~= false then
        parts[#parts + 1] = string.format("%d per cast sec", Round(nums.perCast))
    end
    if nums.perMana and show.perMana ~= false then
        parts[#parts + 1] = string.format("%.2f per mana", nums.perMana)
    end
    if #parts == 0 then return nil end
    local line = table.concat(parts, " " .. DOT .. " ")
    if base then line = line .. " (base)" end
    return line
end

---------------------------------------------------------------------------
-- Tooltip hook
---------------------------------------------------------------------------
-- Forever's descriptions already include spell power (checked in game: Shadow
-- Bolt went from 108-113 to 98-103 with 18 less spell power), so the numbers
-- follow your gear and need no "(base)" label.
local DESCRIPTIONS_ARE_BASE = false

local CHANNELED = SPELL_CAST_CHANNELED or "Channeled"
local LINE_COLOR = { 0.55, 0.78, 1.0 } -- soft blue, apart from the yellow description

-- True if the tooltip shows the "Channeled" cast line.
local function TooltipSaysChanneled(tooltip, data)
    if data and type(data.lines) == "table" then
        for _, line in ipairs(data.lines) do
            for _, txt in ipairs({ line.leftText, line.rightText }) do
                if txt ~= nil and not ns.IsSecret(txt) and txt == CHANNELED then return true end
            end
        end
    end
    local name = tooltip.GetName and tooltip:GetName()
    if name and not ns.IsSecret(name) and tooltip.NumLines then
        for i = 1, tooltip:NumLines() do
            for _, side in ipairs({ "TextLeft", "TextRight" }) do
                local fs = _G[name .. side .. i]
                local txt = fs and fs:GetText()
                if txt ~= nil and not ns.IsSecret(txt) and txt == CHANNELED then return true end
            end
        end
    end
    return false
end

local function Annotate(tooltip, data)
    local settings = ns.db and ns.db.tooltips
    if not settings or not settings.enabled then return end
    if tooltip.IsForbidden and tooltip:IsForbidden() then return end

    local spellID
    if tooltip.GetSpell then
        local _, id = tooltip:GetSpell()
        spellID = id
    end
    if spellID == nil and data then spellID = data.id end
    if spellID == nil or ns.IsSecret(spellID) or type(spellID) ~= "number" then return end
    if tooltip.rmfSpellLine == spellID then return end -- already added on this tooltip

    local desc = ns.SpellDescription(spellID)
    if desc == nil or ns.IsSecret(desc) then return end
    local parsed = ns.ParseSpellDamage(desc)
    if not parsed then return end

    local castMs = ns.SpellCastTimeMs(spellID)
    if ns.IsSecret(castMs) then return end
    local mana = ns.SpellManaCost(spellID)
    if mana == false then return end -- hidden by the game

    local channeled = (castMs == nil or castMs == 0) and TooltipSaysChanneled(tooltip, data)
    local nums = ns.SpellDamageNumbers(parsed, castMs, channeled, mana)
    local line = ns.FormatSpellDamageLine(nums, settings, DESCRIPTIONS_ARE_BASE)
    if not line then return end

    tooltip.rmfSpellLine = spellID
    tooltip:AddLine(line, LINE_COLOR[1], LINE_COLOR[2], LINE_COLOR[3], true)
    tooltip:Show()
end

local function SafeAnnotate(tooltip, data)
    pcall(Annotate, tooltip, data)
end

local function ClearMark(tooltip) tooltip.rmfSpellLine = nil end

local hookedClear = {}
local function HookClear(tooltip)
    if tooltip and not hookedClear[tooltip] and tooltip.HookScript then
        hookedClear[tooltip] = true
        pcall(tooltip.HookScript, tooltip, "OnTooltipCleared", ClearMark)
    end
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall
    and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Spell then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Spell, function(tooltip, data)
        HookClear(tooltip)
        SafeAnnotate(tooltip, data)
    end)
    ns.tooltipHook = "TooltipDataProcessor"
elseif GameTooltip and GameTooltip.HookScript then
    HookClear(GameTooltip)
    GameTooltip:HookScript("OnTooltipSetSpell", function(tooltip) SafeAnnotate(tooltip) end)
    ns.tooltipHook = "OnTooltipSetSpell"
end
