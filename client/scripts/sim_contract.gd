## Guards for sim contracts other agents are still landing (Agent BC's
## rules work: Command.surrender / follow / demolish / cancel_*, force
## attack, tuning). The client codes against the documented names and asks
## here first, so it runs unchanged before and after those merges.
extends RefCounted

const Command = preload("res://sim/command.gd")


## True if `script` (default: Command) has a static or member function `fn`.
static func has_func(fn: String, script: Script = Command) -> bool:
	for m: Dictionary in script.get_script_method_list():
		if m["name"] == fn:
			return true
	return false


## Calls the static Command builder `fn` with `args`, or returns null when
## the sim does not have it yet.
static func command(fn: String, args: Array) -> Variant:
	if not has_func(fn):
		return null
	var s: Script = Command
	return s.callv(fn, args)


## Number of parameters of Command.`fn` (-1 when missing): picks the call
## shape of a builder whose signature grew (attack(..., force)).
static func arg_count(fn: String, script: Script = Command) -> int:
	for m: Dictionary in script.get_script_method_list():
		if m["name"] == fn:
			return (m["args"] as Array).size()
	return -1
