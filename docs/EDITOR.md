# Bug Wars Editor

The editor we ship: one Godot window with three modules that share the game's schemas and loaders.

| Module | What it edits | Saves to |
|---|---|---|
| **Map** (Ctrl+1) | terrain, heights, resources, start locations, creep camps, tunnels, doodads, regions | `maps/<id>.json` |
| **Data** (Ctrl+2) | units, buildings, mutations, heroes, abilities | `data/**` (same files, same layout) |
| **Tech Tree** (Ctrl+3) | mutations as a unit → building → unit graph | `data/mutations`, `data/buildings` |

![Map editor](screenshots/editor_01_map_overview.jpg)

## Launch

```sh
G=/home/energma-dev/tools/godot/Godot_v4.7.2-stable_linux.x86_64
$G --path client res://editor/editor_main.tscn                 # the editor
$G --path client res://editor/playtest/playtest.tscn -- --map=maps/twin_hollows.json --sandbox   # a test match
```

`client/editor` is a symlink to `editor/` (like `client/sim`), so the editor runs inside the client project
and uses `res://sim/...` and `res://scripts/rts_camera.gd` directly. Add `--rendering-driver opengl3` on
machines without Vulkan.

## Map editor

WC3 World Editor layout: tool palette on the left, the 3D view in the middle (the game's angled RTS camera:
WASD, wheel zoom, plus middle-drag pan), minimap, inspector and history on the right.

- **Terrain tab**: Raise, Lower, Smooth, Flatten (plateau at the height you click first), Roughen and Paint.
  Brush size and strength sliders; the brush ring is drawn on the ground. Terrain types show their pathing,
  buildability and diggability in the tooltip.
- **Objects tab**: palettes built from `data/` (units, buildings, tunnel pairs) plus resources, creep-camp
  presets, neutral creeps, mercenary camps, doodads, start locations and regions. Pick an entry and click
  the map; Shift keeps placing; right-click or Esc stops. Owner and faction filters apply to units and
  buildings.
  - **Creep camps (C)**: the neutral presets from `data/neutral/camp_presets` first, grouped easy (green),
    medium (orange), hard (red), boss (purple); the tooltip shows the recommended hero level and the creeps.
    A placed camp keeps `difficulty`, `hero_level`, `preset`, `leash_radius` and `respawn`, which the
    inspector edits. Generated faction presets (one per tier) follow.
  - **Neutral creeps (N)**: every `faction: "neutral"` unit grouped by threat class (bug, plant, fungus,
    swamp, soil, predator, parasite, hazard; coloured, bosses starred) then level; tooltips show threat level,
    size, HP, sleep phase, bounty, XP, tooltip text and counter. Always placed neutral; drop them inside a camp
    ring and set their `camp`. Structures (X) list raid nests first. The camp inspector toggles `hunt`.
  - **Mercenary camps (M)**: neutral buildings with a `mercenary` block (tooltip lists the offers).
  - **Neutral structures (X)**: obstacles (logs, boulders, thorn walls, webs, brambles), spawners (nests,
    mounds, egg sacs) and caches; tooltips show HP, armor, waves, bounty and regrow time. Presets with
    `structures` put them in the camp's middle with `camp` set; a camp drags and deletes its structures.
- **Select**: click, Shift-click, or drag a box. Drag to move (a camp drags its creeps). The inspector edits
  every field of the selection; spin-box nudges merge into one undo step.
- **Tunnels**: the tunnel palette places both ends (two clicks) and links them. `L` links any two selected
  entrances; deleting one end unlinks the other.
- **Map tab**: name, id, author, description, player count, and a Problems list that runs the same checks as
  `tools/validate_maps.py`. The status bar shows the result for the open map.
- **History**: every action is one undo step (a whole brush stroke, a whole drag). Click a step to jump to it.
- **Play from here** (F5): saves a test copy to the user folder, then starts a 1v1 in a new process. You are
  player 1, the combat bot (docs/BOT.md) is player 2, and the camera starts where the editor camera is. The ⋯ button next
  to Play picks factions. Sandbox (on by default) gives both sides their tier-1 mutation buildings, because
  the sim cannot construct buildings yet. The match runs in its own process, so the editor never loses state.

## Data editor

![Data editor](screenshots/editor_07_data_unit_form.png)

- One tab per type. The table sorts by any column and filters by text and faction. A warning icon marks
  records that fail validation.
- The form is generated from `schema/*.schema.json`. A new optional field in a schema shows up under
  "Add field" with no editor change. References (faction, abilities, produces, mutates, requires, from_unit,
  to_unit, aura) are pickers over the right record type. Costs, tags, attack targets and ability effects
  have dedicated editors.
- Errors use the same rules as `tools/validate.py` (a GDScript port of its schema subset plus its
  cross-reference checks). They appear in red under the field, and a banner summarises them.
- **New / Duplicate / Delete**: delete warns when other records reference the id. Renaming the Id field
  renames the file and updates every reference across `data/`. All of it is undoable.
- **Saving** (Ctrl+S) writes only changed files, in the existing layout (`units/<faction>/<id>.json`, Python
  `json.dumps(indent=2)` formatting). An untouched record saves byte for byte, so git diffs show only real edits.
- **Balance preview** follows `docs/BALANCE_NOTES.md`: real cost through the mutation chain (a Soldier costs a
  Worker plus the mutation), DPS, eHP = hp × (1 + 0.06 × armor), HP and DPS per resource, and power/cost².
  Each value is compared with the faction median, and a bar chart ranks the faction on any metric. It updates
  as you type.

## Tech tree

![Tech tree](screenshots/editor_09_tech_graph.png)

Unit nodes (blue) and mutation nodes (amber, titled by the building the worker enters). Cost and time can be
edited on the node. Drag from a unit's right port to another unit to create a mutation. Drag between a unit
and a mutation to re-point it. Changing a mutation's building updates both buildings' `mutates` lists, so the
data stays valid. Del removes mutations, and double-click opens a node in the data editor. Node positions are
editor-only and are stored in the user folder, never in `data/`.

## Keyboard

| Keys | Action |
|---|---|
| Ctrl+S / Ctrl+Shift+S | Save (map or data, by module) / Save map as |
| Ctrl+Z, Ctrl+Y (Ctrl+Shift+Z) | Undo / redo in the current module |
| Ctrl+1 / 2 / 3 | Map / Data / Tech Tree |
| Ctrl+N / Ctrl+O | New / open map |
| F5 | Play from here |
| F1 | Shortcut sheet |
| Q, 1–6 | Select tool; Raise, Lower, Smooth, Flatten, Roughen, Paint |
| [ ] , Ctrl+wheel, Shift+wheel | Brush size, brush size, brush strength |
| U B R C N M X T E | Palette: units, buildings, resources, camps, neutral creeps, mercenary camps, neutral structures, tunnels, doodads |
| Del, Ctrl+D, L | Delete, duplicate, link tunnel pair |
| F / Home / G | Frame selection / whole map / toggle grid |
| Ctrl+F (data) | Search records |

## Map format (`maps/<id>.json`, `schema/map.schema.json`)

```jsonc
{
  "format": 1, "id": "twin_hollows", "name": "Twin Hollows", "players": 2,
  "theme": "meadow"?,                  // look: meadow, cave, nest, tree, log, anthill, stone (docs/MAPS.md)
  "width": 64, "height": 64,          // cells
  "cell_size": 2.0,                    // world units per cell
  "height_scale": 0.1,                 // world units per height step
  "terrain_types": [{"id": "water", "color": "#3f6f9a", "pathing": ["air"], "speed": 1.0,
                     "buildable": false, "diggable": false}, ...],
  "terrain": ["0033…", ...],           // height rows of width chars, base-36 index into terrain_types
  "heights": [[0, 1, …], ...],         // (height+1) rows of (width+1) int vertex heights
  "start_locations": [{"player": 0, "x": 24.0, "y": 24.0, "faction": "ants"?}],
  "resources":   [{"id": 1, "resource": "food", "amount": 2000, "x": …, "y": …}],
  "buildings":   [{"id": 76, "building": "neutral_burrow_entrance", "owner": -1, "x": …, "y": …,
                   "tunnel_id": 1, "linked_to": 77}],
  "units":       [{"id": 14, "unit": "spider_widow", "owner": -1, "x": …, "y": …, "facing": 0.0, "camp": 13}],
  "creep_camps": [{"id": 13, "name": "Widow nest", "x": …, "y": …, "guard_radius": 7.0, "level": 2,
                   "difficulty": "medium"?, "hero_level": 3?, "preset": "…"?, "leash_radius": 16.0?, "respawn": 240.0?}],
  "doodads":     [{"id": 30, "doodad": "pebble", "x": …, "y": …, "scale": 1.4, "blocking": true}],
  "regions":     [{"id": 80, "name": "center", "x": …, "y": …, "w": 24.0, "h": 24.0}],
  "triggers":    [{"id": "center_warning", "event": {"type": "unit_enters_region", "region": "center"},
                   "conditions": [...], "actions": [{"type": "show_message", "text": "…"}]}]
}
```

- Coordinates are world units from the top-left corner: x points east, y points south (the sim's y is the
  client's z).
- Every placed object has an int `id` that is unique within the map.
- **Pathing**: terrain types list the movement layers they allow, with the same spellings as `unit.movement`
  (`ground`, `air`). Flyers ignore terrain. Water is `["air"]`, so ground units cannot cross it, and a ground
  unit, building, resource, camp or start placed on it is reported as a problem.
- **Walls**: `"blocks_vision": true` on a terrain type hides its cells from ground sight (rock walls);
  `"liquid": false` on a no-ground type (rock, chasm) stops the renderer drawing water on it. See docs/MAPS.md.
- **Burrowing**: digging is a unit tag (`digger`) and a terrain flag (`diggable`), not a separate layer
  (agreed with Agent A).
- **Tunnels** (agreed with Agents A and C): two `buildings` entries share a `tunnel_id`, and each has
  `linked_to` = the other's id. The building type must have a `tunnel` object in `data/`.
  `neutral_burrow_entrance` is the map tunnel any player can use.
- **Creeps**: normal unit ids with `owner: -1` and `camp` set to their camp's id, placed inside the camp's
  `guard_radius` (their spawn is their home spot). Camp fields and creep AI: docs/NEUTRALS.md.
- **Mercenary camps**: `buildings` entries with owner -1 whose type has a `mercenary` block.
- **Neutral structures**: `buildings` entries with owner -1 whose type has a `destructible` block; set
  `camp` to make a nest or cache part of a creep camp.
- **Generated maps**: `maps/grand_meadow.json` comes from `python3 tools/gen_grand_meadow.py` (seeded; it
  writes this same layout, so saving it unchanged in the editor is a no-op). Edit the tables at the top of
  the script and rerun rather than hand-editing, or hand-edit and stop regenerating.
- Files are written with number rows and small objects on one line, so diffs show the cells and objects that
  changed.

Loading: `sim/map_data.gd` is the single loader (sim, client, editor). `sim/map_setup.gd` populates a `World`:
it lays out start bases from each faction's `start` block, then spawns resources, buildings and creeps through
`World.spawn_*` in a fixed order, so map starts are deterministic. It returns `map object id → sim entity id`,
which tunnel linking needs.

## Validation and tests

```sh
python3 tools/validate.py                 # data/ (Agent A)
python3 tools/validate_maps.py            # maps/ against schema + data/
python3 -m unittest discover -s tools/tests
$G --headless --path client -s res://sim/tests/run_tests.gd       # sim, incl. map loading
$G --headless --path client -s res://editor/tests/run_tests.gd    # editor: JSON IO, schema, history,
                                                                   # map IO/edit/undo, data edit round trips
$G --headless --path client res://editor/tests/ui_smoke.tscn      # drives the real UI with synthetic
                                                                   # mouse/keys: brush, undo, tunnels,
                                                                   # box select, camps, data form, graph
```

Screenshots (needs a display; writes `/tmp/bugwars/editor_*.png`):

```sh
$G --path client --rendering-driver opengl3 res://editor/tools/screenshots.tscn -- --out=/tmp/bugwars
$G --path client --rendering-driver opengl3 res://editor/playtest/playtest.tscn -- \
   --sandbox --spectate --autoplay=45 --shot=/tmp/bugwars/editor_10_playtest.png
```

## Layout of `editor/`

```
editor_main.gd/.tscn   window shell: menus, shortcuts, save, dialogs, status bar, Play
core/                  json_io (tidy JSON), json_schema (validate.py port), data_repo, history, balance, paths
map/                   map_document (model + undo), map_view (3D + tools), terrain_renderer, object_visuals,
                       minimap, editor_camera (extends the game camera), map_editor (panel)
data/                  data_editor, schema_form, balance_panel, bar_chart
graph/                 tech_graph
playtest/              playtest (test match, plays the sim/ai bot)
ui/                    editor_theme, icons (drawn in code), widgets
tests/                 headless suites
tools/                 screenshot tour
```

## Known gaps and hand-offs

- Play launches the game client (`res://scenes/main.tscn`) when its `game.gd` documents `--map=` (Agent C's
  client, with combat and construction), and otherwise falls back to `editor/playtest`, which runs the sim
  with whatever rules it has. Both take the same `--map --you --ai --focus --sandbox --seed` arguments.
- The opponent is the combat bot (`sim/ai/bot.gd`, docs/BOT.md); `--difficulty` and `--personality` pick how it plays.
- Unit and building visuals are primitives. When the client's model library lands, replace
  `object_visuals.make_unit/make_building`.
- Triggers and regions round-trip and validate, but the map editor has no trigger editor yet (WC3's trigger
  editor is a module of its own).

## Screenshots

| | |
|---|---|
| ![Sculpting](screenshots/editor_02_map_terrain_brush.jpg) | ![Creep camp inspector](screenshots/editor_03_map_objects_inspector.jpg) |
| ![Mutation form](screenshots/editor_08_data_mutation.png) | ![Test match](screenshots/editor_10_playtest.jpg) |
