# Bug Wars

An insect RTS: workers gather, a worker entering a building mutates into a fighter, heroes level up.
Races: ants (red, yellow) and spiders. Godot 4.7, GDScript, deterministic simulation in `sim/`.

## Run
    make run            # or ./run.sh, or the shortcut command: bugwars
    make editor         # map and data editor

## Check
    make validate       # data and maps, fast
    make check          # validate + python tests
    make test           # all suites, slow

## Layout
    sim/      game simulation (no engine code), tests in sim/tests
    client/   Godot project: scenes, UI, rendering, models
    editor/   map and data editor
    data/     units, buildings, heroes, abilities (JSON)
    maps/     maps
    schema/   JSON schemas for data and maps
    tools/    validators, generators
    docs/     design notes (VISION.md first)
    .tools/   Godot binary (not in git)

Docs: `docs/VISION.md` (what the game is), `docs/ARCHITECTURE.md`, `docs/BUILDINGS.md`, `docs/HEROES.md`.
