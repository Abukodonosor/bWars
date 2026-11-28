# Building identity per race

Every race used to share one slot template (base, house, feeder, mutation tower, upgrade
tower, healer, siege, two defenses, six soldier buildings) with look-alike names, costs and
crews. Each race now has its own building rule, its own composition and its own names.
Engine hooks: `placement` and `upgrades_to` in `schema/building.schema.json`, enforced by
`sim/placement_rules.gd`. Per-race lists: [buildings/](buildings/) and [BUILDINGS.md](BUILDINGS.md).

| Race | Identity rule | Engine hook | Feel |
|---|---|---|---|
| Ants | **Tunnel network.** Tunnel Entrances and Satellite Hills link underground; units travel between them. Expansions are hills. | `tunnel` on Tunnel Entrance and Satellite Hill | cheap, 1 worker to start, up to 6-8 speed it up a lot |
| Spiders | **Web network.** Every building must sit within 6 of a web node (the Web Citadel or a Web Hub). Hubs extend the web. | `placement.near: [web_node], radius 6` | fragile (low HP), quick, 1-2 workers |
| Termites | **Mound cathedral.** The mound grows in place: Clay Chamber, Mound Cathedral, Cathedral Nave, Crown Cathedral; each level gives more supply. | `upgrades_to` chain, `supply` per level | big 4x4, slow, tough, heavy mineral (clay) cost |
| Centipedes | **Burrows.** Every building is a pit and needs diggable soil; Burrow Hatches link pits by tunnel. | `placement.dig: true`, `tunnel` on Burrow Hatch | cheap, numerous, 2x2 hatches, 1 worker |
| Wasps | **Paper comb.** Each cell must touch the Paper Nest or another comb cell (gap 1.5), so the base grows as one hex cluster. | `placement.near: [comb], radius 1.5` | light, fast, built by many workers at once |

## What each race replaces

| Race | Missing standard role | What it has instead |
|---|---|---|
| Ants | none | Satellite Hill (expansion + tunnel), 2 tunnel buildings, Sapper Pit siege |
| Spiders | Feeder | Web Larder (food from prey in the web) and Web Hub (build radius); Snare Line extra trap |
| Termites | House, healer crypt | Supply from mound levels; Ventilation Shaft heals garrisoned units; 3 static defenses |
| Centipedes | Siege building | Mortar Warren is a dug-in artillery defense; two healers (Symbiont Bath, Glowworm Spring) |
| Wasps | Trap building | Two flyer buildings (Raider Comb, Hornet Loft); Mud Kiln makes potters and daubers |

## Rules in the sim

- `placement.near` lists building ids or tags; `radius` is the edge-to-edge gap in world
  units to an own finished building that matches. Checked for the player's own builds
  (workers, bot, build ghost), never for map setup.
- `placement.dig` needs diggable ground under the centre (like tunnels).
- `upgrades_to` names the next level. Ordering a worker to build the next level on a
  finished own building of the level before (same footprint) regrows it in place: it keeps
  its HP, gives no supply, training or drop-off while growing, and a cancel reverts it.
