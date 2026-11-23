extends Control

signal status(text: String)
signal title_changed

var repo
var history


func setup(r, h) -> void:
	repo = r
	history = h


func refresh() -> void:
	pass


func duplicate_current() -> void:
	pass


func delete_current() -> void:
	pass


func show_first_invalid() -> void:
	pass
