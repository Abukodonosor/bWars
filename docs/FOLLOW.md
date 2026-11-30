# Follow order

Code: `sim/follow.gd`, with tests in `sim/tests/test_follow.gd`.

`Command.follow(tick, player, unit_ids, target_id, shift := false)`. The target must be a visible
unit, not the follower itself, and the follower must be able to move.

- **Escort (friendly target).** The followers of one target (per owner) take slots on a ring at the
  follow distance: the sum of the two radii plus 1.5 world units. Slots are assigned like Surround
  (`Surround.assign`: least walking, deterministic) and recomputed every tick, so the escort re-paths
  as the target moves. A follower never attacks a friendly target.
- **Chase (hostile target).** A follower that can attack the target chases it and attacks once in
  range: melee closes in, ranged keeps its range. One that cannot attack keeps the follow distance.
- **Ends** when the target dies (`target_died`), or when it is lost from sight: the follower walks
  to the last known position, then stops (`lost_vision`). Any other order replaces it (`replaced`).
  It is shift-queued like any other order; orders queued after a follow run once it ends.
- Data flag `follow_match_speed` (unit file, boolean): within two follow distances of its slot, the
  follower moves no faster than the target, so it does not surge and stop.
- Events: `follow_started` {unit, target, hostile}, `follow_ended` {unit, target, reason}.

## Client contract (Agent BD wires the input)

| input | command |
|---|---|
| F, then click a unit | `Command.follow(tick, player, selected, target_id, shift)` |
| Follow button on the command card | the same |
| double right-click on a unit within 0.3 s | the same (the first right-click's normal order is replaced) |

Shift with any of these queues the follow. Order id for the HUD: `Entity.Order.FOLLOW`.
`Command.to_dict()` serialises it as `"type": "FOLLOW"`.
