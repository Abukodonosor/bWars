# Lobby and multi-player skirmish

PLAY opens the lobby (`client/scripts/ui/lobby/lobby_screen.gd`), a custom-game room in the menu
theme. The left panel shows the map preview with numbered starts and the map info. The centre
panel has one row per start location (up to 8) and the slot buttons: Add Player, Add Bot, Fill
Bots, Balance and Randomize. The right panel holds Game Options and the lobby log. The bottom bar
has Cancel, Select Map, Quick Match, team presets and START GAME. When START GAME is disabled, a
label next to it gives the reason.

## Settings format

`MatchSettings.players` is a list of slot dicts (`sim/match_slots.gd`):

| key | values |
|---|---|
| slot | 1..8 |
| kind | `human`, `bot` (Computer), `open`, `closed` |
| name | display name |
| team | 0 = none (free-for-all), 1-4 |
| faction / species | faction id / species id, `""`, or `random` |
| colour | 0-11, from the 12 colours in `lobby_palette.gd` |
| difficulty, personality | ids from `data/ai` (Easy, Normal = `medium`, Hard, Brutal) |
| handicap_hp_pct | 50-100 (max HP of every unit and building) |
| start_location | -1 = auto, else a map start index |
| ai_enabled | true for Computer slots |

`MatchSettings.spectate` allows a lobby with no human. `to_args()` passes the slots to the match as
`--lobby=<json>` (`{"players": [...], "spectate": bool}`), so a lobby match can also start from the
command line.

Validation (`MatchSlots.validate`) requires a human (or spectate), at least two players and two
teams, no more players than start locations, and no start location used twice.

`MatchSlots.resolve` turns the slots into sim players, and is a pure function of the slots and the
seed:
- The first human becomes player 0, the local player. The rest follow in slot order.
- Random races are resolved from the seed.
- Auto starts take the free start locations in order.

Any further humans are local seats with no controller yet; the network seam will drive them later.

## Sim

- `World.teams` / `World.allied(a, b)`: allies never target each other, shove like their own units,
  give no loot or XP for kills and share vision.
- Victory goes to the last team with buildings. Every member of that team wins, including allies
  who were knocked out.
- `World.handicap` scales max HP per player and is part of the state hash.
- One Bot runs per Computer slot, aimed at the nearest enemy start.
- `sim/ai/bot_scheduler.gd` shares the bot thinking budget: at most 2 bots think per tick, in a
  tick-based round-robin. The order never depends on wall time, so lockstep stays exact. The cost:
  in an 8-player game each bot thinks every 4th tick and issues its command budget only on those
  ticks.

Maps: `tools/gen_map.py` builds `four_corners` (4 starts), `six_clearing` (6) and `eight_ring` (8).
The bases are rotationally symmetric and the generator asserts it. There are no creep camps, and
start locations carry a `team` hint. `tools/validate_maps.py` requires the start count to equal
`players` (2-8).

## Network seam

`client/scripts/net/`:
- `lobby_host.gd` owns the settings, accepts `request_change(seat, settings)` and runs `start()`.
- `lobby_client.gd` is one seat's view, forwarding edits with `send()`.
- `local_host.gd` is the only implementation today. Every seat is local, and `start()` hands the
  settings to MatchLauncher.

The lobby screen talks only to this API. A LAN host would subclass `LobbyHost`, offer Open slots
through `open_seats()`, broadcast `settings_changed` and start every peer with the same settings
and seed.
