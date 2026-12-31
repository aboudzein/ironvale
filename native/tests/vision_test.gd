extends SceneTree
## Compare every cell against a complete redraw. The reference has no source
## cache, overlap counts, incremental spans or knowledge of changed_cells.
const Terrain = preload("res://game/terrain.gd")
const Recon = preload("res://game/recon.gd")
const HIGHLAND = preload("res://maps/highland-reach.json")
var passed := 0
var failed := 0
var _memory := PackedByteArray()
var _last := PackedByteArray()
var _revision := 0


func _initialize() -> void:
	_transitions()
	_random_walk()
	Terrain.use_map(Terrain.decode(HIGHLAND.data))
	_mass_overlap()
	_large_rebuild()
	print("Vision: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _check(ok: bool, message: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(message)


func _fresh() -> Recon:
	var intel := Recon.new()
	_memory.resize(intel.width * intel.height)
	_memory.fill(Recon.UNKNOWN)
	_last = _memory.duplicate()
	_revision = 0
	return intel


func _draw(layer: PackedByteArray, width: int, height: int, pos: Vector2, reach: float) -> void:
	var center := pos / Recon.CELL - Vector2(0.5, 0.5)
	var r := reach / Recon.CELL
	var top := maxi(0, ceili(center.y - r * Terrain.ASPECT))
	var bottom := mini(height - 1, floori(center.y + r * Terrain.ASPECT))
	for y in range(top, bottom + 1):
		var dy := (y - center.y) / Terrain.ASPECT
		var dx := sqrt(maxf(0, r * r - dy * dy))
		var left := maxi(0, ceili(center.x - dx))
		var right := mini(width - 1, floori(center.x + dx))
		for x in range(left, right + 1):
			layer[y * width + x] = 0
			_memory[y * width + x] = Recon.MEMORY


func _verify(intel: Recon, tank: Vector2, units: Array, label: String, full := false, stations := []) -> void:
	var expected := _memory.duplicate()
	_draw(expected, intel.width, intel.height, tank, Recon.SCOUT_RADIUS)
	for source: Dictionary in stations + units:
		_draw(expected, intel.width, intel.height, source.pos, source.sight)
	_revision += 1
	_check(intel.revision == _revision and intel.full_refresh == full, label + " refresh cadence")
	_check(intel.coverage == expected, label + " visibility")
	_check(intel.explored() == _memory, label + " saved exploration")
	if full:
		_check(intel.changed_cells.is_empty(), label + " full paint has a redundant patch")
	else:
		var valid := true
		for i in intel.changed_cells:
			if i < 0 or i >= expected.size() or _last[i] == expected[i]:
				valid = false  # Out of bounds, unchanged, or already applied.
				break
			_last[i] = expected[i]
		_check(valid and _last == expected, label + " patch must reconstruct the redraw exactly once")
	_last = expected


func _transitions() -> void:
	var intel := _fresh()
	var tank := Vector2(41.25, 68.5)
	var units := [
		{"pos": Vector2(961, 821), "sight": 280.0},
		{"pos": Vector2(1910, 1485), "sight": 450.0},
		{"pos": Terrain.WORLD, "sight": 310.0},
	]
	intel.rebuild([], [], tank, units)
	_verify(intel, tank, units, "Initial reveal", true)
	_check(intel.visible(Terrain.WORLD) and not intel.known(Vector2(-1, 0)), "World edges")
	units[0].pos += Vector2(18.75, 17.25)
	tank.x += 14.25
	intel.scout(tank, units)
	_check(intel.revision == _revision and intel.coverage == _last, "Within-cell motion must wait")
	units[1].pos.y += Recon.CELL
	intel.scout(tank, units)
	_verify(intel, tank, units, "One crossing commits all fractional centers")
	var patch := intel.changed_cells.duplicate()
	intel.scout(tank, units)
	_check(not patch.is_empty() and intel.revision == _revision and intel.changed_cells == patch,
		"Idle calls must retain the latest revision for the renderer")
	units.reverse()
	intel.scout(tank, units)
	_verify(intel, tank, units, "Reordered observers")
	_check(intel.changed_cells.is_empty(), "Exchanging positions cannot change the final visibility")
	units[0].sight = 760.25
	intel.scout(tank, units)
	_verify(intel, tank, units, "Sight upgrade in place")
	units.remove_at(1)
	intel.scout(tank, units)
	_verify(intel, tank, units, "Removal in the middle")
	var saved := intel.explored()
	var bad := saved.duplicate()
	bad[42] = 0
	_check(not intel.restore(bad) and not intel.restore(PackedByteArray()) and intel.explored() == saved,
		"Reject corrupt exploration without partially applying it")
	var post := {"sprite": "radar", "kind": "radar", "pos": Vector2(1890, 1540)}
	var fixed := [{"pos": post.pos, "sight": 450.0}, {"pos": Terrain.CAMPS[0], "sight": Recon.POST_RADIUS}]
	intel.rebuild([post], [0], tank, units)
	_verify(intel, tank, units, "Station and lookout", true, fixed)
	tank = post.pos
	intel.scout(tank, [])
	_verify(intel, tank, [], "Observer over station", false, fixed)
	tank = Vector2.ZERO
	intel.scout(tank, [])
	_verify(intel, tank, [], "Observer leaving station", false, fixed)
	intel.rebuild([], [], tank)
	_verify(intel, tank, [], "Station sold", true)
	_check(intel.restore(saved), "Valid exploration rejected")
	_memory = saved.duplicate()
	saved.fill(Recon.UNKNOWN)
	_check(intel.coverage == _memory, "Restore leaked live observers from the previous mission")
	intel.scout(tank)
	_verify(intel, tank, [], "Reload does not retain observers or newer discoveries", true)
	units = [{"pos": Vector2(1990, 1350), "sight": 0.0}]
	intel.scout(tank, units)
	_verify(intel, tank, units, "A zero-radius observer on a cell center")
	units[0].pos = Vector2(2020, 1340)
	intel.scout(tank, units)
	_verify(intel, tank, units, "A footprint spanning no cell centers")


func _random_walk() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 253946
	var intel := _fresh()
	var tank := Terrain.TANK_START
	var units := []
	for i in 12:
		units.append({"pos": Vector2(500 + 35 * i, 600 + 42 * i), "sight": [500.0, 580.0, 760.0][i % 3]})
	for step in 90:
		# Alternate map-wide jumps and sub-cell offsets with guaranteed refreshes.
		tank.x += 20.25 if step % 2 == 0 else -20.25
		for i in units.size():
			var unit: Dictionary = units[i]
			if (i + step) % 7 == 0:
				unit.pos = Vector2(rng.randf(), rng.randf()) * Terrain.WORLD
			else:
				unit.pos = (unit.pos + Vector2(rng.randf_range(-8, 8), rng.randf_range(-8, 8))).clamp(Vector2.ZERO, Terrain.WORLD)
		if step % 6 == 1:
			units[0].sight = rng.randf_range(5, 840)
		if step % 9 == 3:
			units.reverse()
		intel.scout(tank, units)
		_verify(intel, tank, units, "Seeded step %d" % step, step == 0)


func _mass_overlap() -> void:
	var intel := _fresh()
	var tank := Terrain.TANK_START
	var units := []
	for i in 1000:
		units.append({"pos": Vector2(1010, 1210), "sight": 100.0})
	intel.rebuild([], [], tank, units)
	_verify(intel, tank, units, "1,000 simultaneous observers", true)
	units[0].pos += Vector2(20, 0)
	intel.scout(tank, units)
	_verify(intel, tank, units, "One crossing in a crowd")
	units.resize(2)
	intel.scout(tank, units)
	_verify(intel, tank, units, "Overlapping observers still present")
	intel.scout(tank)
	_verify(intel, tank, [], "Final observer removed")


func _large_rebuild() -> void:
	var intel := _fresh()
	var tank := Terrain.TANK_START
	var units := []
	var post := {"sprite": "radar", "kind": "radar", "pos": Vector2(1250, 1850)}
	var stations := [{"pos": post.pos, "sight": 450.0}, {"pos": Terrain.CAMPS[0], "sight": Recon.POST_RADIUS}]
	# Dense mixed sources with ranges clipped against all four borders,
	# including spans ending exactly one cell past the map.
	for i in 256:
		var pos := Vector2(i % 16, i / 16) * Terrain.WORLD / 15.0
		units.append({"pos": pos, "sight": [500.0, 580.0, 760.0][i % 3]})
	intel.rebuild([post], [0], tank, units)
	_verify(intel, tank, units, "Mixed full map rebuild", true, stations)
	units[0].pos = tank
	units[255].pos = tank
	intel.scout(tank, units)
	_verify(intel, tank, units, "Movement after batched rebuild", false, stations)
	intel.scout(tank, [])
	_verify(intel, tank, [], "Stations after all mobile observers leave", false, stations)
	intel.rebuild([], [], tank)
	_verify(intel, tank, [], "Return to a small rebuild", true)
