# Buildings: design catalog

The source of truth for what every building is for and how it should look. Agent G models from this
document. `data/buildings/` holds the numbers; the files in [buildings/](buildings/) hold the rest, and
`tools/tests/test_buildings_doc.py` fails if they drift from the data.

**Rules**
- **Ids are role-based and stable.** Once an id is listed here, it never changes. Rename the display
  `name` instead. Base content starts with the faction (`ant_`, `spider_`), species content with the
  species (`red_`, `yellow_`).
- **Every building has one unique purpose.** No two buildings in a faction's roster share a role and a
  look. The same role in two factions (each has a `*_house`) must look completely different, in that
  faction's material language.
- **`role` in data** is one of `base`, `supply`, `economy`, `mutation`, `upgrade`, `defense`, `utility`.
  See the schema for what each means.
- **Roster per race (user rule): 12-18 buildings, ants and spiders 15-18.** About six core (base,
  house, feeder, mutation tower, upgrade tower, healer), 5-7 mutation / soldier buildings that each make a
  different fighter class (one of them siege), and 2-3 defense or utility buildings (at least 2 defense).
  `slot` in data says which; the catalog counts them per race. Today: ants 16 (+3 species), spiders 17, termites 17, centipedes 17, wasps 15, each with its own
  rule and composition ([building_identity.md](building_identity.md)); full tech costs about 3100 for every race.
- **Two key towers:** the upgrade tower (`*_upgrade_spire`, research in levels) and the mutation tower
  (`*_mutation_tower`, mutations unlocked by its tier). See [buildings/towers.md](buildings/towers.md).
- **Workers** are `build.workers_required`-`build.workers_max` (docs/CONSTRUCTION.md). **Time** is in
  seconds with the required crew. **Cost** is food/minerals.

## Where things are

- [buildings/catalog.md](buildings/catalog.md): every building's numbers (faction, role, tier, workers,
  cost, time, requires, produces / mutates), generated from data by `python3 tools/gen_buildings_catalog.py`.
- [buildings/towers.md](buildings/towers.md): upgrade and mutation towers, tiers, soldier inputs.
- Client hooks per id: model (`client/scripts/models/model_registry.gd`, else a spec row in
  `models/buildings/procedural_specs.gd`, shape by role), icon (`python3 tools/icons/generate.py`, role
  glyph fallback), build hotkey (`client/scripts/ui/hotkeys.gd`, unique per race).
- Per race (rule, drawback, purpose): [ants](buildings/ants.md), [spiders](buildings/spiders.md),
  [termites](buildings/termites.md), [centipedes](buildings/centipedes.md), [wasps](buildings/wasps.md), [parasites](buildings/parasites.md),
  [bees](buildings/bees.md), [neutral](buildings/neutral.md). One-line looks: [buildings/looks.md](buildings/looks.md).
- Race rules and what each race replaces: [building_identity.md](building_identity.md). Race models:
  `models/buildings/race_shapes_<race>.gd`; race icons: `tools/icons/glyphs_race_buildings.py`.


**Renamed ids** (changed once, before this catalog existed; G's model registry should map the new ids):
`ant_fungus_garden` -> `ant_house`, `ant_evolution_tower` -> `ant_upgrade_spire`,
`spider_cocoon_larder` -> `spider_house`, `spider_evolution_tower` -> `spider_upgrade_spire`.

## Faction material language

**Ants: earth, resin, armour.** Packed red-brown earth and clay shaped into rounded mounds and domes,
glazed with amber resin. Openings are dark round holes with a warm glow. Structural parts are overlapping
chitin plates, and **team colour goes on the chitin plates**. Forms are low, wide, heavy and organic.
Base glow is **warm amber `#ffb347`**.
- *Red Ants* add scorched clay, soot and ember-cracked surfaces, glowing **ember red-orange `#ff5a1f`**.
- *Yellow Ants* add sandy ochre earth and wax-sealed ring collars around tunnels, glowing **sulphur
  yellow `#ffd84a`**.

**Spiders: silk, stone, bone.** Dark basalt and obsidian anchor stones, pale bone-white struts and taut
silk sheets and guy-lines. Forms are tall, angular, tented and suspended, the opposite of the ant mounds.
**Team colour goes on silk banners and thread accents.** Base glow is **cold violet `#9b7bff`**, with
**silk teal `#4fe3d0`** for silk-working buildings and **venom green `#7dff6a`** for poison.
- **Bees: wax, paper, honey.** Hexagonal wax comb and grey chewed-paper shells, hanging or stacked in
  layers; team colour on the paper bands. Base glow is **honey gold `#ffc23a`**.

## Uniqueness check (per faction roster)

Pre-identity table for ants, spiders and bees; current names and looks are in
[buildings/looks.md](buildings/looks.md).

| role | Ants | Spiders | Bees |
|---|---|---|---|
| base | Hive (tiered dome) | Nest (anchored funnel) | Hive (hanging comb) |
| supply | Fungus Garden (flat mushroom farm) | Cocoon Larder (hanging cocoons) | Honeycomb House (open cells) |
| economy | Feeder (nectar trough mound) | Feeder (prey sheet web) | Nectar Feeder (wax cup) |
| mutation | Forge (plated vent), Venom/Ember Nest (spout / kiln), Caste Chamber (colonnade dome), Tunnel Network (Yellow, arch hub), Beetle Pen (horn corral), Mutation Tower (ringed brood tower), Siege Workshop (sling horseshoe) | Silk Loom (harp frame), Ambush Burrow (trapdoor pit), Venom Den (sac den), Brood Throne (rock throne), Mutation Tower (cocoon tripod), Siege Loom (A-frame sling) | Wax Forge (wax kiln), Stinger Barracks (paper nest), Royal Jelly Lab (jelly vats) |
| upgrade | Evolution Spire (earthen ringed spire) | Evolution Spire (silk-wrapped needle) | Upgrade Spire (twisted comb) |
| defense | Spitter Mound (crenellated spout tower), Skyguard Tower (thin thorn spire) | Web Trap (flat ground web), Web Spire (anti-air spike) | Watch Tower (comb pillar) |
| utility | Royal Altar (wax terrace), Tunnel Entrance (dirt hole), Tunnel Mouth (Yellow, wax shaft), Healing Den (mossy sunken burrow) | Shrine (standing stones), Silk Tunnel (silk dome hole), Healing Cocoon (single hanging cocoon) | Royal Cell (upright royal cell) |

Each mutation building turns a different unit into a different role (frontline, ranged, elite, raider,
capital), so even within the `mutation` role no two buildings share a purpose.

## Main base tiers (T1, T2)

Every race has one in-place base upgrade (workers build the next level over the base; it cannot train meanwhile;
cancel refunds and reverts): +10 supply, more HP and armor, bigger sight, a defensive spit, and it unlocks tier 2.
Buildings with `requires_base_tier` 2 (every tier 2+ building and the mutation tower) and mutations into tier 2+
units wait for it; the second hero and Ascension too. Termites: Mound Cathedral is T1, Cathedral Nave is T2, Crown
Cathedral is a T2+ level (more supply and HP, nothing more to unlock). T2 costs 150 food / 200 minerals and 60 s for
every race. The top bar shows T1 / T2 beside the supply.

| race | T1 base | T2 base | needs T2 |
|---|---|---|---|
| ants | Queen's Mound | Queen's Great Mound | Acid Flak Mound, Beetle Pen, Brood Spire, Caste Chamber, Nurse Gallery, Resin Spire, Sapper Pit, Tunnel Mouth, Tunnel Network |
| spiders | Web Citadel | High Web Citadel | Brood Throne, Healing Cocoon, Siege Loom, Silk Crucible, Silk Obelisk, Silk Zipline, Venom Den |
| termites | Mound Cathedral | Cathedral Nave | Acid Cannon Mound, Cocoon Chamber, Metamorph Kiln, Royal Cell, Saliva Spire, Ventilation Shaft |
| centipedes | Hollow | Deep Hollow | Lantern Shaft, Leviathan Deep, Molt Tower, Mortar Warren, Slime Grotto, Symbiont Bath |
| wasps | Paper Nest | Paper Palace | Hornet Loft, Hornet Throne, Metamorph Comb, Mud Kiln, Nectar Hall, Paper Spire |
| parasites | Host Mound | Swollen Host Mound | Bile Cyst, Engorgement Sac, Gland Spire, Leech Bog, Molting Cyst, Transfusion Sac |
