## A World with a fake day/night sight hook (vision_range), so fog tests can
## check circadian vision without the real clock: day 8, night 4.
extends "res://sim/world.gd"

var night := false


func vision_range(e) -> int:
	if not e.is_unit():
		return 0
	return Fixed.SCALE * (4 if night else 8)
