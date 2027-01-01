extends "res://game/recon.gd"
## There is no permanent Vanguard slot. All observers can disappear.
var mobiles := []
var _seen_revision := -1
var _seen_layout := -1
var _visible_sites := []


func reset(side, samples := PackedVector2Array()) -> void:
	_clear_live()
	for b in side.buildings:
		if not b.ready or b.stats.sight <= 0:
			continue
		var reach: float = b.stats.sight
		if b.kind == "hq":
			reach += 35.0 * (b.level - 1) + 295.0 * (Terrain.regional_scale() - 1.0)
		elif b.jobs.has("weapon") and not b.stats.has("spot"):
			reach = maxf(reach, b.stats.range + 110)
		_change(b.pos, reach)
	for i in side.outposts:
		_change(Terrain.CAMPS[i], POST_RADIUS)
	mobiles = side.units.filter(func(u): return not u.inside)
	for i in mobiles.size():
		_sync(i, mobiles[i].pos if samples.is_empty() else samples[i], mobiles[i].sight)
	revision += 1


func advance() -> void:
	var changed := false
	for i in mobiles.size():
		var p: Vector2 = mobiles[i].pos
		if p == _positions[i] or Vector2i(p / CELL) == Vector2i(_positions[i] / CELL):
			continue
		if not changed:
			full_refresh = false
			changed_cells.clear()
			changed = true
		_sync(i, p, mobiles[i].sight)
	if changed:
		_finish_changes()
		revision += 1


func observe(side, enemy, layout: int) -> void:
	if revision != _seen_revision or layout != _seen_layout:
		_seen_revision = revision
		_seen_layout = layout
		_visible_sites.clear()
		for b in enemy.buildings:
			if visible(b.pos):
				_visible_sites.append(b)
		for id in side.scouted.keys():
			if visible(side.scouted[id].pos) and side.game.find(id).is_empty():
				side.scouted.erase(id)
	for b in _visible_sites:
		# Rules and stats are immutable per level. Only live collections
		# need a new copy while a structure stays in sight.
		var copy: Dictionary = b.duplicate()
		for key in ["queue", "progress", "garrison", "links"]:
			copy[key] = b[key].duplicate()
		side.scouted[b.id] = copy
