## An inline yes / no row for the pause menu (surrender): hidden until its
## item is pressed, so a stray click never ends the match.
extends VBoxContainer

const Style = preload("res://scripts/ui/menu_style.gd")


## Adds the row to `box`; `on_yes` runs on the confirm button.
static func build(box: VBoxContainer, question: String, yes_text: String, on_yes: Callable) -> Control:
	var c := new()
	c.name = "Confirm" + yes_text.replace(" ", "")
	c.visible = false
	c.add_theme_constant_override("separation", 8)
	var q := Style.text(question, false, 18)
	q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	q.add_theme_color_override("font_color", Color("ff7a5a"))
	c.add_child(q)
	var row := Style.button_row(c)
	var yes := Style.button(yes_text, on_yes)
	yes.name = "Yes"
	yes.add_theme_color_override("font_color", Color("ff7a5a"))
	var no := Style.button("Cancel", func() -> void: c.visible = false)
	no.name = "No"
	for b: Button in [yes, no]:
		# HUD rule (tools/check_cta.py): HUD buttons never take keyboard focus.
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(150, 44)
		row.add_child(b)
	box.add_child(c)
	return c
