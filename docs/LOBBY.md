# Lobby and multi-player skirmish

PLAY opens the lobby (`client/scripts/ui/lobby/lobby_screen.gd`), a custom-game room in the menu's
chitin-and-gold theme (`lobby_theme.gd`).

Top area: slots grouped into framed team blocks in a two-column grid. There is one block per team,
labelled TEAM 1 · RED and so on. In a free-for-all each player gets a block of one, and Open/Closed
slots collect in a last block. Each row holds slot, colour (click for the next free colour),
name/kind ("Computer (Normal)", Open, Closed), team, race (one dropdown) and handicap, plus a "..." popup
for start location, difficulty, personality and name (one view). Click a row to select it (blue); click a number on the
map to put the selected slot on that start. Under the blocks are the buttons Add Player, Add
Computer, Fill Computers, Balance Teams and Randomize.

Bottom strip, left to right:
- the map thumbnail
- an info plate (game name, host, players n/m, map, author)
- a game options box of fixed size (it never moves the slot list): Speed always, plus one "Advanced
  options" toggle that shows every other option at once in four small groups (Game, World, Heroes
  and loot, Start, including a handicap for all slots). Open by default; the state is remembered in
  `user://settings.cfg` [lobby] advanced_open. There are no nested menus: every setting is at most
  one click away, and the row "..." popup shows start, difficulty and personality (or name) in one
  view
- a log with All/Slots/Map tabs

Bottom bar: Cancel, Select Map, Quick Match, team presets, and START GAME. When START GAME is
disabled, a label next to it gives the reason.

The layout is built for the project's 1600x900 logical canvas (scaled to the window). With 8 slots
its minimum size is 1534x671, measured in `client/tests/lobby_test.gd`.

## Settings format

`MatchSettings.players` is a list of slot dicts (`sim/match_slots.gd`):

| key | values |
|---|---|
| slot | 1..8 |
| kind | `human`, `bot` (Computer), `open`, `closed` |
| name | display name |
| team | 0 = none (free-for-all), 1-4 |
| faction / species | picked together from one flat race list (`client/scripts/factions_list.gd`): Random, Ants (Red), Ants (Yellow), Spiders; species `""` for a faction without species |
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
- Random races are resolved from the seed, uniformly over the flat race list (the same list the
  menu, lobby and Quick Match show; parked factions from `parked_factions.gd` are left out).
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
