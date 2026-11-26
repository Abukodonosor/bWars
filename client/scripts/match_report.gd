## What the match really started with, read back from the running game
## (opts after parsing, the World's Rules, the bots): one console line with
## every option, and the "Match: ..." banner shown top-left for 5 seconds.
## Reading the applied values (not the menu's) is the point: if a menu pick
## is lost on the way, the line shows it.
extends RefCounted

const GameSpeed = preload("res://sim/game_speed.gd")
const MatchSettings = preload("res://scripts/ui/match_settings.gd")

const BANNER_SECONDS := 5.0


## g: the game node (game.gd).
static func line(g: Node) -> String:
	var o: Dictionary = g.opts
	var r = g.world.rules if g.world != null else null
	var parts: Array[String] = [
		"map=%s" % (g.map.name if g.map != null else "demo base"),
		"you=%s" % o["you"], "ai=%s" % o["ai"],
		"opponent=%s" % _opponent(g),
		"difficulty=%s" % _difficulty(g), "personality=%s" % o["personality"],
		"speed=%s" % GameSpeed.name_of(g.game_speed), "seed=%d" % int(o["seed"]),
		"sandbox=%s" % o["sandbox"]]
	if r != null:
		parts.append_array(["mode=%s" % (r.mode_id if not r.mode_id.is_empty() else "classic"),
			"fog=%s" % (str(o["fog"]) if not str(o["fog"]).is_empty() else r.fog),
			"day_night=%s" % r.day_night, "raids=%s" % r.pressure, "creeps=%d%%" % r.neutral_density_pct,
			"heroes=%s" % r.heroes_allowed, "hero_max_level=%d" % r.hero_max_level, "loot=%s" % r.loot,
			"xp_gating=%s" % r.evo_xp_gating, "start_resources=%s" % _resources(r),
			"win=%s" % "|".join(r.win_lines()), "time_limit=%d" % int(r.time_limit_minutes)])
	return "[match] " + " ".join(parts)


static func banner_text(g: Node) -> String:
	var map_name: String = g.map.name if g.map != null else "Demo base"
	var vs := "no opponent" if g.ai == null else str(g.opts["ai"]).capitalize()
	var diff := "" if g.ai == null else " (%s)" % MatchSettings.difficulty_label(_difficulty(g))
	return "Match: %s, %s vs %s%s" % [map_name, str(g.opts["you"]).capitalize(), vs, diff]


## Top-left label over the HUD that fades out after BANNER_SECONDS.
static func show_banner(hud: Node, text: String) -> void:
	var root: Node = hud.get_node_or_null("Root")
	if root == null:
		root = hud
	var l := Label.new()
	l.name = "MatchBanner"
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.position = Vector2(16, 52)
	l.add_theme_font_size_override("font_size", 18)
	l.add_theme_color_override("font_color", Color("ffcf5a"))
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	root.add_child(l)
	var t := l.create_tween()
	t.tween_interval(BANNER_SECONDS - 0.8)
	t.tween_property(l, "modulate:a", 0.0, 0.8)
	t.tween_callback(l.queue_free)


static func _opponent(g: Node) -> String:
	if g.ai == null:
		return "none"
	return "two_bots" if g.get("ai_self") != null else "bot"


static func _difficulty(g: Node) -> String:
	var d := str(g.opts["difficulty"])
	if d.is_empty() and g.world != null:
		d = str(g.world.rules.ai_difficulty)
	return d


static func _resources(r) -> String:
	if r.start_resources.is_empty():
		return "faction"
	var bits: Array[String] = []
	for k: String in r.start_resources:
		bits.append("%s:%d" % [k, int(r.start_resources[k])])
	return ",".join(bits)
