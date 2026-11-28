## BBCode tooltip for a tech map node: name and role, stats, the data
## description, cost and time, what it needs and unlocks, and its live state
## (count, in production, why it is locked). Pure text from the graph.
extends RefCounted

const GraphModel = preload("graph_model.gd")

const KIND_WORDS := {"worker": "Worker", "building": "Building", "step": "Mutation step", "unit": "Unit",
	"hero": "Hero", "upgrade": "Upgrade"}


static func build(g: Dictionary, id: String, st: Dictionary) -> String:
	var n: Dictionary = g["nodes"][id]
	var lines: Array[String] = []
	var role := str(n.get("role", ""))
	var kind: String = KIND_WORDS.get(n["kind"], n["kind"])
	lines.append("[b][color=#ffcf5a]%s[/color][/b]  [color=#a8906a]%s%s · tier %d[/color]" % [n["name"], kind,
		(" · " + role) if not role.is_empty() else "", int(n.get("tier", 1))])
	if n.has("stats"):
		lines.append(str(n["stats"]))
	var desc := str(n.get("description", ""))
	if not desc.is_empty():
		lines.append("[i]%s[/i]" % desc)
	var cost: Dictionary = n.get("cost", {})
	var t := int(n.get("time", 0))
	if not cost.is_empty() or t > 0:
		lines.append("Cost: %s%s" % [GraphModel.cost_text(cost), ("  ·  %ds" % t) if t > 0 else ""])
	if int(n.get("levels", 1)) > 1:
		lines.append("%d levels (cost shown for level 1)" % int(n["levels"]))
	if n.has("needs"):
		lines.append(str(n["needs"]) + "  at " + _name(g, str(n.get("building", ""))))
	if n.has("workers"):
		lines.append("Built by %d workers" % int(n["workers"]))
	var req: Array = n.get("requires", [])
	if not req.is_empty():
		lines.append("Requires: " + ", ".join(req.map(func(r: String) -> String: return _name(g, r))))
	if n.has("slot"):
		lines.append(str(n["slot"]))
	var un: Array = n.get("unlocks", [])
	if not un.is_empty():
		lines.append("Unlocks: " + ", ".join(un.map(func(r: String) -> String: return _name(g, r))))
	lines.append(_state_line(st))
	return "\n".join(lines.filter(func(s: String) -> bool: return not s.is_empty()))


static func _state_line(st: Dictionary) -> String:
	match str(st.get("state", "static")):
		"owned":
			var s := "[color=#6fdc6f]Owned x%d[/color]" % int(st.get("count", 0))
			if int(st.get("making", 0)) > 0:
				s += "  [color=#5ab8ff]+%d in production[/color]" % int(st["making"])
			return s
		"making":
			return "[color=#5ab8ff]In production (%d)[/color]" % int(st.get("making", 0))
		"ready":
			var note := str(st.get("note", ""))
			return "[color=#e8d36a]Available now[/color]" + (("  (%s)" % note) if not note.is_empty() else "")
		"locked":
			return "[color=#c06050]Locked: %s[/color]" % st.get("why", "")
	return ""


static func _name(g: Dictionary, id: String) -> String:
	var n: Dictionary = g["nodes"].get(id, {})
	return str(n.get("name", id.capitalize()))
