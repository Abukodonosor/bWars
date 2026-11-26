# Playing Bug Wars

## Start
    /home/energma-dev/tools/godot/Godot_v4.7.2-stable_linux.x86_64 --path client

The start screen opens. Pick a map (every `maps/*.json`), your side (Red Ants, Yellow Ants, Ants base,
Spiders) and the AI's side, then press **Start** (or Enter). **Sandbox** gives both sides their mutation
buildings from the start; untick **AI opponent plays** for a passive enemy base. **Shift+Esc** in a match
returns to this screen; the end screen also has **Main menu**.

Skip the menu (scripts, the editor's Play from here):

    godot --path client -- --map=$PWD/maps/twin_hollows.json --you=red_ants --ai=spiders [--sandbox] [--no-ai]

Maps: **Twin Hollows** (64x64, quick games) and **Grand Meadow** (128x128, four times the area: a creek
with three leaf bridges, tunnels, five expansions a side and 32 creep camps). Camps mix bugs, carnivorous
plants, fungi and swamp things; bosses (Venus Flytrap Behemoth, Queen Wasp, Stump Guardian) guard the
centre and expansions. Logs, webs, brambles and boulders block shortcuts until you attack them (they are
never attacked automatically), nests and mounds keep spawning until destroyed, and honey pots, aphid farms
and crystal caches pay a big bounty when broken. Creep camps wake when you walk
into their ring or hit one of them, chase you to their leash and then walk home healing; killing creeps
gives your hero XP, pays a small food/mineral bounty and sometimes drops an item your hero picks up by
walking over it. Diurnal creeps sleep at night and nocturnal ones by day, and sleeping camps are only
fought when you order it. Mercenary camps (Wasp Nest, Beetle Den) sell neutral units to a player with a
unit nearby. Details: docs/NEUTRALS.md.

**Neutral pressure**: from 3.5 minutes, neutral nests raid your bases every 2-3 minutes (expansions first),
with an on-screen warning and a minimap arrow 18 s ahead. Raids grow over time and at night; bosses, birds,
kamikaze beetles and hazards (a giant foot, a lawn mower, a spray can, storms) come later. Destroy nests to
stop their raids. Pick Off, Low, Normal, High or Brutal on the start screen (`--pressure=`); default is
Normal against the AI and Off in sandbox.

![Start screen](screenshots/play_01_start_menu.jpg)

## Controls (SC2 style)
| Input | Does |
|---|---|
| Left-click / drag a box | Select (Shift adds, Ctrl-click or double-click selects that type on screen) |
| Right-click ground | Move (green ring) |
| Right-click enemy | Attack it (red ring) |
| Right-click food or minerals | Gather (workers) |
| Right-click own mutation building | Walk in and mutate (worker) |
| Right-click with a building selected | Set its rally point (on a resource: new workers start gathering) |
| Shift + any order | Queue it |
| **M** then click | Move |
| **A** then click | Attack: an enemy = attack it, ground = attack-move |
| **S** | Stop |
| **H** | Hold position |
| **G** then click a node | Gather |
| **B** | Build menu; the letter on each button places it, left-click to build |
| **U** | Mutate menu; pick a mutation, then click the building to enter |
| **V** | Burrow (units that can) |
| Esc / right-click | Cancel targeting or placement; back out of a sub-menu |
| Ctrl+1..9 / 1..9 (twice: jump) | Control groups |
| Tab | Next type in a mixed selection |
| Mouse at a screen edge (16 px zone, corners diagonal) | Scroll the camera, faster right at the edge and when zoomed out |
| Arrow keys, middle-drag; WASD when no units are selected | Scroll the camera; mouse wheel zooms; left-click the minimap to jump |

During a match the mouse is kept inside the window (released in menus, on the end screen and when you
alt-tab), so edge scrolling works the same windowed or fullscreen. Dragging a selection box against an
edge keeps scrolling. The start screen's **Options** turn edge scrolling on/off, set its speed, and can
stop the mouse being kept in the window; they are saved in `user://settings.cfg`
(`~/.local/share/godot/app_userdata/Bug Wars/settings.cfg`).

Food, minerals and supply are at the top centre. Refused actions show a red notice above the HUD
("Not enough minerals", "Supply is full: build more houses"). Buttons show their cost in the corner.

## A first game
1. Drag a box around your 5 workers and right-click a mineral node; send two to a food bush.
2. Click the Hive, right-click the minerals (rally), press **O** to train workers.
3. Select a worker, **B**, **N** (Fungus Garden, +8 supply), click open ground.
4. **B**, **C** (Chitin Forge). When it is done, select a worker and right-click the forge: the worker walks
   in, a "Soldier Ant NN%" bar shows over the forge, and a Soldier Ant walks out (still selected).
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
    $G --headless --path client -s res://tests/run_tests.gd            # client logic
    $G --headless --path client -s res://sim/tests/run_tests.gd        # sim
    python3 tools/validate.py

Headless runs feed events through `Viewport.push_input` (GUI -> `_input` -> `_unhandled_input` -> picking).
`real_input_test.gd` and `playthrough.gd` can also run in a real window (drop `--headless`; add
`BUGWARS_WINDOW=2400x1350` for a scaled window): they then go through `Input.parse_input_event` at window
coordinates and save screenshots to /tmp/bugwars. A windowed run takes over the mouse and keyboard, so only
start one when you are at the machine and expect it.
