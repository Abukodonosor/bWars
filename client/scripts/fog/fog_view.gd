## Client side of fog of war (docs/FOG.md). Reads the sim's vision API and
## never changes sim state itself: the map reveal goes through
## Command.set_fog, but the client applies it at once (optimistically) so the
## toggle feels instant.
##
## Owns: the full-screen fog mask (fog_overlay.gdshader), ghost markers for
## enemy buildings last seen in fog, the selected unit's vision ring (it
## grows and shrinks with day and night sight) and the "Enemy spotted"
## notices. Entity views, picking, health bars and the minimap ask shows().
extends "res://scripts/fog/fog_view/fog_view_base.gd"


func setup(sim_world: World, player: int, reveal_allowed: bool, fog_settings: RefCounted) -> void:
	world = sim_world
	local_player = player
	allow_reveal = reveal_allowed
	settings = fog_settings
	_reveal = allow_reveal and world.reveal_map
	quality = RenderSettings.current_level
	_build_overlay()
	_build_ring()
	refresh(true)


# --- The toggle (F7 / eye button) ---

## Flips the reveal (when allowed) or the vision ring. Returns the notice to show.
func toggle() -> String:
	if not active():
		return "Fog of war is off for this match"
	if allow_reveal:
		set_reveal(not _reveal)
		return "Fog of war off" if _reveal else "Fog of war on"
	settings.vision_ring = not settings.vision_ring
	settings.save()
	return "Vision range overlay %s (map reveal is not allowed in this match)" % ("on" if settings.vision_ring else "off")


func set_reveal(on: bool) -> void:
	if not allow_reveal:
		return
	_reveal = on
	if issue.is_valid():
		issue.call(Command.set_fog(world.tick, local_player, on))
	settings.reveal = on
	settings.save()
	refresh(true)


## Tooltip and state for the eye button.
func button_state() -> Dictionary:
	var key := FogSettings.TOGGLE_KEY_NAME
	if not active():
		return {"on": false, "enabled": false, "tip": "Fog of war: off for this match"}
	if allow_reveal:
		return {"on": not _reveal, "enabled": true,
			"tip": "Fog of war: %s (%s)\nClick to %s the map" % ["on" if not _reveal else "off", key,
				"reveal" if not _reveal else "hide"]}
	return {"on": settings.vision_ring, "enabled": true,
		"tip": "Vision range overlay: %s (%s)\nMap reveal is off in this match" % ["on" if settings.vision_ring else "off", key]}


# --- Events ---

## Returns notices to show; pings go through `ping` (Callable(Vector3)).
func on_events(events: Array, ping: Callable) -> Array[String]:
	var out: Array[String] = []
	for ev: Dictionary in events:
		match ev["type"]:
			"unit_spotted":
				if ev["player"] != local_player or ev["owner"] < 0 or not ev["first"] or _reveal:
					continue
				if world.vision.allied(local_player, ev["owner"]):
					continue
				if _clock - _last_ping >= PING_GAP and ping.is_valid():
					_last_ping = _clock
					ping.call(EntityViews.to_3d(Vector2i(ev["x"], ev["y"])))
				if _clock - _last_notice >= NOTICE_GAP:
					_last_notice = _clock
					out.append("Enemy spotted")
			"fog_changed":
				if ev["player"] == local_player:
					_reveal = allow_reveal and bool(ev["reveal"])
	return out


# --- Per frame ---

func _process(delta: float) -> void:
	if world == null:
		return
	_clock += delta
	_refresh_left -= delta
	if _refresh_left <= 0.0:
		_refresh_left = REFRESH_SECONDS
		refresh(false)
	if _blend < 1.0:
		_blend = minf(1.0, _blend + delta / BLEND_SECONDS) if FogMask.quality(quality)["animate"] else 1.0
		_mat.set_shader_parameter("blend", _blend)
	_overlay.visible = active() and not _reveal
	_sync_ghosts()


## Rebuilds the mask when the sim's grids or the reveal changed.
func refresh(force: bool) -> void:
	if world == null:
		return
	var v := world.vision
	if not force and v.version == _version and _reveal == _shown_reveal:
		return
	_version = v.version
	_shown_reveal = _reveal
	_states = v.grid_bytes(local_player)
	var q := FogMask.quality(quality)
	var mask := FogMask.grid_to_mask(_states)
	var ds := FogMask.downsample(mask, v.w, v.h, int(q["downsample"]))
	var img := Image.create_from_data(ds["w"], ds["h"], false, Image.FORMAT_R8, ds["bytes"])
	var size := Vector2i(ds["w"], ds["h"])
	if _tex == null or size != _tex_size:
		_tex = ImageTexture.create_from_image(img)
		_prev_tex = ImageTexture.create_from_image(img)
		_tex_size = size
		_blend = 1.0
	else:
		_prev_tex.update(_tex.get_image())
		_tex.update(img)
		_blend = 0.0
	var r := grid_rect()
	_mat.set_shader_parameter("fog_tex", _tex)
	_mat.set_shader_parameter("prev_tex", _prev_tex)
	_mat.set_shader_parameter("blend", _blend)
	_mat.set_shader_parameter("map_rect", Vector4(r.position.x, r.position.y, r.size.x, r.size.y))
	_mat.set_shader_parameter("texel", Vector2(1.0 / size.x, 1.0 / size.y))
	_mat.set_shader_parameter("taps", int(q["taps"]))
	_mat.set_shader_parameter("animate", 1.0 if q["animate"] else 0.0)
	var mm := Image.create_from_data(v.w, v.h, false, Image.FORMAT_RGBA8, FogMask.minimap_overlay(_states))
	if _minimap_tex == null or Vector2i(_minimap_tex.get_width(), _minimap_tex.get_height()) != Vector2i(v.w, v.h):
		_minimap_tex = ImageTexture.create_from_image(mm)
	else:
		_minimap_tex.update(mm)


func _build_overlay() -> void:
	_overlay = MeshInstance3D.new()
	_overlay.name = "FogMask"
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	_overlay.mesh = quad
	_overlay.extra_cull_margin = 16384.0
	_overlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	# After other transparent things (rings) so they sit under the fog edge.
	_mat.render_priority = 10
	_overlay.material_override = _mat
	add_child(_overlay)
