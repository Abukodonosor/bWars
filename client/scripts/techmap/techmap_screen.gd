## Main menu entry for the Race Tech Map (no match): loads the data, lists
## every stage 1 race and species, and shows the static tree. Back / Esc
## returns to the menu (main_menu.gd listens to back_requested).
extends Control

signal back_requested

const DataLoader = preload("res://sim/data_loader.gd")
const TechMapView = preload("techmap_view.gd")
const Sources = preload("techmap_sources.gd")


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var data := DataLoader.load_dir(DataLoader.default_data_dir())
	var v := TechMapView.new()
	v.name = "TechMap"
	v.data = data
	v.standalone = true
	v.sides = Sources.sides_for(data)
	add_child(v)
	v.closed.connect(func() -> void: back_requested.emit())
	v.open()
