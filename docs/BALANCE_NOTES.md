# Balance Notes (data v0)

First-pass numbers for Ants (base, Red, Yellow) and Spiders. These are starting points to playtest
against, not tuned values. The goal of v0 is that the core loop works end to end and that the two
factions feel different, not that they are balanced.

## Units and conventions
- **Distances and speed** are in sim world units (a unit is about 0.5 radius, a building about 2.0), and speed is
  in world units per second. This is WC3 scale divided by 100: speed 2.7 is "normal", melee range is
  0.9-1.5, ranged is 3.5-5.0, and ability radius is 2-9. The sim loader converts to fixed-point so the
  sim stays deterministic.
- **Times** (`build_time`, mutation `time`, `cooldown`, `duration`) are in seconds; the sim converts to ticks.
- **Armor** is assumed to work like WC3: each point reduces damage by about 6%, with diminishing returns.
  The table below uses `eHP = hp * (1 + 0.06 * armor)`.
- **Cost** is always `{food, minerals}`. A mutation's cost is paid *on top of* the source unit, so a
  Soldier really costs a Worker (50f) plus the mutation (40f/50m) = 90f/50m.
- **Food vs minerals**: workers cost food only, buildings cost mostly minerals, and fighters cost both.
  Saturating minerals builds tech; saturating food makes more bodies. Both matter, so expanding is worth it.

## Supply
`unit.supply` is the supply a unit uses, and `building.supply` is the cap a building provides. Every unit
sets it explicitly so the editor shows it.

| | Ants | Spiders |
|---|---|---|
| worker | 1 | 1 |
| T1 fighters | Soldier 1, Spitter 1, Fire Spitter 1 | Weaver 2, Trapdoor 2 |
| T2 | Major 2, Runner 1 | Widow 3 |
| capital | Rhino Beetle 6 | Giant Tarantula 7 |
| summons (Broodling, Hatchling) | 0 | 0 |
| town hall | Hive +10 | Nest +10 |
| supply building | Fungus Garden +8 (100m, 25 s) | Cocoon Larder +10 (130m, 30 s) |

- **Ants have cheap, small supply** (12.5 minerals per supply). Every ant fighter is 1 supply except the
  Major and the Beetle, so ants fill a supply cap with bodies.
- **Spiders spend 2-3 supply per fighter.** At the same supply, a spider army is smaller but each unit is
  tougher, which fits "fewer, tougher". The Larder costs about the same per supply (13 minerals).
- **Higher tiers pack more power into each supply.** This is the same trade-off as the mutation economy:
  with a supply cap, a Major (2) beats two Soldiers (2) on value per supply even though it costs more.
- **Summons use 0 supply**, as in WC3, so the Queen and Matriarch summons never block production.
- **Heroes use 4 supply**, slightly less than WC3's 5 food, because our caps are smaller (Hive 10).
- **Upkeep**: there is no upkeep yet. With a supply cap, WC3-style upkeep tiers (income penalty above
  X supply) can be added later as a sim rule without data changes.

## Feeder and Evolution Tower (requested by Agent C for the HUD)
- **Feeder** (`ant_feeder`, `spider_feeder`): tier 1, 120 minerals, 30 s, requires the town hall. It is a
  second `dropoff` (put it next to far resource nodes), and it gives passive `income` every 60 s:
  ants +30 food, spiders +25 food.
  - A worker on a nearby node brings in roughly 40-45 resources a minute (5 per trip, 2 s gather plus
    the walk at speed 2.7). So a Feeder is worth about 2/3 of a worker, pays for itself in about 4 minutes,
    and uses no supply.
  - It softens the mutation economy without replacing it: income lost by mutating a worker into a fighter
    can be partly bought back with minerals, but not fully. Keep Feeder income well below one worker's
    income, or worker trades stop mattering.
  - Ants get more income because they are the economy faction.
- **Evolution Tower** (`ant_evolution_tower`, `spider_evolution_tower`): tier 2, 50 food and 150 minerals,
  45 s. It requires the first tech building (Chitin Forge or Silk Loom) and is tagged `upgrade`. It is a
  placeholder: it has no `produces` or `mutates` yet, because there is no upgrade data type. It will hold
  the research that unlocks further mutation tiers.

## Tunnels, burrow and air (requested by Agent C)
- **Tunnels are Yellow Ants only**, because speed is Yellow's identity and tunnels are part of the "living
  map" pillar. The Tunnel Network (the tech building) is also an entrance. The Tunnel Mouth
  (`yellow_tunnel_mouth`) is a cheap extra entrance: 75 minerals, 20 s, tier 2, requires the Network.
  Both use `tunnel {travel_time: 2, capacity: 6}`.
  - Capacity is units in transit per network link at once. Extra units queue at the entrance in order
    (FIFO), and the HUD shows "n/6 in transit". Any friendly ground unit can use a tunnel; air units never can.
  - Capacity is 6 instead of unlimited on purpose. A 2-second trip anywhere on the map with no limit
    would let a whole army jump into a base with no counterplay. With 6 at a time, Runners can raid and
    an army can be moved, but it trickles out and can be caught at the exit. Raise it if it feels bad.
- **`digger`** is on `ant_worker` (inherited by all ant species). It means the unit can dig (build) tunnel
  entrances, i.e. buildings with a `tunnel` object. Only Yellow Ants have such buildings today, so the tag
  does nothing for base and Red Ants until they get tunnels.
- **`burrow`** is on `spider_trapdoor`. There is one way to burrow: the tag is the capability (the sim's
  hidden state: underground, can't attack or be attacked), and the `spider_burrow` ability is the toggle
  command that enters and leaves that state (agreed with Agent C). The sim allows it, and the HUD shows
  its button, only on units with the tag. Its extra effect is the ambush bonus: double damage on the first
  attack after unburrowing. The sim reads that from the ability's effects once combat lands (M3).
- **Air**: there are no flying units in v0, so nothing has `movement: "air"` yet. The ranged units
  (Spitter, Fire Spitter, Weaver, Widow) and the Matriarch already have `attack.targets: ["ground","air"]`,
  so both factions have anti-air ready for Bees. Melee units stay ground only.

- **Neutral map tunnels** (`neutral_burrow_entrance`, added for Agent E's skirmish map): faction `neutral`,
  placed by the map in linked pairs, so players can't build it. `travel_time: 3`, `capacity: 0` (unlimited).
  Unlimited is fine here, unlike Yellow's tunnels: both exits are fixed, visible on the map and the same
  for both players, so an army coming through can be scouted and camped. Yellow's tunnels can be dug
  anywhere, which is why they are capped at 6. It is tagged `invulnerable` so map tunnels can't be
  destroyed. hp 800 / armor 5 only apply if the sim doesn't support that tag.

## Layout and ids
- One entity per file, and the filename equals the `id`. All ids are global and lowercase snake_case.
  The file's type comes from its nearest folder (`units/`, `buildings/`, `mutations/`, `heroes/`,
  `abilities/`, `factions/`, `species/`), following Agent A's validator (`tools/validate.py`).
- Base faction content starts with the faction (`ant_`, `spider_`). Species content starts with the
  species (`red_`, `yellow_`). Heroes start with `hero_`, mutations with `mut_`, and hero abilities with
  the hero name (`queen_`, `matriarch_`).
- `data/factions/<faction>.json` has only the name, resources, worker, heroes and start state. The roster
  comes from each entity's `faction` field, and the capital is the unit tagged `capital`.
- `data/factions/species/<species>.json` is an overlay with `faction`, `color`, `add`, `remove` and
  `override`. Apply `remove`, then `add`, then `override`. A building whose `mutates[]` points at a removed
  mutation drops that entry. Overrides deep-merge objects and replace arrays and scalars, so
  `attack: {dmg: 15}` alone is a valid patch.
- Species-only content (e.g. `red_fire_spitter`, `yellow_tunnel_network`) is defined in the normal folders
  with the base `faction`. Being listed in a species' `add` is what makes it species-only (rule agreed with
  Agent A). There is no per-entity marker.
- Hero ultimates have `"ultimate": true` on the ability, and the ultimate is always the 4th entry in
  `abilities` (unlocks at hero level 6). Ability scaling uses flat effect parameters: `<param>_per_level`
  is added for each level above 1 (e.g. `amount: 90, amount_per_level: 55`).

## Fields beyond the architecture sketch (agreed with Agent A, in schema/)
- `attack.targets` (`ground`/`air`; omitted means ground only): Bees are air, and Web Snare grounds flyers.
- `unit.gather {resources?, amount, time}` on workers. Our 5 per 2.0 s is deliberate; the sim's 1.0 s is
  only a fallback for when `gather` is missing.
- ability `max_level`, `target` (`unit`|`point`|`self`), `target_filter`, `trigger` (`on_attack`), `toggle`.
- `building.produces` may list hero ids (altars train heroes).
- faction `start {resources, buildings[], units[{id,count}]}`. Town halls carry `tags: ["dropoff"]`,
  which the sim reads.
- Builders: any unit tagged `builder` can build any building in its resolved faction, so overlays don't
  need to patch a build list.

`python3 tools/validate.py --data data` (Agent A's branch) passes on this data.

## Core loop (checked)
A scratch checker resolved every variant (ants, red_ants, yellow_ants, spiders) and confirmed that:
all references resolve; the worker gathers food and minerals; a `dropoff` exists at the start; every
fighter, the hero and the single `capital` can be reached from the start state through `requires` and
mutation chains; and no overlay leaves a dangling reference.

Ant tech: Hive -> Chitin Forge (Worker -> Soldier), Venom Nest (Worker -> Spitter), Royal Altar (Queen)
-> T2 Caste Chamber (Soldier -> Major) -> T3 Beetle Pen (Worker -> Rhino Beetle).
Spider tech: Nest -> Silk Loom (-> Weaver), Ambush Burrow (-> Trapdoor), Shrine (Matriarch)
-> T2 Venom Den (-> Widow) -> T3 Brood Throne (-> Giant Tarantula).

## Snapshot
`power/cost²` = DPS × eHP / total_cost². It is a crude Lanchester-style efficiency score that ignores
range, abilities and splash.

| variant | unit | T | food | min | time | DPS | eHP | power/cost² ×100 |
|---|---|---|---|---|---|---|---|---|
| ants | ant_worker | 1 | 50 | 0 | 12 | 3.3 | 120 | 16.0 |
| ants | ant_soldier | 1 | 90 | 50 | 28 | 10.8 | 403 | 22.29 |
| ants | ant_spitter | 1 | 90 | 70 | 30 | 9.4 | 240 | 8.79 |
| ants | ant_major | 2 | 150 | 170 | 53 | 18.7 | 967 | 17.63 |
| ants | ant_rhino_beetle | 3 | 250 | 350 | 72 | 28.0 | 2992 | 23.27 |
| red_ants | ant_soldier | 1 | 90 | 50 | 28 | 12.5 | 403 | 25.71 |
| red_ants | red_fire_spitter | 1 | 95 | 70 | 30 | 8.6 (+6 burn) | 240 | 7.56 |
| yellow_ants | ant_worker | 1 | 50 | 0 | 12 | 3.3 | 105 | 14.0 |
| yellow_ants | yellow_runner | 2 | 100 | 60 | 27 | 12.0 | 318 | 14.91 |
| spiders | spider_spiderling | 1 | 60 | 0 | 14 | 4.3 | 150 | 17.86 |
| spiders | spider_weaver | 1 | 110 | 70 | 34 | 8.2 | 318 | 8.08 |
| spiders | spider_trapdoor | 1 | 120 | 80 | 36 | 13.8 | 538 | 18.48 |
| spiders | spider_widow | 2 | 140 | 140 | 42 | 17.8 (+8 dot) | 551 | 12.5 |
| spiders | spider_giant_tarantula | 3 | 280 | 380 | 79 | 33.3 | 3380 | 25.86 |

Heroes: Queen Ant has 650 hp and 14.1 DPS at L1 and 1280 hp and 30 DPS at L10. Matriarch Spider has
575 hp and 14.4 DPS at L1 and 1115 hp and 29.4 DPS at L10.

## Reasoning
- **Ranged units score low on purpose.** A ranged unit standing behind melee effectively adds 50-100%
  to its value, and the score doesn't count that. Spitter and Weaver at 8-9 are about where they should be
  next to a Soldier at 22. The Weaver's Web Shot slow is its real value.
- **Higher tiers buy power density, not efficiency.** The Major is less cost-efficient than the Soldier
  (17.6 vs 22.3), but it packs more power into one body and one worker. That matters because every
  fighter used to be a worker, so a worker spent is income lost. This is the main mutation-economy
  trade-off. The Major mutates from a Soldier instead of a Worker, so upgrading doesn't cost a second worker.
- **Capitals are the most efficient units in the table, but they are gated.** They need the whole T3
  chain plus about 600-660 resources and more than 70 s of production. One Rhino Beetle or Tarantula
  should beat about 4 T1 units of the same cost, and it is countered by kiting (speed 2.2-2.3).
- **Ants vs Spiders.** Ant workers are cheaper and faster (50f/12s vs 60f/14s), so ants expand and replace
  losses quicker. Spider units are fewer and tougher (Trapdoor 538 eHP vs Soldier 403 eHP) and get
  ambush bonuses: Burrow doubles the first strike, Great Web reveals the area and hides allies, and
  Egg Sac hatches after a delay. Spider costs are about 15-25% higher per fighter to pay for that.
- **Red Ants** lose the Venom Nest/Spitter and get the Ember Nest/Fire Spitter: shorter range (3.5 vs 4.5)
  with a 6 DPS burn that doesn't stack. They are better at forcing fights and worse at sieging from range.
  Soldiers get +2 damage. Overall they hit harder in the early game with a weaker late-game poke.
- **Yellow Ants** have workers that carry 6 instead of 5, which is about +20% income per trip. Workers also
  move faster (3.0) but are more fragile (105 hp). Yellow loses the Major caste. Its T2 is the Tunnel
  Network with the Runner raider (3.8 speed), and the Beetle Pen requires the Tunnel Network instead.
  The +20% income is the biggest balance risk in v0. If it is too strong, reduce `carry` back to 5 and
  give a shorter `gather_time` (2.0 -> 1.8) instead.
- **Heroes** cost 150f/300m. That is roughly 3-4 T1 fighters, the same ratio as WC3. Each hero has
  3 abilities with 3 levels each and an ultimate at level 6. Queen: summon, nuke plus armor shred,
  heal, and an army-wide frenzy ult. Her aura gives +1/2/3 armor. Matriarch: root that also grounds flyers
  (a counter to Bees), poison plus slow, delayed summon, and a zone ult. Her aura gives +10/15/20% damage.

## Open questions
- Hard supply maximum (WC3 100, SC2 200) is a sim/match setting, not data. 100 is my suggestion.
- A third resource per faction (Silk for spiders, Nectar for bees) is out of v0 scope.
- `ant_broodling` and `spider_hatchling` are summon-only, are tagged `summoned`, and have zero cost.
  Neutral creeps will reuse the unit data later.
- There are no damage/armor types yet (pierce vs normal, etc.). The `armored` and `siege` tags are there so they can be added later.
