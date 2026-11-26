## Frame statistics for the F10 overlay, gathered without touching game.gd:
## entity_views.snapshot() runs right before each sim step and
## combat_fx.on_events() right after it, so they bracket the sim time.
extends RefCounted

static var _step_start := 0
## Sim time spent in steps since the last frame read, and its smoothed value.
static var _sim_us_acc := 0
static var sim_ms := 0.0
static var sim_steps := 0
static var units := 0
static var animated := 0
static var statues := 0


static func sim_begin() -> void:
	_step_start = Time.get_ticks_usec()


static func sim_end() -> void:
	if _step_start > 0:
		_sim_us_acc += Time.get_ticks_usec() - _step_start
		sim_steps += 1
		_step_start = 0


## Folds this frame's sim time into the smoothed value; call once per frame.
static func end_frame() -> void:
	sim_ms = lerpf(sim_ms, _sim_us_acc / 1000.0, 0.1)
	_sim_us_acc = 0
