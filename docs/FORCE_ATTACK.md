# Force attack

Code: `sim/force_attack.gd`, with tests in `sim/tests/test_force_attack.gd`.

## Rule

- `World.is_hostile()` stays the default filter. Auto-acquire, attack-move, splash, abilities and the
  bot never hurt friendlies.
- An ATTACK order against a friendly target is accepted only with the force flag
  (`Command.attack(tick, player, ids, target_id, shift, force = true)`), and only when the target
  belongs to the same player. An ally's unit or building is also accepted when the match option
  `allow_ally_attack` is on (default off). Without the flag, the command is rejected with "cannot
  attack a friendly target".
- `world.force_attack.can_force_attack(attacker, target, force)` answers whether such an order is
  allowed. Self, resources, neutrals and enemies return false: enemies use the normal attack.
- The forced pair only lives as long as that ATTACK order (shift-queued ones included). Any other order
  ends it. A projectile already in flight still lands.
- Killing your own (or an allied) unit or building gives **no XP, bounty, loot or combo trigger**. The
  `died` event has `killer: -1` and `friendly_fire: true`.

## Client contract (Agent BD wires the input)

| input | command |
|---|---|
| A, then left-click on your own unit or building | `Command.attack(..., target_id, shift, true)` |
| Ctrl+right-click on your own unit or building | the same |
| A, then click on an enemy or the ground | unchanged (attack / attack-move, no force) |
| plain right-click on a friendly | unchanged (move or follow, never an attack) |

Before sending, the client can check `world.force_attack.can_force_attack(unit, target, true)` and
show the attack cursor only when it returns true. A rejection comes back as a `rejected` event.
`Command.to_dict()` writes `"force": true`, so replays and lockstep carry the flag.
