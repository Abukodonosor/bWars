## Procedural animation for the insect models, posing the bones of one
## skinned mesh (see skin_builder.gd). No baked clips.
##
## Ground units walk with planted feet: each foot is pinned to the ground
## while in stance and swings to a predicted landing spot, then a two-bone IK
## (femur/tibia, tarsus held at a fixed angle) bends the leg to reach it. So
## feet never skate, whatever speed or turn rate the sim produces. Legs work
## in two alternating groups (ant tripod, spider alternating tetrapod).
##
## Motion is read from the node's own movement (auto_speed): the client only
## moves and turns the model from interpolated sim state, the rig derives
## velocity, acceleration and turn rate from that. With auto_speed off it
## walks on a virtual treadmill at `move_speed` (gallery turntables).
##
## Actions, callable by the client from sim state:
##   set_windup(amount 0..1, kind)  attack wind-up held while cooling down
##   strike(kind)                   the hit itself, then recover
##   hit(from_dir, strength)        flinch away from a blow, flash
##   die() -> seconds               collapse, twitch, dissolve; then free it
## kind is "melee" or "ranged" ("" = the unit's default).
## Forward is -Z, up is +Y, origin on the ground.
extends "res://scripts/models/insect_rig/rig_body.gd"


## Call once after the builder registered bones and legs.
func finalize() -> void:
	_rest.clear()
	for i in skeleton.get_bone_count():
		_rest.append(skeleton.get_bone_rest(i))
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_time = rng.randf() * 10.0
	_temper = rng.randf_range(0.75, 1.3)
	_fidget_next = rng.randf_range(1.0, 5.0)
	_twitch_seed = rng.randf() * 100.0
	for leg in legs:
		leg.foot = leg.rest_foot
		leg.lift = leg.rest_foot
	_pose(0.0)


## Model-factory hook: recolour team accents after instancing.
func set_team_color(color: Color) -> void:
	Mat.retint(self, color)


## `amount` is the sim windup's progress (0..1). With `duration` (the sim's
## windup seconds) the strike motion is placed at the end of the windup so
## the lunge peaks exactly on the sim's hit event.
func set_windup(amount: float, kind := "", duration := 0.0) -> void:
	_windup_target = clampf(amount, 0.0, 1.0)
	if amount > 0.0:
		_windup_kind = kind if kind != "" else default_kind
	if duration > 0.0:
		_windup_dur = duration
		_windup = _windup_target   # follow the sim exactly, no easing lag
	elif amount <= 0.0:
		_windup_dur = 0.0


func strike(kind := "") -> void:
	_strike_kind = kind if kind != "" else (_windup_kind if _windup > 0.2 else default_kind)
	_strike = 1.0
	# The lunge already played inside a timed windup: the hit event is the
	# peak, so go straight into recovery. Otherwise play the whole strike.
	_strike_t = float(_timing().strike) if _pre_s > 0.6 else 0.0
	_since_shot = 0.0
	if siege or _strike_kind == "ranged":
		_muzzle_puff()
	_pre_s = 0.0
	_windup_target = 0.0
	_windup = 0.0
	_windup_dur = 0.0


## Hook for the client: "windup" holds the wind-up, "strike" plays the hit
## on the damage frame (then recovers), "cancel" drops the wind-up.
func play_attack(kind := "", phase := "strike") -> void:
	match phase:
		"windup": set_windup(1.0, kind)
		"cancel": set_windup(0.0)
		_: strike(kind)


## Hook for abilities: "start" channels (rise, forelegs up), "cast" releases.
## Called as play_cast(kind) by the spell VFX manager (starts the cast) and
## as play_cast(ability, phase) by combat_fx.
func play_cast(_ability := "", phase := "start") -> void:
	if phase == "start":
		_cast_target = 1.0
	else:
		_cast_target = 0.0
		_cast_release = 0.0


## Work gesture from the worker's sim state: "gather_minerals",
## "gather_food", "build", "repair", "drop" (one-shot hop at a drop-off) or
## "" to stop. Plays while the unit stands still; walking fades it out.
func play_work(kind := "") -> void:
	if kind == "drop":
		_drop_t = 0.0
		if _last_cargo == "food" and food_look != "":
			FoodLooks.delivery(self)
		return
	if kind != _work:
		_work = kind
		_work_ph = randf()   # staggered: a crew never moves in lockstep


func work_kind() -> String:
	return _work


## Whether this unit has a gesture for `kind` (tests, tools).
func has_work(kind: String) -> bool:
	return WorkAnims.has(kind) and WorkAnims.registered(kind, work_style)


## Shows what the worker carries: "minerals" (a crystal shard) or "food"
## (a bundle), sized by `amount`; "" or 0 hides it. Ants hold it in the
## mandibles, spiders and bees on the back. Carrying makes the walk heavier.
func set_cargo(kind := "", amount := 0) -> void:
	if kind == _cargo_kind and amount == _cargo_amount:
		return
	_cargo_kind = kind
	_cargo_amount = amount
	if kind != "":
		_last_cargo = kind
	var shown := kind != "" and amount > 0
	if shown and _cargo_node == null and skeleton != null:
		var mount := BoneAttachment3D.new()
		mount.name = "CargoMount"
		skeleton.add_child(mount)
		mount.bone_name = "Head" if work_style == "ant" and skeleton.find_bone("Head") >= 0 else "Body"
		_cargo_node = MeshInstance3D.new()
		_cargo_node.name = "Cargo"
		mount.add_child(_cargo_node)
	if _cargo_node == null:
		return
	_cargo_node.visible = shown
	if not shown:
		return
	var own_food := kind == "food" and food_look != ""
	_cargo_node.mesh = FoodLooks.cargo_mesh(food_look) if own_food else _cargo_mesh(kind)
	_cargo_node.material_override = FoodLooks.cargo_mat(food_look) if own_food else _cargo_mat(kind)
	var s := 0.7 + 0.5 * clampf(amount / 10.0, 0.0, 1.0)
	var at := Vector3(0, -0.04, -0.42) if work_style == "ant" else Vector3(0, 0.16, 0.12)
	_cargo_node.transform = Transform3D(Basis.from_scale(Vector3.ONE * s), at)


func cargo() -> Dictionary:
	return {"kind": _cargo_kind, "amount": _cargo_amount,
		"visible": _cargo_node != null and _cargo_node.visible}


static func _cargo_mesh(kind: String) -> Mesh:
	if not _cargo_meshes.has(kind):
		if kind == "minerals":
			_cargo_meshes[kind] = KitW.crystal(0.06, 0.16, 6)
		else:
			_cargo_meshes[kind] = KitW.ellipsoid(Vector3(0.08, 0.07, 0.09), Callable(), 0.8, 8, 10)
	return _cargo_meshes[kind]


static func _cargo_mat(kind: String) -> Material:
	if not _cargo_mats.has(kind):
		_cargo_mats[kind] = Mat.glow(Color(0.25, 0.7, 1.0), 0.4, {"base_color": Color(0.1, 0.45, 0.85), "roughness": 0.1}) \
				if kind == "minerals" else Mat.chitin(Color(0.6, 0.15, 0.2), Color.WHITE, 0.0, {"roughness": 0.3, "clearcoat": 0.8,
				"pitting": 0.6, "pit_scale": 30.0, "translucency": 0.5})
	return _cargo_mats[kind]


## Cast cancelled or channel ended (spell VFX manager): drop the pose.
func stop_cast() -> void:
	_cast_target = 0.0


## How hard this unit's hits knock the victim (attack_anims impact).
func attack_impact() -> float:
	return float(_timing().get("impact", 1.0))
