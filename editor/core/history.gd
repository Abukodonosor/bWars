## Undo/redo stack shared by every editor module.
##
## Each step is a pair of callables. Callers record a step after they applied
## the change themselves (do, then push), which keeps live previews (dragging,
## brush strokes) out of the history until the gesture ends.
##
## Steps with the same non-empty merge_key coalesce into one, so typing "250"
## into a field, or nudging a slider, is a single undo step.
extends RefCounted

signal changed

const MAX_STEPS := 200

var _undo: Array[Dictionary] = []
var _redo: Array[Dictionary] = []
## Step count at the last save, for dirty tracking; -1 = unreachable.
var _saved_depth := 0
var _serial := 0


func push(label: String, undo: Callable, redo: Callable, merge_key: String = "") -> void:
	if not merge_key.is_empty() and not _undo.is_empty() and _undo.back()["merge_key"] == merge_key \
			and _undo.size() != _saved_depth:
		_undo.back()["redo"] = redo
	else:
		_serial += 1
		_undo.append({"label": label, "undo": undo, "redo": redo, "merge_key": merge_key, "serial": _serial})
		if _undo.size() > MAX_STEPS:
			_undo.pop_front()
			_saved_depth -= 1
	if _saved_depth > _undo.size():
		_saved_depth = -1
	_redo.clear()
	changed.emit()


## Ends coalescing, so the next push with the same key starts a new step
## (e.g. when a field loses focus).
func break_merge() -> void:
	if not _undo.is_empty():
		_undo.back()["merge_key"] = ""


func undo() -> bool:
	if _undo.is_empty():
		return false
	var step: Dictionary = _undo.pop_back()
	step["undo"].call()
	_redo.append(step)
	changed.emit()
	return true


func redo() -> bool:
	if _redo.is_empty():
		return false
	var step: Dictionary = _redo.pop_back()
	step["redo"].call()
	_undo.append(step)
	changed.emit()
	return true


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


func undo_label() -> String:
	return _undo.back()["label"] if not _undo.is_empty() else ""


func redo_label() -> String:
	return _redo.back()["label"] if not _redo.is_empty() else ""


## Labels oldest first, for the history panel.
func labels() -> PackedStringArray:
	var out: PackedStringArray = []
	for s in _undo:
		out.append(s["label"])
	return out


## Redo labels, next-to-redo first (shown greyed after the current step).
func redo_labels() -> PackedStringArray:
	var out: PackedStringArray = []
	for i in range(_redo.size() - 1, -1, -1):
		out.append(_redo[i]["label"])
	return out


func mark_saved() -> void:
	_saved_depth = _undo.size()
	break_merge()
	changed.emit()


func is_dirty() -> bool:
	return _saved_depth != _undo.size()


func clear() -> void:
	_undo.clear()
	_redo.clear()
	_saved_depth = 0
	changed.emit()
