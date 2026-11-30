## One colour and one glyph per building role, used everywhere a building
## shows (build buttons, build tabs, the minimap, the selection name icon),
## so a player learns them once:
##   supply      gold     house
##   food        green    leaf      (food drop-off / farm)
##   minerals    blue     crystal   (mineral drop-off / mine)
##   production  red      sword     (trains units)
##   mutation    red      helix     (mutation chambers)
##   tech        purple   star      (upgrade spires, towers that research)
##   defense     steel    shield
##   hero        orange   crown     (altars, hero houses)
##   base        amber    crown on a hall (the main base)
## The role comes from data (BuildingDef.role, tags, produces): see role_of.
extends RefCounted

const GameData = preload("res://sim/game_data.gd")

const COLORS := {"supply": Color("ffcf5a"), "food": Color("7ddc4a"), "minerals": Color("4fb3ff"),
	"production": Color("e8473a"), "mutation": Color("e0506a"), "tech": Color("b06bff"),
	"defense": Color("9fb4c8"), "hero": Color("ff9a3a"), "base": Color("e8a33a"), "": Color("a8906a")}
const NAMES := {"supply": "Supply", "food": "Food", "minerals": "Minerals", "production": "Army",
	"mutation": "Mutation", "tech": "Tech", "defense": "Defense", "hero": "Hero", "base": "Main base"}
const INK := Color(0.05, 0.03, 0.02, 0.9)
## One-line purpose per role, for build button tooltips.
const PURPOSES := {"supply": "Raises your supply cap so you can keep training units.",
	"food": "Food income: workers drop food here or it produces food.",
	"minerals": "Mineral income: workers drop minerals here or it produces minerals.",
	"production": "Trains your army.", "mutation": "Evolves units that walk in.",
	"tech": "Researches upgrades that make your units stronger.",
	"defense": "Defends your base while the army is away.", "hero": "Summons and revives your heroes.",
	"base": "Your main base: workers, drop-off and the tier upgrade."}


## Role key of a building definition (see the table above).
static func role_of(data: GameData, b: GameData.BuildingDef) -> String:
	if b == null:
		return ""
	if b.base_tier > 0 or b.role == "base":
		return "base"
	for u: String in b.produces:
		if data != null and data.heroes.has(u):
			return "hero"
	match b.role:
		"supply":
			return "supply"
		"defense":
			return "defense"
		"upgrade":
			return "tech"
		"mutation":
			return "mutation"
	if b.supply > 0:
		return "supply"
	if b.is_dropoff() or b.role == "economy" or not b.income.is_empty():
		return "minerals" if _minerals(b) else "food"
	if not b.produces.is_empty():
		return "production"
	return "tech" if b.has_tag("upgrade") else ""


static func _minerals(b: GameData.BuildingDef) -> bool:
	var inc: Dictionary = b.income
	if not inc.is_empty():
		return int(inc.get("minerals", 0)) > int(inc.get("food", 0))
	return b.id.contains("mine") or b.id.contains("crystal") or b.id.contains("quarry")


static func color(role: String) -> Color:
	return COLORS.get(role, COLORS[""])


## The role glyph in `r` (any size; drawn at its centre).
static func draw(ci: CanvasItem, r: Rect2, role: String, dim := false) -> void:
	var c := r.get_center()
	var s := minf(r.size.x, r.size.y) / 2.0
	var col := color(role) if not dim else Color("5e5140")
	match role:
		"supply":
			_poly(ci, [c + Vector2(0, -s), c + Vector2(s, -0.1 * s), c + Vector2(0.75 * s, -0.1 * s),
				c + Vector2(0.75 * s, s), c + Vector2(-0.75 * s, s), c + Vector2(-0.75 * s, -0.1 * s),
				c + Vector2(-s, -0.1 * s)], col)
		"food":
			_poly(ci, [c + Vector2(0, -s), c + Vector2(0.7 * s, -0.2 * s), c + Vector2(0.3 * s, 0.7 * s),
				c + Vector2(0, s), c + Vector2(-0.3 * s, 0.7 * s), c + Vector2(-0.7 * s, -0.2 * s)], col)
		"minerals":
			_poly(ci, [c + Vector2(0, -s), c + Vector2(0.6 * s, -0.2 * s), c + Vector2(0.35 * s, s),
				c + Vector2(-0.35 * s, s), c + Vector2(-0.6 * s, -0.2 * s)], col)
		"production":
			ci.draw_line(c + Vector2(-0.8, 0.8) * s, c + Vector2(0.8, -0.8) * s, INK, maxf(3.0, s * 0.55))
			ci.draw_line(c + Vector2(-0.8, 0.8) * s, c + Vector2(0.8, -0.8) * s, col, maxf(1.5, s * 0.3))
			ci.draw_line(c + Vector2(-0.6, 0.0) * s, c + Vector2(0.0, 0.6) * s, col, maxf(1.5, s * 0.3))
		"mutation":
			for k in 2:
				var pts := PackedVector2Array()
				for i in 9:
					var t := float(i) / 8.0
					pts.append(c + Vector2(sin(t * TAU + k * PI) * 0.55 * s, (t * 2.0 - 1.0) * s))
				ci.draw_polyline(pts, col, maxf(1.5, s * 0.25))
		"tech":
			var star: Array = []
			for i in 10:
				var rr := s if i % 2 == 0 else s * 0.45
				star.append(c + Vector2.from_angle(-PI / 2 + i * PI / 5) * rr)
			_poly(ci, star, col)
		"defense":
			_poly(ci, [c + Vector2(-0.8 * s, -0.8 * s), c + Vector2(0.8 * s, -0.8 * s), c + Vector2(0.8 * s, 0.1 * s),
				c + Vector2(0, s), c + Vector2(-0.8 * s, 0.1 * s)], col)
		"hero", "base":
			var y := 0.35 * s if role == "hero" else -0.05 * s
			_poly(ci, [c + Vector2(-s, y), c + Vector2(-s, -0.7 * s), c + Vector2(-0.5 * s, -0.15 * s),
				c + Vector2(0, -s), c + Vector2(0.5 * s, -0.15 * s), c + Vector2(s, -0.7 * s), c + Vector2(s, y)], col)
			if role == "base":
				ci.draw_rect(Rect2(c + Vector2(-0.8 * s, 0.1 * s), Vector2(1.6 * s, 0.9 * s)), col)
		_:
			ci.draw_circle(c, s * 0.5, col)


static func _poly(ci: CanvasItem, pts: Array, col: Color) -> void:
	var p := PackedVector2Array(pts)
	var outline := p.duplicate()
	outline.append(p[0])
	ci.draw_colored_polygon(p, col)
	ci.draw_polyline(outline, INK, 1.2, true)


static var _cache := {}


## role_of by type id, cached (the minimap asks every frame).
static func role_for_type(data: GameData, type_id: String) -> String:
	if not _cache.has(type_id):
		_cache[type_id] = role_of(data, data.buildings.get(type_id)) if data != null else ""
	return _cache[type_id]


## Minimap: the player-coloured square of an own building gets its role
## glyph on top, so bases, houses and towers read apart at a glance.
static func draw_minimap(ci: CanvasItem, data: GameData, e, rect: Rect2, own: bool) -> void:
	if not own:
		return
	var role := role_for_type(data, e.type_id)
	if role.is_empty():
		return
	draw(ci, rect.grow(-1.0) if rect.size.x > 8.0 else rect.grow(1.0), role)


# --- B menu category: the one place data "role" maps to the four tabs ----

## Tab / tag per building: Supply, Mutation, Base, Hero (build_menu.gd,
## the build button tag, the selection panel tag).
const CATEGORIES: Array[String] = ["Supply", "Mutation", "Base", "Hero"]
const CATEGORY_COLORS := {"Supply": Color("ffcf5a"), "Mutation": Color("e0506a"), "Base": Color("9fb4c8"),
	"Hero": Color("ff9a3a")}
## Data role -> category; utility goes by what it does (category_of).
const ROLE_CATEGORY := {"supply": "Supply", "economy": "Supply", "mutation": "Mutation",
	"base": "Base", "upgrade": "Base", "defense": "Base"}
## Utility with an income is Supply-like; heal dens, tunnels, hubs: Base.
const UTILITY_FALLBACK := "Base"


static func category_of(b: GameData.BuildingDef, data: GameData = null) -> String:
	if b == null:
		return ""
	# The main base also summons the first hero: it stays a Base building.
	if b.role == "base" or b.base_tier > 0:
		return "Base"
	if b.has_tag("altar") or b.has_tag("tavern"):
		return "Hero"
	for u: String in b.produces:
		if (data != null and data.heroes.has(u)) or u.begins_with("hero_"):
			return "Hero"
	if ROLE_CATEGORY.has(b.role):
		return ROLE_CATEGORY[b.role]
	return "Supply" if not b.income.is_empty() else UTILITY_FALLBACK


static func category_color(cat: String) -> Color:
	return CATEGORY_COLORS.get(cat, COLORS[""])
