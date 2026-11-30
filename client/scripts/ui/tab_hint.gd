## "Tab: next group" beside the group's tiles while the
## selection has two or more subgroups. Each Tab press counts (saved in
## user://settings.cfg [hints] tab_uses); after USES presses it fades out
## for good: by then the player knows. It only watches the key, never eats
## it (subgroup_tab.gd handles Tab).
extends Label

const Settings = preload("res://scripts/settings.gd")

## Short: it sits beside the group's tiles; Shift+Tab is in the tooltip.
const TEXT := "Tab: next group"
const USES := 5
const SECTION := "hints"
const KEY := "tab_uses"

var g: Node
var uses := 0
## Settings file (tests point it elsewhere).
var file := ""


static func attach(game: Node) -> Control:
	var h := new()
	h.g = game
	game.hud.selection_panel.group_row.add_child(h)
	return h


func _ready() -> void:
	name = "TabHint"
	text = TEXT
	tooltip_text = "Tab: next group   Shift+Tab: previous"
	mouse_filter = Control.MOUSE_FILTER_PASS
	add_theme_font_size_override("font_size", 12)
	add_theme_color_override("font_color", Color("c9a24a"))
	uses = load_uses(file)
	visible = false


static func load_uses(f: String = "") -> int:
	var cfg := ConfigFile.new()
	cfg.load(f if not f.is_empty() else Settings.path)
	return int(cfg.get_value(SECTION, KEY, 0))


func count_use() -> void:
	uses += 1
	var f := file if not file.is_empty() else Settings.path
	var cfg := ConfigFile.new()
	cfg.load(f)
	cfg.set_value(SECTION, KEY, uses)
	cfg.save(f)


## Shown with 2+ subgroups until USES presses; fades over the last one.
func wanted() -> bool:
	return uses < USES and g != null and g.selection.subgroup_types().size() >= 2


func _process(delta: float) -> void:
	visible = wanted() or (modulate.a > 0.02 and uses >= USES and visible)
	if uses >= USES:
		modulate.a = maxf(0.0, modulate.a - delta)
	else:
		modulate.a = 1.0 if uses < USES - 1 else 0.6


func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo and k.physical_keycode == KEY_TAB and wanted():
		count_use()
