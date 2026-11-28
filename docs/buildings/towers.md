# Key towers, mutation tiers and soldier inputs

Every race has an **upgrade tower** (research in levels) and a **mutation tower** (mutations unlocked by the
tower's tier). Soldier buildings each make one fighter class, with its own input rule. Numbers:
[catalog.md](catalog.md). Research and tower tiers are data (`data/upgrades`); sim support is pending.

## Upgrade towers

| race | tower | research lines (3 levels each) | level gates |
|---|---|---|---|
| ants | `ant_upgrade_spire` | carapace (armor), mandibles (melee damage), acid glands (ranged damage), swift legs (speed), royal glands (ability mana) | L2 needs the Mutation Tower, L3 the Beetle Pen |
| spiders | `spider_upgrade_spire` | chitin (armor), fangs (melee damage), venom sacs (ranged damage), silk legs (speed), ritual silk (ability mana) | L2 needs the Mutation Tower, L3 the Brood Throne |

## Mutation towers

The tier is research at the tower itself (`ant_mutation_tower_tiers`, `spider_mutation_tower_tiers`);
mutations name the tier in `requires_research`.

| tier | reach it by | ants (`ant_mutation_tower`) | spiders (`spider_mutation_tower`) |
|---|---|---|---|
| 1 | building it (needs Chitin Forge / Silk Loom) | Worker -> Thorn Archer, Worker -> Resin Layer | Spiderling -> Cocoon Tender |
| 2 | research (needs Evolution Spire) | Thorn Archer -> Thorn Marksman | Weaver -> Snare Weaver |
| 3 | research (needs Beetle Pen / Brood Throne) | Thorn Archer -> Thorn Volleyer | Needle Spinner -> Needle Storm, Widow -> Spitting Sniper |

## Tech requirements

- **Ants:** Hive -> Chitin Forge -> {Mutation Tower, Evolution Spire} -> Caste Chamber (Yellow: Tunnel
  Network) -> Beetle Pen. Siege Workshop and Skyguard Tower need the Evolution Spire; the Healing Den needs
  the Fungus Garden.
- **Spiders:** Nest -> Silk Loom -> {Mutation Tower, Evolution Spire} -> Venom Den -> Brood Throne. The
  Siege Loom needs the Evolution Spire; the Healing Cocoon needs the Cocoon Larder.

## Soldier buildings: input rules

Format is Agent S's `inputs` (docs/evolution/FUSION.md, feat/evolution-tree). Until it is on master the
mutation files keep `from_unit`. **W** = worker only, **F** = warrior only (veteran), **W+F** = fusion.

| race | building | class | outputs and inputs |
|---|---|---|---|
| ants | Chitin Forge | melee tank | Soldier, Burster (W); Soldier -> Bullet Ant (F) |
| ants | Venom Nest / Red: Ember Nest | ranged | Spitter / Fire Spitter (W) |
| ants | Caste Chamber / Yellow: Tunnel Network | skirmisher | Soldier -> Major (F); Runner (W, Yellow); Jelly Carrier (W + Nurse) |
| ants | Siege Workshop | siege | Catapult Beetle (W + Soldier) |
| ants | Royal Altar | flyer / special | heroes; Alate (W); Herald (W + Alate) |
| ants | Beetle Pen | capital | Rhino Beetle (W + Major); Bombardier Beetle (W + Spitter) |
| spiders | Silk Loom | trap layer | Weaver, Needle Spinner (W) |
| spiders | Ambush Burrow | skirmisher | Trapdoor, Wolf Spider (W) |
| spiders | Venom Den | ranged | Widow, Balloon Bomber (W) |
| spiders | Matriarch Shrine | flyer / special | heroes; Orb Weaver (W) |
| spiders | Siege Loom | siege | Silk Slinger (W + Weaver) |
| spiders | Brood Throne | capital | Giant Tarantula (W + Trapdoor) |
