# Playing Bug Wars

## Start
    /home/energma-dev/tools/godot/Godot_v4.7.2-stable_linux.x86_64 --path client

The start screen opens. Pick a map (every `maps/*.json`), your side (Red Ants, Yellow Ants, Ants base,
Spiders) and the AI's side, then press **Start** (or Enter). **Sandbox** gives both sides their mutation
buildings from the start; untick **AI opponent plays** for a passive enemy base. **Shift+Esc** in a match
returns to this screen; the end screen also has **Main menu**.

Skip the menu (scripts, the editor's Play from here):

    godot --path client -- --map=$PWD/maps/twin_hollows.json --you=red_ants --ai=spiders [--sandbox] [--no-ai]

**Demo / Sandbox** opens a small test arena with a cheat panel (Ctrl+Shift+D: spawn anything, hero
levels, instant build, god mode, snapshots); **Watch demo** plays a captioned tour of the game. Both are
described in [DEMO.md](DEMO.md).

Maps: **Twin Hollows** (64x64, quick games) and **Grand Meadow** (128x128, four times the area: a creek
with three leaf bridges, tunnels, five expansions a side and 32 creep camps). Camps mix bugs, carnivorous
plants, fungi and swamp things; bosses (Venus Flytrap Behemoth, Queen Wasp, Stump Guardian) guard the
centre and expansions. Logs, webs, brambles and boulders block shortcuts until you attack them (they are
never attacked automatically), nests and mounds keep spawning until destroyed, and honey pots, aphid farms
and crystal caches pay a big bounty when broken. Creep camps wake when you walk
into their ring or hit one of them, chase you to their leash and then walk home healing; killing creeps
gives your hero XP, pays a small food/mineral bounty and drops loot (docs/LOOT.md). Diurnal creeps sleep at night and nocturnal ones by day, and sleeping camps are only
fought when you order it. Mercenary camps (Wasp Nest, Beetle Den) sell neutral units to a player with a
unit nearby. Details: docs/NEUTRALS.md.

**Neutral pressure**: from 3.5 minutes, neutral nests raid your bases every 2-3 minutes (expansions first),
with an on-screen warning and a minimap arrow 18 s ahead. Raids grow over time and at night; bosses, birds,
kamikaze beetles and hazards (a giant foot, a lawn mower, a spray can, storms) come later. Destroy nests to
stop their raids. The game mode sets the pressure (Off, Low, Normal, High or Brutal; Sandbox is Off).

![Start screen](screenshots/play_01_start_menu.jpg)

## Screen (WC3 layout)
- Top right: minerals, food, supply (and per-minute income). Top centre: game clock (Day/Night).
- Left edge: hero avatars (golden ring, level, **+** while skill points wait, HP and mana). Click selects
  and centres; **F1 F2 F3** select (twice: centre); a fallen hero's avatar revives it. Below them the
  idle-worker button: count of idle workers, click for the next one, Shift/double-click for all
  (**F8**; twice quickly: all); it hides when nobody is idle.
- Bottom, WC3 style, three separate frames: the minimap in the bottom-left corner (with a column for map
  buttons such as the fog-of-war eye), the command card in the bottom-right corner (orders and
  production only), and between them a centre panel about 60% of the screen wide: portrait, name,
  level, HP/mana, attributes and stat chips, the spells beside the stats (Q W E R..., "+" badges to
  learn, locked unlocks greyed), and an Evolve row with the mutations the selection can take (cost,
  time, building; locked ones say why). There is no item inventory: loot is picked up, not carried.
- Every button, ability, portrait and resource has a tooltip: name, hotkey in gold, cost, time,
  what it does, what it is good against, and in red what is missing.
- **F12** (or the **?** in the top bar): help with all controls and a glossary of every unit, building,
  mutation and concept. The match pauses while it is open.

## Controls
Command card slots never move (WC3 grid), and all keys live in `client/scripts/ui/hotkeys.gd`:

| Row | Unit card | Building card |
|---|---|---|
| 1 | Move **M**, Stop **S** (X), Hold **H**, Attack **A** | Train / mutate options **W E R T** |
| 2 | Patrol **P**, Gather **G**, Build **B**, Mutate **T** (Burrow **D**) | |

Spells (centre panel) use **Q W E R** (then T D F...); Ctrl + spell key or the "+" badge learns.

| Input | Does |
|---|---|
| Left-click / drag a box | Select (Shift adds, Ctrl-click or double-click selects that type on screen); a box skips resource nodes |
| Right-click ground / enemy / resource | Move (green ring) / attack (red ring) / gather |
| Right-click own mutation building | The worker walks in and mutates |
| Right-click with a building selected (or **Y**, then click) | Rally point: on a resource new workers gather, on your unit they follow it; **Shift** adds waypoints (a route A→B→C), **A** on the building card makes attack-move points, **C** / **Ctrl+Y** clears. Several buildings can share one route |
| Ctrl + click a numbered waypoint | Remove that waypoint (unit order queues and rally routes) |
| Shift + any order | Queue it |
| **A** then click | An enemy: attack it; the ground: attack-move |
| **B**, then the building's letter | Place a building (H house, F feeder, C Chitin Forge, V hive...) |
| **T**, then a mutation | Then click the building to enter |
| Ctrl + ability key | Learn that ability (heroes with skill points) |
| Esc / right-click | Cancel targeting or placement; back out of a sub-menu |
| Ctrl+1..9 / 1..9 (twice: jump) | Control groups |
| Tab | Next type in a mixed selection (the card shows that type's orders and spells) |
| Mouse at a screen edge (16 px zone, corners diagonal) | Scroll the camera, faster right at the edge and when zoomed out |
| Arrow keys, middle-drag, minimap click | Scroll the camera; mouse wheel zooms. Letter keys (W, A, S, D, ...) are always hotkeys, never camera movement |

During a match the mouse is kept inside the window (released in menus, on the end screen, in the help
and when you alt-tab), so edge scrolling works the same windowed or fullscreen. Dragging a selection
box against an edge keeps scrolling. The start screen's **Options** turn edge scrolling on/off, set its
speed, and can stop the mouse being kept in the window; they are saved in `user://settings.cfg`
(`~/.local/share/godot/app_userdata/Bug Wars/settings.cfg`).

Click a resource node to see what is left (1450 / 2000), who is gathering and when it runs out; a
node that runs out is announced ("Mineral patch depleted") with a minimap ping.

## A first game
1. Drag a box around your 5 workers and right-click a mineral node; send two to a food bush.
2. Click the Hive, right-click the minerals (rally), press **W** to train workers.
3. Select a worker, **B**, **H** (Fungus Garden, +8 supply), click open ground.
4. Select two workers, **B**, **C** (Chitin Forge needs two builders). When it is done, select a worker and
   right-click the forge (or select the forge and press **W**): the worker walks in, a "Soldier Ant NN%" bar
   shows over the forge, and a Soldier Ant walks out (still selected).
5. Box the soldiers, **Ctrl+1**, **A**, then click the enemy base on the minimap.

![Move](screenshots/play_02_box_select_right_click_move.jpg)
![Mutation](screenshots/play_05_mutation_progress.jpg)
![Errors](screenshots/play_06_mutate_menu_red_error.jpg)
![Attack](screenshots/play_07_attack_ai_base.jpg)

## Tests
Headless (no window; safe to run while someone uses the desktop):

    G=/home/energma-dev/tools/godot/Godot_v4.7.2-stable_linux.x86_64
    $G --headless --path client -s res://tests/menu_map_input_test.gd  # menu -> Start -> map: select, move (arrives), gather
    $G --headless --path client -s res://tests/ui_flow_test.gd         # every control, edge scroll, errors, mutation, victory
    $G --headless --path client -s res://tests/real_input_test.gd      # menu, move, gather, M/S/H/B, house, mutate, attack
    $G --headless --path client -s res://tests/playthrough.gd          # a short full game vs the AI, logged
    $G --headless --path client -s res://tests/hud_layout_test.gd      # WC3 layout, card spells, help panel
    $G --headless --path client -s res://tests/hotkey_cards_test.gd    # every card: keys present and unique
    $G --headless --path client -s res://tests/resource_flow_test.gd   # resource nodes, depletion, income
    $G --headless --path client -s res://tests/run_tests.gd            # client logic
    $G --headless --path client -s res://sim/tests/run_tests.gd        # sim
    python3 tools/validate.py

Headless runs feed events through `Viewport.push_input` (GUI -> `_input` -> `_unhandled_input` -> picking).
`real_input_test.gd` and `playthrough.gd` can also run in a real window (drop `--headless`; add
`BUGWARS_WINDOW=2400x1350` for a scaled window): they then go through `Input.parse_input_event` at window
coordinates and save screenshots to /tmp/bugwars. A windowed run takes over the mouse and keyboard, so only
start one when you are at the machine and expect it.
