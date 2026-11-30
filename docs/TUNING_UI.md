# Tuning in the client (Agent BD)

The sim side (multipliers, presets, how values apply) is Agent BC's
`sim/tuning.gd` and `docs/TUNING.md`. This page covers what the client sends
and where the player edits it.

| Where | What | Saved / sent as |
|---|---|---|
| Options > Tuning | one slider per key (x0.25 .. x3.00, step 0.05), per-slider reset, Reset all, preset buttons Classic / Faster / Brutal / Epic that fill the sliders | `user://settings.cfg` `[tuning] overrides` (only keys off 1.0); every match launched from the menu gets them as `--rules` `"tuning": {key: mult}` |
| Lobby > Game options > Tuning preset | classic / faster / brutal / epic | `--rules` `"tuning_preset": name` (left out for classic) |
| F6 in a sandbox or vs-bot match | the same sliders over the running match | "Apply live": `Command.debug_tuning(tick, player, values)` in a sandbox, else `World.set_tuning(values)` when the sim has them; "Restart with these": the match's flags with `tuning` in `--rules` |

The sim applies the preset first, then the overrides, so a key the player
never touched in Options still follows the lobby preset.

Contract names the client expects from BC (all guarded, safe before merge):
Rules fields `tuning_preset` and `tuning`, `Rules.tuning_values()`,
`sim/tuning.gd` `KEYS` and `preset(name)`, and optionally the live hooks
`Command.debug_tuning` / `World.set_tuning`.
