## Commands waiting for their tick.
##
## Ordering is (tick, seq), so two runs fed the same commands apply them in the
## same order regardless of when they were pushed in wall-clock time.
extends RefCounted

const Command = preload("command.gd")

var _pending: Array[Command] = []
var _next_seq := 0


func push(cmd: Command) -> void:
	cmd.seq = _next_seq
	_next_seq += 1
	_pending.append(cmd)


## Removes and returns every command due at or before `tick`, in apply order.
## Late commands (tick already passed) still run rather than being dropped.
func pop_due(tick: int) -> Array[Command]:
	var due: Array[Command] = []
	var keep: Array[Command] = []
	for c in _pending:
		if c.tick <= tick:
			due.append(c)
		else:
			keep.append(c)
	_pending = keep
	due.sort_custom(func(a: Command, b: Command) -> bool:
		return a.tick < b.tick or (a.tick == b.tick and a.seq < b.seq))
	return due


func size() -> int:
	return _pending.size()
