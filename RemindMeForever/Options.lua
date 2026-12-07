-- RemindMe Forever: options window (open with /rmf or the minimap button).
-- Layout: title bar, a sidebar listing "General" and each alert, and the
-- selected page on the right.

local ADDON, ns = ...

local frame
local widgets = {}     -- { refresh = function() end } entries
local refreshing = false

---------------------------------------------------------------------------
-- Style
---------------------------------------------------------------------------
local WIDTH, SIDEBAR, TITLE_H, PAD = 620, 170, 34, 20
local CONTENT_W = WIDTH - SIDEBAR - PAD * 2

local C = {
    bg       = { 0.067, 0.067, 0.082, 0.97 },
    sidebar  = { 0.047, 0.047, 0.059, 1 },
    title    = { 0.09, 0.09, 0.11, 1 },
    border   = { 0, 0, 0, 1 },
    line     = { 1, 1, 1, 0.08 },
    control  = { 0.13, 0.13, 0.155, 1 },
    controlB = { 0.25, 0.25, 0.28, 1 },
    hover    = { 1, 1, 1, 0.06 },
    accent   = { 0.95, 0.76, 0.26, 1 },
    on       = { 0.35, 0.85, 0.40, 1 },
    off      = { 0.40, 0.40, 0.43, 1 },
}

local function Tex(parent, layer, color, sub)
    local t = parent:CreateTexture(nil, layer, nil, sub)
    t:SetColorTexture(unpack(color))
    return t
end

-- 1px border around a frame.
local function Border(f, color)
    local function edge(p1, p2, w, h)
        local t = Tex(f, "BORDER", color)
        t:SetPoint(p1); t:SetPoint(p2)
        if w then t:SetWidth(w) else t:SetHeight(h) end
    end
    edge("TOPLEFT", "TOPRIGHT", nil, 1)
    edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1)
    edge("TOPLEFT", "BOTTOMLEFT", 1, nil)
    edge("TOPRIGHT", "BOTTOMRIGHT", 1, nil)
end

local function Font(parent, template, r, g, b)
    local fs = parent:CreateFontString(nil, "OVERLAY", template)
    if r then fs:SetTextColor(r, g, b) end
    fs:SetJustifyH("LEFT")
    return fs
end

local function AddonVersion()
    local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    return get and get(ADDON, "Version") or ""
end

---------------------------------------------------------------------------
-- Controls. Each takes (page, y) and returns the control and the next y.
---------------------------------------------------------------------------
local function Section(page, y, text)
    local fs = Font(page, "GameFontNormalSmall", unpack(C.accent))
    fs:SetPoint("TOPLEFT", 0, y)
    fs:SetText(text:upper())
    local line = Tex(page, "ARTWORK", C.line)
    line:SetHeight(1)
    line:SetPoint("LEFT", fs, "RIGHT", 8, 0)
    line:SetPoint("RIGHT", page, "RIGHT", 0, 0)
    line:SetPoint("TOP", fs, "CENTER", 0, 0)
    return fs, y - 24
end

local function Description(page, y, text, indent)
    local fs = Font(page, "GameFontHighlightSmall", 0.62, 0.62, 0.66)
    fs:SetPoint("TOPLEFT", indent or 0, y)
    fs:SetWidth(CONTENT_W - (indent or 0))
    fs:SetWordWrap(true)
    fs:SetSpacing(2)
    fs:SetText(text)
    return fs, y - fs:GetStringHeight() - 6
end

-- Square checkbox with a label, an optional grey hint below and an optional icon.
local function Toggle(page, y, opts)
    local indent = opts.indent or 0
    local cb = CreateFrame("CheckButton", nil, page)
    cb:SetSize(18, 18)
    cb:SetPoint("TOPLEFT", indent, y)

    local box = Tex(cb, "BACKGROUND", C.controlB)
    box:SetAllPoints()
    local inner = Tex(cb, "BACKGROUND", C.control, 1)
    inner:SetPoint("TOPLEFT", 1, -1)
    inner:SetPoint("BOTTOMRIGHT", -1, 1)

    local check = cb:CreateTexture(nil, "ARTWORK")
    check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    check:SetPoint("CENTER", 1, 0)
    check:SetSize(22, 22)
    check:SetVertexColor(unpack(C.accent))
    cb:SetCheckedTexture(check)
    local dcheck = cb:CreateTexture(nil, "ARTWORK")
    dcheck:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    dcheck:SetPoint("CENTER", 1, 0)
    dcheck:SetSize(22, 22)
    dcheck:SetDesaturated(true)
    dcheck:SetAlpha(0.5)
    cb:SetDisabledCheckedTexture(dcheck)
    cb:SetHighlightTexture(Tex(cb, "HIGHLIGHT", C.hover))

    local anchor, x = cb, 8
    if opts.icon then
        local ic = cb:CreateTexture(nil, "ARTWORK")
        ic:SetSize(18, 18)
        ic:SetPoint("LEFT", cb, "RIGHT", 8, 0)
        ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        ic:SetTexture(opts.icon)
        cb.iconTex = ic
        anchor, x = ic, 6
    end
    cb.label = Font(cb, "GameFontHighlight")
    cb.label:SetPoint("LEFT", anchor, "RIGHT", x, 0)
    cb.label:SetText(opts.label)
    -- Clicking the label toggles too.
    cb:SetHitRectInsets(0, -(cb.label:GetStringWidth() + 40), 0, 0)

    cb:SetScript("OnClick", function(self)
        if not refreshing then opts.set(self:GetChecked() and true or false) end
    end)
    table.insert(widgets, { refresh = function() cb:SetChecked(opts.get() and true or false) end })

    y = y - 24
    if opts.desc then
        local _
        _, y = Description(page, y + 2, opts.desc, indent + 26)
    end
    return cb, y - 6
end

-- Slim slider with a gold fill and value readout.
local function Slider(page, y, opts)
    local title = Font(page, "GameFontHighlight")
    title:SetPoint("TOPLEFT", 0, y)
    title:SetText(opts.label)

    local width = 260
    local s = CreateFrame("Slider", nil, page)
    s:SetOrientation("HORIZONTAL")
    s:SetSize(width, 16)
    s:SetPoint("TOPLEFT", 0, y - 22)
    s:SetMinMaxValues(opts.min, opts.max)
    s:SetValueStep(1)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    s:EnableMouseWheel(true)

    local track = Tex(s, "BACKGROUND", C.control)
    track:SetHeight(4)
    track:SetPoint("LEFT"); track:SetPoint("RIGHT")
    local fill = Tex(s, "ARTWORK", C.accent)
    fill:SetHeight(4)
    fill:SetPoint("LEFT")
    local thumb = Tex(s, "OVERLAY", { 1, 1, 1, 1 })
    thumb:SetSize(8, 16)
    s:SetThumbTexture(thumb)

    local value = Font(page, "GameFontHighlight", unpack(C.accent))
    value:SetPoint("LEFT", s, "RIGHT", 14, 0)
    local low = Font(page, "GameFontDisableSmall")
    low:SetPoint("TOPLEFT", s, "BOTTOMLEFT", 0, -2)
    low:SetText(opts.min)
    local high = Font(page, "GameFontDisableSmall")
    high:SetPoint("TOPRIGHT", s, "BOTTOMRIGHT", 0, -2)
    high:SetText(opts.max)

    local suffix = opts.suffix or ""
    local function show(v)
        value:SetText(v .. suffix)
        local frac = (v - opts.min) / (opts.max - opts.min)
        fill:SetWidth(math.max(1, frac * width))
    end
    s:SetScript("OnValueChanged", function(self, v)
        v = math.floor(v + 0.5)
        show(v)
        if not refreshing and v ~= opts.get() then opts.set(v) end
    end)
    s:SetScript("OnMouseWheel", function(self, delta)
        if self:IsEnabled() then self:SetValue(self:GetValue() + delta) end
    end)
    s.SetActive = function(self, on)
        if on then self:Enable() else self:Disable() end
        local a = on and 1 or 0.35
        for _, r in ipairs({ title, value, low, high, self }) do r:SetAlpha(a) end
    end
    table.insert(widgets, { refresh = function() local v = opts.get(); s:SetValue(v); show(v) end })
    return s, y - 58
end

local function Button(parent, text, width, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width or 180, 26)
    Tex(b, "BACKGROUND", C.controlB):SetAllPoints()
    local inner = Tex(b, "BACKGROUND", C.control, 1)
    inner:SetPoint("TOPLEFT", 1, -1)
    inner:SetPoint("BOTTOMRIGHT", -1, 1)
    b:SetHighlightTexture(Tex(b, "HIGHLIGHT", C.hover))
    b.text = Font(b, "GameFontHighlight")
    b.text:SetPoint("CENTER")
    b.text:SetText(text)
    b:SetScript("OnClick", onClick)
    b:SetScript("OnMouseDown", function() b.text:SetPoint("CENTER", 1, -1) end)
    b:SetScript("OnMouseUp", function() b.text:SetPoint("CENTER") end)
    return b
end

---------------------------------------------------------------------------
-- Pages
---------------------------------------------------------------------------
local function BuildGeneralPage(page)
    local db = ns.db
    local y, _ = 0
    _, y = Section(page, y, "Display")
    _, y = Toggle(page, y, { label = "Test mode",
        desc = "Show every alert icon so you can see how they look and where they sit.",
        get = ns.IsTestMode, set = ns.SetTestMode })
    _, y = Toggle(page, y, { label = "Unlock position",
        desc = "Drag the blue box to move the icons, then untick to lock them in place.",
        get = ns.IsUnlocked, set = ns.SetUnlocked })
    _, y = Toggle(page, y, { label = "Minimap button",
        get = function() return not db.minimap.hide end,
        set = function(v) if ns.SetMinimapShown then ns.SetMinimapShown(v) end end })

    y = y - 10
    _, y = Section(page, y, "Icon size")
    local status
    _, y = Toggle(page, y, { label = "Match Cooldown Manager",
        get = function() return db.matchCooldownManager end, set = ns.SetMatchCooldownManager })
    status = Font(page, "GameFontHighlightSmall", 0.62, 0.62, 0.66)
    status:SetPoint("TOPLEFT", 26, y + 8)
    y = y - 14
    local size
    size, y = Slider(page, y, { label = "Size", min = 16, max = 200,
        get = function() return db.matchCooldownManager and ns.CurrentIconSize() or db.iconSize end,
        set = ns.SetIconSize })
    table.insert(widgets, { refresh = function()
        size:SetActive(not db.matchCooldownManager)
        if not db.matchCooldownManager then
            status:SetText("")
        elseif ns.CooldownManagerFound() then
            status:SetText("Cooldown Manager found, using " .. ns.CurrentIconSize() .. " px")
        else
            status:SetText("Cooldown Manager not found, using " .. ns.CurrentIconSize() .. " px")
        end
    end })
    local reset = Button(page, "Reset position & size", 180, function() ns.ResetLayout() end)
    reset:SetPoint("TOPLEFT", 0, y)
    y = y - 26 - 16

    _, y = Section(page, y, "Tooltips")
    local tips = db.tooltips
    _, y = Toggle(page, y, { label = "Show spell damage numbers",
        desc = "Adds a line to damage spell tooltips so you can compare spells at a glance.",
        get = function() return tips.enabled end,
        set = function(v) tips.enabled = v; ns.RefreshOptions() end })
    local subs = {}
    for _, opt in ipairs({
        { key = "dps", label = "DoT damage per second" },
        { key = "perCast", label = "Damage per cast second" },
        { key = "perMana", label = "Damage per mana" },
    }) do
        local cb
        cb, y = Toggle(page, y, { label = opt.label, indent = 26,
            get = function() return tips[opt.key] end,
            set = function(v) tips[opt.key] = v end })
        subs[#subs + 1] = cb
    end
    table.insert(widgets, { refresh = function()
        for _, cb in ipairs(subs) do
            cb:SetEnabled(tips.enabled and true or false)
            cb.label:SetAlpha(tips.enabled and 1 or 0.45)
        end
    end })
    return -y
end

local function BuildAlertPage(page, alert)
    local s = ns.db.alerts[alert.key]
    local y = 0

    -- Header: icon, name, description.
    local icon = page:CreateTexture(nil, "ARTWORK")
    icon:SetSize(36, 36)
    icon:SetPoint("TOPLEFT", 0, y)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local _, tex = ns.SpellNameAndIcon(alert.iconSpellID or 0)
    icon:SetTexture(tex or alert.iconTexture or 134400)
    local name = Font(page, "GameFontNormalLarge", 1, 1, 1)
    name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 12, -2)
    name:SetText(alert.name)
    local desc = Font(page, "GameFontHighlightSmall", 0.62, 0.62, 0.66)
    desc:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -4)
    desc:SetWidth(CONTENT_W - 48)
    desc:SetWordWrap(true)
    desc:SetSpacing(2)
    desc:SetText(alert.description or "")
    y = y - math.max(36, 26 + desc:GetStringHeight()) - 16

    local _
    _, y = Section(page, y, "Settings")
    for _, opt in ipairs(alert.options or {}) do
        local key = opt.key
        if opt.type == "toggle" then
            _, y = Toggle(page, y, { label = opt.label, desc = opt.desc,
                get = function() return s[key] end,
                set = function(v) ns.SetAlertSetting(alert, key, v) end })
        elseif opt.type == "slider" then
            y = y - 4
            _, y = Slider(page, y, { label = opt.label, min = opt.min, max = opt.max, suffix = opt.suffix,
                get = function() return s[key] end,
                set = function(v) ns.SetAlertSetting(alert, key, v) end })
        elseif opt.type == "radio" then
            -- One checkbox per choice; at most one checked. Clicking the
            -- checked one clears it. Unavailable choices are greyed out.
            y = y - 6
            _, y = Section(page, y, opt.label or "Choose one")
            if opt.desc then _, y = Description(page, y + 4, opt.desc) end
            y = y - 4
            local rowY, nextY, prev = y, y, nil
            for _, choice in ipairs(opt.choices) do
                if not choice.exists or choice.exists() then
                    -- sameLine choices sit just after the previous one's label.
                    local indent = 0
                    if choice.sameLine and prev then
                        local iconW = prev.iconTex and (18 + 6) or 0
                        indent = prev.indent + 18 + 8 + iconW + prev.label:GetStringWidth() + 24
                        y = rowY
                    else
                        rowY = y
                    end
                    local cb
                    cb, nextY = Toggle(page, y, { label = choice.label, indent = indent,
                        icon = choice.icon and choice.icon() or nil,
                        get = function() return opt.get(s) == choice.value end,
                        set = function(v)
                            opt.set(s, v and choice.value or nil)
                            ns.NotifyChanged()
                        end })
                    y = nextY + 2
                    cb.indent, prev = indent, cb
                    table.insert(widgets, { refresh = function()
                        local ok = not choice.available or choice.available()
                        if ok then cb:Enable() else cb:Disable() end
                        local why = choice.unavailableText or "not learned"
                        cb.label:SetText(choice.label .. (ok and "" or ("  |cff707075" .. why .. "|r")))
                        cb.label:SetFontObject(ok and "GameFontHighlight" or "GameFontDisable")
                        if cb.iconTex then cb.iconTex:SetDesaturated(not ok); cb.iconTex:SetAlpha(ok and 1 or 0.5) end
                    end })
                end
            end
        end
    end
    return -y
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local pages, navButtons = {}, {}

local function SelectPage(index)
    for i, p in ipairs(pages) do p:SetShown(i == index) end
    for i, b in ipairs(navButtons) do
        local sel = (i == index)
        b.selBg:SetShown(sel)
        b.selBar:SetShown(sel)
        b.text:SetTextColor(sel and 1 or 0.72, sel and 1 or 0.72, sel and 1 or 0.75)
    end
    if ns.db then ns.db.optionsPage = index end
end

local function NavButton(sidebar, index, text, iconTex, isEnabled)
    local b = CreateFrame("Button", nil, sidebar)
    b:SetSize(SIDEBAR, 30)
    b:SetPoint("TOPLEFT", 0, -10 - (index - 1) * 30)
    b.selBg = Tex(b, "BACKGROUND", { 1, 1, 1, 0.07 })
    b.selBg:SetAllPoints()
    b.selBar = Tex(b, "ARTWORK", C.accent)
    b.selBar:SetPoint("TOPLEFT"); b.selBar:SetPoint("BOTTOMLEFT")
    b.selBar:SetWidth(2)
    b:SetHighlightTexture(Tex(b, "HIGHLIGHT", C.hover))

    local x = 14
    if iconTex then
        local ic = b:CreateTexture(nil, "ARTWORK")
        ic:SetSize(18, 18)
        ic:SetPoint("LEFT", 12, 0)
        ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        ic:SetTexture(iconTex)
        x = 38
    end
    b.text = Font(b, "GameFontHighlight")
    b.text:SetPoint("LEFT", x, 0)
    b.text:SetPoint("RIGHT", -22, 0)
    b.text:SetWordWrap(false)
    b.text:SetText(text)

    if isEnabled then
        local dot = b:CreateTexture(nil, "ARTWORK")
        dot:SetSize(6, 6)
        dot:SetPoint("RIGHT", -12, 0)
        dot:SetTexture("Interface\\Buttons\\WHITE8x8")
        table.insert(widgets, { refresh = function()
            dot:SetVertexColor(unpack(isEnabled() and C.on or C.off))
        end })
    end
    b:SetScript("OnClick", function() SelectPage(index) end)
    navButtons[index] = b
    return b
end

local function Build()
    frame = CreateFrame("Frame", "RemindMeForeverOptions", UIParent)
    frame:SetWidth(WIDTH)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("FULLSCREEN_DIALOG")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    table.insert(UISpecialFrames, "RemindMeForeverOptions") -- Esc closes it

    Tex(frame, "BACKGROUND", C.bg):SetAllPoints()
    Border(frame, C.border)

    -- Title bar (drag to move).
    local bar = CreateFrame("Frame", nil, frame)
    bar:SetPoint("TOPLEFT"); bar:SetPoint("TOPRIGHT")
    bar:SetHeight(TITLE_H)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function() frame:StartMoving() end)
    bar:SetScript("OnDragStop", function() frame:StopMovingOrSizing() end)
    local barBg = Tex(bar, "BACKGROUND", C.title)
    barBg:SetPoint("TOPLEFT", 1, -1); barBg:SetPoint("BOTTOMRIGHT", -1, 0)
    local barLine = Tex(bar, "ARTWORK", C.line)
    barLine:SetHeight(1)
    barLine:SetPoint("BOTTOMLEFT"); barLine:SetPoint("BOTTOMRIGHT")

    local logo = bar:CreateTexture(nil, "ARTWORK")
    logo:SetSize(18, 18)
    logo:SetPoint("LEFT", 12, 0)
    logo:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    logo:SetTexture("Interface\\Icons\\INV_Misc_PocketWatch_01")
    local title = Font(bar, "GameFontNormal", 1, 1, 1)
    title:SetPoint("LEFT", logo, "RIGHT", 8, 0)
    title:SetText("RemindMe Forever")
    local ver = Font(bar, "GameFontDisableSmall")
    ver:SetPoint("LEFT", title, "RIGHT", 8, -1)
    ver:SetText("v" .. AddonVersion())

    local close = CreateFrame("Button", nil, bar)
    close:SetSize(TITLE_H, TITLE_H)
    close:SetPoint("RIGHT", 0, 0)
    close.x = Font(close, "GameFontHighlightLarge", 0.7, 0.7, 0.72)
    close.x:SetPoint("CENTER", 0, 1)
    close.x:SetText("×")
    close:SetHighlightTexture(Tex(close, "HIGHLIGHT", { 0.8, 0.15, 0.15, 0.35 }))
    close:SetScript("OnClick", function() frame:Hide() end)

    -- Sidebar.
    local sidebar = CreateFrame("Frame", nil, frame)
    sidebar:SetPoint("TOPLEFT", 1, -TITLE_H)
    sidebar:SetPoint("BOTTOMLEFT", 1, 1)
    sidebar:SetWidth(SIDEBAR)
    Tex(sidebar, "BACKGROUND", C.sidebar):SetAllPoints()
    local sideLine = Tex(sidebar, "ARTWORK", C.line)
    sideLine:SetWidth(1)
    sideLine:SetPoint("TOPRIGHT"); sideLine:SetPoint("BOTTOMRIGHT")

    -- Pages.
    local function NewPage()
        local p = CreateFrame("Frame", nil, frame)
        p:SetPoint("TOPLEFT", SIDEBAR + PAD, -TITLE_H - PAD)
        p:SetSize(CONTENT_W, 10)
        p:Hide()
        table.insert(pages, p)
        return p
    end

    local tallest = 0
    local general = NewPage()
    tallest = math.max(tallest, BuildGeneralPage(general))
    NavButton(sidebar, 1, "General", nil, nil)

    local group = Font(sidebar, "GameFontDisableSmall")
    group:SetPoint("TOPLEFT", 14, -10 - 30 - 12)
    group:SetText("ALERTS")
    local navIndex = 1
    for _, alert in ipairs(ns.alerts) do
        if not alert.class or alert.class == ns.playerClass then
            local page = NewPage()
            tallest = math.max(tallest, BuildAlertPage(page, alert))
            navIndex = navIndex + 1
            local s = ns.db.alerts[alert.key]
            local _, tex = ns.SpellNameAndIcon(alert.iconSpellID or 0)
            local b = NavButton(sidebar, navIndex, alert.name, tex or alert.iconTexture,
                function() return s.enabled end)
            b:SetPoint("TOPLEFT", 0, -10 - (navIndex - 1) * 30 - 28) -- room for "ALERTS"
        end
    end

    local navHeight = 10 + navIndex * 30 + 28 + 10
    frame:SetHeight(math.max(TITLE_H + PAD + tallest + PAD, TITLE_H + navHeight))
    frame:SetScript("OnShow", ns.RefreshOptions)
    local start = ns.db.optionsPage
    SelectPage((start and pages[start]) and start or 1)
    frame:Hide()
end

function ns.RefreshOptions()
    if not frame or not frame:IsShown() then return end
    refreshing = true
    for _, w in ipairs(widgets) do w.refresh() end
    refreshing = false
end

function ns.ToggleOptions()
    if not ns.db then return end
    if not frame then Build() end
    if frame:IsShown() then frame:Hide() else frame:Show() end
end

---------------------------------------------------------------------------
-- Entry in the game's AddOns options list, pointing at our window
---------------------------------------------------------------------------
function ns.RegisterSettingsPanel()
    local panel = CreateFrame("Frame")
    panel.name = "RemindMe Forever"
    local t = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    t:SetPoint("TOPLEFT", 16, -16)
    t:SetText("RemindMe Forever")
    local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    b:SetSize(200, 26)
    b:SetPoint("TOPLEFT", 16, -50)
    b:SetText("Open options window")
    b:SetScript("OnClick", function()
        if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
        if InterfaceOptionsFrame and InterfaceOptionsFrame:IsShown() then HideUIPanel(InterfaceOptionsFrame) end
        if not (frame and frame:IsShown()) then ns.ToggleOptions() end
    end)

    if Settings and Settings.RegisterCanvasLayoutCategory then
        local category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
        Settings.RegisterAddOnCategory(category)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
    end
end
