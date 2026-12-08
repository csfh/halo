-- Cast ring: an outer ring while you cast or channel, and a red flash when that cast fails.
--
-- The game feeds it through refresh (a cast event, or a full read). A test feeds it through demo, which paints the
-- ring itself. While a test is running, refresh does nothing, and the fail flash does not paint either: one of them
-- owns the track's colour, so a flash left over from a real cast cannot fade the test out or hide its ring.

local _, ns = ...

ns.opt = ns.opt or {}
ns.ui = ns.ui or {}
ns.signals = ns.signals or {}

local opt, ui = ns.opt, ns.ui

local CAST_COLOR    = { 1.00, 0.82, 0.30 }
local CHANNEL_COLOR = { 0.40, 0.80, 1.00 }
local FAIL_COLOR    = { 1.00, 0.22, 0.18 }
local TRACK_ALPHA   = 0.18  -- the full circle behind a cast, so you see how far there is to go
local FLASH_TIME    = 0.45
ns.FLASH_TIME = FLASH_TIME

local CAST_EVENTS = {
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
    "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP",
    "UNIT_SPELLCAST_CHANNEL_UPDATE",
}
local CAST_EVENT = {}
for _, event in ipairs(CAST_EVENTS) do CAST_EVENT[event] = true end

local casting = false
local castID = nil          -- castGUID of the cast last shown; a failure flashes only if it is this cast's
local flash = 0             -- 1 right after a failed cast, down to 0

local function secret(value) return issecretvalue(value) end

-- Equal, and neither a secret nor missing.
local function sameCast(a, b)
    if a == nil or b == nil or secret(a) or secret(b) then return false end
    return a == b
end

-- The player's cast, from the game and never from the events themselves, so a missed or reordered event cannot leave
-- the ring wrong. The timing goes to the Cooldown as the game's own duration object (it may be a secret). The one
-- thing taken from an event is the castGUID of a failure, to know whose it is.
local function refresh(event, eventCastID)
    if not opt.cast or ns.demoing("cast") then return end
    local duration = UnitCastingDuration("player")
    local fill, tint = true, CAST_COLOR
    if duration then
        castID = select(7, UnitCastingInfo("player"))
    else
        duration = UnitChannelDuration("player")
        fill, tint = false, CHANNEL_COLOR
    end

    if duration then
        casting = true
        flash = 0
        ui.cast:Show()
        ui.track:SetVertexColor(tint[1], tint[2], tint[3], TRACK_ALPHA)
        ui.cooldown:SetReverse(fill)       -- a cast fills the ring; a channel drains it
        ui.cooldown:SetSwipeColor(tint[1], tint[2], tint[3], 1)
        ui.cooldown:SetCooldownFromDurationObject(duration)
        return
    end

    casting = false
    ui.cooldown:Clear()
    -- FAILED also fires for attempts that never became a cast (not ready, no resource, out of range), and STOP
    -- comes in either order with it. So flash only for a failure of the very cast the ring showed.
    if (event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_FAILED") and sameCast(eventCastID, castID) then
        castID = nil            -- one flash per cast, even if both events arrive
        flash = 1
        ui.track:SetVertexColor(FAIL_COLOR[1], FAIL_COLOR[2], FAIL_COLOR[3], flash)
        ui.cast:Show()
    elseif flash <= 0 then
        ui.cast:Hide()
    end
end

local function listen()
    ns.bindEvents(CAST_EVENTS, opt.enabled and opt.cast, "player")
    if not opt.enabled then return end
    if not opt.cast and not ns.demoing("cast") then
        casting = false
        flash = 0
        ui.cast:Hide()
        ui.cooldown:Clear()
    end
end

local function onEvent(event, _, eventCastID)
    if CAST_EVENT[event] then refresh(event, eventCastID) end
end

-- Fades a failed cast. Not while a test is painting the same track: the test's colour would lose, and the fade
-- could hide the ring, because a test never sets `casting`.
local function onFrame(dt)
    if ns.demoing("cast") or flash <= 0 then return end
    flash = math.max(0, flash - dt / FLASH_TIME)
    ui.track:SetVertexColor(FAIL_COLOR[1], FAIL_COLOR[2], FAIL_COLOR[3], flash)
    if flash == 0 and not casting then ui.cast:Hide() end
end

-- A cast, then a channel, then a cast. The slot is remembered on this test's own table, so the next test starts over.
local function demo(state)
    local slot = math.floor(state.t / 3.2)
    if state.cast ~= slot then
        state.cast = slot
        local fill = slot % 2 == 0
        local tint = fill and CAST_COLOR or CHANNEL_COLOR
        ui.cast:Show()
        ui.track:SetVertexColor(tint[1], tint[2], tint[3], TRACK_ALPHA)
        ui.cooldown:SetReverse(fill)
        ui.cooldown:SetSwipeColor(tint[1], tint[2], tint[3], 1)
        ui.cooldown:SetCooldown(GetTime(), 3)
    end
end

local function reset()
    casting = false
    flash = 0
    ui.cast:Hide()
    ui.cooldown:Clear()
end

ns.signals[#ns.signals + 1] = {
    key = "cast", listen = listen, onEvent = onEvent, onFrame = onFrame, refresh = refresh, demo = demo, reset = reset,
}
