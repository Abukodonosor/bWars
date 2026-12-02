# BAG WARS

**Economy only feeds the fight: workers mutate, micro wins.**

An insect real-time strategy game. Workers gather food and minerals; a worker that walks into a
mutation building comes out as a fighter, and fighters mutate again into heavier forms. Battles
are won with micro and combos inside one race: oil on the ground, fire over it, a taunt to pull
the enemy in, a surround to pin them. No race is stronger than another; they differ in style,
and every signature trick has a counter. Godot 4.7.2, GDScript, deterministic simulation.

Status: **v0.3.x-alpha** (latest tag `v0.3.1-alpha`). Stage 1: a simple, solid classic RTS
first; parked features come back one at a time ([docs/ROADMAP.md](docs/ROADMAP.md)).

## Races

Red Ants (fire, aggression) · Yellow Ants (speed, economy, tunnels) · Spiders (webs, ambush) ·
Termites (fortress, siege) · Centipedes (sustain, late game) · Paper Wasps (hit and run) ·
Parasites (drain, plague). Bees and beetles are in the data but parked.

## Features

- Mutation economy: workers enter buildings to become fighters; warriors mutate further.
- Heroes per race, level 1 to 10, up to two at a time (summon and revive from the main base, **H**).
- Fog of war in every game; a bot opponent; lobby with maps for 2 to 8 players.
- Win rule: a player loses after 5 minutes without a finished main base, or at once when every
  building is gone ([docs/WIN_CONDITIONS.md](docs/WIN_CONDITIONS.md)).
- Role tags on every command-card icon, same colour on every race:
  `SUPL ECO MUT BASE HERO DEF UPG UTL` for buildings.
- Same build slot and key for the same kind of building on every race ([docs/BUILD_SLOTS.md](docs/BUILD_SLOTS.md)).
- Combos, surround and isolate, taunt, carry flyers ([docs/COMBOS.md](docs/COMBOS.md), [docs/SURROUND.md](docs/SURROUND.md)).
- Loading screen before a match; group selection keeps the solo stat block.
- Map and data editor (`make editor`).

## Download

Releases: <https://github.com/Abukodonosor/bWars/releases> (Linux x86_64 `.tar.gz`, Windows x86_64
`.zip`, `SHA256SUMS`). Needs a Vulkan-capable GPU. The Windows build is untested and unsigned.

## Run

    make run                  # from source (Godot in .tools/godot), same as ./run.sh
    make build && ./build/bugwars   # the release build: one file, data embedded
    make install              # install it: the `bugwars` command + app menu entry
    make editor               # map and data editor

`make install` puts the game in `~/.local/share/bugwars/`, the `bugwars` command in
`~/.local/bin/` (falls back to `run.sh` from this checkout if the binary is missing; output in
`~/.local/share/bugwars/last_run.log`) and a menu entry in `~/.local/share/applications/`.

## Build

    make build                # Linux   -> build/bugwars       (alias: make build-linux)
    make build-windows        # Windows -> build/BAG_WARS.exe
    make dist                 # dist/BAG_WARS-<tag>-{linux-x86_64.tar.gz,windows-x86_64.zip} + SHA256SUMS

Needs Godot 4.7.2 and its export templates. Full guide from a clean machine, presets,
publishing and troubleshooting: [docs/BUILD.md](docs/BUILD.md).

## Controls

| Input | Does |
|---|---|
| Left-click / drag a box | Select (Shift adds; Ctrl-click or double-click: that type on screen) |
| Right-click | Move, attack, gather; on your mutation building: the worker walks in and mutates |
| **M S H A** | Move, Stop, Hold, Attack (**A** then click: attack-move) |
| **P G B T** | Patrol, Gather, Build, Evolve/mutate (**D** burrow on burrowers) |
| **U F** Ctrl+**A** | Surround, Follow, Force attack |
| **Q W E R** | Abilities (Ctrl + key learns, hero with skill points) |
| **B** then key | Build. Basic: **H** supply, **F** economy, **R** hero altar, **V** main base, **P** tower, **W** wall, **D** healing. **Tab** → Advanced: **M** first mutation building, **U** mutation tower, **E** upgrade spire |
| Ctrl+**1..9**, **1..9** | Control groups (twice: jump) |
| **Tab** | Next type in a mixed selection |
| **F1 F2 F3** / **F8** | Select a hero / idle worker |
| Shift + order | Queue it |
| **F12** | Help and glossary (pauses) · **Shift+Esc**: back to the start screen |

More: [docs/GAME_GUIDE.md](docs/GAME_GUIDE.md), [docs/PLAYING.md](docs/PLAYING.md).

## Website

    make dist && make site    # web-site/: race data, icons, downloads, roadmap, changelog
    python3 -m http.server 8780 --directory web-site

Static, offline, no framework. Not published yet; options in [web-site/README.md](web-site/README.md).

## Tests and validation

    make validate             # data and maps (fast)
    make check                # validate + python tests
    make test-sim             # one suite: test-sim | test-client | test-editor | test-py
    make test                 # every suite (slow)

## Layout

    sim/        deterministic game simulation (no rendering), tests in sim/tests
    client/     Godot project: scenes, UI, rendering, procedural models, export presets
    editor/     map and data editor
    data/       units, buildings, mutations, heroes, abilities, factions (JSON)
    maps/       maps
    schema/     JSON schemas for data and maps
    tools/      validators, generators, dist and site scripts
    docs/       design notes and guides
    web-site/   the static website
    .tools/     Godot binary (not in git)

## Docs

- What the game is: [VISION](docs/VISION.md), [CONCEPT](docs/CONCEPT.md), [ART_DIRECTION](docs/ART_DIRECTION.md), [ROADMAP](docs/ROADMAP.md)
- Playing: [GAME_GUIDE](docs/GAME_GUIDE.md), [PLAYING](docs/PLAYING.md), [BUILD_SLOTS](docs/BUILD_SLOTS.md), [COMBOS](docs/COMBOS.md), [SURROUND](docs/SURROUND.md), [WIN_CONDITIONS](docs/WIN_CONDITIONS.md)
- Races: [FACTIONS](docs/FACTIONS.md), [TERMITES](docs/TERMITES.md), [CENTIPEDES](docs/CENTIPEDES.md), [WASPS](docs/WASPS.md), [PARASITES](docs/PARASITES.md), [HEROES](docs/HEROES.md), [BUILDINGS](docs/BUILDINGS.md)
- Code: [ARCHITECTURE](docs/ARCHITECTURE.md), [COMBAT](docs/COMBAT.md), [FOG](docs/FOG.md), [PERF](docs/PERF.md), [EDITOR](docs/EDITOR.md)
- Building and shipping: [BUILD](docs/BUILD.md), [web-site/README](web-site/README.md), [INTEGRATION_LOG](docs/INTEGRATION_LOG.md)
