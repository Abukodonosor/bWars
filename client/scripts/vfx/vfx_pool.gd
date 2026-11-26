## Reusable nodes for one effect id. Nodes are created on demand up to the
## effect's cap, built once for the current quality tier, then recycled:
## a finished effect hides and waits here for the next start().
extends RefCounted

const VfxEffect = preload("res://scripts/vfx/vfx_effect.gd")

var effect_id := ""
var cap := 8
var nodes: Array[VfxEffect] = []
## Nodes ever built by this pool (tests check reuse with it).
var created := 0

var _entry: Dictionary
var _script: GDScript
var _parent: Node
var _tier: Dictionary
var _tier_index := 2


func _init(id: String, entry: Dictionary, script: GDScript, parent: Node, tier: Dictionary, tier_index: int) -> void:
	effect_id = id
	cap = maxi(1, int(entry.get("cap", 8)))
	_entry = entry
	_script = script
	_parent = parent
	_tier = tier
	_tier_index = tier_index


## An idle node, a new one while under the cap, or null when all are busy.
func acquire() -> VfxEffect:
	for n in nodes:
		if not n.active:
			return n
	if nodes.size() >= cap:
		return null
	var n: VfxEffect = _script.new()
	n.name = "%s_%d" % [effect_id, nodes.size()]
	n.setup(effect_id, _entry, _tier, _tier_index)
	_parent.add_child(n)
	nodes.append(n)
	created += 1
	return n


## The longest-running active node (to steal when the pool is full).
func oldest_active() -> VfxEffect:
	var best: VfxEffect = null
	for n in nodes:
		if n.active and (best == null or n.serial < best.serial):
			best = n
	return best


func active_count() -> int:
	var c := 0
	for n in nodes:
		if n.active:
			c += 1
	return c


func free_all() -> void:
	for n in nodes:
		n.queue_free()
	nodes.clear()
