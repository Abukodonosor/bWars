# Roadmap

**Stage 1 (now):** a simple, stable classic RTS with 3 to 6 playable races: ants (red, yellow),
spiders, termites, centipedes, wasps and parasites, their heroes, the normal bot. Bees and beetles
stay parked. Reference feel: tag `classic-stable` (5ea9133). Master takes only fixes and what the
simple game needs. Systems already on master that are parked stay OFF by default (`sim/rules.gd`).
Fog of war is ON in every normal game (Standard, not a match option); day/night, raids and loot are
OFF by default.

## Parked, in the order we add them back

| # | Feature | Where | State |
|---|---|---|---|
| 1 | More buildings | feat/more-buildings | branch, not merged |
| 2 | Unit roster updates | feat/unit-roster (later commits) | roster on master; newer commits parked |
| 3 | Evolution tree XP gating, elements, super forms | on master | `evo_xp_gating` off |
| 4 | Extra heroes (21) | on master (feat/heroes-extra) | data present |
| 5 | Day and night | on master | `day_night` off |
| 7 | Loot pickups | on master | `loot` off |
| 8 | Neutral raids and pressure | on master | `pressure` off |
| 9 | Bees (air) | on master (feat/air-bees) | hidden via client/scripts/parked_factions.gd |
| 10 | Beetles | feat/beetle-faction | branch, not merged |
| 11 | Centipedes | on master (own data, not the old branch) | playable |
| 12 | Game modes and mods | on master | PLAY = Classic; Custom Games opt-in |
| 13 | Damage effects | feat/damage-effects | branch, not merged |

## Parked building ideas (from feat/more-buildings, cut to keep 14-18 per race)

Ants: Nursery (faster workers, healing aura), Watch Tower (detector), Thorn Wall and Thorn Gate (walls,
owner-only gate), Granary (drop-off bonus), Fungus Farm (pure food income), Pheromone Spire (haste aura),
Scout Post (long sight), Armory / Chitin Lab (research moved to the Evolution Spire), Trap Workshop, Alate
Nest. Spiders: Brood Nursery, Venom Tower, Web Trap Workshop. Most need sim support first (auras, walls,
gates, drop-off bonus, train speed). Their data is in git history: feat/more-buildings before 848291a.
