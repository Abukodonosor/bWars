# Bug Wars

An insect RTS: workers gather, a worker entering a building mutates into a fighter, heroes level up.
Races: ants (red, yellow) and spiders. Godot 4.7, GDScript, deterministic simulation in `sim/`.

## Run
    make run            # or ./run.sh, or the shortcut command: bugwars
    make editor         # map and data editor

## Release build
Full guide from a clean machine (Godot, templates, presets, publishing, troubleshooting): [docs/BUILD.md](docs/BUILD.md).

    make build          # Linux x86_64 -> build/bugwars (one file, data embedded)
    ./build/bugwars     # run it from anywhere; it needs nothing beside it
    make build-windows  # Windows x86_64 -> build/BAG_WARS.exe (cross-exported, untested on Windows)
    make dist           # both, packed: dist/BAG_WARS-<tag>-linux-x86_64.tar.gz,
                        #   dist/BAG_WARS-<tag>-windows-x86_64.zip, dist/SHA256SUMS
    make install        # build, then install the play build for you:
                        #   ~/.local/share/bugwars/bugwars  the game
                        #   ~/.local/bin/bugwars            the `bugwars` command
                        #   ~/.local/share/applications/bugwars.desktop (+ ~/Desktop)

The `bugwars` command plays the installed release build (output goes to
`~/.local/share/bugwars/last_run.log`) and falls back to `run.sh` from source
only when that binary is missing. `make install REPO=/path/to/checkout` sets
the fallback checkout (default: the current one).

Needs the official Godot 4.7.2 export templates in
`~/.local/share/godot/export_templates/4.7.2.stable/` (from the
`Godot_v4.7.2-stable_export_templates.tpz` release asset). Presets are in
`client/export_presets.cfg`: `Linux` (what `make build` uses) and `Windows`
(`make build-windows`, one BAG_WARS.exe without a console window; untested on Windows).
`data/`, `maps/`, `schema/` and `tools/demo_script.json` reach the .pck through
the symlinks in `client/`; `sim/repo_paths.gd` reads them from `res://` in an
exported build and from the repo when run from source. Test folders are excluded.
Use `GODOT=/path/to/godot make build` if Godot is not in `.tools/godot`.

## Website
    make site           # web-site/: race data, icons, downloads from dist/, roadmap, changelog
    python3 -m http.server 8780 --directory web-site
Static, offline, no framework; deploy options (not done) in `web-site/README.md`.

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
