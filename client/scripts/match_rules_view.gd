## The match options on screen: the win condition in the HUD top bar and an
## "Options" page in the F12 help (help_panel.extra_pages).
extends RefCounted


## One line per option, e.g. "Fog of war: off".
static func lines(rules) -> Array[String]:
	return ["Win: " + rules.win_text(),
		"Fog of war: %s" % rules.fog,
		"Day and night: %s" % ("on" if rules.day_night else "off"),
		"Raids: %s" % rules.pressure,
		"Heroes: %s" % (("up to level %d" % rules.hero_max_level) if rules.heroes_allowed else "off"),
		"Loot pickups: %s" % ("on" if rules.loot else "off"),
		"Starting resources: %d%%" % rules.start_resources_pct]


static func decorate_hud(hud: Node, rules) -> void:
	var row: Node = hud.get_node_or_null("%TopBar/Row")
	if row != null:
		var label := Label.new()
		label.name = "WinLabel"
		label.text = rules.win_text()
		label.tooltip_text = "\n".join(lines(rules))
		label.theme_type_variation = &"MutedLabel"
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(label)
	var help: Variant = hud.get("help_panel")
	if help != null and "extra_pages" in help:
		help.extra_pages.append(["Options", "[b]Match options[/b]\n• " + "\n• ".join(lines(rules))])
