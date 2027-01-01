extends SceneTree
## The yard under a base is derived from the buildings alone. Anything added and
## taken away again must leave no trace, and a quiet base must cost nothing.
const Grounds = preload("res://client/skirmish/grounds.gd")
const Props = preload("res://client/models/props.gd")
const Forge = preload("res://client/models/forge.gd")
const Camera = preload("res://client/input/camera.gd")
const Terrain = preload("res://game/terrain.gd")
var _passed := 0
var _failed := 0


func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error(message)


func _lot(id: int, pos: Vector2, radius := 80.0, more := {}) -> Dictionary:
	var lot := {"id": id, "pos": pos, "radius": radius, "kind": "district", "style": "vale", "paved": 1.0}
	lot.merge(more, true)
	return lot


func _field(grounds: Grounds, pos: Vector2) -> float:
	var at := Camera.ground(pos) * Grounds.DETAIL
	return grounds._yard[floori(at.z) * grounds._cells.x + floori(at.x)]


func _pieces(grounds: Grounds) -> Array:
	var list := []
	for key in grounds._props:
		var batch: MultiMesh = grounds._props[key].multimesh
		list.append([key, batch.instance_count])
	list.sort()
	return list


func _initialize() -> void:
	var grounds := Grounds.new()
	root.add_child(grounds)
	grounds.setup([])
	var a := Vector2(1400, 1200)
	var close := Vector2(1620, 1200)
	var far := Vector2(2300, 1200)
	var base := [_lot(1, a), _lot(2, close)]
	grounds.present(base)
	_check(_field(grounds, a) >= 1.0, "No yard under a building")
	_check(_field(grounds, (a + close) / 2.0) > 0.5, "Close neighbours should share one yard")
	_check(_field(grounds, Vector2(1950, 1200)) == 0.0, "The yard reached open ground")
	var before := grounds._yard.duplicate()
	var traffic := grounds._traffic.duplicate()
	var pieces := _pieces(grounds)
	_check(pieces.any(func(row): return row[1] > 0), "No equipment beside a finished building")

	# A district further off, a gun and a Union lot come and go again.
	var busy := base + [_lot(3, far, 94.0, {"doors": true}), _lot(4, Vector2(1500, 1420), 58.0, {"guns": true}),
		_lot(5, Vector2(2900, 700), 117.0, {"style": "cinder"})]
	grounds.present(busy)
	_check(_field(grounds, far) >= 1.0 and grounds._slabs.size() == 2, "A new lot or the other side has no yard")
	_check(grounds._traffic != traffic, "Working doors leave no traffic")
	grounds.present(base)
	var drift := 0.0
	for i in before.size():
		drift = maxf(drift, absf(before[i] - grounds._yard[i]) + absf(traffic[i] - grounds._traffic[i]))
	_check(drift < 1e-4, "Removed buildings left %f behind" % drift)
	_check(not grounds._slabs.cinder.visible, "An empty side kept its slab")
	_check(_pieces(grounds).filter(func(row): return row[1] > 0) == pieces.filter(func(row): return row[1] > 0), "Equipment changed after a building left")

	# In play the work is spread over frames. These are gone before their turn comes.
	grounds.present(busy, {}, false)
	_check(not grounds.settled(), "Three new lots were all poured on one frame")
	grounds.present(base, {}, false)
	var frames := 0
	while not grounds.settled() and frames < 200:
		grounds.advance()
		frames += 1
	_check(grounds.settled(), "The ground never came to rest")
	_check(grounds._stamped.size() == base.size(), "A building that was gone before its turn left a yard")
	_check(_pieces(grounds).filter(func(row): return row[1] > 0) == pieces.filter(func(row): return row[1] > 0), "Passing buildings changed the equipment")

	# A site pours its yard as it rises, and a quiet base uploads nothing.
	var site := _lot(6, Vector2(1400, 1500), 80.0, {"paved": 0.25})
	grounds.present(base + [site])
	var partial := _field(grounds, site.pos)
	_check(partial > 0.1 and partial < 0.5, "A new site should be poured in steps")
	site.paved = 0.26
	var key: Variant = grounds._stamped[6].key
	grounds.present(base + [site])
	_check(grounds._stamped[6].key == key, "A tiny change rebuilt the yard")
	site.paved = 1.0
	grounds.present(base + [site])
	_check(_field(grounds, site.pos) >= 1.0, "The finished site is unpaved")
	var start := Time.get_ticks_usec()
	for i in 200:
		grounds.present(base + [site])
	_check(Time.get_ticks_usec() - start < 200 * 1000, "An unchanged base takes too long")
	grounds.present([])
	_check(_field(grounds, a) < 1e-4 and not grounds._slabs.vale.visible, "An empty field kept its yard")

	for kind: String in Props.KINDS:
		var mesh := Props.build(kind, Forge.BLUE)
		var box := mesh.get_aabb()
		_check(mesh.get_faces().size() / 3 < 1400, "%s is too detailed for a small prop" % kind)
		_check(box.size.x < 0.24 and box.size.z < 0.16 and box.position.y > -0.01, "%s would stand in the road" % kind)
	grounds.free()
	print("Ironvale grounds: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed else 0)
