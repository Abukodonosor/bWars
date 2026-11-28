## Deterministic left-to-right layout of a graph_model graph on an integer
## grid. Columns by band: Workers, Buildings T1..T3, Mutation steps,
## Soldiers, Elite steps, Elites, Capital, Heroes. Buildings sit in swim
## lanes (lanes.gd) that span the building columns; every other column is
## ordered by barycenter sweeps (left-to-right then right-to-left, ties by
## id) and packed near its neighbours. Integer rows keep the half-row
## channels between nodes free for edge routing (edge_router.gd).
##
##   var lay := Layout.compute(graph, Lanes.for_graph(data, graph))
##   lay["pos"]["ant_soldier"] -> Vector2(col, row)
extends RefCounted

const GraphModel = preload("graph_model.gd")
const Lanes = preload("lanes.gd")

const FIRST_STEP_COL := 4
const MAX_PASSES := 16
const SWEEPS := 6
## Edges that pull a node right of their source (requires lines do not).
const FLOW: Array[String] = ["at", "input", "output", "train", "hire", "research"]


## {"pos": {id: Vector2}, "col": {id: int}, "cols", "rows", "titles": {col: title},
##  "bands": [{"lane", "title", "row0", "rows"}], "band_cols": Vector2i(first, last)}.
## `lanes`: {building id: lane}; empty puts every building in "utility".
static func compute(g: Dictionary, lanes: Dictionary = {}) -> Dictionary:
	var nodes: Dictionary = g["nodes"]
	var col := _columns(g)
	var by_col := {}
	for id: String in col:
		var c: int = col[id]
		if not by_col.has(c):
			by_col[c] = []
		(by_col[c] as Array).append(id)
	var cols: Array = by_col.keys()
	cols.sort()
	var nbr := _neighbours(g, col)
	var lane_of := {}
	for c: int in cols:
		for id: String in by_col[c]:
			if _is_lane_node(nodes[id]):
				lane_of[id] = str(lanes.get(id, "utility"))
	var bands := _bands(by_col, lane_of)
	var y := {}
	for c: int in cols:
		(by_col[c] as Array).sort()
		_place(by_col[c], y, lane_of, bands, {})
	for i in SWEEPS:
		var order: Array = cols.duplicate() if i % 2 == 0 else _reversed(cols)
		for c: int in order:
			var want := {}
			for id: String in by_col[c]:
				var b := _bary(nbr[id], col, y, c, i % 2 == 0)
				if b >= 0.0:
					want[id] = b
			_place(by_col[c], y, lane_of, bands, want)
	var pos := {}
	var titles := {}
	var rows := 1
	var width := 0
	for c: int in cols:
		for id: String in by_col[c]:
			pos[id] = Vector2(c, y[id])
			rows = maxi(rows, int(y[id]) + 1)
		titles[c] = _title(nodes, by_col[c], c)
		width = maxi(width, c + 1)
	var band_list: Array = []
	for lane: String in Lanes.ORDER:
		if bands.has(lane):
			band_list.append({"lane": lane, "title": Lanes.TITLES[lane], "row0": bands[lane][0], "rows": bands[lane][1]})
	return {"pos": pos, "col": col, "cols": width, "rows": rows, "titles": titles, "bands": band_list,
		"band_cols": Vector2i(1, 3)}


static func _is_lane_node(n: Dictionary) -> bool:
	return n["band"] == GraphModel.BAND_BUILDING


## Lane -> [first row, height]: as tall as its fullest building column.
static func _bands(by_col: Dictionary, lane_of: Dictionary) -> Dictionary:
	var height := {}
	for c: int in by_col:
		var count := {}
		for id: String in by_col[c]:
			if lane_of.has(id):
				count[lane_of[id]] = int(count.get(lane_of[id], 0)) + 1
		for l: String in count:
			height[l] = maxi(int(height.get(l, 0)), count[l])
	var out := {}
	var row := 0
	for l: String in Lanes.ORDER:
		if height.has(l):
			out[l] = [row, height[l]]
			row += height[l]
	return out


## Orders one column by `want` (barycenters; missing = keep) and gives each
## node an integer row: lane rows for buildings, packed rows for the rest.
static func _place(ids: Array, y: Dictionary, lane_of: Dictionary, bands: Dictionary, want: Dictionary) -> void:
	var key := {}
	for id: String in ids:
		key[id] = float(want.get(id, y.get(id, ids.find(id))))
	ids.sort_custom(func(a: String, b: String) -> bool:
		var la := Lanes.ORDER.find(lane_of.get(a, ""))
		var lb := Lanes.ORDER.find(lane_of.get(b, ""))
		if la != lb:
			return la < lb
		if not is_equal_approx(key[a], key[b]):
			return key[a] < key[b]
		return a < b)
	var in_lane := {}
	var prev := -1
	for id: String in ids:
		if lane_of.has(id):
			var l: String = lane_of[id]
			y[id] = int(bands[l][0]) + int(in_lane.get(l, 0))
			in_lane[l] = int(in_lane.get(l, 0)) + 1
		else:
			y[id] = maxi(maxi(0, roundi(key[id])), prev + 1)
			prev = y[id]
	_settle(ids, y, key, lane_of)


## Packed rows drift down only: slide the run back up toward its wishes.
static func _settle(ids: Array, y: Dictionary, key: Dictionary, lane_of: Dictionary) -> void:
	var free := ids.filter(func(id: String) -> bool: return not lane_of.has(id))
	if free.is_empty():
		return
	var over := 0.0
	for id: String in free:
		over += float(y[id]) - key[id]
	var shift := mini(floori(over / free.size()), int(y[free[0]]))
	if shift > 0:
		for id: String in free:
			y[id] = int(y[id]) - shift


## id -> [[other id, weight]] over every edge (requires count half).
static func _neighbours(g: Dictionary, col: Dictionary) -> Dictionary:
	var out := {}
	for id: String in col:
		out[id] = []
	for e: Dictionary in g["edges"]:
		if not col.has(e["from"]) or not col.has(e["to"]):
			continue
		var w := 0.5 if e["kind"] == "requires" else 1.0
		(out[e["from"]] as Array).append([e["to"], w])
		(out[e["to"]] as Array).append([e["from"], w])
	return out


## Weighted mean row of the neighbours on one side (left when `left`), or
## the node's current row when it has none there.
static func _bary(links: Array, col: Dictionary, y: Dictionary, c: int, left: bool) -> float:
	var sum := 0.0
	var w := 0.0
	for l: Array in links:
		var oc: int = col[l[0]]
		if (left and oc < c) or (not left and oc > c):
			sum += float(y[l[0]]) * l[1]
			w += l[1]
	return sum / w if w > 0.0 else -1.0


static func _reversed(a: Array) -> Array:
	var r := a.duplicate()
	r.reverse()
	return r


static func _columns(g: Dictionary) -> Dictionary:
	var nodes: Dictionary = g["nodes"]
	var col := {}
	for id: String in nodes:
		col[id] = _min_col(nodes[id])
	# Relax: a flow edge puts its target at least one column right.
	for i in MAX_PASSES:
		var changed := false
		for e: Dictionary in g["edges"]:
			if not FLOW.has(e["kind"]) or not col.has(e["from"]) or not col.has(e["to"]):
				continue
			var tn: Dictionary = nodes[e["to"]]
			if tn["band"] == GraphModel.BAND_WORKER or tn["band"] == GraphModel.BAND_BUILDING:
				continue
			var want: int = col[e["from"]] + 1
			if want > int(col[e["to"]]):
				col[e["to"]] = want
				changed = true
		if not changed:
			break
	# Capital and heroes after everything else.
	var last := FIRST_STEP_COL + 1
	for id: String in nodes:
		if nodes[id]["band"] != GraphModel.BAND_HERO:
			last = maxi(last, col[id])
	for id: String in nodes:
		var n: Dictionary = nodes[id]
		if n["band"] == GraphModel.BAND_HERO:
			col[id] = last + (2 if n["kind"] == "hero" else 1)
	return col


static func _min_col(n: Dictionary) -> int:
	match n["band"]:
		GraphModel.BAND_WORKER:
			return 0
		GraphModel.BAND_BUILDING:
			return clampi(int(n.get("tier", 1)), 1, 3)
		GraphModel.BAND_STEP:
			return FIRST_STEP_COL
		GraphModel.BAND_UNIT:
			return FIRST_STEP_COL + 1
	return FIRST_STEP_COL + 2


static func _title(nodes: Dictionary, ids: Array, c: int) -> String:
	var n: Dictionary = nodes[ids[0]]
	match n["band"]:
		GraphModel.BAND_BUILDING:
			return "Buildings T%d" % int(n.get("tier", 1))
		GraphModel.BAND_HERO:
			return "Capital" if n["kind"] == "building" else "Heroes"
		GraphModel.BAND_STEP:
			return "Mutation steps" if c <= FIRST_STEP_COL else "Elite steps"
		GraphModel.BAND_UNIT:
			return "Soldiers" if c <= FIRST_STEP_COL + 1 else "Elites"
	return GraphModel.BAND_TITLES.get(n["band"], n["band"])
