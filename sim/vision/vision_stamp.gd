## Vision layer 2 (extends vision_queries.gd): the per-tick update that
## stamps and shifts each source's circle in the count grids.
extends "vision_queries.gd"


# --- Per-tick update ---

## Re-stamps every source whose cell, radius, level, detection or layer
## changed, removes stamps of gone sources, then (every EVENT_INTERVAL ticks)
## emits unit_spotted / unit_lost and refreshes ghost buildings.
func update(force := false) -> void:
	if not enabled:
		return
	var t0 := Time.get_ticks_usec()
	_update(force)
	# Diagnostics only (bench_fog.gd); never hashed or read by the sim.
	cost_usec += Time.get_ticks_usec() - t0
	updates += 1


func _update(force: bool) -> void:
	var stamped := 0
	var refresh: int = world.tick % RADIUS_INTERVAL
	for e: Entity in world._entities:
		if not e.alive or e.kind == Entity.Kind.RESOURCE:
			continue
		# Unmoved sources skip everything; sight radius (day/night) is re-read
		# every RADIUS_INTERVAL ticks, staggered by id.
		if e.position == e.vision_pos and not force and not e.hidden and e.id % RADIUS_INTERVAL != refresh:
			if not e.vision_rec.is_empty():
				stamped += 1
			continue
		var o := e.vision_rec
		if not o.is_empty():
			stamped += 1
		elif not force and e.hidden:
			continue
		e.vision_pos = e.position
		var r := 0 if e.hidden else sight(e)
		var det := 0 if e.hidden else detection(e)
		if r <= 0 and det <= 0:
			if not o.is_empty():
				_unstamp(e.id)
				stamped -= 1
			continue
		var lx := e.position.x - origin.x
		var ly := e.position.y - origin.y
		var cx := clampi(lx / cell, 0, w - 1) if lx >= 0 else 0
		var cy := clampi(ly / cell, 0, h - 1) if ly >= 0 else 0
		var lv := 0 if levels.is_empty() else levels[cy * w + cx]
		var air := 1 if e.air else 0
		var slot := e.owner + 1
		if not o.is_empty() and not force:
			if o[S_CX] == cx and o[S_CY] == cy and o[S_R] == r and o[S_LEVEL] == lv \
					and o[S_DET] == det and o[S_AIR] == air and o[S_SLOT] == slot:
				continue
		var rec := PackedInt32Array([slot, cx, cy, r, lv, det, air])
		if not o.is_empty():
			if not force and o[S_R] == r and o[S_LEVEL] == lv and o[S_DET] == det and o[S_AIR] == air \
					and o[S_SLOT] == slot and absi(o[S_CX] - cx) <= MAX_SHIFT and absi(o[S_CY] - cy) <= MAX_SHIFT:
				# A short move: touch only the cells that changed (circle edges
				# and the always-seen 3x3), not the whole circle twice.
				_shift(o, rec)
				_stamps[e.id] = rec
				e.vision_rec = rec
				continue
			_unstamp(e.id)
		else:
			stamped += 1
		_stamps[e.id] = rec
		e.vision_rec = rec
		_apply(rec, 1)
	if _stamps.size() != stamped:
		# Sources that died or left the world since the last update.
		for id: int in _stamps.keys():
			var e: Entity = world._by_id.get(id)
			if e == null or not e.alive:
				_unstamp(id)
	_event_pass(force)


func _unstamp(id: int) -> void:
	_apply(_stamps[id], -1)
	_stamps.erase(id)
	var e: Entity = world._by_id.get(id)
	if e != null:
		e.vision_rec = PackedInt32Array()


## Adds (sign 1) or removes (sign -1) one source's circle.
func _apply(rec: PackedInt32Array, sign: int) -> void:
	version += 1
	var slot := rec[S_SLOT]
	if slot < 0 or slot >= _slots:
		return
	var base := slot * _n
	var cx := rec[S_CX]
	var cy := rec[S_CY]
	var lv := rec[S_LEVEL]
	var flyer := rec[S_AIR] == 1
	var flat := levels.is_empty()
	if rec[S_R] > 0:
		var spans := _span(rec[S_R])
		var rows := spans.size() - 1
		var gained := 0
		for dy in range(-rows, rows + 1):
			var y := cy + dy
			if y < 0 or y >= h:
				continue
			var half := spans[absi(dy)]
			var x0 := maxi(cx - half, 0)
			var x1 := mini(cx + half, w - 1)
			var row := y * w
			if flat or flyer:
				for x in range(x0, x1 + 1):
					var i := base + row + x
					_vis[i] += sign
					if sign > 0 and _explored[i] == 0:
						_explored[i] = 1
						gained += 1
				if not flat:
					for x in range(x0, x1 + 1):
						_air[base + row + x] += sign
				continue
			var near_row := absi(dy) <= 1
			for x in range(x0, x1 + 1):
				var c := row + x
				var i := base + c
				_air[i] += sign
				if levels[c] <= lv or (near_row and absi(x - cx) <= 1):
					_vis[i] += sign
					if sign > 0 and _explored[i] == 0:
						_explored[i] = 1
						gained += 1
		_explored_count[slot] += gained
	if rec[S_DET] > 0:
		var dspans := _span(rec[S_DET])
		var drows := dspans.size() - 1
		for dy in range(-drows, drows + 1):
			var y := cy + dy
			if y < 0 or y >= h:
				continue
			var half := dspans[absi(dy)]
			var row := base + y * w
			for x in range(maxi(cx - half, 0), mini(cx + half, w - 1) + 1):
				_det[row + x] += sign


## Moves one source's stamp from `o` to `n` (same radius, level, layer,
## owner; centres a few cells apart) by applying only the difference. Gives
## exactly the counts of _apply(o, -1) then _apply(n, 1).
func _shift(o: PackedInt32Array, n: PackedInt32Array) -> void:
	version += 1
	var base := o[S_SLOT] * _n
	var ox := o[S_CX]
	var oy := o[S_CY]
	var nx := n[S_CX]
	var ny := n[S_CY]
	var flat := levels.is_empty()
	var masked := not flat and o[S_AIR] == 0
	var lv := o[S_LEVEL]
	if o[S_R] > 0:
		var spans := _span(o[S_R])
		var rows := spans.size() - 1
		var gained := 0
		for y in range(maxi(mini(oy, ny) - rows, 0), mini(maxi(oy, ny) + rows, h - 1) + 1):
			var ody := absi(y - oy)
			var ndy := absi(y - ny)
			var oa := 1
			var ob := 0
			if ody <= rows:
				oa = maxi(ox - spans[ody], 0)
				ob = mini(ox + spans[ody], w - 1)
			var na := 1
			var nb := 0
			if ndy <= rows:
				na = maxi(nx - spans[ndy], 0)
				nb = mini(nx + spans[ndy], w - 1)
			_cand.clear()
			if oa > ob or na > nb or ob < na or nb < oa:
				for x in range(oa, ob + 1):
					_cand.append(x)
				for x in range(na, nb + 1):
					_cand.append(x)
			else:
				for x in range(mini(oa, na), maxi(oa, na)):
					_cand.append(x)
				for x in range(mini(ob, nb) + 1, maxi(ob, nb) + 1):
					_cand.append(x)
			if masked:
				if ody <= 1:
					for x in range(ox - 1, ox + 2):
						if not _cand.has(x):
							_cand.append(x)
				if ndy <= 1:
					for x in range(nx - 1, nx + 2):
						if not _cand.has(x):
							_cand.append(x)
			var row := y * w
			for x in _cand:
				if x < 0 or x >= w:
					continue
				var oin := x >= oa and x <= ob
				var nin := x >= na and x <= nb
				var c := row + x
				var om := oin
				var nm := nin
				if masked:
					var low := levels[c] <= lv
					om = oin and (low or (ody <= 1 and absi(x - ox) <= 1))
					nm = nin and (low or (ndy <= 1 and absi(x - nx) <= 1))
				var i := base + c
				if om != nm:
					if nm:
						_vis[i] += 1
						if _explored[i] == 0:
							_explored[i] = 1
							gained += 1
					else:
						_vis[i] -= 1
				if not flat and oin != nin:
					_air[i] += 1 if nin else -1
		_explored_count[o[S_SLOT]] += gained
	if o[S_DET] > 0:
		var dspans := _span(o[S_DET])
		var drows := dspans.size() - 1
		for y in range(maxi(mini(oy, ny) - drows, 0), mini(maxi(oy, ny) + drows, h - 1) + 1):
			var ody := absi(y - oy)
			var ndy := absi(y - ny)
			var row := base + y * w
			if ody <= drows:
				for x in range(maxi(ox - dspans[ody], 0), mini(ox + dspans[ody], w - 1) + 1):
					_det[row + x] -= 1
			if ndy <= drows:
				for x in range(maxi(nx - dspans[ndy], 0), mini(nx + dspans[ndy], w - 1) + 1):
					_det[row + x] += 1


## Half widths (in cells) of each row of a circle of fixed radius `r`
## centred on a cell centre: row dy covers cells whose centre is within r.
func _span(r: int) -> PackedInt32Array:
	var cached: Variant = _spans.get(r)
	if cached != null:
		return cached
	var out := PackedInt32Array()
	var rows := r / cell
	for dy in rows + 1:
		var rem := r * r - (dy * cell) * (dy * cell)
		out.append(_isqrt(rem) / cell if rem >= 0 else 0)
	_spans[r] = out
	return out


static func _isqrt(n: int) -> int:
	if n <= 0:
		return 0
	var x := int(sqrt(float(n)))
	while x * x > n:
		x -= 1
	while (x + 1) * (x + 1) <= n:
		x += 1
	return x
