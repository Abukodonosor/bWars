# Healing

How healing works and how a faction adds its healers. All numbers are data; the sim rules live in
`sim/abilities.gd` (`heal()`, heal over time, heal zones, autocast) and `data/healing/healing_rules.json`.
Balance numbers: `docs/BALANCE_NOTES.md` (Healing). Per-faction healer roster: `docs/FACTIONS.md`.

## Three healer tiers per faction
| tier | who | kind | strength |
|---|---|---|---|
| 0 | the faction's **worker** | single target, energy | 40-60% of the faction's single-target healer (burst and sustained) |
| 1 | single-target healer (Nurse Ant, Silk Healer) | strong focused heal | the reference |
| 2 | area healer (Jelly Carrier, Cocoon Tender) | pulse or zone | about a tenth per target, catches up on 5 clumped units |

Healers have no attack, little armor and a mana pool: focusing them is the counterplay.

## The worker-heal pattern (copy this for a new faction)
Every faction's worker can patch up warriors, heroes and buildings, weaker than a real healer and
never at the cost of the economy. Ants spit healing fluid, spiderlings dab silk; centipede worker
organisms would bleed symbiote sap.

1. **Worker unit** (`data/units/<faction>/<worker>.json`): add an energy pool and the ability.
   ```json
   "abilities": ["<faction>_<theme>_heal"],
   "mana": 45,
   "mana_regen": 1.0,
   "energy": true
   ```
   `energy: true` makes the pool refill only while the worker is idle or holding position, so a mining
   or building worker never recharges. The client labels it Energy.
2. **Ability** (`data/abilities/<faction>_<theme>_heal.json`): single target, ally or own building,
   autocast below 60% HP, key E.
   ```json
   {
     "id": "centipede_symbiote_sap", "name": "Symbiote Sap",
     "description": "...", "tooltip": "Heals an ally or repairs a building (E). Uses energy, which refills only at rest.",
     "kind": "target", "target": "unit", "target_filter": ["ally", "structure"],
     "range": 4.0, "cooldown": 5, "mana": 15,
     "autocast": true, "autocast_threshold": 60, "hotkey": "E", "max_level": 1,
     "effects": [
       { "type": "heal", "amount": 20 },
       { "type": "hot", "hps": 5, "duration": 5 }
     ]
   }
   ```
   Any mix of `heal` (instant) and `hot` (over time) works; give each faction its own shape (ants:
   instant + short HoT; spiders: HoT only).
3. **Size it against the faction's single-target healer** so the worker lands at 40-60% of it:
   - burst HPS = (instant + hps x duration) / cooldown
   - sustained HPS = (instant + hps x duration) x energy regen / energy cost

   | worker heal | per cast | burst HPS | sustained HPS | vs its healer |
   |---|---|---|---|---|
   | Ant Healing Spit | 20 + 5/s x 5 s = 45 | 9.0 | 3.0 | Nurse 18.8 / 6.0: 48% / 50% |
   | Spider Silk Patch | 5/s x 8 s = 40 | 8.0 | 2.7 | Silk Healer 15.0 / 5.0: 53% / 53% |

   `sim/tests/test_healing.gd` (`test_every_worker_heals_weaker_than_its_healer`) checks this for every
   faction in data, so a new pack fails the test until its worker heal is in the band, and until the
   faction has a single-target healer to compare with.
4. **Nothing else is needed**: no engine code. The sim already handles energy, autocast (only allies
   below the threshold, heroes first then the most hurt; never while gathering, building, mutating or
   travelling a tunnel), repair (`structure` filter, own finished buildings), and every anti-sustain
   rule below. The client shows the ability on the worker's bar with its data hotkey and plays
   `heal_spit` effects.

## Rules every heal obeys
- Never above max HP; the `healed` event reports only HP actually restored.
- **Fatigue**: each 100 HP healed on a unit makes further healing on it 15% weaker, up to 60% weaker,
  recovering 10% per second (`fatigue_*` in `healing_rules.json`).
- **Recently damaged**: a unit hit in the last 2 s heals at 70%.
- Heal over time (`hot`) follows the buff stacking rules: the same ability refreshes rather than stacks.
- Autocast never interrupts gathering, building or mutating; a direct order from the player does.

## Building blocks (ability effects)
| want | data |
|---|---|
| instant single-target heal | `kind target, target unit` + `heal` |
| heal over time | `hot` (`hps`, `duration`) |
| self-centred pulse | `kind target, target self, radius` + `heal` / `hot` affecting `ally` |
| ground zone (cocoon, mist) | `kind target, target point, radius` + `heal_zone` (`hps`, `duration`, pulses once a second) |
| passive regeneration aura | `kind aura` + `stat_mod hp_regen` |
| repair | add `"structure"` to `target_filter` |

## Events for effects
`heal_spit {source, target, amount, ability}` (single target), `heal_pulse {source, pos, radius, amount,
ability}` (pulse and each zone tick), `heal_zone_started {source, pos, radius, ability, ticks}`, and
`healed {id, amount, source, ability}` per target.
