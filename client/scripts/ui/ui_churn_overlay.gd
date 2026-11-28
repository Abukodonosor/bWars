## F11 debug overlay for UI flicker hunts: per HUD panel, nodes created,
## redraws and container re-sorts per second. A steady panel shows 0 created
## and 0 sorts; anything that rebuilds or re-lays itself out every frame
## stands out at once. Added by hud.gd; hidden and inert (no signals) until
## F11 is pressed the first time.
extends CanvasLayer

const TOGGLE_KEY := KEY_F11

## Debug lines from widgets ("portrait", "tab"), shown under the counts.
static var notes := {}
## Panel name -> root Control (set by hud.gd via track()).
var _panels := {}
var _counts := {}
var _label: Label
var _armed := false
var _window := 0.0


func _ready() -> void:
	layer = 101
	visible = false
	_label = Label.new()
	_label.position = Vector2(12, 170)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", 14)
	_label.add_theme_constant_override("outline_size", 5)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	add_child(_label)


func track(panel_name: String, root: Node) -> void:
	if root != null:
		_panels[panel_name] = root


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo and k.keycode == TOGGLE_KEY:
		visible = not visible
		if visible and not _armed:
			_armed = true
			get_tree().node_added.connect(_on_node_added)
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not visible:
		return
	_window += delta
	if _window < 1.0:
		return
	# Hook new descendants once a second (cheap; only while visible).
	for p: String in _panels:
		_hook(p, _panels[p])
	var lines: Array[String] = ["UI churn per second  [F11]"]
	for p: String in _panels:
		var c: Dictionary = _counts.get(p, {})
		lines.append("%-14s new %3d  draw %4d  sort %3d" % [p, roundi(c.get("new", 0) / _window),
			roundi(c.get("draw", 0) / _window), roundi(c.get("sort", 0) / _window)])
	for n: String in notes:
		lines.append("%-14s %s" % [n, notes[n]])
	_label.text = "\n".join(lines)
	_counts.clear()
	_window = 0.0


func _hook(p: String, n: Node) -> void:
	if not is_instance_valid(n):
		return
	# A meta flag, not is_connected(): bound callables never compare equal.
	if not n.has_meta(&"churn_hooked"):
		n.set_meta(&"churn_hooked", true)
		if n is CanvasItem:
			n.draw.connect(_bump.bind(p, "draw"))
		if n is Container:
			n.sort_children.connect(_bump.bind(p, "sort"))
	for c in n.get_children():
		_hook(p, c)


func _on_node_added(n: Node) -> void:
	if not visible:
		return
	for p: String in _panels:
		var root: Node = _panels[p]
		if is_instance_valid(root) and root.is_ancestor_of(n):
			_bump(p, "new")
			return


func _bump(p: String, what: String) -> void:
	var c: Dictionary = _counts.get(p, {})
	c[what] = int(c.get(what, 0)) + 1
	_counts[p] = c
