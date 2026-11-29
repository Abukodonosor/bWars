## Top bar extras for hud.gd: each resource spelled out next to its icon,
## the income per minute, and the main base tier badge (T1 / T2) beside the
## supply, whose tooltip lists what the next tier unlocks.
extends RefCounted

const Badge = preload("base_tier_badge.gd")


static func setup(hud: Node) -> void:
	# Spell out each resource next to its icon and number: new players should
	# never have to guess which counter is minerals.
	for pair in [["FoodValue", "Food"], ["MineralsValue", "Minerals"], ["SupplyValue", "Supply"]]:
		var value: Label = hud.get_node("%" + pair[0])
		value.add_theme_font_size_override("font_size", 21)
		value.custom_minimum_size.x = 0
		var caption := Label.new()
		caption.name = pair[1] + "Caption"
		caption.text = pair[1]
		caption.theme_type_variation = &"MutedLabel"
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var row := value.get_parent()
		row.add_child(caption)
		row.move_child(caption, value.get_index())
		value.custom_minimum_size.x = 58 if pair[0] != "SupplyValue" else 70
		if pair[0] != "SupplyValue":
			var rate := Label.new()
			rate.name = pair[1] + "Income"
			rate.theme_type_variation = &"MutedLabel"
			rate.tooltip_text = "%s gathered per minute (last minute) plus building income" % pair[1]
			rate.mouse_filter = Control.MOUSE_FILTER_PASS
			rate.custom_minimum_size.x = 64
			row.add_child(rate)
			row.move_child(rate, value.get_index() + 1)
			if pair[0] == "FoodValue":
				hud.food_income = rate
			else:
				hud.minerals_income = rate
	var badge := Badge.new()
	badge.name = "BaseTier"
	badge.hud = hud
	var supply_row: Node = hud.get_node("%SupplyValue").get_parent()
	supply_row.add_child(badge)
