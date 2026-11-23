## Seeded deterministic PRNG owned by the World.
##
## A hand-rolled LCG instead of RandomNumberGenerator so the algorithm is pinned
## by our code, not the engine version, and ports 1:1 if sim-core moves to
## another language.
extends RefCounted

const _MASK := 0x7FFFFFFF

var _state: int


func _init(seed_value: int) -> void:
	_state = seed_value & _MASK
	if _state == 0:
		_state = 1


func next_int() -> int:
	# Operands stay below 2^62, so 64-bit ints never overflow here.
	_state = (_state * 1103515245 + 12345) & _MASK
	return _state


## Uniform-ish int in [lo, hi] inclusive.
func range_int(lo: int, hi: int) -> int:
	return lo + next_int() % (hi - lo + 1)


func get_state() -> int:
	return _state
