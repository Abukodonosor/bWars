# The combat bot

The AI opponent in `sim/ai/`. It plays a full 1v1: economy, tech, army, hero and micro. The goal comes
from docs/VISION.md: a bot that fights well under constant pressure, so a human has a real fight to
practise against.

## Rules it keeps

- **Commands only.** The bot reads the World and issues `Command`s through `world.issue`, like a human
  or a network peer. It never writes sim state, so it can't bend a rule.
- **No rejected commands.** Every command is checked before it is sent: the unit can take orders, the
  target can be attacked, the cast is legal (`abilities.cast_error`), the placement is valid, there are
  free build slots. A money and supply ledger (`Bot._jobs`) holds the cost of builders and mutators who
  are still walking, because the sim only charges them on arrival. Money for `train` and `revive` is
  held for the tick it is spent. Tests count rejected events per player, and the target is zero.
- **Deterministic.** Integer math, id order, the bot's own seeded `Rng`. It never uses the World's RNG
  and never feeds wall-clock time into a decision. Same seed and same options give the same commands
  and the same `state_hash`.
- **Fair vision.** `Perception` only shows the bot what its units and buildings can see. When the match
  runs fog of war (`world.vision`, sim/vision.gd), the bot asks the sim (`is_visible`, and `can_see` so
  stealth and burrow apply). With the shroud off, or with the human's match-wide reveal on, it keeps its
  own vision grid from the sight radius the sim uses to acquire targets (or `world.vision_range(e)`).
  Only a difficulty with `reveal_map` (Brutal) sees everything. The map's start locations and resource
  nodes are public knowledge, like a WC3/SC2 minimap.
- **Engine-free.** The only Godot types it uses are core types (`Vector2i`, `Callable`, `Dictionary`).
  Loading `data/ai` uses `FileAccess`, like the sim's own data loader.
- **Degrades gracefully.** Every system it touches that is still on a branch is looked up by duck
  typing: `world.day_night`, `world.vision`, `world.vision_range`, and evolution mutations from fighters.
  When one is missing, that feature turns off. With no `data/ai` at all, built-in Medium/Balanced
  values are used.

## Architecture

```
bot.gd            entry: think() once per tick before world.step(); scheduler, command budget,
                  money/supply ledger, checked command helpers
ai_data.gd        loads data/ai (personalities, difficulties, plans) with fallbacks; unit roles
snapshot.gd       one pass over the world per tick: own workers/fighters/heroes/buildings,
                  visible hostiles bucketed on an 8-unit grid (hostiles_near)
perception.gd     vision grid (2-unit cells) and memory: enemy buildings, enemy units (45 s),
                  creep camps
metrics.gd        integer DPS vs armor, effective HP, Lanchester power (sqrt(eHP x DPS))
economy.gd        worker target, gathering split, build order, supply, tech requests, towers,
                  expansions, crews for cooperative building
placement.gd      ring search around a base, avoiding mining lanes, with walking gaps
terrain.gd        choke on the way to the enemy (narrowest walkable width) and high ground
production.gd     army composition by role, worker mutations, fighter evolutions, hero train/revive
army.gd           strategy states: rally / defend / attack / retreat / creep, plus the harass squad
micro.gd          focus fire, stutter step and kiting, wounded retreat, spreading, healers,
                  abilities (pure scoring functions are static and unit-tested)
hero_control.gd   skill order, cast priority with mana reserve, hero retreat and rejoin
scouting.gd       opening scout and re-scouts
bot_match.gd      headless match runner (tests, reports)
```

### Scheduling and cost

Each manager runs on its own interval from the difficulty (`think_ticks`, `army_ticks`,
`micro_ticks`). Managers and the two players are staggered so their work lands on different ticks.
`commands_per_tick` caps the commands a bot sends in one tick, which is its APM. Every per-tick loop is
bounded:

- the snapshot is one O(n) pass;
- hostile lookups only touch nearby buckets;
- placement checks at most 28 spots per call;
- focus fire is units x the top 10 targets;
- area-spell clustering looks at no more than 16 centres.

Nothing compares every unit with every other unit. `bot_match.gd` records think time per player, and
`run_bot_matches.gd` reports the average milliseconds per bot per tick. The aim is about 1 ms. The
budget is in units of work, never wall time, so a slow machine can't change what the bot decides.

### Economy

- **Workers.** The target is `workers_per_base x bases`, capped at `max_workers` and scaled by
  `economy_percent`, plus a few spare workers because every fighter starts as a worker. Town halls
  keep two workers queued (one on Easy).
- **Gathering.** Idle workers go to the nearest node of the resource the bank lacks, at about 45%
  food. That leans to 30% or 62% when one resource piles up. Workers never stack past a node's
  harvest slots, and one worker per think is moved to rebalance.
- **Build order.** The steps in the plan run in order (see below). A step that can't be afforded yet
  saves money for itself (`soft_reserve`), so production doesn't spend it.
- **Extra building.** On top of the build order the economy builds:
  - supply before it blocks (margin = `supply_margin` + producers);
  - the tech the army plan needs, following requirement chains;
  - towers: `towers` per base, plus one more for every three raids;
  - expansions at `expand_supply` or when the main base runs dry, after the army clears any camp
    guarding the site;
  - extra mutation buildings when money floats.
- **Crews.** Each building gets `crew` workers, clamped to the building's limits. Sites that fall short
  of `workers_required` (a builder died) get workers sent to them.

### Production and evolution

Units are chosen by role. The roles come from tags (`AiData.role_of`), so new units fit the plan
without code:

| role | from tags |
|---|---|
| healer | `healer` |
| siege | `siege` or `artillery` |
| trap | `trapper` |
| kamikaze | `kamikaze` |
| support | `support` with no attack |
| anti_air | ranged `anti_air` |
| ranged / melee | attack kind |

- **Which role next.** Production picks the role furthest below its share in the plan's `army`. Within
  that role it takes the plan's `prefer` list first, then any unit of that role the species can make.
- **Missing buildings.** If no building can make the role, production asks the economy for one.
- **Workers kept back.** Workers are only mutated while there are more than `min_gatherers`.
- **Evolutions.** A fighter that can mutate further (soldier -> major, and the evolution-tree steps once
  that branch lands) is evolved up to the plan's `evolve` percent. The default is 30% when the plan
  lists none. It only happens at home and out of combat.
- **The hero** is trained as soon as the altar stands, and revived as soon as possible. A revive is
  saved for before anything else.

### Army

The army runs as a small state machine:

| state | what the army does |
|---|---|
| rally | Waits at the rally point: just behind the narrowest walkable spot on the way to the enemy (a bridge on Twin Hollows), on the highest ground nearby. |
| defend | Goes for any hostile unit within 14 units of an own building, after `reaction_ticks`. That covers enemy armies, neutral raids and roaming creeps. When the threat outweighs the army near the town hall by 20% or more, up to six nearby workers join the fight (not on Easy). Every third raid adds a tower. |
| attack | Starts when the conditions below hold. The target is the nearest known enemy building, then the enemy start, then each expansion site in turn. |
| retreat | Back to the rally point when the fight is lost: own power near the army is below `retreat_ratio` of the hostiles there, or the wave has shrunk below 35% while fighting. Easy never retreats. |
| creep | Clears a camp that an expansion needs, or a weak camp near home for hero XP (Balanced, Macro, Harasser), when army power is at least 1.6x the camp's. |

An attack starts when one of these holds:

- army supply is at least `min_attack_supply` **and** army power is at least the required ratio times
  the enemy army it has seen;
- supply is maxed.

The required ratio:

- starts at `attack_ratio`;
- drops 10% per minute after `patience_seconds`, down to 55%, so turtles still end games;
- is multiplied by 0.8 in the army's own time of day and by 1.25 in the wrong one, for nocturnal or
  diurnal armies (day/night branch).

Until the bot has seen the enemy army, it assumes 2 power per game second.

A **harass squad** (Harasser personality) takes the four fastest melee units, hunts the workers it
has seen (or the enemy mining area) and comes home after losing half its HP or meeting real
resistance.

Move orders only go to units that are not already fighting or already heading to the same place, so
the army never cancels its own attacks.

### Micro

Micro runs every `micro_ticks` for units with a hostile in sight.

- **Never cancel a windup.** Any new order cancels the windup and refunds the attack
  (docs/COMBAT.md). So every retarget, kite and spread waits until the shot is out. That is the stutter
  step.
- **Focus fire.** `target_score` is the target's DPS times a role weight, divided by its time to kill
  with the group's damage, with a penalty for distance. Role weights:
  - healer x2.6, hero x2.2, siege x2.0, kamikaze x1.7, trap and support x1.5, ranged x1.4, towers x1.6;
  - workers x0.45, or x4 for a harass squad.

  Enemies standing on the bot's healers, siege or hero get x1.5, so the army peels for them.
  `assign_focus` hands targets out so each one gets enough damage to die in about two seconds and no
  more; the remaining units go to the next target. A unit only switches target when the new one scores
  30% better.
- **Kiting.** A ranged unit steps 2 units away (rotating around cliffs and water) when:
  - its next shot is further off than a micro pass, and a faster-or-equal melee chaser is within its
    reach + 1.5; or
  - an enemy is inside its `min_range` (catapults).
- **Retreat.** A unit below `retreat_hp_percent` that is under threat runs to the nearest healer within
  25 units, or to the rally point. It rejoins at 70% HP, or after 8 s out of danger.
- **Spreading.** Ranged units step apart between shots when enemy splash or ballistic attacks are near
  and at least two allies crowd them.
- **Healers** run from melee, heal the most urgent ally in range (`healer_pick`: lowest HP share, heroes
  25% more urgent, nobody above 92%) and stay behind the most wounded ally. Autocast heals stay on.
- **Abilities** are classified from their data (`Micro.classify`):
  - `disable_unit` (stun or root) and `nuke_unit` go on the highest-scoring target in reach that is not
    already disabled;
  - `aoe_point` goes on the best clump of 3 or more (2 for heroes);
  - `summon_point` goes toward the nearest enemy;
  - `self_aoe` and `self_buff` are cast when 3 or more enemies are close.
- **Hero.**
  - Learns skills in the plan's `hero_skills` order, then the ultimate first, then the hero's own
    order, and takes `hero_choices` at choice unlocks.
  - Casts in priority order: disable > area > summon > self > nuke > heal. The ultimate waits for 6 or
    more enemies.
  - Keeps mana for its disable while an enemy hero is in sight.
  - Retreats at 35% HP and rejoins at 75%.
  - When it dies, Production revives it.

## Difficulties (`data/ai/difficulties/difficulties.json`)

| | Practice | Passive | Easy | Medium | Hard | Brutal |
|---|---|---|---|---|---|---|
| plays / attacks | no / no | yes / no | yes / yes | yes / yes | yes / yes | yes / yes |
| economy, production every (ticks) | - | 10 | 40 | 16 | 8 | 4 |
| army every (ticks) | - | 20 | 60 | 30 | 16 | 8 |
| micro every (ticks) | - | 10 | off | 10 | 4 | 2 |
| commands per tick | 0 | 8 | 3 | 6 | 12 | 24 |
| economy % | - | 100 | 65 | 90 | 100 | 105 |
| supply margin | - | 3 | 1 | 3 | 4 | 5 |
| reaction (ticks) | - | 20 | 100 | 40 | 10 | 2 |
| retreat below HP % | - | 25 | never | 25 | 30 | 30 |
| focus fire / kiting / spread | - | yes / no / no | no / no / no | yes / no / no | yes / yes / yes | yes / yes / yes |
| abilities, healers, hero micro | - | yes | no | yes | yes | yes |
| re-scouting | - | no | no | yes | yes | yes |
| sees the whole map | no | no | no | no | no | **yes** |

Game modes (feat/game-modes) say `ai.difficulty: "normal"`. The bot reads that as Medium
(`AiData.DIFFICULTY_ALIASES`). `ai.enabled: false` is the client's `--no-ai`, or the Practice dummy.

## Personalities (`data/ai/personalities/personalities.json`)

| | attack at ratio | first attack supply | workers per base / max | towers per base | expands at | other |
|---|---|---|---|---|---|---|
| Balanced | 1.25 | 16 | 14 / 34 | 1 | 40 | creeps |
| Rusher | 0.9 | 9 | 11 / 22 | 0 | 70 | early second production building, patience 3 min |
| Turtle | 1.7 | 34 | 14 / 32 | 3 | 50 | tower in the build order, patience 12 min |
| Macro | 1.45 | 30 | 16 / 44 | 1 | 24 | creeps, big late army |
| Harasser | 1.3 | 18 | 13 / 30 | 1 | 44 | harass squad on enemy workers |

## How to add or change build orders

A plan lives in `data/ai/plans/<faction>.json`. There is one file per faction, and species use their
faction's plan: Red Ants get Fire Spitters because `prefer` falls back to any unit of the role the
species can make.

```json
{
  "id": "ants", "faction": "ants", "description": "...",
  "hero_skills": ["queen_formic_spray", "queen_royal_jelly", "..."],
  "hero_choices": ["queen_pheromone_trail"],
  "personalities": {
    "balanced": {
      "build_order": [
        {"build": "ant_house", "supply": 8},
        {"build": "ant_chitin_forge", "supply": 10, "crew": 3},
        {"hero": true, "supply": 14},
        {"expand": true, "supply": 30}
      ],
      "army": {"melee": 45, "ranged": 35, "healer": 10, "siege": 10},
      "prefer": {"melee": ["ant_soldier"], "ranged": ["ant_spitter", "red_fire_spitter"]},
      "evolve": {"mut_ant_soldier_to_major": 40}
    },
    "rusher": {"build_order": ["..."], "army": {"melee": 60, "ranged": 30, "healer": 10}}
  }
}
```

- **Steps** have exactly one of `build`, `hero` or `expand`.
  - A step starts once `supply` is in use. It then blocks later steps until it is placed, saving money
    for itself if needed.
  - `count` is how many of that building to own. The default is how often the building has appeared in
    the list so far, so listing `ant_house` twice means two houses.
  - `crew` is how many workers build it together, clamped to the building's `workers_required` to
    `workers_max`.
  - Supply buildings, towers, tech for the army plan, expansions and extra production are also added
    on their own, so a build order only needs the opening and the tech path.
- **Personalities** other than `balanced` only list what they change. Missing fields come from the
  faction's `balanced` entry, and a missing personality uses `balanced` whole.
- **`army`** weights are per role (the role table above). **`prefer`** lists units per role, best first.
  **`evolve`** maps a fighter mutation id to the percent of eligible fighters to evolve.
- **New personality:** add an object to `data/ai/personalities/personalities.json`. Every field is
  required (schema `ai_personality.schema.json`). Then optionally add an entry under `personalities` in
  each plan. **New difficulty:** the same in `data/ai/difficulties/`.
- `python3 tools/validate.py` checks bot data against `schema/ai_*.schema.json` and also checks:
  - buildings and units belong to the plan's faction;
  - hero skills belong to the faction's hero;
  - evolutions start from fighters, not workers;
  - crews fit the building's slots;
  - personality ids exist and every plan has `balanced`;
  - map reveal is only on the hardest difficulty.

  Bot data only loads from `data/ai/personalities`, `data/ai/difficulties` and `data/ai/plans`. The
  sim's data loader skips `data/ai`.

## Wiring

- **Client.** The start menu lists the difficulties and personalities from `data/ai` and passes
  `--difficulty=` and `--personality=` to the match. `game.gd` builds the bot through
  `Playtest.make_bot`.
- **Editor.** "Play from here" (`editor/playtest/playtest.gd`) uses the same helper with the same flags,
  and `--spectate` puts a bot on both sides.
- **Code.**

  ```
  var bot = Bot.new(world, player, {
      "difficulty": "hard", "personality": "turtle",
      "faction": "ants", "species": "red_ants", "seed": 1,
      "enemy_start": pos, "height_at": callable,
  })
  ```

  Call `bot.think()` once per tick, before `world.step()`. `bot.stats` holds the commands sent and the
  rejections (zero expected), and `bot.last_action` is a short note for a HUD.

## Tests

- `sim/tests/test_bot_micro.gd` covers:
  - target scoring and sharing (no overkill);
  - kiting offsets and when to kite;
  - the retreat rule and healer choice;
  - area-spell clustering and ability classes;
  - when to attack, roles, power;
  - bot data loading and fallbacks.
- `sim/tests/test_bot_match.gd` runs on Twin Hollows inside `run_tests.gd`:
  - the Practice dummy sends nothing;
  - a 150-second Hard vs Hard opening sends no rejected commands, builds and trains;
  - two identical matches end with the same hash.
- `sim/tests/run_bot_matches.gd` is the heavy one, run on its own:
  `godot --headless --path client -s res://sim/tests/run_bot_matches.gd -- games=10`. It checks:
  - full games end with a winner inside a 30-minute cap;
  - no rejected commands;
  - the determinism hash;
  - a bot beats Passive for both factions;
  - Hard beats Easy at least 80% of the time;
  - Hard mirrors are balanced (each side wins 25-75%).

  It prints the win-rate tables and the hash in Markdown, plus the bot's think time.

**Status:** the test and match runs have not been executed yet. A machine-load order stopped all test
runs while this was written. The win-rate tables, the determinism hash and the timing still need to
be produced by running the commands above.

## Not done yet / next

- Tunnels, burrow ambushes and toggles (shield wall) are not used by the bot.
- Spreading is per unit between shots; a spread formation for the approach would be better against
  catapults.
- High ground is used for the rally point only, not for fight positioning.
- Day/night changes when to attack, not how to fight (sight ranges come with fog).
