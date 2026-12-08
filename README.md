# Halo

A World of Warcraft addon for the Forever client (interface 16001): a ring round the mouse pointer, so you always find
it, and so it carries information.

| Signal | What you see | Read from |
|---|---|---|
| What is under the pointer | ring colour: hostile red, neutral yellow, friendly green, dead grey, usable object cyan, nothing white; pops in larger when it changes | `UnitReaction` of `mouseover`; a world tooltip with the mouse over `WorldFrame` |
| Combat | the ring breathes | `PLAYER_REGEN_*` |
| Cast / channel | an outer ring fills (cast) or drains (channel); flashes red when that cast fails or is interrupted | `UnitCastingDuration` / `UnitChannelDuration`, the castGUID of the failure |
| Global cooldown | a thin arc inside the ring fills | `C_Spell.GetSpellCooldownDuration(61304)` |
| Range | the ring breaks into dashes when your target is out of range of the spell you name | `C_Spell.IsSpellInRange` |
| Low health | a red glow behind the ring, beating, stronger the lower your health | `UnitHealthPercent` through a curve |
| Still pointer | ripples spread from the ring until the pointer moves | `GetCursorPosition` |

On this client some values are secret in combat (health, cooldowns, ranges): Lua cannot compare or calculate with them,
so they go straight to the game's widgets (`SetCooldownFromDurationObject`, `SetAlphaFromBoolean`, `SetAlpha` through a
curve), and the few values compared in Lua are checked with `issecretvalue` first.

The ring is drawn on the layer just under the one the minimap is on (asked of the minimap at login and again each
time the world loads): under the minimap and the buttons on its rim, so it never covers them, and over the world.

## The page and the compartment line

Halo's line in the game's Addon Compartment opens its page in the game's Settings (Options > AddOns > Halo) on a click,
and tests every signal on the ring on a right-click. The page is the game's own vertical layout:

- **Ring:** Halo on (the master switch), Size and Opacity, Thickness.
- **What the ring shows:** a switch for each signal with a Test button; the spell for the range dashes (a text field:
  Enter keeps it, Escape puts it back; its words turn red, and its tooltip says so, when the game knows no such spell),
  with a Test button; the low health glow and the ripple.
- **Test:** the glow, the ripple, and every signal together.

Every row hangs under Halo on and is greyed while it is off. The ring follows each change as it is made, and the
pointer is over the page while you use it, so the ring itself is the preview. The game's Defaults button puts every
setting back. Settings are saved in `HaloDB`, holding only what differs from the defaults; an older version's minimap
button switch and place are dropped at login.

Halo has its own ring textures in `src/Media` (drawn by `tools/make_rings.py`; `tools/preview.py` renders
`tools/preview.png`). Everything else on screen is the game's own.

Files: `Settings.lua` (what can be set, its limits, `HaloDB`), `Core.lua` (the ring), `Options.lua` (the page and the
compartment line), `Options.xml` (the template of the range spell's row).

## Install

Put `src/` in the game's `Interface/AddOns/` folder under the name `Halo` (or run `../link.sh halo`), then restart the
game.

## Tests

Offline, from the repository root: `lua5.1 tools/test_halo.lua` (the ring, the settings, the page and the compartment
line, in a stub game), and `luacheck .` for lint.

## License

MIT. See [LICENSE](LICENSE). Copyright (c) 2026 Christoffer Hallas.

If you send a pull request or other contribution, you agree to the [CLA](CLA.md).
