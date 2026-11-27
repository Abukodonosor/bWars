# Bot data: difficulties, personalities, build orders

The tables and file formats behind the combat bot (docs/BOT.md).

## Difficulties (`data/ai/difficulties/difficulties.json`)

| | Practice | Passive | Easy | Normal (`medium`) | Hard | Brutal |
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
| Balanced | 1.25 | 16 | 14 / 34 | 1 | 40 | creeps, first attack by 7 min |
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

