## Live balance preview for the record being edited: real cost (through the
## mutation chain), DPS, eHP and efficiency, compared with the faction, plus a
## bar chart of the whole faction on one metric. Updates as fields change.
extends VBoxContainer

const ETheme = preload("res://editor/ui/editor_theme.gd")
const Icons = preload("res://editor/ui/icons.gd")
const W = preload("res://editor/ui/widgets.gd")
const Balance = preload("res://editor/core/balance.gd")
const BarChart = preload("bar_chart.gd")

const METRICS := [
	["power", "Power / cost²", "DPS × eHP / cost² ×100: crude fight efficiency per resource (BALANCE_NOTES.md)"],
	["dps_per_100", "DPS per 100 res", "Damage per second bought by 100 resources"],
	["hp_per_cost", "HP per resource", "Hit points bought by one resource"],
	["dps", "DPS", "dmg / cooldown"],
	["ehp", "Effective HP", "hp × (1 + 0.06 × armor)"],
	["total_cost", "Real cost", "Food + minerals, including the units it mutates from"],
]

var repo
var _metric := 0
var _body: VBoxContainer
var _chart: BarChart
var _chart_title: Label
var _metric_pick: OptionButton
var _last_type := ""
var _last_id := ""
var _last_data: Dictionary = {}


func setup(r) -> void:
	repo = r
	add_theme_constant_override("separation", 12)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 10)
	add_child(_body)
	var chart_box := W.section(self, "Faction comparison")
	_metric_pick = OptionButton.new()
	for m: Array in METRICS:
		_metric_pick.add_item(m[1])
		_metric_pick.set_item_tooltip(_metric_pick.item_count - 1, m[2])
	_metric_pick.item_selected.connect(func(i: int) -> void:
		_metric = i
		show_record(_last_type, _last_id, _last_data))
	chart_box.add_child(_metric_pick)
	_chart_title = W.dim_label("")
	chart_box.add_child(_chart_title)
	_chart = BarChart.new()
	_chart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chart_box.add_child(_chart)


func show_record(t: String, id: String, d: Dictionary) -> void:
	_last_type = t
	_last_id = id
	_last_data = d
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	var head := W.section(_body, "Balance preview")
	match t:
		"unit", "hero":
			_unit_cards(head, t, id, d)
		"mutation":
			_mutation_cards(head, d)
		"building":
			_building_cards(head, d)
		"ability":
			_ability_cards(head, id)
		_:
			head.add_child(W.dim_label("Select a record."))
	_refresh_chart(t, id, d)


func _metrics_for(t: String, id: String, d: Dictionary) -> Dictionary:
	return Balance.unit_metrics(repo, id, d)


func _unit_cards(parent: Control, t: String, id: String, d: Dictionary) -> void:
	var m := _metrics_for(t, id, d)
	var peers := _peer_metrics(t, str(d.get("faction", "")), id)
	var cost: Dictionary = m["cost"]
	var cost_txt := "%d food  ·  %d minerals" % [int(cost.get("food", 0)), int(cost.get("minerals", 0))]
	for k: String in cost:
		if k != "food" and k != "minerals":
			cost_txt += "  ·  %d %s" % [int(cost[k]), k]
	parent.add_child(_big("Real cost", cost_txt, "%ss to field" % Balance.fmt(m["time"])))
	var path: Array = m["path"]
	if path.size() > 1:
		var names: PackedStringArray = []
		for i in path.size():
			var pt := "unit" if i % 2 == 0 else "building"
			names.append(str(repo.get_data(pt, str(path[i])).get("name", path[i])) if path[i] != id else str(d.get("name", id)))
		parent.add_child(W.dim_label("Mutation path: %s" % "  →  ".join(names)))
	var free: bool = m["total_cost"] <= 0.0
	if free:
		parent.add_child(W.dim_label("Costs nothing to field (summoned or spawned), so per-resource scores do not apply."))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	parent.add_child(grid)
	for spec: Array in [["dps", "DPS", 1], ["ehp", "Effective HP", 0], ["dps_per_100", "DPS / 100 res", 2],
			["hp_per_cost", "HP / resource", 2], ["power", "Power / cost²", 2], ["range", "Range", 1]]:
		var key: String = spec[0]
		if free and key in ["dps_per_100", "hp_per_cost", "power"]:
			grid.add_child(_card(spec[1], "n/a", {}))
		else:
			grid.add_child(_card(spec[1], Balance.fmt(m[key], spec[2]), _delta(m[key], peers, key)))


func _peer_metrics(t: String, faction: String, skip: String) -> Array:
	var out: Array = []
	if t != "unit":
		return out
	for uid: String in repo.ids("unit"):
		var ud: Dictionary = repo.get_data("unit", uid)
		if uid == skip or ud.get("faction") != faction or not ud.has("attack") or (ud.get("tags", []) as Array).has("worker"):
			continue
		out.append(Balance.unit_metrics(repo, uid))
	return out


## Versus the faction median, as text + colour. Cost and time have no "better".
func _delta(v: float, peers: Array, key: String) -> Dictionary:
	if peers.is_empty() or key == "range":
		return {}
	var vals: Array = peers.map(func(p: Dictionary) -> float: return float(p[key]))
	vals.sort()
	var median: float = vals[vals.size() / 2]
	if median <= 0.0:
		return {}
	var pct := (v - median) / median * 100.0
	var col := ETheme.TEXT_DIM
	if absf(pct) >= 5.0:
		col = ETheme.OK if pct > 0 else ETheme.WARN
	return {"text": "%s%d%% vs faction median" % ["+" if pct >= 0 else "", roundi(pct)], "color": col}


func _card(title: String, value: String, delta: Dictionary) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", ETheme.box(Color("#1d2024"), 5, ETheme.BORDER, 1, 10, 7))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	p.add_child(v)
	var t := Label.new()
	t.text = title
	t.add_theme_font_size_override("font_size", 11)
	t.add_theme_color_override("font_color", ETheme.TEXT_DIM)
	v.add_child(t)
	var val := Label.new()
	val.text = value
	val.add_theme_font_size_override("font_size", 20)
	v.add_child(val)
	var d := Label.new()
	d.text = delta.get("text", " ")
	d.add_theme_font_size_override("font_size", 11)
	d.add_theme_color_override("font_color", delta.get("color", ETheme.TEXT_DIM))
	v.add_child(d)
	return p


func _big(title: String, value: String, sub: String) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", ETheme.box(Color("#262019"), 5, ETheme.ACCENT_DIM, 1, 12, 8))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	p.add_child(v)
	var t := Label.new()
	t.text = title.to_upper()
	t.add_theme_font_size_override("font_size", 11)
	t.add_theme_color_override("font_color", ETheme.ACCENT)
	v.add_child(t)
	var val := Label.new()
	val.text = value
	val.add_theme_font_size_override("font_size", 17)
	v.add_child(val)
	v.add_child(W.dim_label(sub, 11))
	return p


func _mutation_cards(parent: Control, d: Dictionary) -> void:
	var src := str(d.get("from_unit", ""))
	var dst := str(d.get("to_unit", ""))
	if not repo.has("unit", src) or not repo.has("unit", dst):
		parent.add_child(W.dim_label("Pick a source and a target unit to see the trade-off."))
		return
	var a := Balance.unit_metrics(repo, src)
	var b := Balance.unit_metrics(repo, dst)
	var cost: Dictionary = d.get("cost", {})
	parent.add_child(_big("Mutation cost", "%d food  ·  %d minerals" % [int(cost.get("food", 0)), int(cost.get("minerals", 0))],
		"%ss inside %s" % [Balance.fmt(float(d.get("time", 0))), repo.get_data("building", str(d.get("building", ""))).get("name", d.get("building", "?"))]))
	parent.add_child(W.dim_label("Every fighter was a worker once: this trade spends a %s (and its gathering) on a %s." % [
		repo.get_data("unit", src).get("name", src), repo.get_data("unit", dst).get("name", dst)]))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	parent.add_child(grid)
	grid.add_child(_card("DPS", "%s → %s" % [Balance.fmt(a["dps"]), Balance.fmt(b["dps"])], {}))
	grid.add_child(_card("Effective HP", "%s → %s" % [Balance.fmt(a["ehp"], 0), Balance.fmt(b["ehp"], 0)], {}))
	grid.add_child(_card("Real cost", "%s → %s" % [Balance.fmt(a["total_cost"], 0), Balance.fmt(b["total_cost"], 0)], {}))
	grid.add_child(_card("Power / cost²", "%s → %s" % [Balance.fmt(a["power"], 2), Balance.fmt(b["power"], 2)], {}))


func _building_cards(parent: Control, d: Dictionary) -> void:
	var cost: Dictionary = d.get("cost", {})
	parent.add_child(_big("Build cost", "%d food  ·  %d minerals" % [int(cost.get("food", 0)), int(cost.get("minerals", 0))],
		"%ss to build" % Balance.fmt(float((d.get("build", {}) as Dictionary).get("time", d.get("build_time", 0))))))
	var rows: PackedStringArray = []
	for mid: Variant in d.get("mutates", []):
		var m: Dictionary = repo.get_data("mutation", str(mid))
		rows.append("%s → %s" % [repo.get_data("unit", str(m.get("from_unit", ""))).get("name", "?"),
			repo.get_data("unit", str(m.get("to_unit", ""))).get("name", "?")])
	if not rows.is_empty():
		parent.add_child(W.dim_label("Mutates: %s" % ", ".join(rows)))
	if not (d.get("produces", []) as Array).is_empty():
		parent.add_child(W.dim_label("Trains: %s" % ", ".join(PackedStringArray(d["produces"]))))
	if d.has("tunnel"):
		parent.add_child(W.dim_label("Tunnel entrance: %ss travel, %s" % [d["tunnel"].get("travel_time", "?"),
			"unlimited" if int(d["tunnel"].get("capacity", 0)) == 0 else "capacity %d" % d["tunnel"]["capacity"]]))


func _ability_cards(parent: Control, id: String) -> void:
	var users: Array = repo.references_to(id)
	parent.add_child(W.dim_label("Used by: %s" % (", ".join(PackedStringArray(users)) if not users.is_empty() else "nothing yet")))


func _refresh_chart(t: String, id: String, d: Dictionary) -> void:
	var show := t == "unit" or t == "mutation"
	_chart.get_parent().get_parent().visible = show
	if not show:
		return
	var faction: String = str(d.get("faction", "")) if t == "unit" else repo.faction_of("unit", str(d.get("to_unit", "")))
	var focus := id if t == "unit" else str(d.get("to_unit", ""))
	var key: String = METRICS[_metric][0]
	var rows: Array = []
	for uid: String in repo.ids("unit"):
		var ud: Dictionary = repo.get_data("unit", uid)
		if ud.get("faction") != faction:
			continue
		var m := Balance.unit_metrics(repo, uid, d if uid == id and t == "unit" else {})
		rows.append({"label": str(ud.get("name", uid)), "value": float(m[key]), "highlight": uid == focus,
			"tip": "%s\n%s: %s\nreal cost %s · DPS %s · eHP %s" % [uid, METRICS[_metric][1], Balance.fmt(m[key], 2),
				Balance.fmt(m["total_cost"], 0), Balance.fmt(m["dps"]), Balance.fmt(m["ehp"], 0)]})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["value"] > b["value"])
	_chart_title.text = "%s · %s units, sorted" % [faction.capitalize(), METRICS[_metric][1]]
	var decimals := 2 if key in ["power", "dps_per_100", "hp_per_cost"] else (0 if key in ["ehp", "total_cost"] else 1)
	_chart.value_format = func(v: float) -> String: return Balance.fmt(v, decimals)
	_chart.set_rows(rows)
