-- Options: Halo's page in the game's own Settings (Options > AddOns > Halo), built from the game's own controls (a
-- vertical layout, as the game's own pages), and its line in the game's Addon Compartment. Top to bottom:
--
--   Ring                  Halo on (the master switch); Size and Opacity (sliders); Thickness (a dropdown)
--   What the ring shows   a switch per signal, each with a Test button; the spell for the range dashes (a text field
--                         with a Test button: a row of our own, HaloRangeSpellRowTemplate in Options.xml); the low
--                         health glow and the ripple (dropdowns)
--   Test                  a Test button for the glow, one for the ripple, and Test all
--
-- Every row but the master switch hangs under it: set in, and greyed while Halo is off (the settings are kept, and
-- nothing shows them). Each control reads and writes a setting (Settings.lua) as it is clicked, and the ring follows
-- live: the pointer is over the page while you use it, so the ring itself is the preview of its size, opacity and
-- thickness. The game's Defaults button puts every setting back (the range spell too, which is not a proxy setting).
--
--   ns.registerSettings()   adds the page (at login, Core.lua's ns.onLogin; and from a click on the compartment line)
--   ns.openSettings()       opens it

local _, ns = ...
local cfg = ns.cfg

local THICKNESS = { { "thin", "Thin" }, { "medium", "Medium" }, { "thick", "Thick" } }
local HEALTH = { { 0, "Off" }, { 25, "25%" }, { 35, "35%" }, { 50, "50%" } }
local IDLE = { { 0, "Off" }, { 3, "3 s" }, { 5, "5 s" }, { 10, "10 s" } }

local TEST_TIP = " The Test button shows it on the ring for a few seconds, whether it is switched on or not."

-- Each signal's switch, top to bottom. test = the signal Halo.demo shows.
local CHECKS = {
    { key = "hover", text = "Colour by what is under the pointer", test = "hover",
      tip = "Red for something hostile, yellow neutral, green friendly, grey dead. White when nothing is there. Hovering a unit frame counts too." },
    { key = "objects", text = "Cyan for things you can use", test = "hover",
      tip = "Mailboxes, nodes, corpses and the like: anything in the world the game shows a tooltip for that is not a unit. The cyan can stay a moment after you move off, until the game hides its tooltip." },
    { key = "snap", text = "Snap when it changes", test = "hover",
      tip = "The ring pops in a little larger when what is under the pointer changes, so you notice without looking." },
    { key = "combat", text = "Pulse in combat", test = "combat",
      tip = "The ring breathes while you are in combat." },
    { key = "cast", text = "Cast ring", test = "cast",
      tip = "An outer ring that fills as you cast and drains as you channel (crafting too). It flashes red when your cast fails or is interrupted." },
    { key = "gcd", text = "Global cooldown arc", test = "gcd",
      tip = "A thin ring inside the pointer ring that fills over the global cooldown." },
}

local RANGE_NAME = "Dashes out of range of"
local RANGE_TIP = "A spell name or ID. While you have a target, the ring breaks into dashes when that spell cannot reach it. Empty turns it off. Use one that fits how you fight, for example your main attack. Press Enter to keep what you typed, Escape to put it back."
local RANGE_PLACEHOLDER = "A spell name or ID"

local function demo(kind) return function() ns.Halo.demo(kind) end end
-- Every row but the master switch is greyed while Halo is off.
local function on() return cfg.get("enabled") end

-- What the game found for the range spell's field: its spell's name, or that it found none. Nothing while it is empty.
local function rangeStatus()
    if cfg.get("rangeSpell") == "" then return nil end
    return ns.Halo.rangeSpellName() or "not a spell the game knows"
end

--------------------------------------------------------------------------------
-- The range spell's row: the game's own row (SettingsListElementTemplate: its label, its tooltip, greyed with the
-- master switch) with the game's own text field (InputBoxInstructionsTemplate) and button (UIPanelButtonTemplate) on it.
-- The template is Options.xml's; this is its mixin, built on the game's row mixin as the game's own custom rows are
-- (Audio.lua: VoicePushToTalkMixin = CreateFromMixins(SettingsListElementMixin)); OnLoad still fills in anything missing.
--------------------------------------------------------------------------------

local Row = (CreateFromMixins and type(SettingsListElementMixin) == "table")
    and CreateFromMixins(SettingsListElementMixin) or {}
HaloRangeSpellRowMixin = Row

local shownRow -- the row's frame (the game makes one when the page first shows it)

-- What the field holds is kept: on Enter, and when the field loses the keyboard (a click elsewhere, the page closing).
local function commit(field)
    local text = field:GetText() or ""
    if text ~= cfg.get("rangeSpell") then cfg.set("rangeSpell", text) end
end

function Row:OnLoad()
    for key, method in pairs(SettingsListElementMixin) do
        if self[key] == nil then self[key] = method end
    end
    SettingsListElementMixin.OnLoad(self)
    shownRow = self

    local field = CreateFrame("EditBox", nil, self, "InputBoxInstructionsTemplate")
    field:SetSize(150, 20)
    field:SetPoint("LEFT", self, "CENTER", -75, 0) -- (its border starts 5 to the left: where the game's checkboxes do)
    field:SetAutoFocus(false)
    field:SetMaxLetters(60)
    field.Instructions:SetText(RANGE_PLACEHOLDER)
    field:SetScript("OnEnterPressed", function(box)
        commit(box)
        box:ClearFocus()
    end)
    field:SetScript("OnEscapePressed", function(box)
        box:SetText(cfg.get("rangeSpell"))
        box:ClearFocus()
    end)
    field:HookScript("OnEditFocusLost", commit) -- (after the template's own: it clears the highlight)
    self.Field = field

    local test = CreateFrame("Button", nil, self, "UIPanelButtonTemplate")
    test:SetSize(80, 22)
    test:SetPoint("LEFT", field, "RIGHT", 6, 0)
    test:SetText("Test")
    test:SetScript("OnClick", demo("range"))
    self.Test = test
end

-- The field shows the saved spell (unless it is being typed in), red when the game knows no such spell.
function Row:Refresh()
    local field = self.Field
    if not field:HasFocus() then field:SetText(cfg.get("rangeSpell")) end
    local found = cfg.get("rangeSpell") == "" or ns.Halo.rangeSpellName() ~= nil
    local color = found and HIGHLIGHT_FONT_COLOR or RED_FONT_COLOR
    if color then field:SetTextColor(color:GetRGB()) end
end

function Row:Init(initializer)
    SettingsListElementMixin.Init(self, initializer)
    self:Refresh()
    self:EvaluateState()
end

-- Greyed with the master switch (the game calls this when it changes: the row hangs under it).
function Row:EvaluateState()
    SettingsListElementMixin.EvaluateState(self)
    local initializer = self:GetElementData()
    local enabled = SettingsListElementMixin.IsEnabled(self) and initializer:EvaluateModifyPredicates()
    if not enabled then self.Field:ClearFocus() end
    self.Field:SetEnabled(enabled)
    self.Test:SetEnabled(enabled)
    self:DisplayEnabled(enabled)
end

function Row:Release()
    self.Field:ClearFocus()
    SettingsListElementMixin.Release(self)
end

-- The row's tooltip is a function (it says what the game found); what is read aloud is its words.
function Row:NarrationGetDescription()
    local initializer = self:GetElementData()
    local tooltip = initializer and initializer.GetTooltip and initializer:GetTooltip()
    if type(tooltip) == "function" then return tooltip() end
    return tooltip
end

--------------------------------------------------------------------------------
-- The page
--------------------------------------------------------------------------------

local category, layout -- the page, once registered

-- A setting the page's controls read and write (Settings.RegisterProxySetting): the setting's own default, and
-- cfg.get / cfg.set, which keep HaloDB as it was.
local function setting(key, name, kind)
    return Settings.RegisterProxySetting(category, "Halo_" .. key, kind, name, cfg.spec[key].default,
        function() return cfg.get(key) end,
        function(value) cfg.set(key, value) end)
end

local function heading(name)
    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(name))
end

-- A slider over a setting's own limits (Settings.lua), its value shown as a percentage.
local function percent(key, name, tooltip)
    local spec = cfg.spec[key]
    local options = Settings.CreateSliderOptions(spec.min, spec.max, spec.step)
    options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
        return ("%d%%"):format(math.floor((tonumber(value) or 0) * 100 + 0.5))
    end)
    return Settings.CreateSlider(category, setting(key, name, Settings.VarType.Number), options, tooltip)
end

-- A dropdown over a setting's own choices; list = { { value, words }, ... } in the order Settings.lua has them.
local function dropdown(key, name, kind, list, tooltip)
    local function choices()
        local container = Settings.CreateControlTextContainer()
        for _, choice in ipairs(list) do container:Add(choice[1], choice[2]) end
        return container:GetData()
    end
    return Settings.CreateDropdown(category, setting(key, name, kind), choices, tooltip)
end

local function button(name, text, tooltip, onClick)
    local init = CreateSettingsButtonInitializer(name, text, onClick, tooltip, true)
    layout:AddInitializer(init)
    return init
end

local function build()
    category, layout = Settings.RegisterVerticalLayoutCategory("Halo")
    local rows = {}
    local function row(init) rows[#rows + 1] = init end

    heading("Ring")
    local master = Settings.CreateCheckbox(category, setting("enabled", "Halo on", Settings.VarType.Boolean),
        "The master switch. Off, there is no ring; every setting below is kept for when you turn it on again.")
    row(percent("size", "Size", "How big the ring is. The cast ring and the glow scale with it."))
    row(percent("opacity", "Opacity", "How solid the ring is when nothing is happening."))
    row(dropdown("thickness", "Thickness", Settings.VarType.String, THICKNESS,
        "How heavy the ring's line is. Thin is easy on the eye; thick is easy to find."))

    heading("What the ring shows")
    for _, check in ipairs(CHECKS) do
        local init = CreateSettingsCheckboxWithButtonInitializer(setting(check.key, check.text, Settings.VarType.Boolean),
            "Test", demo(check.test), nil, false, check.tip .. TEST_TIP)
        layout:AddInitializer(init)
        row(init)
    end
    local range = Settings.CreateElementInitializer("HaloRangeSpellRowTemplate", { name = RANGE_NAME,
        tooltip = function()
            local status = rangeStatus()
            return RANGE_TIP .. TEST_TIP .. (status and ("\n\nNow: " .. status) or "")
        end })
    layout:AddInitializer(range)
    row(range)
    row(dropdown("health", "Low health glow below", Settings.VarType.Number, HEALTH,
        "A red glow behind the ring that beats, stronger the lower your health is. Below this share of your health."))
    row(dropdown("idle", "Ripple when still for", Settings.VarType.Number, IDLE,
        "When the pointer has not moved for this long, rings spread out from it until it moves: here it is."))

    heading("Test")
    row(button("Low health glow", "Test", "Shows the low health glow on the ring for a few seconds, whether it is switched on or not.",
        demo("health")))
    row(button("Ripple", "Test", "Shows the ripple on the ring for a few seconds, whether it is switched on or not.",
        demo("idle")))
    row(button("Every signal together", "Test all",
        "Shows every signal on the ring together for a few seconds, switched on or not. Also a right-click on Halo's line in the Addon Compartment.",
        demo(nil)))

    for _, init in ipairs(rows) do init:SetParentInitializer(master, on) end

    Settings.RegisterAddOnCategory(category)

    -- The game's Defaults button for this page, and its "All Settings" choice: every setting back, the range spell too.
    EventRegistry:RegisterCallback("Settings.CategoryDefaulted", function(_, defaulted)
        if defaulted == category then cfg.reset() end
    end, ns)
    EventRegistry:RegisterCallback("Settings.Defaulted", function() cfg.reset() end, ns)
    -- The range spell's field follows a change made elsewhere (the Defaults). (Added here, at login, after Core's own
    -- listener: by then the ring has looked the spell up.)
    cfg.listen(function(key)
        if shownRow and (key == nil or key == "rangeSpell") and shownRow:IsShown() then shownRow:Refresh() end
    end)
end

function ns.registerSettings()
    if category or not (Settings and Settings.RegisterVerticalLayoutCategory) then return end
    build()
end

-- The game will not open its Settings for an addon in combat (ShowUIPanel refuses and says an addon was blocked), so a
-- click in combat opens the page once combat ends.
local combatWait
local function openWhenFree(id)
    if not (InCombatLockdown and InCombatLockdown() == true) then return Settings.OpenToCategory(id) end
    if not combatWait then
        combatWait = CreateFrame("Frame")
        combatWait:SetScript("OnEvent", function(self)
            self:UnregisterEvent("PLAYER_REGEN_ENABLED")
            if self.id then Settings.OpenToCategory(self.id) end
        end)
    end
    combatWait.id = id
    combatWait:RegisterEvent("PLAYER_REGEN_ENABLED")
    print("|cff55ff55Halo|r settings open when combat ends")
end

function ns.openSettings()
    if category then openWhenFree(category:GetID()) end
end

-- At login (Core.lua runs it, after the ring is built): the saved switch and place of the minimap button an older
-- version had are dropped, and the page joins the game's Settings.
ns.onLogin[#ns.onLogin + 1] = function()
    if type(HaloDB) == "table" then HaloDB.minimap, HaloDB.minimapAngle = nil, nil end
    ns.registerSettings()
end

--------------------------------------------------------------------------------
-- The line in the game's Addon Compartment (the TOC names these three): a click opens the page, a right-click tests
-- every signal on the ring; hovering says what the addon does (its Notes) and what the clicks do.
--------------------------------------------------------------------------------

function Halo_OnAddonCompartmentClick(_, mouseButton)
    if mouseButton == "RightButton" then
        ns.Halo.demo(nil)
    else
        ns.registerSettings() -- (normally done already, at login)
        ns.openSettings()
    end
end

function Halo_OnAddonCompartmentEnter(addonName, line)
    local meta = C_AddOns and C_AddOns.GetAddOnMetadata
    GameTooltip:SetOwner(line, "ANCHOR_LEFT")
    GameTooltip:SetText(meta and meta(addonName, "Title") or addonName)
    local notes = meta and meta(addonName, "Notes")
    if notes then GameTooltip:AddLine(notes, 1, 1, 1, true) end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Click: settings", 1, 0.82, 0)
    GameTooltip:AddLine("Right-click: test every signal", 1, 0.82, 0)
    GameTooltip:Show()
end

function Halo_OnAddonCompartmentLeave()
    GameTooltip:Hide()
end
