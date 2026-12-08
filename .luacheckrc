-- luacheck settings for Halo. Run from the addon root: luacheck .

std = "lua51"
max_line_length = false -- (the comments are whole sentences, and the code keeps its long lines)

-- self is the frame a script is handed, not always a value to use.
ignore = { "212/self" }

-- Written by the addon: the global Halo API, its saved settings (HaloDB), the compartment line's three functions, and
-- the mixin of the range spell's row on the page (Options.xml's template names it).
globals = {
    "Halo", "HaloDB",
    "Halo_OnAddonCompartmentClick", "Halo_OnAddonCompartmentEnter", "Halo_OnAddonCompartmentLeave",
    "HaloRangeSpellRowMixin",
}

-- The game's API, read by the addon.
local GAME = {
    -- the ring
    "CreateFrame", "C_CurveUtil", "C_Spell", "Enum", "GameTooltip", "GetCursorPosition", "GetMouseFoci", "GetTime",
    "IsMouselooking", "issecretvalue", "Minimap", "UIParent", "UnitAffectingCombat", "UnitCastingDuration",
    "UnitCastingInfo", "UnitChannelDuration", "UnitExists", "UnitHealthPercent", "UnitIsDead", "UnitIsDeadOrGhost",
    "UnitReaction", "WorldFrame", "InCombatLockdown",
    -- the game's Settings (the page) and the addon compartment
    "Settings", "CreateSettingsCheckboxWithButtonInitializer", "CreateSettingsButtonInitializer",
    "CreateSettingsListSectionHeaderInitializer", "MinimalSliderWithSteppersMixin", "SettingsListElementMixin", "CreateFromMixins",
    "EventRegistry", "C_AddOns", "HIGHLIGHT_FONT_COLOR", "RED_FONT_COLOR",
}
read_globals = GAME

-- The offline test is the game: it writes every one of these as a stub.
files["tools/"] = { globals = GAME }
