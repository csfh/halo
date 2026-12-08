-- Global cooldown: a thin arc inside the pointer ring. The game's duration object goes straight to the Cooldown.

local _, ns = ...

ns.opt = ns.opt or {}
ns.ui = ns.ui or {}
ns.signals = ns.signals or {}

local opt, ui = ns.opt, ns.ui

local GCD_SPELL = 61304     -- the game's "Global Cooldown" spell
ns.GCD_SPELL = GCD_SPELL

local GCD_EVENTS = { "SPELL_UPDATE_COOLDOWN" }

local function refresh()
    if not opt.gcd or ns.demoing("gcd") then return end
    local duration = C_Spell.GetSpellCooldownDuration(GCD_SPELL)
    if duration then ui.gcd:SetCooldownFromDurationObject(duration) else ui.gcd:Clear() end
end

local function listen()
    ns.bindEvents(GCD_EVENTS, opt.enabled and opt.gcd)
    if not opt.enabled then return end
    if not opt.gcd and not ns.demoing("gcd") then ui.gcd:Clear() end
end

local function onEvent(event)
    if event == "SPELL_UPDATE_COOLDOWN" then refresh() end
end

local function demo(state)
    local slot = math.floor(state.t / 2)
    if state.gcd ~= slot then
        state.gcd = slot
        ui.gcd:SetCooldown(GetTime(), 1.5)
    end
end

local function reset()
    ui.gcd:Clear()
end

ns.signals[#ns.signals + 1] = {
    key = "gcd", listen = listen, onEvent = onEvent, refresh = refresh, demo = demo, reset = reset,
}
