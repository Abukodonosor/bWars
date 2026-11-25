## Game speed: how fast game time runs against real time (SC2's ratios).
##
## The sim always advances in fixed ticks of 1 / Fixed.TICK_RATE game
## seconds, and data times are game seconds, so the speed never changes what
## happens, only how many ticks the client runs per real second. Replays and
## lockstep stay identical at every speed; in a networked match the speed is
## a match setting all peers share.
extends RefCounted

const Fixed = preload("fixed.gd")

enum Speed { SLOW, NORMAL, FAST, FASTER }

const NAMES: Array[String] = ["slow", "normal", "fast", "faster"]
## Game time per real time, in percent.
const PERCENT: Array[int] = [80, 100, 120, 140]
## SC2 plays ranked games on Faster; so do we.
const DEFAULT := Speed.FASTER


static func ticks_per_second(speed: int) -> float:
	return Fixed.TICK_RATE * PERCENT[_clamp(speed)] / 100.0


## Real seconds between two sim ticks.
static func tick_seconds(speed: int) -> float:
	return 1.0 / ticks_per_second(speed)


## Game seconds -> real seconds at `speed` (for UI and balance notes).
static func real_seconds(game_seconds: float, speed: int) -> float:
	return game_seconds * 100.0 / PERCENT[_clamp(speed)]


static func name_of(speed: int) -> String:
	return NAMES[_clamp(speed)]


## Unknown names fall back to DEFAULT (settings files are user input).
static func from_name(speed_name: String) -> int:
	var i := NAMES.find(speed_name.strip_edges().to_lower())
	return i if i >= 0 else DEFAULT


static func _clamp(speed: int) -> int:
	return clampi(speed, 0, NAMES.size() - 1)
