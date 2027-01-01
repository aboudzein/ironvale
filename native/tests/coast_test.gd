extends SceneTree
const T = preload("res://game/terrain.gd")
const Bay = preload("res://tests/fixtures/bay.json")
const Game = preload("res://game/skirmish/skirmish.gd")
var passed := 0
var failed := 0


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(label)


func _initialize() -> void:
	var old := T.current
	var map := T.parse(JSON.stringify(Bay.data))
	check(not map.has("error") and map == T.decode(Bay.data), "Decode validated bay: " + map.get("error", ""))
	if not failed:
		T.use_map(map)
		_geometry()
		_invalid()
		var g := Game.new({"commander": false})
		check(g.deployment_error == "", "Both sides deploy on the bay: " + g.deployment_error)
	T.use_map(old)
	check(not T.coastal and not T.DEPOSITS and not T.water(T.START[0]) and not T.shore(T.START[0]), "Unset coast on map change")
	check(not T.afloat(T.START[0], 36) and not T.blocked(T.START[0], 40), "Dry land restored")
	print("Coast: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _geometry() -> void:
	check(T.coastal and T.DEPOSITS.size() == 4 and T.DEPOSITS.is_read_only(), "Coastal deposits")
	check(T.water(Vector2(2550, 880)) and not T.water(Vector2(2560, 1820)), "River mouth and island")
	check(not T.water(Vector2(3880, 780)) and not T.afloat(Vector2(3880, 780), 36), "Lake stays unnavigable")
	check(not T.afloat(Vector2(2150, 2580), 36) and not T.afloat(Vector2(3230, 2640), 36), "Reefs obstruct ships")
	check(not T.afloat(Vector2(2020, 3570), 44) and T.afloat(Vector2(2020, 3500), 44), "Sea runs off the map, ships cannot")
	check(not T.water(Vector2(-1, 0)) and not T.afloat(Vector2.INF, 44), "Out of bounds")
	check(T.blocked(Vector2(1740, 1700), 0) and T.blocked(Vector2(1701, 1700), 40), "Shore stops wheels")
	check(T.afloat(Vector2(1780, 1700), 40) and not T.afloat(Vector2(1779, 1700), 40), "Hull clearance")
	check(T.blocked(Vector2(1500, 1700), 241) and not T.afloat(Vector2(1940, 1700), 201), "Large custom radii")
	var west := T.shore(Vector2(1500, 1700))
	check(west.normal == Vector2.RIGHT and west.distance == 240 and west.pos == Vector2(1740, 1700), "Shore position and normal")
	var rng := RandomNumberGenerator.new()
	rng.seed = 12041
	for i in 1500:
		var p := Vector2(rng.randf(), rng.randf()) * T.WORLD
		var nearest := INF
		var wet := false
		for ring in T.current.sea:
			if Geometry2D.is_point_in_polygon(p, PackedVector2Array(ring)):
				wet = not wet
			for j in ring.size():
				var a: Vector2 = ring[j - 1].min(T.WORLD)
				var b: Vector2 = ring[j].min(T.WORLD)
				if a.y == T.WORLD.y and b.y == T.WORLD.y:
					continue
				var q := Geometry2D.get_closest_point_to_segment(p * T.GROUND, a * T.GROUND, b * T.GROUND)
				nearest = minf(nearest, q.distance_to(p * T.GROUND))
		var shore := T.shore(p)
		check(absf(shore.distance - nearest) < 0.01 and T.water(p) == wet, "Bucket matches full outline at %s" % p)
		var r := rng.randf_range(1, 130)
		var clear := nearest >= r and not T.intersects(p, r, T.WORLD, T.obstacles(T.current))
		check(T.afloat(p, r) == (wet and clear) and T.blocked(p, r) == (wet or not clear), "Clearance at %s" % p)
		if shore.pos.y < T.WORLD.y - 1:
			check(T.water(shore.pos + shore.normal / T.GROUND) and not T.water(shore.pos - shore.normal / T.GROUND), "Normal faces sea at %s" % p)


func _invalid() -> void:
	var raw: Dictionary = Bay.data.duplicate(true)
	var line := [[1500, 1100], [3000, 1100], [3200, 1700]]
	for patch in [{"api": 1}, {"api": 1.5}, {"sea": []}, {"sea": [line, line, line, line, line]},
			{"sea": [[[1, 2], [2, 3]]]}, {"sea": [[[-401, 100], [2, 400], [3, 310]]]},
			{"sea": [[line[0], line[1], line[0], line[2]]]}, {"sea": [line, line]},
			{"sea": [[[1500, 900], [3100, 1600], [1500, 1400], [3110, 800]]]},
			{"sea": [line, [[2200, 1000], [2500, 1300], [2800, 1000]]]},
			{"deposits": [[2510, 1880]]}, {"deposits": [[1750, 1800]]},
			{"deposits": [[2000, 1700], [2140, 1700]]}, {"deposits": [[2000, "x"]]}]:
		check(T.parse(JSON.stringify(raw.merged(patch, true))).has("error"), "Reject " + str(patch))
	raw.deposits = []
	raw.sea = [[[1740, 1600], [2020, 1600], [2020, 2500]], [[3300, 1600], [3410, 1600], [3410, 1900]]]
	check("same sea" in T.parse(JSON.stringify(raw)).get("error", ""), "Starts by different seas")
	raw.sea = [[[1740, -30], [1900, -30], [1900, 3800], [1740, 3800]]]
	raw.starts[1] = [2310, 1810]
	check("by land" in T.parse(JSON.stringify(raw)).get("error", ""), "Sea cuts the land route")
