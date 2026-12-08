-- What is under the pointer, as the ring's colour.
--
-- A unit's reaction wins. The "objects" setting is not its own signal: it rides this classification, and the world
-- tooltip that says something usable is under the pointer. The "snap" setting rides the moment the colour's state
-- changes (ns.snap); the shared scale eases it back. Listed before the combat and idle signals: the scale reads the
-- snap, and the ripple reads the colour, in the same frame.

local _, ns = ...

ns.opt = ns.opt or {}
ns.ui = ns.ui or {}
ns.signals = ns.signals or {}

local opt, ui = ns.opt, ns.ui

local EASE = 14             -- colour easing speed (the combat pulse eases at the same rate)

local COLORS = {
    none     = { 0.92, 0.92, 0.92 },
    hostile  = { 1.00, 0.22, 0.18 },
    neutral  = { 1.00, 0.84, 0.20 },
    friendly = { 0.30, 0.95, 0.42 },
    dead     = { 0.50, 0.50, 0.50 },
    object   = { 0.35, 0.85, 1.00 },
}
ns.colors = COLORS

local DEMO_STATES = { "hostile", "neutral", "friendly", "dead", "object", "none" }

local state = "none"
local color = { COLORS.none[1], COLORS.none[2], COLORS.none[3] }
ns.color = color

local worldTooltip = false  -- the game is showing a tooltip for something in the world (an object, a node, a corpse)

local function secret(value) return issecretvalue(value) end

-- One of COLORS' keys. UnitReaction: 1-3 hostile, 4 neutral, 5-8 friendly. A unit wins over an object.
function ns.classify()
    if opt.hover and UnitExists("mouseover") then
        if UnitIsDead("mouseover") then return "dead" end
        local reaction = UnitReaction("player", "mouseover")
        if not secret(reaction) and reaction then
            if reaction <= 3 then return "hostile" end
            if reaction == 4 then return "neutral" end
            return "friendly"
        end
    end
    if worldTooltip and opt.objects and not UnitExists("mouseover") then return "object" end
    return "none"
end

-- The tooltip is the game's own statement that something is under the pointer; the mouse focus says it is the world
-- and not a button; and no unit is there, because a unit's tooltip is the same kind of tooltip. Read when the tooltip
-- shows, not every frame (GetMouseFoci makes a table). A tooltip fades out a moment after the pointer leaves, so a
-- unit that comes under the pointer ends the object too (UPDATE_MOUSEOVER_UNIT), or the ring would flash cyan after
-- every unit.
function ns.tooltipShown()
    if not (opt.enabled and opt.objects) then worldTooltip = false; return end -- (nothing reads it then)
    if UnitExists("mouseover") then worldTooltip = false; return end
    local foci = GetMouseFoci()
    worldTooltip = foci ~= nil and foci[1] == WorldFrame
end

function ns.tooltipHidden() worldTooltip = false end

local function listen()
    ns.bindEvents({ "UPDATE_MOUSEOVER_UNIT" }, opt.enabled and opt.objects)
    if not opt.objects then worldTooltip = false end
end

local function onEvent(event)
    if event == "UPDATE_MOUSEOVER_UNIT" and UnitExists("mouseover") then worldTooltip = false end
end

local function onFrame(dt)
    local now
    if ns.demoing("hover") then
        now = DEMO_STATES[math.floor(ns.demoTime() / 0.8) % #DEMO_STATES + 1]
    else
        now = ns.classify()
    end
    if now ~= state then
        state = now
        if opt.snap then ns.snap = 1 end
    end
    local k = 1 - math.exp(-dt * EASE)
    local target = COLORS[state]
    for i = 1, 3 do color[i] = color[i] + (target[i] - color[i]) * k end
    ui.ring:SetVertexColor(color[1], color[2], color[3], 1)
    ui.dash:SetVertexColor(color[1], color[2], color[3], 1)
end

ns.signals[#ns.signals + 1] = { key = "hover", listen = listen, onEvent = onEvent, onFrame = onFrame }
