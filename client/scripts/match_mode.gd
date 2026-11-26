## Match setup for modes and mods, kept out of game.gd: resolves the active
## mods (user://settings.cfg [mods], or --mods=a,b) into GameData, the
## picked mode (--mode=<id>, customized by --rules=<json>) into sim Rules
## stamped with the mod set, and adds the mode line to the HUD top bar and a
## "Mode" tab to the F12 help.
##
## A launch without --mode (editor "Play from here", command line) plays
## Classic, the original game. With no mod enabled the mod loader is a
## no-op and game.gd loads data/ itself.
extends RefCounted

const Mods = preload("res://sim/mods.gd")
const Rules = preload("res://sim/rules.gd")
const GameData = preload("res://sim/game_data.gd")
const MatchOptions = preload("res://scripts/ui/match_options.gd")
const ModsScreen = preload("res://scripts/ui/mods_screen.gd")


## {data (GameData or null when unusable), rules, mode (file dict or {}),
## errors: [String]} for the launch options.
static func resolve(opts: Dictionary) -> Dictionary:
	var enabled: Array[String] = []
	var flag := str(opts.get("mods", ""))
	if flag.is_empty():
		enabled = ModsScreen.load_enabled()
	else:
		for id in flag.split(",", false):
			enabled.append(id.strip_edges())
	var active := Mods.load_active(enabled)
	var errors: Array[String] = []
	errors.assign(active["errors"])
	var data: GameData = active["data"]
	# No mods: game.gd's own loader (data/, as before mods existed).
	if (active["order"] as Array).is_empty() or not data.is_valid() or data.factions.is_empty():
		data = null
	# No --mode (editor Play, command line) plays Classic: the original game.
	var mode_id := str(opts.get("mode", ""))
	var mode := MatchOptions.find_mode(active["modes"], mode_id if not mode_id.is_empty() else MatchOptions.PRIMARY)
	var overrides := {}
	var raw := str(opts.get("rules", ""))
	if not raw.is_empty():
		var parsed: Variant = JSON.parse_string(raw)
		if parsed is Dictionary:
			overrides = parsed
		else:
			errors.append("--rules is not a JSON object; using the mode's rules")
	if not str(opts.get("mode", "")).is_empty() and mode.is_empty():
		errors.append("unknown mode '%s'; playing default rules" % opts["mode"])
	var rules = Rules.from_mode(mode, overrides) if not mode.is_empty() else Rules.from_dict(overrides)
	rules.mods.assign(active["order"])
	rules.mods_hash = str(active["hash"])
	return {"data": data, "rules": rules, "mode": mode, "errors": errors}


## Faction start blocks from GameData (mod-aware), in MapSetup's format.
static func faction_starts(data: GameData) -> Dictionary:
	var out := {}
	for f: GameData.FactionDef in data.factions.values():
		out[f.id] = {"resources": f.start_resources.duplicate(), "buildings": f.start_buildings.duplicate(),
			"units": f.start_units.duplicate(true)}
	return out


## "Combat Sim: Destroy every enemy building" (HUD top bar).
static func hud_text(rules) -> String:
	var name: String = rules.mode_name if not rules.mode_name.is_empty() else "Custom"
	return "%s: %s" % [name, rules.win_lines()[0] if not rules.win_lines().is_empty() else ""]


## The F12 help "Mode" page.
static func help_bbcode(rules) -> String:
	var name: String = rules.mode_name if not rules.mode_name.is_empty() else "Custom rules"
	var t := "[font_size=22][b]%s[/b][/font_size]\n\n[b]How to win[/b]\n• %s\n\n[b]Rules[/b]\n• %s" % [
		name, "\n• ".join(rules.win_lines()), "\n• ".join(rules.summary())]
	t += "\n\n[b]Mods:[/b] %s   [b]Mod set hash:[/b] %s" % [" > ".join(rules.mods) if not rules.mods.is_empty() else "base",
		rules.mods_hash if not rules.mods_hash.is_empty() else "-"]
	return t


## Adds the mode line to the HUD top bar and the Mode page to the F12 help.
## Contained here so the HUD (Agent I) only exposes help_panel.extra_pages.
static func decorate_hud(hud: Node, world) -> void:
	# Top-left of the HUD strip (top_strip.gd), away from the resources.
	var strip: Variant = hud.get("top_strip")
	var row: Node = strip.left if strip != null else hud.get_node_or_null("%TopBar/Row")
	if row != null:
		var label := Label.new()
		label.name = "ModeLabel"
		label.text = hud_text(world.rules)
		label.tooltip_text = "\n".join(world.rules.win_lines() + world.rules.summary())
		label.theme_type_variation = &"MutedLabel"
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(label)
	var help: Variant = hud.get("help_panel")
	if help != null and "extra_pages" in help:
		help.extra_pages.append(["Mode", help_bbcode(world.rules)])
