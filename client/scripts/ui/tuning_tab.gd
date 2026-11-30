## Options > Tuning: the tuning sliders (tuning_sliders.gd) in a scroll box.
## Saves as it changes (user://settings.cfg [tuning], only keys off 1.0);
## every match launched from the menu then carries them (match_options.gd
## flags), on top of the lobby's Tuning preset.
extends ScrollContainer

const TuningView = preload("res://scripts/tuning_view.gd")
const TuningSliders = preload("res://scripts/ui/tuning_sliders.gd")
const Style = preload("res://scripts/ui/menu_style.gd")

var sliders: TuningSliders
## Settings file (tests point it elsewhere).
var file := ""


static func add_to(tabs: TabContainer, settings_file := "") -> Control:
	var t := new()
	t.name = "Tuning"
	t.file = settings_file
	tabs.add_child(t)
	t.build()
	return t


func build() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 8)
	add_child(box)
	var note := Style.text("Multipliers over the game data for your next matches (1.0 = as designed). "
		+ "The lobby's Tuning preset applies under these.", true, 15)
	if not TuningView.sim_has_tuning():
		note.text += " This build's simulation has no tuning layer yet: values are saved but not used."
	box.add_child(note)
	sliders = TuningSliders.new()
	sliders.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(sliders)
	sliders.build(TuningView.load_overrides(file))
	sliders.changed.connect(func(v: Dictionary) -> void: TuningView.save_overrides(v, file))
