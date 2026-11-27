# Match options

PLAY starts the classic match: the original game (faction start resources and workers, supply
cap 100, the faction's hero limit, destroy every enemy building to win, your saved game speed)
with nothing new forced on. The match setup's **Options** button opens these toggles; **Reset to
classic** restores them. The last values are saved in `user://settings.cfg` `[match]`.

| Option | Values (Classic first) | Rules field |
|---|---|---|
| Game speed | Default (saved speed), Slow, Normal, Fast, Faster | `game_speed` |
| Fog of war | Off, Normal, Explored only | `fog` |
| Day and night | off / on | `day_night` |
| Raids and neutral pressure | Off, Low, Normal, High | `raids` |
| Heroes | on / off | `heroes` |
| Hero max level | 10 (1 to 10) | `hero_max_level` |
| Loot pickups | off / on | `loot` |
| Starting resources | 100% (25 to 400%) | `start_resources_percent` |
| Win condition | Destroy all buildings, Destroy the main base, Survive N minutes | `win`, `survive_minutes` |

## How it flows
- `client/scripts/ui/match_options.gd` turns the values into launch flags: `--fog`, `--speed`
  when picked, and `--rules=<json>` with only the fields that differ from Classic.
- `game.gd` builds `Rules.from_flag(--rules)` (Classic plus the overrides) and calls
  `World.set_rules` right after creating the World. The rules are part of the state hash.
- Watch demo uses the engine defaults (like its headless test) and Demo / Sandbox uses its own
  fixed settings (raids off); both ignore `--rules`.
- `Rules.new()` (a bare World, tests) is the engine default with every system on; only
  `Rules.classic()` is the menu's game.

## Who reads what
- `sim/map_setup.gd`: start resources; the per-map clock only when day/night is on.
- `sim/world.gd`: day/night and fog at `set_rules`; loot drops, pickups and their tick.
- `sim/raids.gd`: raid pressure. `sim/heroes.gd`: heroes on/off and the level cap.
- `sim/win_conditions.gd`: the win condition. `client/scripts/match_rules_view.gd`: the HUD
  win line and the F12 "Options" page.
