## Deterministic left-to-right layout of a graph_model graph: columns by band
## (Workers, Buildings by tier, Mutation steps, Soldiers, Capital and Heroes),
## a second step/unit column pair for chains (Soldier -> Major), rows by the
## mean row of the parents then lane and id. Pure: same graph, same picture.
##
##   var lay := Layout.compute(graph)
##   lay["pos"]["ant_soldier"] -> Vector2(col, row) (grid units, rows centred)
extends RefCounted

const GraphModel = preload("graph_model.gd")

const FIRST_STEP_COL := 4
const MAX_PASSES := 16
## Edges that pull a node right of their source (requires lines do not).
const FLOW: Array[String] = ["at", "input", "output", "train", "hire", "research"]


## {"pos": {id: Vector2}, "cols": n, "rows": n, "titles": {col: title}}.
static func compute(g: Dictionary) -> Dictionary:
	var nodes: Dictionary = g["nodes"]
	var col := _columns(g)
	var by_col := {}
	for id: String in col:
		var c: int = col[id]
		if not by_col.has(c):
			by_col[c] = []
		(by_col[c] as Array).append(id)
	var cols := by_col.keys()
	cols.sort()
	var row := {}
	var tallest := 1
	for c: int in cols:
		var ids: Array = by_col[c]
		var key := {}
		for id: String in ids:
			key[id] = _bary(g, id, row)
		ids.sort_custom(func(a: String, b: String) -> bool:
			if not is_equal_approx(key[a], key[b]):
				return key[a] < key[b]
			var la := _lane(nodes[a])
			var lb := _lane(nodes[b])
			return la < lb or (la == lb and a < b))
		for i in ids.size():
			row[ids[i]] = i
		tallest = maxi(tallest, ids.size())
	var pos := {}
	var titles := {}
	for c: int in cols:
		var ids: Array = by_col[c]
		var off := (tallest - ids.size()) / 2.0
		for id: String in ids:
			pos[id] = Vector2(c, row[id] + off)
		titles[c] = _title(nodes, ids)
	var width := 0
	for c: int in cols:
		width = maxi(width, c + 1)
	return {"pos": pos, "cols": width, "rows": tallest, "titles": titles}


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


## Mean row of already placed parents (flow and requires), -1 when none.
static func _bary(g: Dictionary, id: String, row: Dictionary) -> float:
	var sum := 0.0
	var n := 0
	for e: Dictionary in g["edges"]:
		if e["to"] == id and row.has(e["from"]) and e["kind"] != "build":
			sum += row[e["from"]]
			n += 1
	return sum / n if n > 0 else -1.0


static func _lane(n: Dictionary) -> int:
	var i := GraphModel.ROLE_ORDER.find(str(n.get("role", "")))
	return i if i >= 0 else GraphModel.ROLE_ORDER.size()


static func _title(nodes: Dictionary, ids: Array) -> String:
	var band: String = nodes[ids[0]]["band"]
	if band == GraphModel.BAND_BUILDING:
		return "Buildings T%d" % int(nodes[ids[0]].get("tier", 1))
	if band == GraphModel.BAND_HERO:
		return "Capital" if nodes[ids[0]]["kind"] == "building" else "Heroes"
	return GraphModel.BAND_TITLES.get(band, band)
