## Pure functions from the sim's visibility grid to texture bytes, so the fog
## mask and the minimap fog are testable without rendering.
##
## Grid states come from Vision.grid_bytes(): 0 unexplored, 1 explored,
## 2 visible, one byte per cell, row-major.
extends RefCounted

const UNEXPLORED := 0
const EXPLORED := 1
const VISIBLE := 2

## Mask values (R8): the shader maps 0 -> black, ~0.5 -> dim grey, 1 -> clear.
const MASK_UNEXPLORED := 0
const MASK_EXPLORED := 128
const MASK_VISIBLE := 255

## Minimap overlay alpha per state (RGBA8, black).
const MINIMAP_UNEXPLORED_ALPHA := 255
const MINIMAP_EXPLORED_ALPHA := 165
## Fog alpha over explored cells (fog_overlay.gdshader explored_alpha).
const EXPLORED_ALPHA := 0.7

## Quality tiers: texture scale divisor, blur taps and animation.
const QUALITY := {
	"low": {"downsample": 2, "taps": 1, "animate": false},
	"med": {"downsample": 1, "taps": 5, "animate": false},
	"high": {"downsample": 1, "taps": 9, "animate": true},
	"ultra": {"downsample": 1, "taps": 9, "animate": true},
}


static func quality(level: String) -> Dictionary:
	return QUALITY.get(level, QUALITY["high"])


static func mask_value(state: int) -> int:
	match state:
		VISIBLE:
			return MASK_VISIBLE
		EXPLORED:
			return MASK_EXPLORED
	return MASK_UNEXPLORED


## One R8 byte per cell.
static func grid_to_mask(states: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(states.size())
	for i in states.size():
		var s := states[i]
		out[i] = MASK_VISIBLE if s == VISIBLE else (MASK_EXPLORED if s == EXPLORED else MASK_UNEXPLORED)
	return out


## Averages `factor` x `factor` blocks (Low quality: a smaller texture).
## Returns {"bytes", "w", "h"}; edge blocks average what exists.
static func downsample(mask: PackedByteArray, w: int, h: int, factor: int) -> Dictionary:
	if factor <= 1:
		return {"bytes": mask, "w": w, "h": h}
	var dw := (w + factor - 1) / factor
	var dh := (h + factor - 1) / factor
	var out := PackedByteArray()
	out.resize(dw * dh)
	for dy in dh:
		for dx in dw:
			var sum := 0
			var n := 0
			for y in range(dy * factor, mini((dy + 1) * factor, h)):
				for x in range(dx * factor, mini((dx + 1) * factor, w)):
					sum += mask[y * w + x]
					n += 1
			out[dy * dw + dx] = sum / maxi(n, 1)
	return {"bytes": out, "w": dw, "h": dh}


## RGBA8 overlay for the minimap: black, opaque where unexplored, dimmed
## where explored, clear where visible.
static func minimap_overlay(states: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(states.size() * 4)
	for i in states.size():
		var s := states[i]
		out[i * 4 + 3] = 0 if s == VISIBLE else (MINIMAP_EXPLORED_ALPHA if s == EXPLORED else MINIMAP_UNEXPLORED_ALPHA)
	return out


## Whether the minimap should draw an entity in a cell of this state:
## units only when visible, buildings and resources once explored (buildings
## in fog are drawn from ghosts instead), own and allied always.
static func minimap_shows(state: int, own: bool, is_unit: bool) -> bool:
	if own:
		return true
	return state == VISIBLE if is_unit else state != UNEXPLORED


## Alpha of the fog over a mask value (0..255): what the shader computes,
## for tests and the minimap legend.
static func fog_alpha(mask: int, explored_alpha: float = EXPLORED_ALPHA) -> float:
	var v := mask / 255.0
	if v <= 0.5:
		return lerpf(1.0, explored_alpha, smoothstep(0.0, 0.5, v))
	return explored_alpha * (1.0 - smoothstep(0.52, 0.98, v))
