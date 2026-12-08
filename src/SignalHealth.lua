-- Low health: a red glow behind the ring. Its strength is the player's health through a curve, which works on secrets,
-- so Lua never sees the number. The heartbeat is the glow's frame, not that strength.

local _, ns = ...

ns.opt = ns.opt or {}
ns.ui = ns.ui or {}
ns.signals = ns.signals or {}

local opt, ui = ns.opt, ns.ui

local BEAT_HZ = 1.3
local HEALTH_EVENTS = { "UNIT_HEALTH", "UNIT_MAXHEALTH" }
local LIFE_EVENTS = { "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST" }
local HEALTH_EVENT = {
    UNIT_HEALTH = true, UNIT_MAXHEALTH = true,
    PLAYER_DEAD = true, PLAYER_ALIVE = true, PLAYER_UNGHOST = true,
}

local healthCurve, healthCurveFor
local clock = 0

-- 0 (nothing) at and above the threshold, then a step up to 40% and on to 100% at zero.
local function curve(threshold)
    if healthCurveFor ~= threshold then
        local t = threshold / 100
        healthCurve = C_CurveUtil.CreateCurve()
        healthCurve:SetType(Enum.LuaCurveType.Linear)
        healthCurve:AddPoint(0.0, 1)
        healthCurve:AddPoint(t, 0.4)
        healthCurve:AddPoint(t + 0.001, 0)
        healthCurve:AddPoint(1.0, 0)
        healthCurveFor = threshold
    end
    return healthCurve
end

local function refresh()
    if ns.demoing("health") then return end
    if opt.health == 0 or UnitIsDeadOrGhost("player") then
        ui.glow:SetAlpha(0)
        return
    end
    ui.glow:SetAlpha(UnitHealthPercent("player", true, curve(opt.health)))
end

local function listen()
    local on = opt.enabled and opt.health > 0
    ns.bindEvents(HEALTH_EVENTS, on, "player")
    ns.bindEvents(LIFE_EVENTS, on)
end

local function onEvent(event)
    if HEALTH_EVENT[event] then refresh() end
end

local function onFrame(dt)
    clock = clock + dt
    local beat = 0.5 + 0.5 * math.sin(clock * 2 * math.pi * BEAT_HZ)
    ui.glowFrame:SetAlpha(0.45 + 0.55 * beat * beat)
end

local function demo(state)
    ui.glow:SetAlpha(0.4 + 0.6 * (0.5 + 0.5 * math.sin(state.t * 1.6)))
end

local function reset()
    ui.glow:SetAlpha(0)
end

ns.signals[#ns.signals + 1] = {
    key = "health", listen = listen, onEvent = onEvent, onFrame = onFrame, refresh = refresh, demo = demo, reset = reset,
}
