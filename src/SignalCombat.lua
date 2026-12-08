-- Combat: the ring breathes. In and out of combat are events; the breath itself is every frame.
--
-- The ring, the cast ring and the glow share one scale, so the cast ring stays one gap outside however this breathes.
-- The size and the opacity are that scale's other inputs, and so is the snap (set when the colour's state changes,
-- eased away here). Hover is listed before this signal, so a snap is visible in the same frame it happens.

local _, ns = ...

ns.opt = ns.opt or {}
ns.ui = ns.ui or {}
ns.signals = ns.signals or {}

local opt, ui = ns.opt, ns.ui

local EASE = 14             -- combat easing speed (the colour eases at the same rate)
local COMBAT_PULSE_HZ = 1.1
local COMBAT_SCALE = 0.10   -- how much the ring swells at the top of a pulse
local COMBAT_ALPHA = 0.35   -- how much it fades at the bottom of one
local SNAP = 0.30           -- extra size when what is under the pointer changes; settles in SNAP_TIME
local SNAP_TIME = 0.25
ns.SNAP = SNAP
if ns.snap == nil then ns.snap = 0 end

local COMBAT_EVENTS = { "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }

local inCombat = false
local combatMix = 0         -- 0..1, eases with inCombat so a pulse starts and ends softly
local clock = 0

local function sync()
    inCombat = opt.combat and UnitAffectingCombat("player") and true or false
end

local function listen()
    ns.bindEvents(COMBAT_EVENTS, opt.enabled and opt.combat)
    if not opt.enabled then return end
    sync()
end

local function onEvent(event)
    if event == "PLAYER_REGEN_DISABLED" then
        inCombat = true
    elseif event == "PLAYER_REGEN_ENABLED" then
        inCombat = false
    elseif event == "PLAYER_ENTERING_WORLD" then
        sync()
    end
end

local function onFrame(dt)
    clock = clock + dt
    local k = 1 - math.exp(-dt * EASE)
    local fighting = ns.demoing("combat") or (opt.combat and inCombat)
    combatMix = combatMix + ((fighting and 1 or 0) - combatMix) * k
    ns.snap = math.max(0, ns.snap - dt / SNAP_TIME)
    local wave = 0.5 + 0.5 * math.sin(clock * 2 * math.pi * COMBAT_PULSE_HZ)
    local grow = opt.size * (1 + combatMix * COMBAT_SCALE * wave + SNAP * ns.snap)
    ui.inner:SetScale(grow)             -- (the GCD arc is inside it and swells with it)
    ui.inner:SetAlpha(opt.opacity * (1 - combatMix * COMBAT_ALPHA * (1 - wave)))
    ui.cast:SetScale(grow)              -- so the cast ring stays exactly one GAP outside however the ring swells
    ui.glowFrame:SetScale(opt.size)
end

ns.signals[#ns.signals + 1] = { key = "combat", listen = listen, onEvent = onEvent, onFrame = onFrame }
