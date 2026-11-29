# Next big topic: the map resource that speeds up your tech (user idea)

Status: NOT STARTED. Do it right after the stabilization work (fix/stabilize) is merged and tested.

## Idea
- Every map has a special MINERAL (artifact, shard) lying somewhere on the map.
- You have to CARRY it to your base. Delivering it speeds up your development: it advances the
  base upgrade (T1 -> T2, or a similar tech step) faster, or gives a one-time tech boost.
- Carrying needs workers: 4 workers carry it at normal speed, more workers carry it faster,
  a single worker can push it but very slowly.
- Both players race to it and to the other map resources, and keep fighting over it while they
  take the resources. The goal: gather it first to develop first and beat the opponent.

## Design notes (my first thoughts, to refine)
- Several shards per map, appearing in waves (for example 3 to 5), not one: so the loser of the first
  race still has something to fight for (catch-up, no snowball).
- Fixed, limited benefit per shard (for example -25 to -35 percent of the remaining upgrade time,
  max two shards per base), so it speeds you up but never decides the game alone.
- Carrying makes the crew slower and vulnerable: the shard drops when the carriers die and can be
  picked up by anyone; it can be stolen, defended, intercepted. It ties in with taunt, surround,
  carry flyers, zones and fire.
- Symmetric placement (equal distance for both players) and per-map flavour (themes: crystal in
  caves, amber in trees, bone in deserts).
- Carry rule: crew size N (data), speed factor = min(1, workers / 4) with a floor (about 15 percent),
  a visible shard model with a glow, progress and a route line, minimap ping.
- Bots race for shards and fight over them; fog: the shard is revealed when seen.
