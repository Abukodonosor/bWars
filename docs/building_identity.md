# Building identity per race

Every race used to share one slot template (base, house, feeder, mutation tower, upgrade
tower, healer, siege, two defenses, six soldier buildings) with look-alike names, costs and
crews. Each race now has its own building rule, its own composition and its own names.
Engine hooks: `placement` and `upgrades_to` in `schema/building.schema.json`, enforced by
`sim/placement_rules.gd`. Per-race lists: [buildings/](buildings/) and [BUILDINGS.md](BUILDINGS.md).

| Race | Identity rule | Engine hook | Feel |
|---|---|---|---|
| Ants | **Tunnel network.** Tunnel Entrances (tier 1) and Satellite Hills (expansion, drop-off, tunnel) link underground. | `tunnel` on Tunnel Entrance and Satellite Hill | cheap, 1 worker to start, up to 6-8 speed it up a lot |
| Spiders | **Web network.** Every building must sit within 7 of a web node (the Web Citadel or a Web Hub). Hubs extend the web. | `placement.near: [web_node], radius 7` | fragile (low HP), quick, 1-3 workers |
| Termites | **Mound cathedral.** The mound grows in place: Clay Chamber, Mound Cathedral, Cathedral Nave, Crown Cathedral; each level gives more supply. | `upgrades_to` chain, `supply` per level | big 5x5 mound, slow, tough, 2-3 workers |
| Centipedes | **Burrows.** Every building is a pit and needs diggable soil; Burrow Hatches link pits by tunnel. | `placement.dig: true`, `tunnel` on Burrow Hatch | cheap, numerous, small pits, 1 worker |
| Wasps | **Paper comb.** Each cell must touch the Paper Nest or another comb cell (gap 3), so the base grows as one hex cluster. | `placement.near: [comb], radius 3` | light, fast, built by many workers at once |

## What each race replaces

| Race | Missing standard role | What it has instead |
|---|---|---|
| Ants | none | Satellite Hill (expansion + tunnel), 2 tunnel buildings, Sapper Pit siege |
| Spiders | Feeder | Web Larder (food from prey in the web) and Web Hub (build radius); Snare Line extra trap |
| Termites | House, healer crypt | Supply from mound levels; Ventilation Shaft heals garrisoned units; 3 static defenses |
| Centipedes | Siege building | Mortar Warren is a dug-in artillery defense; two healers (Symbiont Bath, Glowworm Spring) |
| Wasps | Trap building | Two flyer buildings (Raider Comb, Hornet Loft); Mud Kiln makes potters and daubers |

## Balance: style, not power (docs/CONCEPT.md)

Every race has 6-7 production (mutation) buildings, a mutation tower and an upgrade tower, and its
full tech (every building once) costs about 3100 food+minerals. Each rule has a drawback and counterplay:

| Race | Drawback | Counterplay |
|---|---|---|
| Ants | HP about 15% lower on every building | raid and splash the sprawl; collapse tunnels by killing hills |
| Spiders | HP about 25% lower; no building off the web | kill Web Hubs to stop expansion; snipe the Web Larder income |
| Termites | builds about 40% slower; a growing mound gives no supply, training or drop-off | hit them while a level regrows; out-expand them |
| Centipedes | no building on rock or hard ground; small low-HP pits | fight on hard ground; raid the scattered pits |
| Wasps | 2 workers to start; every cell clustered, paper HP about 20% lower | splash and siege the cluster; towers can't stand out at chokes |

## Rules in the sim

- `placement.near` lists building ids or tags; `radius` is the edge-to-edge gap in world
  units to an own finished building that matches. Checked for the player's own builds
  (workers, bot, build ghost), never for map setup.
- `placement.dig` needs diggable ground under the centre (like tunnels).
- `upgrades_to` names the next level. Ordering a worker to build the next level on a
  finished own building of the level before (same footprint) regrows it in place: it keeps
  its HP, gives no supply, training or drop-off while growing, and a cancel reverts it.
  A tier 1 level (the Mound Cathedral) may also be built fresh; higher levels only regrow.
  The bot does not regrow mounds yet: it builds Clay Chambers for supply.

## For a new race

Pick one rule from this kit (or add one hook as small as these), give it a drawback with
counterplay, keep 6-7 production buildings and a full-tech cost near 3100, and give the race
its own `race_shapes_<race>.gd` and icon backdrop.
