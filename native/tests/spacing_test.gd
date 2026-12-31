extends SceneTree
## Compare full vehicle state against all earlier vehicles after every tick.
const Routes = preload("res://game/navigation.gd")
const Spacing = preload("res://game/spatial/spacing.gd")
const Terrain = preload("res://game/terrain.gd")
const Waves = preload("res://game/waves.gd")
const DT := 1.0 / 60.0
var passed := 0
var failed := 0


func _initialize() -> void:
	for count in [0, 1, Spacing.MIN_SIZE - 1, Spacing.MIN_SIZE, Spacing.MIN_SIZE + 1, 160]:
		_compare("scattered %d" % count, _formation(count, 85.0), DT, 24)
	_compare("overlapping", _formation(96, 3.0), DT, 12)
	_compare("crossing", _crossing(), 0.125, 32)
	_compare("moving and stationary leaders", _boundaries(), 0.5, 4)
	_compare("zero step", _boundaries(), 0.0, 1)
	print("March spacing: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _compare(label: String, actual: Array, dt: float, ticks: int) -> void:
	var expected := actual.duplicate(true)
	for tick in ticks:
		_reference(expected, dt)
		Routes.march(actual, dt)
		if var_to_bytes(actual) != var_to_bytes(expected):
			failed += 1
			push_error("%s diverged at tick %d" % [label, tick])
			return
	passed += 1


# Original pairwise rule, independent of spatial partitioning or traversal order.
func _reference(units: Array, dt: float) -> void:
	units.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.distance < b.distance or (a.distance == b.distance and a.id < b.id))
	for i in units.size():
		var unit: Dictionary = units[i]
		var stride: float = unit.speed * dt * (0.6 if unit.slow > 0 else 1.0)
		unit.slow = maxf(0.0, unit.slow - dt)
		if unit.get("action", "advance") != "advance":
			continue
		for j in i:
			var front: Dictionary = units[j]
			var gap: float = (front.spacing + unit.spacing) * 0.5
			stride = clampf(Terrain.distance(unit.pos, front.pos) - gap, 0.0, stride)
		Routes.advance(unit, unit.path, stride)
		unit.distance -= stride


func _unit(id: int, pos: Vector2) -> Dictionary:
	var unit: Dictionary = Waves.UNITS[["S", "T", "H"][id % 3]].duplicate()
	unit.merge({"id": id, "pos": pos, "path": [pos + Vector2(2400, 0)],
		"distance": 2400.0, "angle": 0.0, "slow": 0.0})
	return unit


func _formation(count: int, separation: float) -> Array:
	var units := []
	for i in count:
		var pos := Vector2(i % 16, floori(i / 16.0)) * separation / Terrain.GROUND
		var unit := _unit(count - i, pos)
		unit.distance -= i % 7
		unit.slow = 0.18 if i % 5 == 0 else 0.0
		unit.action = "deploy" if i % 11 == 0 else "advance"
		if i % 13 == 0:
			unit.speed = 0.0
		units.append(unit)
	return units


func _crossing() -> Array:
	var units := []
	var center := Vector2(5600, 2800)
	for i in 48:
		var offset := Vector2.from_angle(TAU * i / 48.0) * 340.0 / Terrain.GROUND
		var unit := _unit(48 - i, center + offset)
		unit.path = [unit.pos, center + offset * 0.75, center - offset]
		unit.spacing = 10.375 + (i % 4) * 2.5
		unit.speed = 140.75 + i
		units.append(unit)
	return units


func _boundaries() -> Array:
	# The widest vehicle holds position. The fastest starts 730 units away
	# and has to brake even though its 600-unit step alone cannot span the gap.
	var wide := _unit(1, Vector2(1380, 100))
	wide.merge({"speed": 0, "spacing": 320, "action": "aim", "slow": 0.8}, true)
	var fast := _unit(2, Vector2(650, 100))
	fast.merge({"speed": 1200, "spacing": 60}, true)
	# The leader crosses the y cell boundary and finishes its short route.
	# The follower must see its final position, including ground projection.
	var lead := _unit(3, Vector2(3000, 640))
	lead.path = [Vector2(3000, 660), Vector2(3000, 680)]
	var tail := _unit(4, Vector2(3000, 620))
	tail.slow = 0.5
	# Diagonally adjacent cells on opposite sides of the same corner.
	var corner := Vector2(5, 5) * 921.0 / Terrain.GROUND
	var guard := _unit(5, corner + Vector2(32, 24))
	guard.action = "deploy"
	var diagonal := _unit(6, corner - Vector2(32, 24))
	var units := [tail, fast, lead, wide, diagonal, guard]
	for i in Spacing.MIN_SIZE:
		var parked := _unit(7 + i, Vector2(8000, 7500))
		parked.action = "fire"
		units.append(parked)
	return units
