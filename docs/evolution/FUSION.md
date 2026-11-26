# Mutation inputs and fusion

Different buildings take different inputs (part of [EVOLUTION_TREES.md](../EVOLUTION_TREES.md)).
A mutation names what enters and what comes out; a step with more than one entering unit is a
**fusion**: the units are held inside until every input is there, then mutate as one group.

## Field format (data/mutations/*.json)

```json
{
  "id": "mut_ant_worker_soldier_fusion",
  "building": "ant_fusion_pit",
  "inputs": [{ "match": "worker", "count": 1 }, { "match": "fighter", "count": 1 }],
  "outputs": [{ "unit": "ant_bullet_ant", "count": 1 }],
  "cost": { "food": 80, "minerals": 80 },
  "time": 25,
  "combine": "warrior",
  "input_timeout": 20,
  "requires": ["ant_upgrade_spire"],
  "experience": { "hits": 10 }
}
```

- `inputs` (instead of `from_unit`): 1 to 3 units in all. `match` is a unit id, or `worker`,
  `fighter` (alias `warrior`: attacks and is not a worker), `ranged`, `melee`, or any unit tag.
  Heroes never match. A one-entry input with a tag (`{"match": "fighter"}`) lets any warrior take
  a one-unit step.
- `outputs` (instead of `to_unit`): unit ids and counts. `from_unit` / `to_unit` still work for
  one-in, one-out steps.
- `combine`: how the inputs' evolution records and experience merge: `warrior` (default, the
  most evolved input's), `max` (best of each trait, element and counter), `sum` (added up).
- `input_timeout`: seconds a partial group waits before the held units walk out (0 = until
  cancelled). All other mutation fields (cost, time, requires, experience, consume_pct...) apply.

## Rules (sim/mutation_fusion.gd, sim/mutation_inputs.gd)

- Every unit ordered into the fusion walks to the door and is held inside (hidden). The group
  starts when the held units fill every input and a slot is free; the cost is paid then, and
  supply is checked for outputs minus inputs. A group fills one `mutation_slots` slot.
- Cancel (or a new order) lets a held unit out; cancelling a running fusion lets every input
  out and refunds the cost. If the building dies, the units inside die with it.
- The outputs come out at full HP with the combined record, extended by the building's traits
  and element, and the combined experience minus `consume_pct`.
- Events: `fusion_waiting {id, building, mutation, text: "Needs 1 more Warrior"}`,
  `fusion_timeout`, `mutation_started {..., inputs: [ids]}`, `fused {inputs, outputs}`, then the
  usual `mutated` / `mutation_finished` (old_id = the first input, new_id = the first output).

## UI (client/scripts/ui/fusion_logic.gd)

- Evolve entries carry `needs` ("Needs: 1 Worker + 1 Warrior"); the button tooltip adds what the
  selection lacks (`FusionLogic.missing_for`).
- Right-click on the building with a mixed selection feeds whole input sets into its fusions
  first (`FusionLogic.smart`), the rest take their own steps; the game shows `fusion_waiting`.
- The Evolution Tree draws a fusion from its primary input (the first unit-id input, else the
  worker), dashed lines from its other unit inputs, and the needs text on the edge.
