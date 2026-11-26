## A projectile in flight: launched by a ranged attack, it travels at a fixed
## speed and resolves on arrival (see combat.gd). Kept out of World.entities()
## because it is never selectable, targetable or part of victory checks; read
## them with World.projectiles().
extends RefCounted

const StateHash = preload("state_hash.gd")

## Own id sequence (World.projectiles()), separate from entity ids.
var id: int
## Player of the attacker at launch; it still counts after the attacker dies.
var owner: int = -1
var attacker_id: int = -1
## Unit type that fired it: damage, splash and damage type are read from it.
var attacker_type: String = ""
var target_id: int = -1
## Fixed-point.
var position := Vector2i.ZERO
## Fixed-point movement during the last tick (zero on the launch tick).
var velocity := Vector2i.ZERO
## Where it is flying: the target's position, refreshed every tick while
## homing, or fixed at launch for ballistic shots.
var aim := Vector2i.ZERO
## Fixed-point units per tick.
var speed: int = 0
var homing := true
## True when the target was flying at launch (client: aim at flight height).
var target_air := false
## Ticks left before it fizzles (a homing shot chasing something faster).
var ticks_left: int = 0
## "homing", "direct" or "ballistic" (see GameData.UnitDef.trajectory).
var trajectory: String = "homing"
## Where it was launched from (fixed-point), for drawing the arc.
var launch_pos := Vector2i.ZERO
## Ticks a straight flight from launch_pos to aim takes, and ticks flown.
var flight_ticks: int = 1
var elapsed: int = 0
## Fixed-point peak height of a ballistic arc (0 for flat shots).
var arc_height: int = 0
## Ability shells (barrages): damage and splash radius instead of the
## attacker's attack; -1 = use the attack.
var damage_override: int = -1
var splash_override: int = -1


## Flight progress 0..1000 (milli): the client draws a ballistic shell at
## height 4 * arc_height * p * (1 - p) above the ground line launch_pos -> aim.
func progress_milli() -> int:
	return mini(1000, elapsed * 1000 / maxi(1, flight_ticks))


func hash_into(h: StateHash) -> void:
	h.add_int(id)
	h.add_int(owner)
	h.add_int(attacker_id)
	h.add_str(attacker_type)
	h.add_int(target_id)
	h.add_vec(position)
	h.add_vec(velocity)
	h.add_vec(aim)
	h.add_int(speed)
	h.add_int(1 if homing else 0)
	h.add_int(1 if target_air else 0)
	h.add_int(ticks_left)
	h.add_str(trajectory)
	h.add_vec(launch_pos)
	h.add_int(flight_ticks)
	h.add_int(elapsed)
	h.add_int(arc_height)
	h.add_int(damage_override)
	h.add_int(splash_override)
