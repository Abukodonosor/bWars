## Visual check for heroes and abilities: plays a scripted scene in the real
## renderer and saves screenshots (default docs/screenshots/, or the dir after --).
##   godot --path client -s res://tests/hero_screenshots.gd [-- /some/dir]
## Needs a display (not --headless), so it opens a visible window that takes the
## mouse and keyboard focus: run it only when the user asks for screenshots.
extends SceneTree

const Driver = preload("scenario_driver.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")

var d: Driver
var out_dir := ProjectSettings.globalize_path("res://").path_join("../docs/screenshots").simplify_path()


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out_dir = args[0]
	_run.call_deferred()
	create_timer(180.0).timeout.connect(func() -> void:
		print("TIMEOUT")
		quit(1))


func _shot(name: String) -> void:
	await d.screenshot(out_dir.path_join(name + ".png"))


func _ticks(n: int) -> void:
	for i in n:
		d.game._step_sim()
	await d.frames(2)


func _fp(v: Vector2) -> Vector2i:
	return Vector2i(Fixed.from_float(v.x), Fixed.from_float(v.y))


func _run() -> void:
	d = Driver.new(self)
	await d.start()
	var g := d.game
	var w = g.world
	g.hud.message_label.visible = false
	w.add_resources(0, {"food": 1500, "minerals": 1500})
	var base: Vector2 = g.BASES[0]
	var home := base + Vector2(4, 10)
	var hero: Entity = w.spawn_unit("hero_queen_ant", 0, _fp(home))
	w.heroes.add_xp(hero, 950)  # level 4: 4 points
	for ab in ["queen_lay_eggs", "queen_formic_spray", "queen_formic_spray", "queen_royal_jelly"]:
		w.heroes.learn(hero, ab)
	w.heroes.add_xp(hero, 500)  # level 5: one point left to spend
	var army: Array[int] = []
	for i in 6:
		army.append(w.spawn_unit("ant_soldier", 0, _fp(home + Vector2(-3 + i * 1.2, 2.5))).id)
	for i in 5:
		var s: Entity = w.spawn_unit("spider_spiderling", 1, _fp(home + Vector2(7 + (i % 3) * 1.2, -1 + (i / 3) * 1.4)))
		s.speed = 0
	g.camera_rig.focus(Vector3(home.x + 2, 0, home.y + 3))
	g.camera_rig.distance = 24.0
	g.camera_rig._target_distance = 24.0
	await d.frames(6)
	await d.click(g.hud.hero_panel.get_node("Hero0").get_global_rect().get_center())
	# Eggs around the Mother and the Lay Eggs cooldown sweep running.
	w.issue(w.Command.cast(w.tick, 0, [hero.id] as Array[int], "queen_lay_eggs", -1, _fp(home + Vector2(-2, -2))))
	await _ticks(14)
	g.hud.message_label.visible = false
	await _shot("hero_01_bar_eggs_cooldown")

	# Targeting Formic Spray: range circle around the queen and AoE disc under the cursor.
	await d.key(KEY_W)
	var aim := Vector3(home.x + 7.5, 0, home.y - 0.5)
	d._motion(d.screen_of_ground(aim))
	await d.frames(8)
	await _shot("hero_02_targeting_range_aoe")
	await d.click(d.screen_of_ground(aim))
	await _ticks(10)
	await _shot("hero_03_spray_damage_text")

	# Level up mid-fight: floating text and the card flash.
	w.heroes.add_xp(hero, 600)
	await _ticks(1)
	g.hud.hero_panel.flash_hero(hero.id)
	await d.frames(4)
	await _shot("hero_04_level_up")

	# Dead hero: grey portrait offering the revive.
	hero.hp = 1
	var killer: Entity = w.spawn_unit("spider_widow", 1, hero.position + Vector2i(900, 0))
	w.issue(w.Command.attack(w.tick, 1, [killer.id] as Array[int], hero.id))
	for i in 80:
		await _ticks(1)
		if w.heroes.heroes_of(0)[0].dead:
			break
	killer.alive = false
	g.selection.box(d.entities(army), false)
	await _ticks(2)
	await _shot("hero_05_fallen_panel")
	quit(0)
