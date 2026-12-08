-- Range: the solid ring and the dashed ring trade places when the named spell cannot reach the target.
--
-- The spell, the question to the game, the poll (there is no event for a target walking out of range), the spellbook
-- and target events, the test's blink, and putting the solid ring back when the spell is cleared all live here.

local _, ns = ...

ns.opt = ns.opt or {}
ns.ui = ns.ui or {}
ns.signals = ns.signals or {}

local opt, ui = ns.opt, ns.ui

local RANGE_INTERVAL = 0.1  -- how often the range check is asked
ns.RANGE_INTERVAL = RANGE_INTERVAL

local RANGE_EVENTS = { "SPELLS_CHANGED", "PLAYER_TARGET_CHANGED" }

local rangeSpell = nil      -- spell ID of the spell named in the settings, if the game knows it
local rangeShown = false    -- the dashes are being driven by a range check (so they can be put back)
local rangeClock = 0        -- seconds since the range check was last asked

local function secret(value) return issecretvalue(value) end

-- The spell named in the settings, as the game knows it. A name, or an ID. Resolved even while Halo is off: the
-- settings page shows what the typed spell is.
local function resolve()
    rangeSpell = nil
    local text = opt.rangeSpell
    if text and text ~= "" then
        local info = C_Spell.GetSpellInfo(tonumber(text) or text)
        rangeSpell = info and info.spellID or nil
    end
end

function ns.rangeSpellName()
    if not rangeSpell then return nil end
    local info = C_Spell.GetSpellInfo(rangeSpell)
    return info and info.name or nil
end

-- nil from the game means nothing about range (the spell cannot be used on that target): no dashes then. A secret
-- goes straight to the widgets; it is never compared.
local function refresh()
    if ns.demoing("range") then return end
    if rangeSpell and UnitExists("target") then
        local inRange = C_Spell.IsSpellInRange(rangeSpell, "target")
        if secret(inRange) or inRange ~= nil then
            ui.ring:SetAlphaFromBoolean(inRange, 1, 0)
            ui.dash:SetAlphaFromBoolean(inRange, 0, 1)
            rangeShown = true
            return
        end
    end
    if rangeShown then
        ui.ring:SetAlpha(1)
        ui.dash:SetAlpha(0)
        rangeShown = false
    end
end

local function listen()
    resolve()
    ns.bindEvents(RANGE_EVENTS, opt.enabled and opt.rangeSpell ~= "")
    if not opt.enabled then return end
    if opt.rangeSpell == "" and rangeShown and not ns.demoing("range") then
        ui.ring:SetAlpha(1)
        ui.dash:SetAlpha(0)
        rangeShown = false
    end
end

local function onEvent(event)
    if event == "SPELLS_CHANGED" then
        resolve()
        refresh()
    elseif event == "PLAYER_TARGET_CHANGED" then
        refresh()
    end
end

local function onFrame(dt)
    rangeClock = rangeClock + dt
    if rangeClock >= RANGE_INTERVAL then
        rangeClock = math.min(rangeClock - RANGE_INTERVAL, RANGE_INTERVAL)  -- a long hitch leaves one extra check, not a run of them
        refresh()
    end
end

local function demo(state)
    local out = math.floor(state.t / 1.2) % 2 == 1
    ui.ring:SetAlpha(out and 0 or 1)
    ui.dash:SetAlpha(out and 1 or 0)
end

local function reset()
    ui.ring:SetAlpha(1)
    ui.dash:SetAlpha(0)
    rangeShown = false
end

ns.signals[#ns.signals + 1] = {
    key = "range", listen = listen, onEvent = onEvent, onFrame = onFrame, refresh = refresh, demo = demo, reset = reset,
}
