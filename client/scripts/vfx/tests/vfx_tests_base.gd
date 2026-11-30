## Shared state, fakes and fixtures of the headless VFX tests (run_vfx_tests.gd,
## through vfx_tests_effects.gd). Split from run_vfx_tests.gd to keep each
## file under the line limit.
extends SceneTree

const DataLoader = preload("res://sim/data_loader.gd")
const GameData = preload("res://sim/game_data.gd")
const World = preload("res://sim/world.gd")
const Fixed = preload("res://sim/fixed.gd")
const Entity = preload("res://sim/entity.gd")
const VfxTable = preload("res://scripts/vfx/vfx_table.gd")
const VfxManager = preload("res://scripts/vfx/vfx_manager.gd")
const VfxEffect = preload("res://scripts/vfx/vfx_effect.gd")
const VfxQuality = preload("res://scripts/vfx/vfx_quality.gd")
const Settings = preload("res://scripts/settings.gd")

const FRAME := 1.0 / 60.0

var _fails: Array[String] = []
var _checks := 0
var _data: GameData
var _table: VfxTable


class ErrorCounter extends Logger:
	var count := 0
	var last := ""

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		count += 1
		last = "%s (%s:%d in %s)" % [rationale if rationale else code, file, line, function]


## Stand-in for entity_views.gd: positions by id, a model that records casts.
class FakeViews extends Node:
	var positions := {}
	var models := {}

	func interpolated_position(id: int) -> Variant:
		return positions.get(id)

	func bar_anchor(id: int) -> Variant:
		var p: Variant = positions.get(id)
		return (p as Vector3) + Vector3(0, 1.2, 0) if p != null else null

	func model_of(id: int) -> Node3D:
		return models.get(id)


class FakeModel extends Node3D:
	var casts: Array[String] = []
	var stops := 0

	func play_cast(kind: String) -> void:
		casts.append(kind)

	func stop_cast() -> void:
		stops += 1


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_fails.append(what)


func _manager(tier := VfxQuality.Tier.HIGH) -> VfxManager:
	var m := VfxManager.new()
	m.table = _table
	m.tier = tier
	m.set_process(false)
	root.add_child(m)
	return m


func _run(m: VfxManager, seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		m._process(FRAME)
		t += FRAME


func _world_fixture() -> Dictionary:
	var w := World.new(_data, 1, 2)
	var hero_type := "hero_queen_ant" if _data.units.has("hero_queen_ant") else str(_data.units.keys()[0])
	var unit_type := "ant_spitter" if _data.units.has("ant_spitter") else str(_data.units.keys()[0])
	var hero := w.spawn_unit(hero_type, 0, Vector2i(0, 0))
	var foe := w.spawn_unit(unit_type, 1, Vector2i(Fixed.from_float(5.0), 0))
	var views := FakeViews.new()
	root.add_child(views)
	for e: Entity in [hero, foe]:
		views.positions[e.id] = Vector3(Fixed.to_float(e.position.x), 0, Fixed.to_float(e.position.y))
	var model := FakeModel.new()
	views.add_child(model)
	views.models[hero.id] = model
	var m := _manager()
	m.world = w
	m.views = views
	return {"w": w, "hero": hero, "foe": foe, "views": views, "model": model, "m": m}


## Built exactly like world._event(): fields never overwrite "type".
func _ev(type: String, fields: Dictionary) -> Dictionary:
	var ev := {"type": type, "tick": 0}
	ev.merge(fields)
	return ev


func _send(m: VfxManager, evs: Array) -> void:
	var typed: Array[Dictionary] = []
	typed.assign(evs)
	m.on_events(typed)
