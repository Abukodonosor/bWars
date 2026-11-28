## Fills a techmap_view.gd with the current graph: lanes, layout, one
## NodeView per node at its grid place, routed edges, bands, titles and the
## content extent. Split out of the view to keep both files short; it only
## touches the view's own members.
extends RefCounted

const GameData = preload("res://sim/game_data.gd")
const Fixed = preload("res://sim/fixed.gd")
const Layout = preload("layout.gd")
const Lanes = preload("lanes.gd")
const Geometry = preload("map_geometry.gd")
const EdgeRouter = preload("edge_router.gd")
const Fold = preload("fold.gd")
const NodeView = preload("node_view.gd")


static func build(v: Control) -> void:
	for old: Node in v._views.values():
		old.queue_free()
	v._views.clear()
	var g: Dictionary = v.graph
	var data: GameData = v.data
	v._lanes = Lanes.for_graph(data, g)
	var lay := Layout.compute(g, v._lanes)
	var geo := Geometry.build(lay, NodeView.SIZE)
	var sp: String = v.sides[v.side]["species"]
	var can_fold := Fold.foldable(g)
	for id: String in lay["pos"]:
		var n: Dictionary = g["nodes"][id]
		var nv := NodeView.new()
		var cb := func(t: Texture2D) -> void:
			if is_instance_valid(nv):
				nv.set_picture(t)
		var mid := model_id(n)
		var cls := Lanes.unit_class(data, id) if n["kind"] in ["unit", "hero"] else ""
		nv.setup(n, v._portraits.request(mid, n["kind"], radius(data, mid), sp, cb), str(v._lanes.get(id, "")), cls)
		nv.foldable = can_fold.has(id)
		nv.position = (geo["rects"][id] as Rect2).position
		nv.picked.connect(v.select)
		nv.fold_toggled.connect(v._toggle_fold)
		nv.hovered.connect(v._on_hover)
		v._content.add_child(nv)
		v._views[id] = nv
	var router := EdgeRouter.new()
	router.prepare(geo["rects"], lay["col"], Geometry.CELL, NodeView.SIZE, g["edges"])
	var routes: Array = []
	for e: Dictionary in g["edges"]:
		var ok: bool = geo["rects"].has(e["from"]) and geo["rects"].has(e["to"]) and e["from"] != e["to"]
		routes.append(router.route(e["from"], e["to"]) if ok else {})
	v._canvas.edges = g["edges"]
	v._canvas.routes = routes
	v._canvas.bands = geo["bands"]
	v._canvas.titles = geo["titles"]
	v._extent = geo["extent"]
	v._content.size = v._extent
	v._canvas.size = v._extent
	v._overview.content_size = v._extent


## Steps and upgrades show their building's model (the place it happens).
static func model_id(n: Dictionary) -> String:
	return str(n.get("building", n["id"])) if n["kind"] in ["step", "upgrade"] else n["id"]


static func radius(data: GameData, id: String) -> float:
	if data.units.has(id):
		return float((data.units[id] as GameData.UnitDef).radius) / Fixed.SCALE
	if data.buildings.has(id):
		return float((data.buildings[id] as GameData.BuildingDef).radius) / Fixed.SCALE
	return 1.0
