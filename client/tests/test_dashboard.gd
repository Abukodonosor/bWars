## Centre dashboard pieces: buff icons with timers, the extras bars, the
## building tier line, the Tab hint and Tab over big mixed selections.
extends "res://sim/tests/test_case.gd"

const H = preload("res://sim/tests/helpers.gd")
const Entity = preload("res://sim/entity.gd")
const World = preload("res://sim/world.gd")
const Selection = preload("res://scripts/selection.gd")
const AbilityState = preload("res://sim/ability_state.gd")
const BuffIcon = preload("res://scripts/ui/buff_icon.gd")
const DashboardExtras = preload("res://scripts/ui/dashboard_extras.gd")
const TabHint = preload("res://scripts/ui/tab_hint.gd")

const PATH := "user://test_dashboard.cfg"


func test_buff_icon_timer_and_harm() -> void:
	var b := AbilityState.Buff.new()
	b.ability_id = "x"
	b.type = "stun"
	b.ticks_left = World.TICK_RATE * 3 - 1
	var icon := BuffIcon.new()
	icon.show_buff(b, null, World.TICK_RATE)
	check_eq(icon.seconds, 3, "seconds left rounded up")
	check(icon.harmful, "a stun is harmful")
	b.type = "stat_mod"
	b.mul_delta = 20
	b.ticks_left = -1
	icon.show_buff(b, null, World.TICK_RATE)
	check(not icon.harmful and icon.seconds == -1, "a held buff: good, no timer")
	icon.free()


func test_extras_bar_text() -> void:
	var bar := ProgressBar.new()
	var l := Label.new()
	l.name = "Text"
	bar.add_child(l)
	DashboardExtras._set_bar(bar, 6, 10, "Hits 6/10")
	check_eq(bar.value, 6.0, "value")
	check_eq(bar.max_value, 10.0, "need")
	check_eq(l.text, "Hits 6/10", "label")
	bar.free()


func test_tab_hint_counts_and_retires() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	var h := TabHint.new()
	h.file = PATH
	for i in TabHint.USES:
		h.count_use()
	check_eq(TabHint.load_uses(PATH), TabHint.USES, "uses saved")
	check(not h.wanted(), "retired after enough presses")
	h.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func test_tab_cycles_huge_mixed_selection() -> void:
	var w := H.make_world(1)
	var ids: Array[int] = []
	for i in 150:
		ids.append(w.spawn_unit("ant_worker" if i % 2 == 0 else "ant_soldier", 0, H.at(1 + i % 10, 1 + i / 10)).id)
	var s := Selection.new(w, 0)
	s.ids = ids
	check_eq(s.subgroup_types().size(), 2, "two subgroups")
	var first := s.active_type()
	s.cycle_subgroup()
	check(s.active_type() != first, "Tab moves on")
	s.cycle_subgroup(true)
	check_eq(s.active_type(), first, "Shift+Tab comes back")
	for id in ids.slice(0, 150, 2):
		w.get_entity(id).alive = false
	s.prune()
	check(not s.active_type().is_empty() and not s.active_ids().is_empty(), "still a valid group after deaths")
