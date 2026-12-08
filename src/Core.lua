-- Halo: a ring round the mouse pointer. It makes the pointer easy to find and carries information through it.
--
--   Inner ring    always there; its colour is what is under the pointer: hostile / neutral / friendly by UnitReaction,
--                 grey for a dead unit, cyan for something you can interact with, white for nothing. It breathes in
--                 combat, snaps in larger when what is under the pointer changes, and breaks into dashes when your
--                 target is out of range of the spell you named.
--   GCD arc       a thin ring inside it that fills over the global cooldown.
--   Cast ring     outside it, only while you cast or channel: it fills as a cast goes and drains as a channel does.
--                 A failed or interrupted cast flashes it red.
--   Low health    a red glow behind the ring, beating, stronger the lower your health is.
--   Ripple        after the pointer has been still for a while, rings spread out from it: here it is.
--
-- Each of these is one switch (Settings.lua, Options.lua) and one signal (Signal*.lua, listed before this file). A
-- signal keeps its events, the read from the game, the step it takes every frame, and what a test draws instead.
-- This file builds the frames and, each frame, runs two adapters over that list: the game (events, a full read) and
-- the test (Halo.demo). Objects and snap are settings, not signals. Objects rides the hover classification; snap
-- rides the hover state's change and the one scale the combat signal applies.
--
-- Everything is read from the game's own statements, never guessed. On this client some values are "secret" (health,
-- cooldowns, ranges, in combat): Lua may not compare or calculate with them, only hand them to the game's own widgets.
-- So the cast and the global cooldown go to their Cooldown frames as duration objects, the range to SetAlphaFromBoolean,
-- the health through UnitHealthPercent and a curve to SetAlpha, and the few values we do compare (a reaction, a
-- castGUID) are checked with issecretvalue first. A secret is never an error and never a guess: it is simply not used.
--
-- Our own frames only. The ring never takes the mouse; it hides while the camera is turned with the mouse.

local _, ns = ...
local cfg = ns.cfg

local Halo = {}
_G.Halo = Halo
ns.Halo = Halo

ns.opt = ns.opt or {}
ns.ui = ns.ui or {}
ns.signals = ns.signals or {}

local opt, ui, signals = ns.opt, ns.ui, ns.signals

--------------------------------------------------------------------------------
-- Look. Sizes are UI units (UIParent's scale), like every other frame.
--------------------------------------------------------------------------------

local MEDIA = "Interface\\AddOns\\Halo\\Media\\"
local INNER = 44            -- diameter of the pointer ring
local GLOW = 70             -- ... of the low-health glow
local GAP = 1.5             -- between one ring and the next, in UI units, whatever the thickness

-- The rings sit tight against each other: each is sized from the one inside it, so the gap is GAP and no more.
-- These are the pixel radii of the drawn rings in the textures (tools/make_rings.py draws them; keep the two in step):
local RING_EDGES = { thin = { 54, 58 }, medium = { 51, 58 }, thick = { 47, 58 } } -- ring_*.tga, 64 px from the middle
local GCD_EDGES, GCD_HALF = { 57, 62 }, 64      -- gcd.tga
local CAST_EDGES, CAST_HALF = { 115, 126 }, 128 -- cast.tga
local GCD_COLOR = { 1.00, 1.00, 1.00 }
local GCD_ALPHA = 0.8
local GLOW_COLOR = { 1.00, 0.10, 0.08 }

-- The diameters of the arc inside the ring and of the cast ring outside it, for a thickness.
local function geometry(thickness)
    local edges = RING_EDGES[thickness]
    local ringInner = INNER / 2 * edges[1] / 64
    local ringOuter = INNER / 2 * edges[2] / 64
    return {
        gcd = 2 * (ringInner - GAP) * GCD_HALF / GCD_EDGES[2],
        cast = 2 * (ringOuter + GAP) * CAST_HALF / CAST_EDGES[1],
    }
end
local OUTER = geometry("medium").cast   -- (the same for every thickness: they share an outer edge)

-- (Read at load, so a client without it reads as not mouselooking, and the ring stays on.)
local mouselooking = IsMouselooking or function() return false end

--------------------------------------------------------------------------------
-- Frames
--------------------------------------------------------------------------------

local root, inner, ring, dash, gcdCooldown, glowFrame, glow, ripple, rippleTexture
local cast, track, cooldown, driver

local function newCooldown(parent, texture)
    local c = CreateFrame("Cooldown", nil, parent, "CooldownFrameTemplate")
    c:ClearAllPoints() -- (the template anchors it to every side of its parent: a size would do nothing)
    c:SetPoint("CENTER")
    c:SetSwipeTexture(MEDIA .. texture)
    c:SetDrawEdge(false)
    c:SetDrawBling(false)
    c:SetHideCountdownNumbers(true)
    c.noCooldownCount = true -- keeps cooldown-text addons off it
    return c
end

-- The ring is drawn on the layer just under the one the minimap is on, so it never covers the minimap or the buttons
-- on its rim (they are drawn over it). The minimap's own layer is asked for, not assumed: another addon may move it.
-- Under a layer the ring does not know it stays where it was, on top, rather than lose its place.
local STRATA = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG", "TOOLTIP" }

local function layerUnderMinimap()
    local minimap = Minimap and Minimap.GetFrameStrata and Minimap:GetFrameStrata()
    for i, name in ipairs(STRATA) do
        if name == minimap then return STRATA[math.max(1, i - 1)] end
    end
    return "TOOLTIP"
end

local layerNow -- the layer the ring is on

-- A frame and every frame under it: a child made before the move is not left behind.
local function setLayer(frame, strata)
    frame:SetFrameStrata(strata)
    for _, child in ipairs({ frame:GetChildren() }) do setLayer(child, strata) end
end

local function layer()
    if not root then return end
    local wanted = layerUnderMinimap()
    if wanted == layerNow then return end
    layerNow = wanted
    setLayer(root, wanted)
end

local function build()
    root = CreateFrame("Frame", "HaloFrame", UIParent)
    root:SetSize(OUTER, OUTER)
    layerNow = layerUnderMinimap()
    root:SetFrameStrata(layerNow) -- (the ring's frames, made next, start on it)
    root:SetFrameLevel(100)
    root:EnableMouse(false)

    glowFrame = CreateFrame("Frame", nil, root)
    glowFrame:SetSize(GLOW, GLOW)
    glowFrame:SetPoint("CENTER")
    glowFrame:EnableMouse(false)
    glow = glowFrame:CreateTexture(nil, "BACKGROUND")
    glow:SetAllPoints()
    glow:SetTexture(MEDIA .. "glow")
    glow:SetVertexColor(GLOW_COLOR[1], GLOW_COLOR[2], GLOW_COLOR[3], 1)
    glow:SetAlpha(0)

    ripple = CreateFrame("Frame", nil, root)
    ripple:SetSize(INNER, INNER)
    ripple:SetPoint("CENTER")
    ripple:EnableMouse(false)
    ripple:Hide()
    rippleTexture = ripple:CreateTexture(nil, "ARTWORK")
    rippleTexture:SetAllPoints()

    inner = CreateFrame("Frame", nil, root)
    inner:SetSize(INNER, INNER)
    inner:SetPoint("CENTER")
    inner:EnableMouse(false)

    local shadow = inner:CreateTexture(nil, "BACKGROUND")
    shadow:SetAllPoints()
    shadow:SetTexture(MEDIA .. "shadow")

    ring = inner:CreateTexture(nil, "ARTWORK")
    ring:SetAllPoints()
    dash = inner:CreateTexture(nil, "ARTWORK")
    dash:SetAllPoints()
    dash:SetAlpha(0)

    gcdCooldown = newCooldown(inner, "gcd")
    gcdCooldown:SetReverse(true)                -- fills
    gcdCooldown:SetSwipeColor(GCD_COLOR[1], GCD_COLOR[2], GCD_COLOR[3], GCD_ALPHA)

    cast = CreateFrame("Frame", nil, root)
    cast:SetSize(OUTER, OUTER)
    cast:SetPoint("CENTER")
    cast:EnableMouse(false)
    cast:Hide()
    track = cast:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints()
    track:SetTexture(MEDIA .. "cast")
    cooldown = newCooldown(cast, "cast")
    cooldown:SetAllPoints()

    driver = CreateFrame("Frame") -- separate from root, which is hidden during mouselook

    ui.root, ui.inner, ui.ring, ui.dash = root, inner, ring, dash
    ui.gcd, ui.glowFrame, ui.glow = gcdCooldown, glowFrame, glow
    ui.ripple, ui.rippleTexture = ripple, rippleTexture
    ui.cast, ui.track, ui.cooldown = cast, track, cooldown
    ui.driver = driver
end

--------------------------------------------------------------------------------
-- The two adapters. A signal registers on ns.signals (load order, which is the list order): listen and teardown when
-- settings change, onEvent, onFrame, refresh (the game), demo (a test), reset (the test stopped). Hover is before
-- combat and idle, so a snap and a colour are ready in the same frame the scale and the ripple use them.
--------------------------------------------------------------------------------

local shown = false
local demo = nil            -- a running test: { kinds = {...}, t = seconds, length = seconds }

local function demoing(kind) return demo ~= nil and demo.kinds[kind] == true end
local function demoTime() return demo and demo.t or 0 end
ns.demoing, ns.demoTime = demoing, demoTime

local function bindEvents(events, on, unit)
    for _, event in ipairs(events) do
        if on then
            if unit then driver:RegisterUnitEvent(event, unit) else driver:RegisterEvent(event) end
        else
            driver:UnregisterEvent(event)
        end
    end
end
ns.bindEvents = bindEvents

local function refreshAll()
    if not root then return end
    for _, signal in ipairs(signals) do
        if signal.refresh then signal.refresh() end
    end
end

local function stopDemo()
    demo = nil
    for _, signal in ipairs(signals) do
        if signal.reset then signal.reset() end
    end
    refreshAll()
end

local ALL = { hover = true, combat = true, cast = true, gcd = true, range = true, health = true, idle = true }

-- Halo.demo(kind): "hover", "combat", "cast", "gcd", "range", "health", "idle"; nil runs them all together.
-- A test is never held back by the switches: it shows what that switch would do.
function Halo.demo(kind, length)
    -- (with Halo off nothing drives a test: it would sit waiting and play when Halo is switched on)
    if not root or not opt.enabled then return end
    if demo then stopDemo() end -- the earlier test's visuals are put back first
    demo = { kinds = kind and { [kind] = true } or ALL, t = 0, length = length or (kind and 5 or 9) }
end

local function onUpdate(_, dt)
    if mouselooking() then
        if shown then root:Hide(); shown = false end
        return
    end
    if not shown then root:Show(); shown = true end

    -- Follow the pointer.
    local x, y = GetCursorPosition()
    local s = UIParent:GetEffectiveScale()
    root:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / s, y / s)

    if demo then
        demo.t = demo.t + dt
        if demo.t > demo.length then
            stopDemo()
        else
            for _, signal in ipairs(signals) do
                if signal.demo and demo.kinds[signal.key] then signal.demo(demo) end
            end
        end
    end

    for _, signal in ipairs(signals) do
        if signal.onFrame then signal.onFrame(dt) end
    end
end

local function onEvent(_, event, ...)
    if event == "PLAYER_ENTERING_WORLD" then layer() end -- the minimap may have moved since the last look
    for _, signal in ipairs(signals) do
        if signal.onEvent then signal.onEvent(event, ...) end
    end
    if event == "PLAYER_ENTERING_WORLD" then refreshAll() end
end

-- Reads the settings and puts the ring, its textures and its events as they say. Switching a signal off stops
-- listening for it; nothing runs for what is off.
local function apply()
    if not root then return end
    for _, key in ipairs(cfg.order) do opt[key] = cfg.get(key) end

    for _, signal in ipairs(signals) do
        if signal.listen then signal.listen() end
    end
    if opt.enabled then driver:RegisterEvent("PLAYER_ENTERING_WORLD") else driver:UnregisterEvent("PLAYER_ENTERING_WORLD") end

    if not opt.enabled then
        driver:SetScript("OnUpdate", nil)
        root:Hide()
        shown = false
        demo = nil
        return
    end
    driver:SetScript("OnUpdate", onUpdate)

    local g = geometry(opt.thickness)
    gcdCooldown:SetSize(g.gcd, g.gcd)
    cast:SetSize(g.cast, g.cast)
    root:SetSize(g.cast, g.cast)

    ring:SetTexture(MEDIA .. "ring_" .. opt.thickness)
    dash:SetTexture(MEDIA .. "dash_" .. opt.thickness)
    rippleTexture:SetTexture(MEDIA .. "ring_thin")

    refreshAll()
end

local function start()
    build()
    layer()
    driver:SetScript("OnEvent", onEvent)
    GameTooltip:HookScript("OnShow", ns.tooltipShown)
    GameTooltip:HookScript("OnHide", ns.tooltipHidden)
    cfg.listen(apply)
    apply()
end

-- SavedVariables are there from PLAYER_LOGIN on. The other files' login steps (Options) are added to ns.onLogin
-- as they load, and run here after this one, in load order.
ns.onLogin = {}
local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    start()
    for _, login in ipairs(ns.onLogin) do login() end
end)

function Halo.classify() return ns.classify() end

function Halo.rangeSpellName() return ns.rangeSpellName() end

-- The ring's fixed numbers and its geometry, for the tests (they drive the ring through its frames, as the game does).
Halo._test = {
    colors = ns.colors,
    constants = { INNER = INNER, OUTER = OUTER, GAP = GAP, SNAP = ns.SNAP, FLASH_TIME = ns.FLASH_TIME,
        RIPPLE_TIME = ns.RIPPLE_TIME, GCD_SPELL = ns.GCD_SPELL, RANGE_INTERVAL = ns.RANGE_INTERVAL },
    geometry = geometry,
    edges = { ring = RING_EDGES, gcd = GCD_EDGES, gcdHalf = GCD_HALF, cast = CAST_EDGES, castHalf = CAST_HALF },
}
