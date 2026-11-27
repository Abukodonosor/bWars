## Own / allied / enemy tints for selection rings and health bars, from the
## World's teams (World.allied). One place so the ring, the bar and the
## player list agree.
extends RefCounted

const OWN := Color("4dff5e")
const ALLY := Color("4ad8ff")
const ENEMY := Color("ff4a3a")
const NEUTRAL := Color("ffd84a")


## "own" | "ally" | "enemy" | "neutral" for `owner` seen by `local`.
static func relation(world, local: int, owner: int) -> String:
	if owner < 0:
		return "neutral"
	if owner == local:
		return "own"
	return "ally" if world != null and world.allied(owner, local) else "enemy"


static func ring(world, local: int, owner: int) -> Color:
	match relation(world, local, owner):
		"own":
			return OWN
		"ally":
			return ALLY
		"enemy":
			return ENEMY
	return NEUTRAL


## Health bar fill: own bars keep the hp colour, allies lean blue, enemies
## lean red, so a crowded team fight still reads at a glance.
static func bar(world, local: int, owner: int, hp_color: Color) -> Color:
	match relation(world, local, owner):
		"ally":
			return hp_color.lerp(ALLY, 0.45)
		"enemy":
			return hp_color.lerp(ENEMY, 0.45)
	return hp_color
