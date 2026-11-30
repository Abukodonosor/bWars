## State and the object palette of map_editor.gd (split out to keep files
## short). Chain: map_editor_base.gd <- map_editor_tools.gd <-
## map_editor_inspector.gd <- map_editor.gd; always instantiate map_editor.gd.
extends HSplitContainer

signal status(text: String)
signal hover(text: String)
signal title_changed

const MapDocument = preload("map_document.gd")
const MapView = preload("map_view.gd")
const Minimap = preload("minimap.gd")
const MapData = preload("res://sim/map_data.gd")
const W = preload("res://editor/ui/widgets.gd")
const ETheme = preload("res://editor/ui/editor_theme.gd")
const Icons = preload("res://editor/ui/icons.gd")
const Paths = preload("res://editor/core/paths.gd")

const DOODADS := [
	["pebble", "Pebble", true], ["acorn", "Acorn", true], ["mushroom", "Mushroom", false],
	["grass_tuft", "Grass tuft", false], ["clover", "Clover", false], ["twig", "Twig", false], ["dry_leaf", "Dry leaf", false],
]
const CATEGORIES := [
	["units", "unit", "Units (U)"], ["buildings", "building", "Buildings (B)"], ["resources", "resource", "Resources (R)"],
	["camps", "camp", "Creep camps (C)"], ["creeps", "unit", "Neutral creeps (N)"], ["mercs", "building", "Mercenary camps (M)"],
	["structures", "building", "Neutral structures (X)"],
	["tunnels", "tunnel", "Tunnels (T)"], ["doodads", "doodad", "Doodads (E)"],
	["starts", "start", "Start locations"], ["regions", "region", "Regions"],
]
## Camp difficulty -> minimap level (WC3 green/orange/red; bosses share red) and
## default guard / leash radii (docs/NEUTRALS.md, sim/neutral.gd).
const CAMP_DIFFICULTY := {
	"easy": {"level": 1, "guard": 6.0, "leash": 14.0}, "medium": {"level": 2, "guard": 7.0, "leash": 16.0},
	"hard": {"level": 3, "guard": 8.0, "leash": 18.0}, "boss": {"level": 3, "guard": 9.0, "leash": 20.0},
}
const BRUSHES := [
	[MapDocument.Brush.RAISE, "raise", "Raise", "1"], [MapDocument.Brush.LOWER, "lower", "Lower", "2"],
	[MapDocument.Brush.SMOOTH, "smooth", "Smooth", "3"], [MapDocument.Brush.FLATTEN, "flatten", "Flatten (plateau)", "4"],
	[MapDocument.Brush.NOISE, "noise", "Roughen", "5"], [MapDocument.Brush.PAINT, "paint", "Paint terrain", "6"],
]

var doc := MapDocument.new()
var repo
var view: MapView
var minimap: Minimap

var _tabs: TabContainer
var _brush_buttons: Dictionary = {}
var _select_button: Button
var _size_slider: HSlider
var _strength_slider: HSlider
var _terrain_list: ItemList
var _category := "units"
var _category_buttons: Dictionary = {}
var _palette: ItemList
var _palette_specs: Array[Dictionary] = []
var _owner_pick: OptionButton
var _faction_pick: OptionButton
var _search: LineEdit
var _owner_row: Control
var _faction_row: Control
var _inspector: VBoxContainer
var _history_list: ItemList
var _problems: ItemList
var _meta_fields: Dictionary = {}
var _rebuilding_inspector := false


# --- Palette ---

func _owner() -> int:
	return _owner_pick.selected - 1


## Builds palette entries for the current category from data/.
func _refresh_palette() -> void:
	_palette.clear()
	_palette_specs.clear()
	var q := _search.text.strip_edges().to_lower()
	var faction_filter: Variant = _faction_pick.get_item_metadata(_faction_pick.selected) if _faction_pick.selected > 0 else null
	var add := func(label: String, icon: Texture2D, spec: Dictionary, tip: String) -> void:
		if not q.is_empty() and not label.to_lower().contains(q) and not tip.to_lower().contains(q):
			return
		var i := _palette.add_item(label, icon)
		_palette.set_item_tooltip(i, tip)
		spec["label"] = label
		_palette_specs.append(spec)
	var owner := _owner()
	var pc := ETheme.player_color(owner)
	match _category:
		"units":
			for id: String in repo.ids("unit"):
				var d: Dictionary = repo.get_data("unit", id)
				if faction_filter != null and d.get("faction") != faction_filter:
					continue
				var tip := "%s\n%s · tier %s · hp %s%s" % [id, str(d.get("faction", "")).capitalize(), d.get("tier", "?"), d.get("hp", "?"),
					" · flying" if d.get("movement") == "air" else ""]
				add.call(str(d.get("name", id)), Icons.get_icon("unit", 18, pc), {"list": "units", "fields": {"unit": id, "owner": owner, "facing": 270.0}}, tip)
		"buildings":
			for id: String in repo.ids("building"):
				var d: Dictionary = repo.get_data("building", id)
				if faction_filter != null and d.get("faction") != faction_filter:
					continue
				add.call(str(d.get("name", id)), Icons.get_icon("building", 18, pc),
					{"list": "buildings", "fields": {"building": id, "owner": owner}}, "%s\n%s · hp %s" % [id, str(d.get("faction", "")).capitalize(), d.get("hp", "?")])
		"resources":
			for r: Array in [["food", 1500, "Food (small)"], ["food", 2500, "Food (large)"], ["minerals", 1500, "Minerals (small)"],
					["minerals", 2500, "Minerals (large)"]]:
				add.call(r[2], Icons.get_icon("resource", 18, ETheme.INFO if r[0] == "minerals" else Color("#e06a3a")),
					{"list": "resources", "fields": {"resource": r[0], "amount": r[1]}}, "%s node with %d" % [r[0].capitalize(), r[1]])
		"camps":
			for preset in _camp_presets():
				var tip := "%s camp · hero level %d+\n%s" % [str(preset.get("difficulty", "easy")).capitalize(),
					int(preset.get("hero_level", 1)), ", ".join(PackedStringArray(preset.get("structures", []) + preset["units"]))]
				if float(preset.get("respawn", 0.0)) > 0.0:
					tip += "\nRespawns after %ds" % int(preset["respawn"])
				add.call(preset["name"], Icons.get_icon("camp", 18, preset["color"]), {"list": "creep_camp_preset", "fields": preset}, tip)
		"creeps":
			# Neutral creeps by threat class, then level; they join the camp you drop
			# them in (owner is always neutral). Hazards are raid events, listed last.
			var creeps: Array = []
			for id: String in repo.ids("unit"):
				var d: Dictionary = repo.get_data("unit", id)
				if d.get("faction") == "neutral":
					creeps.append(d)
			var class_order := ["bug", "plant", "fungus", "swamp", "soil", "predator", "parasite", "hazard"]
			var cls_of := func(d: Dictionary) -> String: return str(d.get("creep", {}).get("threat_class", "bug"))
			creeps.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return [class_order.find(cls_of.call(a)), int(a.get("level", 1)), str(a["id"])] \
					< [class_order.find(cls_of.call(b)), int(b.get("level", 1)), str(b["id"])])
			var class_colors := {"bug": ETheme.NEUTRAL_COLOR, "plant": Color("#6fcf5a"), "fungus": Color("#c9a0e0"),
				"swamp": Color("#6f9a8a"), "soil": Color("#b08050"), "predator": Color("#e07040"), "parasite": Color("#d0d040"),
				"hazard": Color("#ff4060")}
			for d: Dictionary in creeps:
				var c: Dictionary = d.get("creep", {})
				var kinds := PackedStringArray()
				for t in ["plant", "fungus", "swamp", "wood", "night_guard", "nature_guardian", "rooted"]:
					if (d.get("tags", []) as Array).has(t):
						kinds.append(t.replace("_", " "))
				var cls: String = cls_of.call(d)
				var tip := "%s%s\n%s%s · threat %s/5\nLevel %s · %s · hp %s · %s%s\nBounty %s · XP %s\n%s\nCounter: %s" % [d["id"],
					" (%s)" % ", ".join(kinds) if not kinds.is_empty() else "", cls.capitalize(), " · BOSS" if c.get("boss", false) else "",
					c.get("threat_level", "?"), d.get("level", "?"), c.get("size", "?"),
					d.get("hp", "?"), d.get("attack", {}).get("kind", "none"),
					" · sleeps at %s" % d["sleeps_at"] if d.has("sleeps_at") else "", JSON.stringify(c.get("bounty", {})), d.get("xp", "?"),
					c.get("tooltip", d.get("description", "")), c.get("counter", "-")]
				add.call("[%s] %s (Lv %s)%s" % [cls, d.get("name", d["id"]), d.get("level", "?"), " ★" if c.get("boss", false) else ""],
					Icons.get_icon("unit", 18, class_colors.get(cls, ETheme.NEUTRAL_COLOR)),
					{"list": "units", "fields": {"unit": d["id"], "owner": -1, "facing": 270.0}}, tip)
		"mercs":
			for id: String in repo.ids("building"):
				var d: Dictionary = repo.get_data("building", id)
				if not d.has("mercenary"):
					continue
				var offers: PackedStringArray = []
				for o: Dictionary in d["mercenary"].get("offers", []):
					offers.append("%s ×%d" % [o["unit"], int(o.get("stock", 1))])
				add.call(str(d.get("name", id)), Icons.get_icon("building", 18, Color("#e0c050")),
					{"list": "buildings", "fields": {"building": id, "owner": -1}},
					"%s\nHire: %s\nPlayers hire with a unit within %s" % [id, ", ".join(offers), d["mercenary"].get("hire_radius", 8.0)])
		"structures":
			# Obstacles first, then spawners, then caches; always neutral.
			var groups := {"obstacle": [], "raid_nest": [], "spawner": [], "cache": []}
			for id: String in repo.ids("building"):
				var d: Dictionary = repo.get_data("building", id)
				if not d.has("destructible"):
					continue
				var dd: Dictionary = d["destructible"]
				var g := "spawner" if dd.has("spawner") else ("obstacle" if d.get("collision", {}).get("blocks_pathing", true) else "cache")
				if (d.get("tags", []) as Array).has("raid_nest"):
					g = "raid_nest"
				groups[g].append(d)
			var colors := {"obstacle": Color("#a08060"), "raid_nest": Color("#ff4060"), "spawner": ETheme.ERROR, "cache": Color("#e0c050")}
			for g: String in ["raid_nest", "obstacle", "spawner", "cache"]:
				for d: Dictionary in groups[g]:
					var dd: Dictionary = d["destructible"]
					var tip := "%s · %s%s\nhp %s · armor %s %s%s%s%s" % [d["id"], g.replace("_", " "),
						"\n%s\nCounter: %s" % [dd.get("tooltip", ""), dd.get("counter", "-")] if dd.has("tooltip") else "", d.get("hp", "?"), d.get("armor", 0),
						d.get("armor_type", "structure"),
						"\nSpawns %d %s every %ss (max %d)" % [dd["spawner"]["count"], dd["spawner"]["unit"], dd["spawner"]["interval"],
							dd["spawner"]["max_alive"]] if dd.has("spawner") else "",
						"\nBounty %s" % JSON.stringify(dd["bounty"]) if dd.has("bounty") else "",
						"\nRegrows after %ss" % dd["respawn"] if float(dd.get("respawn", 0)) > 0 else ""]
					add.call(str(d.get("name", d["id"])), Icons.get_icon("building", 18, colors[g]),
						{"list": "buildings", "fields": {"building": d["id"], "owner": -1}}, tip)
		"tunnels":
			for id: String in repo.ids("building"):
				var d: Dictionary = repo.get_data("building", id)
				if d.has("tunnel"):
					add.call("%s pair" % d.get("name", id), Icons.get_icon("tunnel", 18, Color("#e0a050")),
						{"list": "tunnel", "fields": {"building": id}},
						"Places two linked entrances: click once for each end.\nTravel %ss · %s" % [d["tunnel"].get("travel_time", "?"),
							"unlimited" if int(d["tunnel"].get("capacity", 0)) == 0 else "capacity %d" % d["tunnel"]["capacity"]])
		"doodads":
			for dd: Array in DOODADS:
				var f := {"doodad": dd[0], "facing": 0.0, "scale": 1.0}
				if dd[2]:
					f["blocking"] = true
				add.call(dd[1], Icons.get_icon("doodad", 18, Color("#8fbf6a")), {"list": "doodads", "fields": f},
					"%s%s" % [dd[0], " · blocks pathing" if dd[2] else ""])
		"starts":
			for p in doc.map.players:
				add.call("Player %d start" % (p + 1), Icons.get_icon("start", 18, ETheme.player_color(p)),
					{"list": "start_locations", "fields": {"player": p}}, "Moves player %d's start location" % (p + 1))
		"regions":
			for s: Array in [[8.0, "Region 8×8"], [16.0, "Region 16×16"], [32.0, "Region 32×32"]]:
				add.call(s[1], Icons.get_icon("region", 18, Color("#5aa8ff")),
					{"list": "regions", "fields": {"name": "region_%d" % doc.map.next_object_id(), "w": s[0], "h": s[0]}},
					"Named area for triggers")


## Camp presets: the neutral ones from data/neutral/camp_presets by
## difficulty first, then generated per faction (level 1 = two tier-1
## fighters, level 2 = a tier-2 unit with two tier-1 escorts, level 3 = the
## tier-3 unit with a tier-2).
func _camp_presets() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var colors := {"easy": ETheme.OK, "medium": ETheme.WARN, "hard": ETheme.ERROR, "boss": Color("#b05ae0")}
	var neutral: Array = []
	for id: String in repo.ids("camp_preset"):
		neutral.append(repo.get_data("camp_preset", id))
	var order := ["easy", "medium", "hard", "boss"]
	neutral.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return [order.find(a.get("difficulty")), int(a.get("hero_level", 1)), str(a["id"])] \
			< [order.find(b.get("difficulty")), int(b.get("hero_level", 1)), str(b["id"])])
	for p: Dictionary in neutral:
		var diff := str(p.get("difficulty", "easy"))
		var rules: Dictionary = CAMP_DIFFICULTY.get(diff, CAMP_DIFFICULTY["easy"])
		var preset := {"name": str(p.get("name", p["id"])), "level": rules["level"], "difficulty": diff,
			"hero_level": int(p.get("hero_level", 1)), "preset": p["id"], "units": p["units"],
			"structures": p.get("structures", []),
			"guard_radius": float(p.get("guard_radius", rules["guard"])), "leash_radius": float(p.get("leash_radius", rules["leash"])),
			"color": colors.get(diff, ETheme.OK)}
		if float(p.get("respawn", 0.0)) > 0.0:
			preset["respawn"] = float(p["respawn"])
		out.append(preset)
	for f: String in repo.ids("faction"):
		var tiers := {1: [], 2: [], 3: []}
		for id: String in repo.ids("unit"):
			var d: Dictionary = repo.get_data("unit", id)
			if d.get("faction") != f or (d.get("tags", []) as Array).has("worker") or not d.has("attack"):
				continue
			tiers[int(d.get("tier", 1))].append(id)
		var name_of := func(id: String) -> String: return str(repo.get_data("unit", id).get("name", id))
		if tiers[1].size() > 0:
			out.append({"name": "%s ×2" % name_of.call(tiers[1][0]), "level": 1, "units": [tiers[1][0], tiers[1][0]],
				"guard_radius": 6.0, "color": ETheme.OK})
		if tiers[2].size() > 0 and tiers[1].size() > 0:
			out.append({"name": "%s + escorts" % name_of.call(tiers[2][0]), "level": 2,
				"units": [tiers[2][0], tiers[1][0], tiers[1][-1]], "guard_radius": 7.0, "color": ETheme.WARN})
		if tiers[3].size() > 0:
			var units: Array = [tiers[3][0]]
			if tiers[2].size() > 0:
				units.append(tiers[2][0])
			out.append({"name": "%s lair" % name_of.call(tiers[3][0]), "level": 3, "units": units, "guard_radius": 8.0,
				"color": ETheme.ERROR})
	out.append({"name": "Empty camp", "level": 1, "units": [], "guard_radius": 6.0, "color": ETheme.TEXT_DIM})
	return out


func _on_palette_pick(i: int) -> void:
	if i < 0 or i >= _palette_specs.size():
		return
	var spec := _palette_specs[i].duplicate(true)
	view.set_place_spec(spec)
	view.grab_focus()
	status.emit("Placing %s: click the map" % spec["label"])
