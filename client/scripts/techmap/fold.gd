## Collapse / expand of tech map branches, pure over a graph_model graph.
## A node is hidden when every one of its hosts (who builds, trains, hosts
## or yields it) is folded or hidden itself, so folding a building hides
## the steps done there and the units only it leads to. The layout never
## changes: hidden nodes just leave a gap.
##
##   Fold.hidden(graph, {"ant_chitin_forge": true}) -> {"ant_soldier": true, ...}
extends RefCounted

const HOST: Array[String] = ["build", "at", "train", "hire", "research", "output"]


## Ids that have at least one child to fold.
static func foldable(g: Dictionary) -> Dictionary:
	var out := {}
	for e: Dictionary in g["edges"]:
		if HOST.has(e["kind"]):
			out[e["from"]] = true
	return out


static func hidden(g: Dictionary, folded: Dictionary) -> Dictionary:
	var hosts := {}
	for e: Dictionary in g["edges"]:
		if HOST.has(e["kind"]) and e["from"] != e["to"]:
			if not hosts.has(e["to"]):
				hosts[e["to"]] = []
			(hosts[e["to"]] as Array).append(e["from"])
	var out := {}
	if folded.is_empty():
		return out
	var changed := true
	while changed:
		changed = false
		for id: String in hosts:
			if out.has(id):
				continue
			var all_gone := true
			for h: String in hosts[id]:
				if not (folded.has(h) or out.has(h)):
					all_gone = false
					break
			if all_gone:
				out[id] = true
				changed = true
	# A folded node stays visible unless an ancestor fold hides it too.
	return out
