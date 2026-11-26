# Modding Bug Wars

A mod is a folder of data files that is merged over the base game. It can add
factions, units, buildings, mutations, abilities, heroes, game modes and maps,
and change existing ones. No code is involved: everything goes through the
same loaders and schemas as the base game.

## Layout

```
mods/
  base/mod.json           the base game (points at data/ and maps/), always first
  example_mod/
    mod.json
    data/
      units/ex_stag_beetle.json
      mutations/mut_ex_worker_to_stag_beetle.json
      units/ant_soldier.json        override of a base unit
      modes/ex_blitz.json           a new game mode
      maps/                         optional: new maps
```

Folders work as in `data/`: a file's type is its nearest known folder
(`units`, `buildings`, `mutations`, `heroes`, `abilities`, `factions`,
`species`, `combat`, `healing`, `modes`, `maps`). A file holds one object or an
array of objects.

## mod.json

```json
{
  "id": "example_mod",
  "name": "Example: Stag Beetle and Blitz",
  "version": "1.0.0",
  "author": "You",
  "description": "What the mod does, shown on the Mods screen.",
  "requires": [],
  "load_order": 100,
  "overrides": ["units/ant_soldier"]
}
```

- `id` must equal the folder name.
- `version` is `major.minor.patch`. Bump it whenever the data changes.
- `requires`: mods that must be enabled and load first (base always is).
- `load_order`: where the mod lands when first enabled (lower = earlier). The
  player can reorder on the Mods screen; later mods win.
- `overrides`: every base (or earlier mod) definition you change, as
  `<folder>/<id>`.
- `data_path` / `maps_path` (optional, default `data` and `data/maps`) must stay
  inside the mod folder.

## Adding and changing

- **New definitions** (new id): just add the file. Give it every required
  field, a `description` and a `tooltip` (players see them).
- **Changing a definition**: write a file with the same `id` and only the
  fields you change, and list `<folder>/<id>` in `overrides`. Objects merge
  key by key (`"attack": {"dmg": 9}` keeps the other attack fields); arrays
  and plain values are replaced. The merged result must pass the schema.
- Redefining an id without listing it in `overrides` is a **conflict**: it is
  reported and your version is ignored. Two mods overriding the same id is a
  note: the one that loads later wins.
- **New factions**: add `factions/<id>.json`, its units, buildings and
  mutations. They show up on the side picker; a mode can restrict sides with
  `rules.factions.allowed`.
- **New modes**: add `modes/<id>.json` (docs/MODES.md). It appears as a card.
- **New maps**: add `maps/<id>.json` (the editor saves this format;
  `tools/validate_maps.py` describes it). The file name must equal its id.
- New unit and building ids also need a model script and a registry entry in
  the client (`client/scripts/models/`); without one they show a placeholder.

## Validate

```
python3 tools/validate.py --mod mods/example_mod
```

Loads base, the mod's requirements and the mod in load order, merges them,
checks the merged data with the same schemas and cross-reference rules as the
base game, checks the mod's maps, lists conflicts, and prints the load order
and the **mod set hash**.

## Enable

Start screen, mode picker, **Mods**: tick a mod, order it with the arrows, and
Save. The list is stored in `user://settings.cfg` (`[mods] enabled`). New
matches use it at once; restart the game if mod models or icons look stale.
From the command line: `--mods=example_mod,other_mod`.

## Mod set hash

`sha256` of each file, then per mod over `path<TAB>hash` lines (plus
`mod.json`), then over `id<TAB>version<TAB>content` lines in load order; the
first 16 hex digits. `sim/mods.gd` and `tools/modkit.py` compute the same
value. The match stores it in its rules (`world.rules.mods_hash`, part of the
state hash), so replays and multiplayer peers can check they run the same
mods in the same order.
