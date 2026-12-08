-- Still pointer: after a while, rings spread out from the pointer ring until it moves. The colour is the hover
-- signal's, already eased this frame (hover is listed before this one).

local _, ns = ...

ns.opt = ns.opt or {}
ns.ui = ns.ui or {}
ns.signals = ns.signals or {}

local opt, ui = ns.opt, ns.ui

local RIPPLE_TIME = 1.6     -- one ripple, from the ring out to nothing
local RIPPLE_REACH = 1.5    -- ... and how far beyond the ring it gets (a multiple of its size)
ns.RIPPLE_TIME = RIPPLE_TIME

local lastX, lastY, still = nil, nil, 0

local function onFrame(dt)
    local x, y = GetCursorPosition()
    if x == lastX and y == lastY then still = still + dt else still = 0 end
    lastX, lastY = x, y
    local waiting = ns.demoing("idle") and ns.demoTime() or (opt.idle > 0 and still >= opt.idle and still - opt.idle)
    if waiting then
        local phase = (waiting % RIPPLE_TIME) / RIPPLE_TIME
        local eased = 1 - (1 - phase) * (1 - phase)
        ui.ripple:Show()
        ui.ripple:SetScale(opt.size * (1 + (RIPPLE_REACH - 1) * eased))
        ui.ripple:SetAlpha(0.8 * (1 - phase))
        ui.rippleTexture:SetVertexColor(ns.color[1], ns.color[2], ns.color[3], 1)
    elseif ui.ripple:IsShown() then
        ui.ripple:Hide()
    end
end

ns.signals[#ns.signals + 1] = { key = "idle", onFrame = onFrame }
