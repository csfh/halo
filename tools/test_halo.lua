-- Offline test for Halo: a stub game world, then the addon's files loaded into it in toc order.
--   lua5.1 test_halo.lua        (from anywhere)

local here = (arg and arg[0] or ""):match("^(.*)/[^/]*$") or "."
local passed, failed = 0, 0

local function check(ok, what)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. what) end
end
local function near(a, b) return math.abs(a - b) < 1e-6 end

--------------------------------------------------------------------------------
-- Stub world
--------------------------------------------------------------------------------

-- Any method name works and is recorded; a few keep state the way the game's widgets do. A frame keeps the events it
-- is registered for (events[event] = true, or the set of units a RegisterUnitEvent named): fire() below delivers an
-- event to those frames only. Each object knows its parent, and a frame the textures made on it (in order).
local CHILDREN = { Text = true, Slider = true, Low = true, High = true, Instructions = true }
local function newObject(kind, parent)
    local o = { kind = kind, parent = parent, calls = {}, shown = true, scripts = {}, hooks = {}, events = {}, textures = {} }
    return setmetatable(o, { __index = function(t, name)
        if CHILDREN[name] then local c = newObject("child", t); rawset(t, name, c); return c end
        return function(_, ...)
            local list = rawget(t, "calls")[name] or {}
            rawget(t, "calls")[name] = list
            list[#list + 1] = { ... }
            local a, b = ...
            if name == "Show" then t.shown = true
            elseif name == "Hide" then t.shown = false
            elseif name == "SetShown" then t.shown = a and true or false
            elseif name == "IsShown" then return t.shown
            elseif name == "SetScript" then t.scripts[a] = b
            elseif name == "HookScript" then t.hooks[a] = t.hooks[a] or {}; t.hooks[a][#t.hooks[a] + 1] = b
            elseif name == "RegisterEvent" then t.events[a] = true
            elseif name == "RegisterUnitEvent" then
                local units = {}
                for i = 2, select("#", ...) do units[(select(i, ...))] = true end
                t.events[a] = units
            elseif name == "UnregisterEvent" then t.events[a] = nil
            elseif name == "UnregisterAllEvents" then t.events = {}
            elseif name == "SetText" then t.text = a
            elseif name == "GetText" then return t.text or ""
            elseif name == "SetChecked" then t.checked = a
            elseif name == "GetChecked" then return t.checked
            elseif name == "SetEnabled" then t.enabled = a
            elseif name == "SetFocus" then t.focus = true
            elseif name == "ClearFocus" then t.focus = false
            elseif name == "HasFocus" then return t.focus == true
            elseif name == "CreateTexture" or name == "CreateFontString" or name == "CreateMaskTexture" then
                local made = newObject(name == "CreateFontString" and "fontstring" or "texture", t)
                t.textures[#t.textures + 1] = made
                return made
            elseif name == "GetID" then return 1 end
        end
    end })
end
local function last(o, name) local l = o.calls[name]; return l and l[#l] end
local function count(o, name) return o.calls[name] and #o.calls[name] or 0 end

-- A secret value: it may be passed around, never compared or calculated with.
local SECRET = newproxy(true)
do
    local mt = getmetatable(SECRET)
    local function boom() error("attempt to use a secret value", 2) end
    mt.__lt, mt.__le, mt.__add, mt.__sub, mt.__mul, mt.__div, mt.__concat, mt.__eq = boom, boom, boom, boom, boom, boom, boom, boom
end
function issecretvalue(v) return rawequal(v, SECRET) end

local world
local function reset()
    world = {
        mouseover = nil,        -- { dead=, reaction= }
        target = false,
        cursor = { 800, 600 },
        scale = 1,
        mouselook = false,
        time = 100,
        casting = nil,          -- { duration = object, castID = }
        channeling = nil,       -- { duration = object }
        combat = false,
        gcd = nil,              -- a duration object
        inRange = true,
        health = 0.9,           -- what UnitHealthPercent hands back for the curve in use
        dead = false,
        tooltipOwner = nil,
        minimapStrata = "LOW",  -- the layer the minimap is drawn on
        spells = { Shoot = { spellID = 75, name = "Shoot" }, [75] = { spellID = 75, name = "Shoot" } },
    }
end
reset()

local frames = {}
UIParent = newObject()
rawset(UIParent, "GetEffectiveScale", function() return world.scale end)
WorldFrame = newObject()
GameTooltip = newObject()
Minimap = newObject() -- (Core.lua: the ring is drawn on the layer under the minimap's)
rawset(Minimap, "GetWidth", function() return 140 end)
rawset(Minimap, "GetCenter", function() return 100, 100 end)
rawset(Minimap, "GetEffectiveScale", function() return 1 end)
rawset(Minimap, "GetFrameStrata", function() return world.minimapStrata end)
function CreateFrame(kind, name, parent, template)
    local f = newObject(kind, parent)
    f.template, f.name = template, name
    frames[#frames + 1] = f
    return f
end
function GetMouseFoci() return { world.tooltipOwner } end
function UnitExists(unit)
    if unit == "mouseover" then return world.mouseover ~= nil end
    if unit == "target" then return world.target end
    return false
end
function UnitIsDead() return world.mouseover.dead end
function UnitReaction() return world.mouseover.reaction end
function UnitAffectingCombat() return world.combat end
function UnitIsDeadOrGhost() return world.dead end
function IsMouselooking() return world.mouselook end
function GetCursorPosition() return world.cursor[1], world.cursor[2] end
function GetTime() return world.time end
function UnitCastingDuration() return world.casting and world.casting.duration end
function UnitChannelDuration() return world.channeling and world.channeling.duration end
function UnitCastingInfo()
    local c = world.casting
    if c then return "Fireball", "", "", 0, 0, false, c.castID, false, 1 end
end
C_CurveUtil = { CreateCurve = function()
    local c = { points = {} }
    function c:SetType(t) self.type = t end
    function c:AddPoint(x, y) self.points[#self.points + 1] = { x, y } end
    return c
end }
Enum = { LuaCurveType = { Linear = "Linear" } }
function UnitHealthPercent(_, _, theCurve) world.healthCurve = theCurve; return world.health end
C_Spell = {
    GetSpellCooldownDuration = function() return world.gcd end,
    GetSpellInfo = function(id) return world.spells[id] end,
    IsSpellInRange = function() world.rangeQueries = (world.rangeQueries or 0) + 1; return world.inRange end,
}
HaloDB = { minimap = false, minimapAngle = 77 } -- (a save from before the minimap button went)
HIGHLIGHT_FONT_COLOR = { GetRGB = function() return 1, 1, 1 end }
RED_FONT_COLOR = { GetRGB = function() return 1, 0.1, 0.1 end }

-- The game's Settings, recording the page: S.items in the order the page has them, each
-- { kind = "checkbox"|"checkboxButton"|"slider"|"dropdown"|"button"|"element"|"header", name, setting, tooltip,
--   parent, predicate, ... }. (Settings.CreateCheckbox/Slider/Dropdown add their row to the page themselves, as the
-- game's do; the others are added with the layout's AddInitializer.)
local S = { items = {}, categories = {}, opened = {}, callbacks = {}, settings = {} }
local function initializer(item)
    function item.SetParentInitializer(self, parent, predicate) self.parent, self.predicate = parent, predicate end
    function item.GetName(self) return self.name end
    function item.GetTooltip(self) return self.tooltip end
    function item.EvaluateModifyPredicates(self) return self.predicate == nil or self.predicate() end
    return item
end
local function added(item) S.items[#S.items + 1] = item; return item end
Settings = {
    VarType = { Boolean = "boolean", Number = "number", String = "string" },
    RegisterVerticalLayoutCategory = function(name)
        local category = { name = name, GetID = function() return 4242 end }
        S.categories[#S.categories + 1] = category
        return category, { AddInitializer = function(_, init) added(init) end }
    end,
    RegisterAddOnCategory = function(category) category.added = true end,
    -- a proxy setting, as the game's (Blizzard_Setting.lua:100-150, SettingMixin:ApplyValue): the page's setter is
    -- called only when the value differs from what its getter says, and the value must be of the setting's kind
    RegisterProxySetting = function(category, variable, kind, name, default, get, set)
        local s = { category = category, variable = variable, kind = kind, name = name, default = default }
        function s.GetValue() return get() end
        function s.SetValue(_, v)
            if get() ~= v then
                assert(type(v) == kind, name .. ": a " .. kind .. " setting given a " .. type(v))
                set(v)
            end
        end
        function s.SetValueToDefault(self) self:SetValue(self.default) end
        S.settings[#S.settings + 1] = s
        return s
    end,
    CreateCheckbox = function(_, setting, tooltip)
        return added(initializer({ kind = "checkbox", name = setting.name, setting = setting, tooltip = tooltip }))
    end,
    CreateSliderOptions = function(min, max, step)
        return { min = min, max = max, step = step, SetLabelFormatter = function(self, _, f) self.format = f end }
    end,
    CreateSlider = function(_, setting, options, tooltip)
        return added(initializer({ kind = "slider", name = setting.name, setting = setting, options = options,
            tooltip = tooltip }))
    end,
    CreateControlTextContainer = function()
        local c = { data = {} }
        function c.Add(self, value, text) self.data[#self.data + 1] = { value = value, label = text } end
        function c.GetData(self) return self.data end
        return c
    end,
    CreateDropdown = function(_, setting, options, tooltip)
        return added(initializer({ kind = "dropdown", name = setting.name, setting = setting, options = options,
            tooltip = tooltip }))
    end,
    CreateElementInitializer = function(template, data)
        return initializer({ kind = "element", template = template, data = data, name = data.name,
            tooltip = data.tooltip })
    end,
    OpenToCategory = function(id) S.opened[#S.opened + 1] = id end,
}
function CreateSettingsCheckboxWithButtonInitializer(setting, text, click, evaluate, requiresSet, tooltip)
    return initializer({ kind = "checkboxButton", name = setting.name, setting = setting, buttonText = text,
        click = click, evaluate = evaluate, requiresSet = requiresSet, tooltip = tooltip })
end
function CreateSettingsButtonInitializer(name, text, click, tooltip, searchTags)
    assert(searchTags ~= nil, "the game asserts the fifth argument")
    return initializer({ kind = "button", name = name, buttonText = text, click = click, tooltip = tooltip })
end
function CreateSettingsListSectionHeaderInitializer(name) return { kind = "header", name = name } end
MinimalSliderWithSteppersMixin = { Label = { Right = 2 } }
EventRegistry = { RegisterCallback = function(_, event, f, owner) S.callbacks[event] = { f = f, owner = owner } end }
-- EventRegistry:TriggerEvent, as the game's: each callback gets its owner first, then the event's arguments
local function trigger(event, ...)
    local callback = S.callbacks[event]
    if callback then callback.f(callback.owner, ...) end
end
-- The game's own row (SettingsListElementTemplate's mixin), as far as the range spell's row uses it.
SettingsListElementMixin = {
    OnLoad = function(self) self.loaded = true end,
    Init = function(self, init) self.data = init.data; self.inited = init end,
    EvaluateState = function() end,
    IsEnabled = function() return true end,
    DisplayEnabled = function(self, enabled) self.displayEnabled = enabled end,
    Release = function(self) self.released = true end,
}
-- The compartment line's tooltip
local tip = { lines = {} }
C_AddOns = { GetAddOnMetadata = function(addon, field)
    if addon ~= "Halo" then return nil end
    for line in io.lines(here .. "/../src/Halo.toc") do
        local key, value = line:match("^## ([%w%-]+): (.-)%s*$")
        if key == field then return value end
    end
end }
rawset(GameTooltip, "SetOwner", function(_, owner) tip = { owner = owner, lines = {} } end)
rawset(GameTooltip, "SetText", function(_, t) tip.title = t end)
rawset(GameTooltip, "AddLine", function(_, t) tip.lines[#tip.lines + 1] = t end)
rawset(GameTooltip, "Show", function() tip.shown = true end)
rawset(GameTooltip, "Hide", function() tip.shown = false end)

local function halo()
    for _, category in ipairs(S.categories) do if category.name == "Halo" then return category end end
end
local function opened() return halo() ~= nil and S.opened[#S.opened] == halo():GetID() end
-- The game's Defaults button on a page (Blizzard_SettingsPanel.lua:500-550): every setting of that page to its default
-- first, then Settings.CategoryDefaulted. Its "All Settings" (:459-497): every setting of every page, then
-- Settings.Defaulted.
local function pressDefaults(category)
    for _, s in ipairs(S.settings) do if s.category == category then s:SetValueToDefault() end end
    trigger("Settings.CategoryDefaulted", category)
end
local function pressAllDefaults()
    for _, s in ipairs(S.settings) do s:SetValueToDefault() end
    trigger("Settings.Defaulted")
end
local function close() S.opened = {} end

-- the addon's files, in the order its toc lists them
local ns = {}
local files = {}
for line in io.lines(here .. "/../src/Halo.toc") do
    local file = line:match("^([%w_]+%.%a+)%s*$")
    if file then
        files[#files + 1] = file
        if file:match("%.lua$") then assert(loadfile(here .. "/../src/" .. file))("Halo", ns) end
    end
end
check(table.concat(files, " ") == "Settings.lua SignalCast.lua SignalGcd.lua SignalRange.lua SignalHealth.lua SignalHover.lua SignalCombat.lua SignalIdle.lua Core.lua Options.lua Options.xml",
    "the toc lists each signal between settings and the ring, and the range spell row's template after the mixin it names")
check(io.open(here .. "/../src/Minimap.lua") == nil, "the minimap button is gone")
do
    local toc = assert(io.open(here .. "/../src/Halo.toc")):read("*a")
    check(not toc:find("## Dependencies", 1, true) and not toc:find("OptionalDeps", 1, true)
        and not toc:find("## Group", 1, true), "the toc needs nothing else and is in no group")
    check(toc:find("\n## AddonCompartmentFunc: Halo_OnAddonCompartmentClick\n", 1, true)
        and toc:find("\n## AddonCompartmentFuncOnEnter: Halo_OnAddonCompartmentEnter\n", 1, true)
        and toc:find("\n## AddonCompartmentFuncOnLeave: Halo_OnAddonCompartmentLeave\n", 1, true),
        "the toc names the compartment line's three functions")
    check(toc:find("\n## Version: 0.5.0\n", 1, true), "version 0.5.0")
    check(not toc:find("/halo", 1, true), "the notes name no slash command")
    check(io.open(here .. "/../src/Page.lua") == nil, "the hand-built widget kit is gone")
    local xml = assert(io.open(here .. "/../src/Options.xml")):read("*a")
    check(xml:find('name="HaloRangeSpellRowTemplate" inherits="SettingsListElementTemplate" mixin="HaloRangeSpellRowMixin" virtual="true"', 1, true)
        and xml:find('<OnLoad method="OnLoad"/>', 1, true), "the row's template: the game's row, with Halo's mixin and its OnLoad")
end
check(type(HaloRangeSpellRowMixin) == "table" and type(HaloRangeSpellRowMixin.OnLoad) == "function",
    "the row's mixin is there before the template that names it")
-- No slash command: the game's table of them is not stubbed here (a file adding to it would fail to load), and no
-- global names one.
local function slashGlobals()
    local found = {}
    for name in pairs(_G) do if type(name) == "string" and name:match("^SLASH") then found[#found + 1] = name end end
    return #found
end
check(slashGlobals() == 0, "no slash command")
check(halo() == nil, "the page waits for the login (the saved settings are there then)")
local cfg = ns.cfg

--------------------------------------------------------------------------------
-- Settings
--------------------------------------------------------------------------------

check(cfg.get("size") == 1 and cfg.get("opacity") == 0.9 and cfg.get("thickness") == "medium", "defaults read as defaults")
check(cfg.get("enabled") == true and cfg.get("health") == 35 and cfg.get("idle") == 5 and cfg.get("rangeSpell") == "", "more defaults")

local heard = {}
cfg.listen(function(key) heard[#heard + 1] = key or "reset" end)

cfg.set("size", 1.5)
check(cfg.get("size") == 1.5 and HaloDB.size == 1.5, "a set value is read back and saved")
cfg.set("size", 99)
check(cfg.get("size") == 2, "a number above the limit is held at the limit")
cfg.set("size", 1)
check(HaloDB.size == nil, "a default is stored as nothing")
cfg.set("size", 0.7000000001)
check(HaloDB.size == 0.7, "a value is snapped to the slider's steps, without float dust")
cfg.set("opacity", 0.9)
check(HaloDB.opacity == nil, "...and the default stays nothing after snapping")
cfg.set("thickness", "bogus")
check(cfg.get("thickness") == "medium" and HaloDB.thickness == nil, "a choice that is not offered is the default")
cfg.set("health", 50)
check(cfg.get("health") == 50, "a choice that is offered is kept")
cfg.set("hover", false)
check(HaloDB.hover == false and cfg.get("hover") == false, "a switch turned off is saved as off, not as nothing")
cfg.set("hover", true)
check(HaloDB.hover == nil, "...and back on is nothing again")
cfg.set("hover", "yes")
check(cfg.get("hover") == true, "a switch only takes true or false")
cfg.set("rangeSpell", "  Shoot  ")
check(cfg.get("rangeSpell") == "Shoot", "text is trimmed")
cfg.set("nonsense", 1)
check(HaloDB.nonsense == nil, "an unknown key is ignored")
HaloDB.size = "huge"; HaloDB.idle = 7; HaloDB.snap = 3
check(cfg.get("size") == 1 and cfg.get("idle") == 5 and cfg.get("snap") == true, "a hand-edited file reads as defaults")
HaloDB.size = 0 / 0
check(cfg.get("size") == 1, "NaN reads as the default")
cfg.reset()
check(next(HaloDB) == nil and cfg.get("health") == 35, "reset empties the saved settings")
check(heard[1] == "size" and heard[#heard] == "reset", "listeners hear every set and a reset")

for _, key in ipairs(cfg.order) do check(cfg.spec[key] ~= nil, "order lists a known key: " .. key) end

--------------------------------------------------------------------------------
-- Start: the game logs in
--------------------------------------------------------------------------------

-- An event, as the game delivers it: to every frame registered for it (RegisterEvent, or RegisterUnitEvent for that
-- unit), in the order the frames were made, through its OnEvent script; to no other frame. A unit event's first
-- argument is its unit: fire("UNIT_SPELLCAST_START", "player", castGUID).
local function fire(event, ...)
    local unit = ...
    local listening = {}
    for _, f in ipairs(frames) do listening[#listening + 1] = f end
    for _, f in ipairs(listening) do
        local on = f.events[event]
        if on and (on == true or on[unit]) and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
    end
end

HaloDB = { minimap = false, minimapAngle = 77, idle = 5 } -- (a save from before the minimap button went)
fire("PLAYER_LOGIN")
local T = Halo._test

-- The ring's frames and textures, found the way they are drawn: the ring's root is HaloFrame; under it, the frame
-- with the dashes is the ring itself, the one with the glow texture the glow, the one with the cast texture the cast
-- ring, the other one with a ring texture the ripple; the Cooldowns sit in the ring (the GCD arc) and in the cast
-- ring; the driver is the frame that listens for the world loading.
local F = {}
do
    local function file(t) local c = last(t, "SetTexture"); return c and c[1] or "" end
    local function texture(f, pattern)
        for _, t in ipairs(f.textures) do if file(t):find(pattern) then return t end end
    end
    for _, f in ipairs(frames) do if f.name == "HaloFrame" then F.root = f end end
    for _, f in ipairs(frames) do
        if F.root and rawget(f, "parent") == F.root then
            if texture(f, "dash_") then F.inner, F.ring, F.dash = f, texture(f, "\\ring_"), texture(f, "dash_")
            elseif texture(f, "\\glow$") then F.glowFrame, F.glow = f, texture(f, "\\glow$")
            elseif texture(f, "\\cast$") then F.cast, F.track = f, texture(f, "\\cast$")
            elseif texture(f, "\\ring_") then F.ripple = f end
        end
    end
    for _, f in ipairs(frames) do
        local parent = rawget(f, "parent")
        if f.kind == "Cooldown" and F.inner and parent == F.inner then F.gcd = f end
        if f.kind == "Cooldown" and F.cast and parent == F.cast then F.cooldown = f end
        if f.events.PLAYER_ENTERING_WORLD and f.scripts.OnEvent then F.driver = f end
    end
end
check(F.root ~= nil and F.driver ~= nil, "the ring is built at login")
check(F.inner and F.ring and F.dash and F.glowFrame and F.glow and F.cast and F.track and F.ripple and F.gcd
    and F.cooldown, "...every part of it")
check(halo() ~= nil and halo().added, "the settings page joins the game's Settings, under AddOns, at login")
check(not opened(), "...which is not opened by it")
check(HaloDB.minimap == nil and HaloDB.minimapAngle == nil, "the old minimap button's saved switch and place are dropped at login")
check(HaloDB.idle == 5, "...and the other saved settings are kept")
HaloDB.idle = nil
check(not opened(), "...which is not opened by it")
check(F.driver.scripts.OnUpdate ~= nil and F.root.scripts.OnUpdate == nil, "OnUpdate lives on the driver, not the hideable root")

-- The ring is drawn just under the layer the minimap is on, so it never covers the minimap or its rim buttons.
check(last(F.root, "SetFrameStrata")[1] == "BACKGROUND", "a minimap on LOW: the ring goes on BACKGROUND, under it")
world.minimapStrata = "MEDIUM"
fire("PLAYER_ENTERING_WORLD")
check(last(F.root, "SetFrameStrata")[1] == "LOW", "the minimap moved to MEDIUM: the ring follows to LOW, when the world loads")
world.minimapStrata = "BACKGROUND"
fire("PLAYER_ENTERING_WORLD")
check(last(F.root, "SetFrameStrata")[1] == "BACKGROUND", "a minimap on the lowest layer: the ring is on it too (there is none below)")
world.minimapStrata = "DIALOG"
fire("PLAYER_ENTERING_WORLD")
check(last(F.root, "SetFrameStrata")[1] == "HIGH", "any layer: the one under it")
world.minimapStrata = "WHATEVER"
fire("PLAYER_ENTERING_WORLD")
check(last(F.root, "SetFrameStrata")[1] == "TOOLTIP", "a layer the ring does not know: it stays on top, as it was, not lost")
world.minimapStrata = "LOW"
fire("PLAYER_ENTERING_WORLD")
check(last(F.root, "SetFrameStrata")[1] == "BACKGROUND", "and comes down again when the minimap reports one it knows")
-- every frame of the ring, not just its root: a child made before the move does not take it for granted
rawset(F.root, "GetChildren", function() return F.inner, F.cast end)
rawset(F.inner, "GetChildren", function() return F.gcd end)
world.minimapStrata = "MEDIUM"
fire("PLAYER_ENTERING_WORLD")
check(last(F.inner, "SetFrameStrata")[1] == "LOW" and last(F.cast, "SetFrameStrata")[1] == "LOW"
        and last(F.gcd, "SetFrameStrata")[1] == "LOW",
    "the ring's frames and theirs all move to the layer")
local moves = count(F.root, "SetFrameStrata")
fire("PLAYER_ENTERING_WORLD")
check(count(F.root, "SetFrameStrata") == moves, "and nothing is set again while the layer is the same")
world.minimapStrata = "LOW"
fire("PLAYER_ENTERING_WORLD")
check(last(F.root, "EnableMouse")[1] == false and last(F.inner, "EnableMouse")[1] == false, "the ring never takes the mouse")
check(GameTooltip.hooks.OnShow and GameTooltip.hooks.OnHide, "the world tooltip is watched")

-- One drawn frame: the OnUpdate script of every frame that is visible (it and every parent shown), as the game runs them.
local function visible(f)
    while f do
        if not f.shown then return false end
        f = rawget(f, "parent")
    end
    return true
end
local function frame(dt)
    for _, f in ipairs(frames) do
        if f.scripts.OnUpdate and visible(f) then f.scripts.OnUpdate(f, dt or 0.016) end
    end
end
local function settle() for _ = 1, 40 do frame(0.1) end end
local function events() local n = {} for e in pairs(F.driver.events) do n[#n + 1] = e end table.sort(n) return n end
local function has(e) return F.driver.events[e] ~= nil end

--------------------------------------------------------------------------------
-- What is under the pointer
--------------------------------------------------------------------------------

check(Halo.classify() == "none", "nothing under the pointer is 'none'")
world.mouseover = { reaction = 2 };  check(Halo.classify() == "hostile",  "reaction 2 is hostile")
world.mouseover = { reaction = 3 };  check(Halo.classify() == "hostile",  "reaction 3 is hostile")
world.mouseover = { reaction = 4 };  check(Halo.classify() == "neutral",  "reaction 4 is neutral")
world.mouseover = { reaction = 5 };  check(Halo.classify() == "friendly", "reaction 5 is friendly")
world.mouseover = { reaction = 8 };  check(Halo.classify() == "friendly", "reaction 8 is friendly")
world.mouseover = { reaction = 2, dead = true }; check(Halo.classify() == "dead", "a dead hostile is 'dead', not hostile")
world.mouseover = { reaction = nil }; check(Halo.classify() == "none", "a unit with no reaction is 'none'")
world.mouseover = { reaction = SECRET }
local ok, kind = pcall(Halo.classify)
check(ok and kind == "none", "a secret reaction is no signal and no error")

-- Things in the world: a tooltip with the mouse over the world.
world.mouseover = nil
world.tooltipOwner = WorldFrame
GameTooltip.hooks.OnShow[1]()
check(Halo.classify() == "object", "a world tooltip with no unit is an object")
world.mouseover = { reaction = 2 }
check(Halo.classify() == "hostile", "a unit wins over the tooltip")
world.mouseover = nil
GameTooltip.hooks.OnHide[1]()
check(Halo.classify() == "none", "the tooltip hiding clears the object")
world.tooltipOwner = newObject()
GameTooltip.hooks.OnShow[1]()
check(Halo.classify() == "none", "a tooltip over a button is not an object")

-- Leaving a unit: the unit is gone at once, its tooltip fades after. The ring must not flash cyan in between.
world.tooltipOwner = WorldFrame
world.mouseover = { reaction = 2 }
GameTooltip.hooks.OnShow[1]()                 -- the game shows the unit's tooltip
world.mouseover = nil                         -- pointer leaves; the tooltip is still up (no OnHide yet)
check(Halo.classify() == "none", "leaving a unit: its fading tooltip is not an object")
-- An object's tooltip is up, then a unit comes under the pointer and goes again, the tooltip never hiding.
GameTooltip.hooks.OnHide[1]()
GameTooltip.hooks.OnShow[1]()
check(Halo.classify() == "object", "(an object under the pointer is cyan)")
world.mouseover = { reaction = 5 }
check(has("UPDATE_MOUSEOVER_UNIT"), "objects on: the mouseover event is listened to")
fire("UPDATE_MOUSEOVER_UNIT")
world.mouseover = nil
check(Halo.classify() == "none", "a unit that came and went does not leave the object behind")
GameTooltip.hooks.OnHide[1]()

cfg.set("objects", false)
check(not has("UPDATE_MOUSEOVER_UNIT"), "objects off: the mouseover event is not listened to")
world.tooltipOwner = WorldFrame; GameTooltip.hooks.OnShow[1]()
check(Halo.classify() == "none", "objects off: a world tooltip is nothing")
cfg.set("objects", true)
GameTooltip.hooks.OnHide[1]()
cfg.set("hover", false)
world.mouseover = { reaction = 2 }
check(Halo.classify() == "none", "hover off: a hostile is nothing")
world.tooltipOwner = WorldFrame; GameTooltip.hooks.OnShow[1]()
check(Halo.classify() == "none", "hover off: a unit's own world tooltip does not make it an object")
GameTooltip.hooks.OnHide[1]()
cfg.set("hover", true)
world.mouseover = { reaction = SECRET }
world.tooltipOwner = WorldFrame; GameTooltip.hooks.OnShow[1]()
check(Halo.classify() == "none", "a unit with a secret reaction is not an object either")
GameTooltip.hooks.OnHide[1]()
world.mouseover = nil

--------------------------------------------------------------------------------
-- Following the pointer
--------------------------------------------------------------------------------

world.cursor, world.scale = { 800, 600 }, 0.5
frame()
local p = last(F.root, "SetPoint")
check(p and p[1] == "CENTER" and p[2] == UIParent and p[3] == "BOTTOMLEFT" and near(p[4], 1600) and near(p[5], 1200),
    "ring is anchored at cursor pixels divided by the UI scale")
check(count(F.root, "ClearAllPoints") == 0, "following never calls ClearAllPoints")

world.cursor, world.scale = { 100, 50 }, 1
frame()
p = last(F.root, "SetPoint")
check(near(p[4], 100) and near(p[5], 50), "ring follows a moved cursor at scale 1")

local before = count(F.root, "SetPoint")
world.mouselook = true
frame()
check(F.root.shown == false, "mouselook hides the ring")
frame()
check(count(F.root, "SetPoint") == before, "no SetPoint while mouselooking")
world.mouselook = false
frame()
check(F.root.shown == true, "ring comes back when mouselook ends")
check(count(F.root, "SetPoint") == before + 1, "ring re-anchors on the first frame back")

--------------------------------------------------------------------------------
-- Colour, snap, combat pulse, size and opacity
--------------------------------------------------------------------------------

local function ringColor() local c = last(F.ring, "SetVertexColor"); return c[1], c[2], c[3] end
settle()
local r, g, b = ringColor()
check(near(r, T.colors.none[1]) and near(g, T.colors.none[2]) and near(b, T.colors.none[3]), "idle ring settles on white")

world.mouseover = { reaction = 2 }
settle()
r, g, b = ringColor()
check(near(r, T.colors.hostile[1]) and near(g, T.colors.hostile[2]) and near(b, T.colors.hostile[3]),
    "hovering a hostile settles the ring on red")
check(near(last(F.dash, "SetVertexColor")[2], g), "the dashed ring wears the same colour")

world.mouseover = { reaction = 6 }
frame(0.01)
r = ringColor()
check(r < T.colors.hostile[1] and r > T.colors.friendly[1], "colour is part way after a short frame")
settle()
g = select(2, ringColor())
check(near(g, T.colors.friendly[2]), "...and settles on green for a friendly")

local function scaleNow() return last(F.inner, "SetScale")[1] end
world.mouseover = nil
settle()
check(near(scaleNow(), 1), "settled ring in peace has scale 1")
world.mouseover = { reaction = 2 }
frame(0.001)
check(scaleNow() > 1 + T.constants.SNAP * 0.9, "a change under the pointer snaps in from a larger ring")
frame(0.3)
check(near(scaleNow(), 1), "...and settles back within the snap time")

cfg.set("snap", false)
world.mouseover = nil
settle()
world.mouseover = { reaction = 5 }
frame(0.001)
check(near(scaleNow(), 1), "snap off: no pop when what is under the pointer changes")
cfg.set("snap", true)
world.mouseover = nil
settle()

local function swing(frames_)
    local lo, hi = math.huge, -math.huge
    for _ = 1, frames_ or 200 do frame(0.02); local sc = scaleNow(); lo, hi = math.min(lo, sc), math.max(hi, sc) end
    return hi - lo
end
-- a fight starts or ends: the game says so to whoever listens, and the player is in combat or out of it
local function combat(on)
    world.combat = on
    fire(on and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
end
check(has("PLAYER_REGEN_DISABLED"), "combat events are listened to")
combat(true)
check(swing() > 0.05, "in combat the ring pulses in size")
combat(false)
settle()
check(near(scaleNow(), 1), "out of combat the pulse eases away")

cfg.set("combat", false)
check(not has("PLAYER_REGEN_DISABLED") and not has("PLAYER_REGEN_ENABLED"), "combat off: its events are not listened to")
combat(true)
check(swing() < 0.001, "combat off: no pulse")
cfg.set("combat", true)
check(has("PLAYER_REGEN_DISABLED"), "combat back on: listening again")
combat(false)
settle()

cfg.set("size", 1.5)
frame()
check(near(scaleNow(), 1.5) and near(last(F.cast, "SetScale")[1], 1.5) and near(last(F.glowFrame, "SetScale")[1], 1.5),
    "size scales the ring, the cast ring and the glow")
cfg.set("size", 1)
cfg.set("opacity", 0.5)
frame()
check(near(last(F.inner, "SetAlpha")[1], 0.5), "opacity sets the ring's opacity")
cfg.set("opacity", 0.3)
combat(true)
local floor = math.huge
for _ = 1, 200 do frame(0.02); floor = math.min(floor, last(F.inner, "SetAlpha")[1]) end
check(floor > 0.05, "at the lowest opacity the combat pulse never reaches nothing (" .. floor .. ")")
combat(false)
settle()
cfg.set("opacity", 0.9)
cfg.set("thickness", "thick")
check(last(F.ring, "SetTexture")[1]:find("ring_thick") and last(F.dash, "SetTexture")[1]:find("dash_thick"),
    "thickness picks the ring and dash textures")
cfg.set("thickness", "medium")

--------------------------------------------------------------------------------
-- The rings sit tight against each other
--------------------------------------------------------------------------------

-- The radii (in texture pixels) where a drawn ring starts and ends, read from the .tga itself along its middle row.
local function drawnEdges(file)
    local fh = assert(io.open(here .. "/../src/Media/" .. file, "rb"))
    local data = fh:read("*a"); fh:close()
    local w = data:byte(13) + data:byte(14) * 256
    local h = data:byte(15) + data:byte(16) * 256
    local bottomUp = math.floor(data:byte(18) / 32) % 2 == 0
    local row = math.floor(h / 2)
    if bottomUp then row = h - 1 - row end
    local c, inner, outer = (w - 1) / 2, nil, nil
    for x = math.ceil(c), w - 1 do
        local a = data:byte(19 + (row * w + x) * 4 + 3)
        if a >= 128 then
            local d = x - c
            inner = inner or d
            outer = d
        end
    end
    return inner, outer, w
end

for thickness, edges in pairs(T.edges.ring) do
    local i, o = drawnEdges("ring_" .. thickness .. ".tga")
    check(math.abs(i - edges[1]) <= 1 and math.abs(o - edges[2]) <= 1,
        "ring_" .. thickness .. ".tga is drawn where Core thinks (" .. tostring(i) .. "-" .. tostring(o) .. " vs " .. edges[1] .. "-" .. edges[2] .. ")")
end
do
    local i, o = drawnEdges("gcd.tga")
    check(math.abs(i - T.edges.gcd[1]) <= 1 and math.abs(o - T.edges.gcd[2]) <= 1, "gcd.tga is drawn where Core thinks")
    i, o = drawnEdges("cast.tga")
    check(math.abs(i - T.edges.cast[1]) <= 1 and math.abs(o - T.edges.cast[2]) <= 1, "cast.tga is drawn where Core thinks")
end

-- In UI units: where each ring really is on screen, from the texture radii and the frame sizes.
for thickness, edges in pairs(T.edges.ring) do
    local geo = T.geometry(thickness)
    local ringInner = T.constants.INNER / 2 * edges[1] / 64
    local ringOuter = T.constants.INNER / 2 * edges[2] / 64
    local gcdOuter = geo.gcd / 2 * T.edges.gcd[2] / T.edges.gcdHalf
    local castInner = geo.cast / 2 * T.edges.cast[1] / T.edges.castHalf
    check(near(ringInner - gcdOuter, T.constants.GAP), thickness .. ": the GCD arc is one gap inside the ring")
    check(near(castInner - ringOuter, T.constants.GAP), thickness .. ": the cast ring is one gap outside the ring")
end
check(near(T.geometry("thin").cast, T.geometry("thick").cast), "the cast ring is the same size for every thickness")

for _, thickness in ipairs({ "thin", "medium", "thick" }) do
    cfg.set("thickness", thickness)
    local geo = T.geometry(thickness)
    check(near(last(F.gcd, "SetSize")[1], geo.gcd) and near(last(F.cast, "SetSize")[1], geo.cast), thickness .. ": the frames are sized from the geometry")
end
cfg.set("thickness", "medium")

-- The ring swells and snaps; the cast ring and the arc inside move with it, so the gaps never change.
combat(true)
local same = true
for _ = 1, 100 do
    frame(0.03)
    if not near(last(F.cast, "SetScale")[1], last(F.inner, "SetScale")[1]) then same = false end
end
check(same, "the cast ring scales with the ring while it pulses")
world.mouseover = { reaction = 2 }
frame(0.001)
check(near(last(F.cast, "SetScale")[1], last(F.inner, "SetScale")[1]), "...and while it snaps")
combat(false)
world.mouseover = nil
settle()

--------------------------------------------------------------------------------
-- Cast ring
--------------------------------------------------------------------------------

check(F.cast.shown == false, "cast ring starts hidden")
local fireball = { id = "duration-fireball" }

local function startCast(id, duration)
    world.casting = { duration = duration or { id = id }, castID = id }
    fire("UNIT_SPELLCAST_START", "player", id)
end
local function endCast() world.casting = nil end
local function flashing() return F.cast.shown == true end

world.casting = { duration = fireball, castID = "cast-0" }
fire("UNIT_SPELLCAST_START", "player", "cast-0")
check(F.cast.shown == true, "a cast shows the outer ring")
check(last(F.cooldown, "SetCooldownFromDurationObject")[1] == fireball,
    "the game's own duration object goes to the Cooldown, untouched")
check(last(F.cooldown, "SetReverse")[1] == true, "a cast fills the ring")
local pushed = { id = "pushed-back" }
world.casting.duration = pushed
fire("UNIT_SPELLCAST_DELAYED", "player")
check(last(F.cooldown, "SetCooldownFromDurationObject")[1] == pushed, "a pushed-back cast is re-read from the game")
world.casting = nil
fire("UNIT_SPELLCAST_STOP", "player")
check(F.cast.shown == false and count(F.cooldown, "Clear") > 0, "the ring hides and clears when the cast ends")

local drain = { id = "drain" }
world.channeling = { duration = drain }
fire("UNIT_SPELLCAST_CHANNEL_START", "player")
check(F.cast.shown == true and last(F.cooldown, "SetReverse")[1] == false, "a channel shows the ring and drains it")
check(last(F.cooldown, "SetCooldownFromDurationObject")[1] == drain, "the channel's own duration object")
world.channeling = nil
fire("UNIT_SPELLCAST_CHANNEL_STOP", "player")
check(F.cast.shown == false, "the ring hides when the channel ends")

-- Failure: flash only for the cast the ring showed, in either event order.
startCast("cast-A")
endCast()
fire("UNIT_SPELLCAST_INTERRUPTED", "player", "cast-A")
check(flashing(), "an interrupted cast keeps the ring up to flash")
local t = last(F.track, "SetVertexColor")
check(near(t[1], 1) and t[2] < 0.3, "the flash is red")
fire("UNIT_SPELLCAST_STOP", "player", "cast-A")      -- the game follows INTERRUPTED with STOP at once
check(flashing(), "the STOP that follows an interrupt does not cut the flash short")
frame(T.constants.FLASH_TIME + 0.05)
check(F.cast.shown == false, "the flash fades and the ring hides")

startCast("cast-B")
endCast()
fire("UNIT_SPELLCAST_STOP", "player", "cast-B")      -- STOP first this time
check(F.cast.shown == false, "STOP alone hides the ring")
fire("UNIT_SPELLCAST_INTERRUPTED", "player", "cast-B")
check(flashing(), "INTERRUPTED after STOP still flashes")
fire("UNIT_SPELLCAST_FAILED", "player", "cast-B")
frame(T.constants.FLASH_TIME + 0.05)
check(F.cast.shown == false, "a second failure event for the same cast does not flash it again")
fire("UNIT_SPELLCAST_FAILED", "player", "cast-B")
check(F.cast.shown == false, "...not even later")

fire("UNIT_SPELLCAST_FAILED", "player", "never-cast")
check(F.cast.shown == false, "FAILED with nothing shown does not flash")
fire("UNIT_SPELLCAST_FAILED", "player", nil)
check(F.cast.shown == false, "FAILED with no castGUID does not flash")

startCast("cast-C")
fire("UNIT_SPELLCAST_FAILED", "player", "cast-other")
check(F.cast.shown == true and last(F.track, "SetVertexColor")[4] < 0.3, "a failed second spell leaves the running cast alone")
endCast()
fire("UNIT_SPELLCAST_STOP", "player", "cast-C")
check(F.cast.shown == false, "a cast that just ends hides the ring without a flash")

-- Secrets: no error, no flash.
startCast(SECRET)
endCast()
ok = pcall(fire, "UNIT_SPELLCAST_INTERRUPTED", "player", SECRET)
check(ok and F.cast.shown == false, "a secret castGUID is no flash and no error")
startCast("cast-D")
endCast()
ok = pcall(fire, "UNIT_SPELLCAST_INTERRUPTED", "player", SECRET)
check(ok and F.cast.shown == false, "a secret event castGUID is no flash and no error")

-- Cast off: not listened to, not shown.
cfg.set("cast", false)
check(not has("UNIT_SPELLCAST_START") and not has("UNIT_SPELLCAST_CHANNEL_STOP"), "cast off: its events are not listened to")
world.casting = { duration = fireball, castID = "x" }
fire("UNIT_SPELLCAST_START", "player")
check(F.cast.shown == false, "cast off: the ring stays hidden")
world.casting = nil
cfg.set("cast", true)
check(has("UNIT_SPELLCAST_START"), "cast back on: listening again")

--------------------------------------------------------------------------------
-- Global cooldown
--------------------------------------------------------------------------------

check(has("SPELL_UPDATE_COOLDOWN"), "the cooldown event is listened to")
local gcdObject = { id = "gcd" }
world.gcd = gcdObject
fire("SPELL_UPDATE_COOLDOWN")
check(last(F.gcd, "SetCooldownFromDurationObject")[1] == gcdObject, "the GCD arc takes the game's duration object for the GCD spell")
check(last(F.gcd, "SetReverse")[1] == true, "the GCD arc fills")
world.gcd = nil
fire("SPELL_UPDATE_COOLDOWN")
check(count(F.gcd, "Clear") > 0, "no duration clears the arc")
cfg.set("gcd", false)
check(not has("SPELL_UPDATE_COOLDOWN"), "GCD off: its event is not listened to")
local n = count(F.gcd, "SetCooldownFromDurationObject")
world.gcd = gcdObject
fire("SPELL_UPDATE_COOLDOWN")
check(count(F.gcd, "SetCooldownFromDurationObject") == n, "GCD off: the arc is not fed")
cfg.set("gcd", true)
world.gcd = nil

--------------------------------------------------------------------------------
-- Range
--------------------------------------------------------------------------------

world.target = true
frame(T.constants.RANGE_INTERVAL)
check(count(F.ring, "SetAlphaFromBoolean") == 0, "no range spell: the ring is not touched")

cfg.set("rangeSpell", "Shoot")
check(has("SPELLS_CHANGED"), "a range spell: spellbook changes are listened to")
check(Halo.rangeSpellName() == "Shoot", "the spell is resolved by name")
world.inRange = false
frame(T.constants.RANGE_INTERVAL)
local a1, a2, a3 = unpack(last(F.ring, "SetAlphaFromBoolean"))
local d1, d2, d3 = unpack(last(F.dash, "SetAlphaFromBoolean"))
check(a1 == false and a2 == 1 and a3 == 0 and d1 == false and d2 == 0 and d3 == 1, "the ring and the dashes trade places on the range check")
world.inRange = nil                          -- the game: this spell cannot be used on that target (a friendly, say)
before = count(F.ring, "SetAlphaFromBoolean")
frame(T.constants.RANGE_INTERVAL)
check(count(F.ring, "SetAlphaFromBoolean") == before and last(F.ring, "SetAlpha")[1] == 1 and last(F.dash, "SetAlpha")[1] == 0,
    "no statement about range: the solid ring, and nothing is passed to the widgets")
frame(T.constants.RANGE_INTERVAL)
check(count(F.ring, "SetAlphaFromBoolean") == before, "...every frame")
world.inRange = false
frame(T.constants.RANGE_INTERVAL)
check(count(F.ring, "SetAlphaFromBoolean") == before + 1, "(and a real answer is used again)")
world.inRange = SECRET
ok = pcall(frame, T.constants.RANGE_INTERVAL)
check(ok and rawequal(last(F.ring, "SetAlphaFromBoolean")[1], SECRET), "a secret range goes straight to the widgets, no error")
world.inRange = true
world.target = false
frame(T.constants.RANGE_INTERVAL)
check(last(F.ring, "SetAlpha")[1] == 1 and last(F.dash, "SetAlpha")[1] == 0, "no target: the solid ring is put back")
local m = count(F.ring, "SetAlphaFromBoolean")
frame(T.constants.RANGE_INTERVAL)
check(count(F.ring, "SetAlphaFromBoolean") == m, "no target: the range is not asked")

cfg.set("rangeSpell", "75")
check(Halo.rangeSpellName() == "Shoot", "a spell ID works too")
cfg.set("rangeSpell", "Nonsense")
check(Halo.rangeSpellName() == nil, "a name the game does not know is no spell")
world.target = true
m = count(F.ring, "SetAlphaFromBoolean")
frame(T.constants.RANGE_INTERVAL)
check(count(F.ring, "SetAlphaFromBoolean") == m, "an unknown spell is never asked about")
cfg.set("rangeSpell", "Shoot")
frame(T.constants.RANGE_INTERVAL)
cfg.set("rangeSpell", "")
check(last(F.ring, "SetAlpha")[1] == 1 and last(F.dash, "SetAlpha")[1] == 0 and not has("SPELLS_CHANGED"),
    "emptying the spell puts the ring back and stops listening")
world.target = false

-- The range check is asked a few times a second, and at once when the target or the spell changes
cfg.set("rangeSpell", "Shoot")
check(has("PLAYER_TARGET_CHANGED"), "a range spell: target changes are listened to")
world.target = true
world.inRange = true
frame(T.constants.RANGE_INTERVAL)
world.rangeQueries = 0
for _ = 1, 6 do frame(0.016) end
check(world.rangeQueries <= 1, "the range check is not asked every frame (" .. world.rangeQueries .. " in 0.1 s)")
world.rangeQueries = 0
for _ = 1, 100 do frame(0.01) end
check(world.rangeQueries >= 9 and world.rangeQueries <= 11, "...but about ten times a second (" .. world.rangeQueries .. " in 1 s)")
-- A long hitch (a loading screen, an alt-tab) leaves no backlog of checks behind it
frame(5)
world.rangeQueries = 0
for _ = 1, 10 do frame(0.016) end
check(world.rangeQueries <= 2, "after a 5 s hitch the range is not asked every frame (" .. world.rangeQueries .. " in 0.16 s)")

world.inRange = false
fire("PLAYER_TARGET_CHANGED")
check(last(F.ring, "SetAlphaFromBoolean")[1] == false and last(F.dash, "SetAlphaFromBoolean")[1] == false,
    "a change of target is shown at once, without waiting for a frame")
world.inRange = true
fire("SPELLS_CHANGED")
check(last(F.ring, "SetAlphaFromBoolean")[1] == true, "a change of spellbook is shown at once too")
world.target = false
fire("PLAYER_TARGET_CHANGED")
check(last(F.ring, "SetAlpha")[1] == 1 and last(F.dash, "SetAlpha")[1] == 0,
    "losing the target puts the solid ring back at once, without waiting for a frame")
world.target = true
world.inRange = false
frame(T.constants.RANGE_INTERVAL)
check(last(F.ring, "SetAlphaFromBoolean")[1] == false, "...and a new target is picked up on the next check")
world.target = false
world.inRange = nil
cfg.set("rangeSpell", "")
check(not has("PLAYER_TARGET_CHANGED"), "...and without one, not listened to")
world.target = false

--------------------------------------------------------------------------------
-- Low health
--------------------------------------------------------------------------------

check(has("UNIT_HEALTH") and has("UNIT_MAXHEALTH") and has("PLAYER_DEAD"), "health events are listened to")
local c = world.healthCurve
check(c ~= nil and c.type == "Linear", "the glow reads health through a linear curve")
local pts = c.points
check(#pts == 4 and pts[1][1] == 0 and pts[1][2] == 1 and near(pts[2][1], 0.35) and pts[2][2] == 0.4
    and near(pts[3][1], 0.351) and pts[3][2] == 0 and pts[4][1] == 1 and pts[4][2] == 0, "the curve: full glow at 0, 40% at the threshold, nothing above")
world.health = 0.6
fire("UNIT_HEALTH", "player")
check(last(F.glow, "SetAlpha")[1] == 0.6, "the glow takes whatever the curve gives, as it is")
world.health = SECRET
ok = pcall(fire, "UNIT_HEALTH", "player")
check(ok and rawequal(last(F.glow, "SetAlpha")[1], SECRET), "a secret goes straight to the widget, no error")
world.dead = true
fire("PLAYER_DEAD")
check(last(F.glow, "SetAlpha")[1] == 0, "no glow when dead")
world.dead = false
world.health = 0.5
fire("PLAYER_ALIVE")
check(last(F.glow, "SetAlpha")[1] == 0.5, "the glow is back when alive")
cfg.set("health", 50)
check(near(world.healthCurve.points[2][1], 0.5), "a new threshold builds a new curve")
cfg.set("health", 0)
check(last(F.glow, "SetAlpha")[1] == 0 and not has("UNIT_HEALTH") and not has("PLAYER_DEAD"),
    "health off: no glow and its events are not listened to")
cfg.set("health", 35)

-- The heartbeat beats the frame, never the glow's strength.
local lo, hi = math.huge, -math.huge
for _ = 1, 100 do frame(0.02); local al = last(F.glowFrame, "SetAlpha")[1]; lo, hi = math.min(lo, al), math.max(hi, al) end
check(hi - lo > 0.3 and lo >= 0.45 - 1e-9 and hi <= 1 + 1e-9, "the glow's frame beats")

--------------------------------------------------------------------------------
-- Ripple when the pointer is still
--------------------------------------------------------------------------------

cfg.set("idle", 3)
world.cursor = { 10, 10 }
frame()
check(F.ripple.shown == false, "a moving pointer has no ripple")
for _ = 1, 20 do frame(0.1) end
check(F.ripple.shown == false, "still for 2 s of 3: no ripple yet")
for _ = 1, 20 do frame(0.1) end
check(F.ripple.shown == true, "still past the time: ripple")
local small, big = math.huge, 0
for _ = 1, 30 do frame(0.05); local v = last(F.ripple, "SetScale")[1]; small, big = math.min(small, v), math.max(big, v) end
check(big > small + 0.1, "the ripple spreads")
world.cursor = { 11, 10 }
frame()
check(F.ripple.shown == false, "moving the pointer stops the ripple")
cfg.set("idle", 0)
for _ = 1, 400 do frame(0.1) end
check(F.ripple.shown == false, "ripple off: never")
cfg.set("idle", 5)

--------------------------------------------------------------------------------
-- Tests (the Test buttons)
--------------------------------------------------------------------------------

cfg.set("cast", false); cfg.set("gcd", false); cfg.set("hover", false); cfg.set("health", 0); cfg.set("idle", 0)
Halo.demo("cast", 4)
frame(0.01)
check(F.cast.shown == true and last(F.cooldown, "SetCooldown")[2] == 3, "the cast test shows the cast ring even with cast switched off")
frame(3.3)
check(last(F.cooldown, "SetReverse")[1] == false, "...and then a channel")
frame(1)
check(F.cast.shown == false, "the test ends by itself and the ring goes back")

Halo.demo("gcd", 3)
frame(0.01)
check(last(F.gcd, "SetCooldown")[2] == 1.5, "the GCD test runs an arc with GCD switched off")
frame(3.2)

-- a second test while one runs puts the first one's visuals back (a range test's dashes, here)
Halo.demo("range", 5)
frame(0.01)
F.ring:SetAlpha(0); F.dash:SetAlpha(1) -- as if caught in its dashed phase
Halo.demo("cast", 2)
check(last(F.ring, "SetAlpha")[1] == 1 and last(F.dash, "SetAlpha")[1] == 0, "starting another test first puts the ring back as it was")
frame(2.5)
-- the cooldown frames are not anchored to every side by their template
check(count(F.gcd, "ClearAllPoints") >= 1, "the GCD arc's template anchors are cleared so its size counts")

Halo.demo("hover", 6)
local colors = {}
for _ = 1, 60 do frame(0.1); local rr, gg = ringColor(); colors[string.format("%.1f,%.1f", rr, gg)] = true end
local distinct = 0 for _ in pairs(colors) do distinct = distinct + 1 end
check(distinct >= 4, "the hover test cycles the colours")
frame(2)

Halo.demo("range", 3)
local seenDash, seenRing = false, false
for _ = 1, 25 do
    frame(0.1)
    if last(F.dash, "SetAlpha")[1] == 1 then seenDash = true end
    if last(F.ring, "SetAlpha")[1] == 1 then seenRing = true end
end
check(seenDash and seenRing, "the range test swaps ring and dashes")
frame(1)

Halo.demo("health", 3)
frame(0.5)
check(last(F.glow, "SetAlpha")[1] > 0.3, "the health test lights the glow with health switched off")
frame(3)
check(last(F.glow, "SetAlpha")[1] == 0, "...and puts it out")

Halo.demo("idle", 3)
frame(0.5)
check(F.ripple.shown == true, "the ripple test ripples with ripple switched off")
frame(3)
check(F.ripple.shown == false, "...and stops")

Halo.demo("combat", 3)
check(swing(40) > 0.03, "the combat test pulses with combat off")
frame(3); settle()

Halo.demo(nil, 2)
frame(0.01)
check(F.cast.shown == true and last(F.gcd, "SetCooldown") ~= nil, "'test all' runs the signals together")
frame(2.5)
check(F.cast.shown == false and F.ripple.shown == false, "...and every one of them ends")

cfg.set("cast", true); cfg.set("gcd", true); cfg.set("hover", true); cfg.set("health", 35); cfg.set("idle", 5)

--------------------------------------------------------------------------------
-- On and off
--------------------------------------------------------------------------------

cfg.set("enabled", false)
check(F.driver.scripts.OnUpdate == nil and F.root.shown == false, "off: no OnUpdate and no ring")
check(#events() == 0, "off: no events listened to at all (" .. table.concat(events(), ",") .. ")")
cfg.set("enabled", true)
check(F.driver.scripts.OnUpdate ~= nil and has("PLAYER_ENTERING_WORLD") and has("UNIT_SPELLCAST_START"), "on again: running and listening")
frame()
check(F.root.shown == true, "on again: the ring is back")
check(last(F.driver, "RegisterUnitEvent")[2] == "player", "unit events are for the player only")

--------------------------------------------------------------------------------
-- The settings page
--------------------------------------------------------------------------------

local items, by, names = S.items, {}, {}
for _, item in ipairs(items) do
    names[#names + 1] = item.kind .. ":" .. item.name
    if item.kind ~= "header" then by[item.name] = by[item.name] or item end
end
check(table.concat(names, " | ") == table.concat({
    "header:Ring", "checkbox:Halo on", "slider:Size", "slider:Opacity", "dropdown:Thickness",
    "header:What the ring shows", "checkboxButton:Colour by what is under the pointer",
    "checkboxButton:Cyan for things you can use", "checkboxButton:Snap when it changes", "checkboxButton:Pulse in combat",
    "checkboxButton:Cast ring", "checkboxButton:Global cooldown arc", "element:Dashes out of range of",
    "dropdown:Low health glow below", "dropdown:Ripple when still for",
    "header:Test", "button:Low health glow", "button:Ripple", "button:Every signal together" }, " | "),
    "the page, top to bottom: " .. table.concat(names, " | "))

-- each setting's control, by its words on the page
local WORDS = { enabled = "Halo on", size = "Size", opacity = "Opacity", thickness = "Thickness",
    hover = "Colour by what is under the pointer", objects = "Cyan for things you can use", snap = "Snap when it changes",
    combat = "Pulse in combat", cast = "Cast ring", gcd = "Global cooldown arc", rangeSpell = "Dashes out of range of",
    health = "Low health glow below", idle = "Ripple when still for" }
local KINDS = { boolean = "boolean", number = "number", string = "string" }
local control = {}
local master = by["Halo on"]
for _, key in ipairs(cfg.order) do
    local item = by[WORDS[key]]
    control[key] = item
    check(item ~= nil, "the page has a control for " .. key)
    if item and key ~= "rangeSpell" then
        local spec = cfg.spec[key]
        check(item.setting.variable == "Halo_" .. key, "...a setting of its own: " .. key)
        check(item.setting.kind == KINDS[type(spec.default)], "...of the setting's kind: " .. key)
        check(item.setting.default == spec.default, "...whose default is the setting's: " .. key)
        check(item.setting:GetValue() == cfg.get(key), "...which reads the setting: " .. key)
        if item.kind == "dropdown" then
            local options = item.options()
            check(#options == #spec.choices, "every value of " .. key .. " can be chosen")
            for i, option in ipairs(options) do
                check(option.value == spec.choices[i] and type(option.label) == "string",
                    "a choice is a value the setting accepts: " .. key .. "=" .. tostring(option.value))
            end
        elseif item.kind == "slider" then
            check(item.options.min == spec.min and item.options.max == spec.max and item.options.step == spec.step,
                "a slider runs over the setting's own limits: " .. key)
            check(item.options.format(1.3) == "130%" and item.options.format(0.95) == "95%",
                "...and shows a percentage: " .. key)
        end
    end
    local tooltip = item and item.tooltip
    if type(tooltip) == "function" then tooltip = tooltip() end
    check(type(tooltip) == "string" and #tooltip > 20, "a control has a tooltip: " .. key)
    if item and key ~= "enabled" then
        check(item.parent == master and type(item.predicate) == "function",
            "...hangs under the master switch, greyed while the ring is off: " .. key)
    end
end
for _, name in ipairs(names) do check(not name:lower():find("minimap"), "nothing about the minimap button on the page: " .. name) end
check(master.parent == nil, "the master switch itself is never greyed")
for _, item in ipairs(items) do
    if item.kind ~= "header" and item ~= master then
        check(item.parent == master, "every row hangs under the master switch: " .. item.name)
    end
end

cfg.set("hover", false)
check(control.hover.setting:GetValue() == false, "a check follows a change")
control.hover.setting:SetValue(true)
check(cfg.get("hover") == true, "clicking a check sets the setting")
control.idle.setting:SetValue(10)
check(cfg.get("idle") == 10, "a choice sets the setting")
control.thickness.setting:SetValue("thick")
check(cfg.get("thickness") == "thick" and last(F.ring, "SetTexture")[1]:find("ring_thick"), "...and the ring follows live")
cfg.set("thickness", "medium")
control.size.setting:SetValue(1.3000000001)
check(cfg.get("size") == 1.3 and HaloDB.size == 1.3, "a slider sets the setting, on its steps")
control.size.setting:SetValue(1)
check(HaloDB.size == nil, "...and its default is stored as nothing, as before")
control.health.setting:SetValue(0)
check(HaloDB.health == 0 and cfg.get("health") == 0, "the low health glow's Off is kept as 0, as before")
cfg.set("health", 35)

-- the Test buttons: on each signal's switch, the range spell's row, and the Test section
local tested = {}
local demoAll = Halo.demo
Halo.demo = function(what) tested[#tested + 1] = what or "all" end
for _, item in ipairs(items) do
    if item.kind == "checkboxButton" then
        check(item.buttonText == "Test" and item.requiresSet == false, "a signal's Test works with it off: " .. item.name)
        check(item.tooltip:find("whether it is switched on or not", 1, true), "...and its tooltip says so: " .. item.name)
        item.click()
    elseif item.kind == "button" then
        item.click()
    end
end
check(table.concat(tested, ",") == "hover,hover,hover,combat,cast,gcd,health,idle,all",
    "each Test shows its own signal, Test all every one: " .. table.concat(tested, ","))
check(by["Every signal together"].buttonText == "Test all", "the last one says Test all")
Halo.demo = demoAll
by["Every signal together"].click()
frame(0.01)
check(F.cast.shown == true, "Test all runs every signal's test")
frame(10)

control.enabled.setting:SetValue(false)
check(cfg.get("enabled") == false and F.root.shown == false, "the master switch turns the ring off")
local greyed = 0
for _, item in ipairs(items) do if item.predicate and item.predicate() == false then greyed = greyed + 1 end end
check(greyed == 15, "with the ring off, every other row greys out (" .. greyed .. ")")
control.enabled.setting:SetValue(true)
check(cfg.get("enabled") == true and control.hover.predicate() == true, "...and on")

--------------------------------------------------------------------------------
-- The range spell's row: the game's row with a text field and a Test button (HaloRangeSpellRowMixin)
--------------------------------------------------------------------------------

local range = control.rangeSpell
check(range.kind == "element" and range.template == "HaloRangeSpellRowTemplate", "the range spell is a row of Halo's template")
local Row = HaloRangeSpellRowMixin
local row = newObject()
-- (as the game makes it from the template: the game's row's mixin, then Halo's over it)
for key, method in pairs(SettingsListElementMixin) do rawset(row, key, method) end
for key, method in pairs(Row) do rawset(row, key, method) end
rawset(row, "GetElementData", function() return range end)
before = #frames
row:OnLoad()
local field, test
for i = before + 1, #frames do
    if frames[i].template == "InputBoxInstructionsTemplate" then field = frames[i] end
    if frames[i].template == "UIPanelButtonTemplate" then test = frames[i] end
end
check(row.loaded and field ~= nil and test ~= nil, "the row makes the game's text field and button")
check(field.kind == "EditBox" and last(field, "SetAutoFocus")[1] == false, "...a text field that does not take the keyboard by itself")
check(field.Instructions.text == "A spell name or ID", "...saying what to type while it is empty")
check(test.text == "Test", "...and a Test button")

row:Init(range)
check(row.inited == range and field:GetText() == "", "shown, the field holds the saved spell: none")
local status = range.tooltip
check(not status():find("Now:", 1, true), "the row's tooltip says nothing of a spell while there is none")

field:SetText("Shoot")
field.scripts.OnEnterPressed(field)
check(cfg.get("rangeSpell") == "Shoot" and Halo.rangeSpellName() == "Shoot", "Enter keeps the spell typed")
check(status():find("Now: Shoot", 1, true), "...and the tooltip says which spell the game found")
r, g = last(field, "SetTextColor")[1], last(field, "SetTextColor")[2]
check(r == 1 and g == 1, "...and the field's words are white")
check(count(field, "ClearFocus") >= 1, "...and Enter lets go of the keyboard")

field:SetText("Nonsense")
field.scripts.OnEscapePressed(field)
check(field:GetText() == "Shoot" and cfg.get("rangeSpell") == "Shoot", "Escape puts the field back and keeps the spell")

field:SetText(" 75 ")
for _, hook in ipairs(field.hooks.OnEditFocusLost) do hook(field) end
check(cfg.get("rangeSpell") == "75" and Halo.rangeSpellName() == "Shoot", "leaving the field keeps what it holds (an ID)")

field:SetText("Nonsense")
field.scripts.OnEnterPressed(field)
check(status():find("not a spell the game knows", 1, true), "the tooltip says so when the game knows no such spell")
r, g = last(field, "SetTextColor")[1], last(field, "SetTextColor")[2]
check(r == 1 and g < 0.5, "...and the field's words are red")

local shows = 0
Halo.demo = function(what) if what == "range" then shows = shows + 1 end end
test.scripts.OnClick(test)
Halo.demo = demoAll
check(shows == 1, "the row's Test shows the range dashes")

control.enabled.setting:SetValue(false)
row:EvaluateState()
check(field.enabled == false and test.enabled == false and row.displayEnabled == false, "with the ring off the row greys out")
control.enabled.setting:SetValue(true)
row:EvaluateState()
check(field.enabled == true and test.enabled == true and row.displayEnabled == true, "...and back")

field:SetText("")
field.scripts.OnEnterPressed(field)
check(cfg.get("rangeSpell") == "" and not status():find("Now:", 1, true), "an empty field turns it off and says nothing")
r = last(field, "SetTextColor")[1]
check(r == 1 and last(field, "SetTextColor")[2] == 1, "...in white")
check(type(row:NarrationGetDescription()) == "string", "what is read aloud is words, not the tooltip's function")
row:Release()
check(row.released, "released, the row lets the game's own part go too")

--------------------------------------------------------------------------------
-- The game's Defaults button
--------------------------------------------------------------------------------

cfg.set("size", 1.5); cfg.set("rangeSpell", "Shoot")
field.focus = false
pressDefaults({ name = "another page" })
check(HaloDB.size == 1.5, "another page's Defaults: nothing")
pressDefaults(halo())
check(next(HaloDB) == nil and cfg.get("size") == 1, "this page's Defaults: every setting back")
check(field:GetText() == "", "...and the range spell's field follows")
cfg.set("size", 1.5); cfg.set("rangeSpell", "Shoot")
pressAllDefaults()
check(next(HaloDB) == nil, "the Defaults button's All Settings: this page's too")

--------------------------------------------------------------------------------
-- The Addon Compartment line (no minimap button of its own, no slash command)
--------------------------------------------------------------------------------

check(cfg.spec.minimap == nil and HaloDB.minimap == nil and HaloDB.minimapAngle == nil, "no minimap setting")
for _, f in ipairs(frames) do check(f.name ~= "HaloMinimapButton", "no minimap button is made") end
check(io.open(here .. "/../src/Media/Halo.tga", "rb") ~= nil, "the compartment's icon file exists")
check(slashGlobals() == 0, "still no slash command")
close()
Halo_OnAddonCompartmentClick("Halo", "LeftButton")
check(opened(), "a left-click opens the page")
check(#S.categories == 1, "...the one registered at login")
close()
frame(0.01)
Halo_OnAddonCompartmentClick("Halo", "RightButton")
frame(0.01)
check(F.cast.shown == true and not opened(), "a right-click tests every signal, and opens nothing")
frame(10)
local line = {}
Halo_OnAddonCompartmentEnter("Halo", line)
check(tip.owner == line and tip.shown and tip.title == "Halo", "hovering shows the title at the line")
check(tip.lines[1] == C_AddOns.GetAddOnMetadata("Halo", "Notes"), "...then what Halo does (its notes)")
local said = table.concat(tip.lines, " / ")
check(said:find("Click: settings", 1, true) and said:find("Right-click: test every signal", 1, true),
    "...and what the two clicks do")
Halo_OnAddonCompartmentLeave("Halo", line)
check(tip.shown == false, "leaving hides it")

print(string.format("halo: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
