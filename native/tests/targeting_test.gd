extends SceneTree
## A local query must pick the same targets and resolve the same damage as a
## scan of the entire column, even if buckets are visited in a different order.
const Army = preload("res://game/army.gd")
const Catalog = preload("res://game/catalog.gd")
const Combat = preload("res://game/combat.gd")
const Targets = preload("res://game/spatial/targets.gd")
const Terrain = preload("res://game/terrain.gd")
const KINDS := ["scout", "tank", "siege"]
const DT := 1.0 / 60.0
const CENTER := Vector2(1600, 1152)
var passed := 0
var failed := 0


func _initialize() -> void:
	_queries()
	_column_order()
	_army()
	_defenses()
	print("Targeting: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _check(ok: bool, message: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(message)


func _enemy(id: int, pos: Vector2, hp := 200) -> Dictionary:
	return {"id": id, "kind": KINDS[id % 3], "pos": pos, "hp": hp, "slow": 0.0, "distance": float(id)}


func _within(column: Array, center: Vector2, reach: float) -> Array:
	var found := []
	for unit: Dictionary in column:
		if Terrain.distance(center, unit.pos) <= reach:
			found.append(unit)
	return found


func _queries() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8123
	for size in [0, 1, Targets.MIN_SIZE - 1, Targets.MIN_SIZE, 80, 500]:
		var units := []
		for i in size:
			var p := Vector2(rng.randf_range(-800, 4500), rng.randf_range(-200, 2400))
			units.append(_enemy(i, p, 0 if i % 5 == 0 else 80))
		var view := Targets.new(units)
		for i in 48:
			var pos := Vector2(rng.randf_range(-500, 4200), rng.randf_range(-300, 2200))
			var reach: float = [0, 120, 230, 450, 760, 20000][i % 6]
			var after := float(i * 3) if i % 3 == 0 else -INF
			var local := _within(view.candidates(pos, reach), pos, reach)
			var expected := _within(units, pos, reach)
			var first := {}
			for unit in expected:
				if unit.hp > 0 and unit.distance > after:
					first = unit
					break
			_check(local == expected and view.first(pos, reach, after) == first,
					"Wrong candidate order or range at size %d, query %d" % [size, i])


func _pad(units: Array) -> Array:
	for i in 160:
		units.append(_enemy(i + 200, Vector2(8000 + i * 10, 5000)))
	return units


func _column_order() -> void:
	var units := _pad([_enemy(1, CENTER + Vector2(320, 0)), _enemy(2, CENTER - Vector2(2, 0)),
			_enemy(3, CENTER - Vector2(0, 120)), _enemy(4, CENTER)])
	var view := Targets.new(units)
	_check(is_same(view.first(CENTER, 320), units[0]), "An earlier cell beat an inclusive range hit")
	units[0].hp = 0
	_check(is_same(view.first(CENTER, 320), units[1]), "Target HP was cached at the start of the tick")
	_check(is_same(view.first(CENTER, 320, 2.0), units[2]), "A chain revisited the same distance")
	_check(is_same(view.first(CENTER, 0), units[3]), "Point query missed an exact center")
	_check(view.candidates(CENTER, 320).size() < units.size(), "Local lookup still returns all distant units")
	# A new phase must rebuild the view after units move, sort and reinforce.
	units[1].pos = Vector2.ZERO
	units.reverse()
	var arrival := _enemy(500, CENTER)
	units.push_front(arrival)
	_check(is_same(Targets.new(units).first(CENTER, 320), arrival), "Stale column order after reinforcements")


func _army() -> void:
	var army := Army.new()
	var enemies := []
	for i in 150:
		var pos := Vector2((i % 15) * 141 + 100, (i / 15) * 97 + 100)
		army.units.append(Army._make(KINDS[i % 3], i, pos, 0.0, 1 + i % 3))
		enemies.append(_enemy(i, pos + Vector2(-60, 35), 60 + (i % 7) * 52))
	var direct := army.units.duplicate(true)
	var expected := enemies.duplicate(true)
	for tick in 155:
		var shots := []
		var reference := []
		army.step(DT, true, enemies, shots)
		for unit in direct:
			unit.cooldown = maxf(0.0, unit.cooldown - DT)
			if unit.cooldown > 1e-10:
				continue
			for target in expected:
				if target.hp <= 0 or Terrain.distance(unit.pos, target.pos) > unit.range:
					continue
				target.hp -= unit.damage
				unit.cooldown = unit.interval
				if unit.splash > 0:
					for other in expected:
						if not is_same(target, other) and Terrain.distance(target.pos, other.pos) <= unit.splash:
							other.hp -= roundi(unit.damage * 0.5)
				reference.append({"type": "shot", "kind": "tank", "site": unit.id, "from": unit.pos, "to": target.pos})
				break
		_check(enemies == expected and army.units == direct and shots == reference, "Army drift at tick %d" % tick)


func _defenses() -> void:
	# Adding distant targets switches from direct scans to local queries.
	# Both columns must produce identical shots, salvos, impacts and slowdowns.
	var catalog := Catalog.create({})
	var buildings := []
	for kind in ["hq", "barrage", "gatling", "mortar", "tesla", "cannon", "missile"]:
		buildings.append(Catalog.structure(catalog[kind], kind, CENTER))
	var enemies := []
	for i in 18:
		enemies.append(_enemy(i, CENTER + Vector2((1 if i % 2 == 0 else -1) * (50 + i * 30), 8), 350))
	var expanded := _pad(enemies.duplicate(true))
	var guns := buildings.duplicate(true)
	var tank := {"pos": CENTER, "moving": false, "angle": 0.0}
	var escort := tank.duplicate()
	var reference := Combat.new()
	var indexed := Combat.new()
	var detected := func(p: Vector2) -> bool: return p.x < CENTER.x
	for tick in 190:
		var a := []
		var b := []
		reference.step(DT, tank, buildings, enemies, a, detected)
		indexed.step(DT, escort, guns, expanded, b, detected)
		_check(a == b and enemies == expanded.slice(0, enemies.size()) and tank == escort
				and buildings == guns and reference._missiles == indexed._missiles, "Defense drift at tick %d" % tick)
