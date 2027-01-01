extends SceneTree
## What a player has to see on everything that flies and on the vehicle that shoots
## at it, and what it may cost to draw.
const Aircraft = preload("res://client/models/aircraft.gd")
const Airframe = preload("res://client/models/airframe.gd")
const Bores = preload("res://client/skirmish/bores.gd")
const Coat = preload("res://client/models/coat.gd")
const Forge = preload("res://client/models/forge.gd")
const Herd = preload("res://client/skirmish/herd.gd")
const Library = preload("res://client/models/library.gd")
const Portraits = preload("res://client/ui/portraits.gd")
const SIDES := {"vale": Forge.BLUE, "cinder": Forge.CRIMSON}
const PAD := 0.46
## Moving parts that are only drawn in the air.
const LIGHT := [Airframe.Air.DISC, Airframe.Air.FLAME, Airframe.Air.BEAM]
## Motions from here on belong to the dark line around the same parts.
const CONTOUR := 16
var _passed := 0
var _failed := 0


func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error(message)


func _initialize() -> void:
	for kind: String in Aircraft.KINDS:
		_numbers(kind)
		_lean(kind)
		for style: String in SIDES:
			_mesh(kind, style)
			_node(kind, style)
			_wreck(kind, style)
	_arms()
	_rows()
	_track()
	_cards()
	print("Air models: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed else 0)


func _mesh(kind: String, style: String) -> void:
	var label := "%s of %s" % [kind, style]
	var mesh := Aircraft.mesh(kind, SIDES[style], style)
	_check(mesh == Aircraft.mesh(kind, SIDES[style], style), label + " is built twice")
	_check(mesh.get_surface_count() == 1, label + " takes more than one draw")
	var faces := mesh.get_faces()
	_check(faces.size() / 3 < 5000, "%s costs %d triangles" % [label, faces.size() / 3])
	var sound := true
	for i in range(0, faces.size(), 3):
		sound = sound and (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i]).length_squared() > 1e-18
	_check(sound, label + " has broken faces")
	# On its pad: wings folded, rotors still, nothing that shines.
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var tags: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var pivots: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var box := AABB(Vector3(0, 0.05, 0), Vector3.ZERO)
	var wide := 0.0
	var contour := 0
	for i in points.size():
		var motion := roundi(tags[i].y)
		if motion in LIGHT or motion >= CONTOUR:
			contour += int(motion >= CONTOUR)
			continue
		var at := points[i]
		wide = maxf(wide, absf(at.z))
		if motion == Airframe.Air.WING:
			var arm := Vector2(absf(at.z) - absf(pivots[i].y), at.y - pivots[i].x).rotated(tags[i].x)
			at = Vector3(at.x, pivots[i].x + arm.y, (absf(pivots[i].y) + arm.x) * signf(pivots[i].y))
		box = box.expand(at)
	_check(box.size.x <= PAD + 0.03 and box.size.z <= PAD + 0.03 and absf(box.get_center().x) < 0.03, "%s doesn't fit its pad: %s" % [label, box])
	_check(contour > 300, label + " would melt into a roof of its own colour")
	_check(absf(box.position.y) < 0.004, "%s stands %.3f above its pad" % [label, box.position.y])
	_check(kind != "jet" or wide > box.size.z * 0.85, "The jet has no wings to unfold")
	# Its owner's colour covers enough of what the camera sees.
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var corners: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var own := 0.0
	var all := 0.0
	for i in range(0, corners.size(), 3):
		if roundi(tags[corners[i]].y) in LIGHT or tags[corners[i]].y > CONTOUR - 1:
			continue
		var normal := (points[corners[i + 2]] - points[corners[i]]).cross(points[corners[i + 1]] - points[corners[i]])
		var color := colors[corners[i]]
		all += maxf(normal.y, 0.0)
		if color.s > 0.6 and absf(wrapf(color.h - SIDES[style].h, -0.5, 0.5)) < 0.05:
			own += maxf(normal.y, 0.0)
	_check(own / all > 0.18, "%s shows %.2f of its owner's colour" % [label, own / all])


func _numbers(kind: String) -> void:
	var look := Aircraft.file(kind)
	var parked := Aircraft.motion(kind, 0.0, 0.0, 1.0, 1.0, 3.0)
	_check(parked == Aircraft.motion(kind, 0.0, 0.0, 1.0, 1.0, 77.7), kind + " moves on its pad")
	_check(Aircraft.motion(kind, look.TOP, 0.0, 1.0, 1.0, 3.0) == parked, kind + " starts its engines on the ground")
	_check(Aircraft.motion(kind, 1.0, 1.0, 1.0, 1.0, 3.0) == Aircraft.motion(kind, 1.0, 1.0, 1.0, 1.0, 3.0), kind + " doesn't hold still with the clock")
	_check(Aircraft.motion(kind, 1.0, 1.0, 1.0, 1.0, 3.0).r != Aircraft.motion(kind, 1.0, 1.0, 1.0, 1.0, 3.04).r, kind + " flies on dead engines")
	# A take-off may not jump anywhere, and neither may gaining speed.
	var before := Aircraft.motion(kind, look.TOP * 0.5, 0.0, 1.0, 1.0, 0.0)
	for i in range(1, 101):
		var now := Aircraft.motion(kind, look.TOP * 0.5, i / 100.0, 1.0, 1.0, 0.0)
		_check(now.b - before.b < 0.02 and (i == 1 or floorf(now.r) == floorf(before.r)), "%s jumps at a height of %.2f" % [kind, i / 100.0])
		before = now
	for i in 41:
		var fast := floorf(Aircraft.motion(kind, look.TOP * i / 40.0, 1.0, 1.0, 1.0, 9.99).r) / Airframe.PACES
		_check(absf(fast - i / 40.0) < 0.02, "%s shows %.2f of its speed at %.2f" % [kind, fast, i / 40.0])
	for row: Array in [[1.0, 0], [0.67, 0], [0.65, 1], [0.34, 1], [0.32, 2], [0.0, 2]]:
		var told := Aircraft.motion(kind, 0.0, 1.0, 0.5, row[0], 0.0).g
		_check(floori(told / 2.0) == row[1] and is_equal_approx(fmod(told, 2.0), 0.5), "%s looks wrong at a health of %.2f" % [kind, row[0]])


func _lean(kind: String) -> void:
	var look := Aircraft.file(kind)
	_check(Aircraft.lean(kind, look.TOP, 2.0, 0.0).is_equal_approx(Basis.IDENTITY), kind + " leans on its pad")
	var left := Aircraft.lean(kind, 0.0, look.TURN, 1.0)
	var right := Aircraft.lean(kind, 0.0, -look.TURN, 1.0)
	_check((left * Vector3.FORWARD).y < -0.1 and (right * Vector3.BACK).y < -0.1, kind + " leans out of its turn")
	# The camera looks down at 45 degrees. Nobody may turn into a line.
	_check((left * Vector3.UP).normalized().angle_to(Vector3.UP) < 0.70, kind + " can hardly be seen in a turn")
	var size := Aircraft.lean(kind, 0.0, 0.0, 1.0).get_scale()
	_check(size.is_equal_approx(Vector3.ONE * size.x) and size.x > 1.0, kind + " doesn't come nearer as it climbs")


func _node(kind: String, style: String) -> void:
	var model := Library.unit(kind, 1, style)
	var body: MeshInstance3D = model.get_node("Body")
	_check(model.get_child_count() == 1 and body.mesh == Aircraft.mesh(kind, SIDES[style], style), "A %s on a card is another one" % kind)
	_check(body.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, kind + " casts a shadow of its own")
	Aircraft.fly(model, 1.5, 0.8, 1.0, 4.0)
	Aircraft.arm(model, 0.5)
	Aircraft.hurt(model, 0.5)
	var want := Aircraft.motion(kind, 1.5, 1.0, 0.5, 0.5, 4.0)
	_check(is_equal_approx(body.get_instance_shader_parameter("travel"), want.r) and is_equal_approx(body.get_instance_shader_parameter("recoil"), want.g)
		and is_equal_approx(body.get_instance_shader_parameter("pace"), want.b), "A %s is posed in two different ways" % kind)
	_check(body.basis.is_equal_approx(Aircraft.lean(kind, 1.5, 0.8, 1.0)), kind + " lies in the air in two different ways")
	model.free()


func _wreck(kind: String, style: String) -> void:
	var model := Library.wreck(kind, 1, style)
	_check(model.has_node("Body") and model.has_node("Turret"), "Nothing is thrown clear of a " + kind)
	for part: MeshInstance3D in model.get_children():
		var tags: PackedVector2Array = part.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
		_check(Array(tags).all(func(tag: Vector2) -> bool: return tag == Vector2.ZERO), "A wrecked %s still moves" % kind)
	var coat := Coat.new(model, 1.3, style == "cinder", 7.5, true)
	_check(coat.shells.size() == 2, "A wrecked %s doesn't burn" % kind)
	coat.off()
	model.free()


## A jet shows what is left of its six bombs, a Gunship its eight rockets, and the
## places they leave from are where they hang.
func _arms() -> void:
	for row: Array in [["jet", 6], ["gunship", 8]]:
		var mesh := Aircraft.mesh(row[0], Forge.BLUE)
		var arrays := mesh.surface_get_arrays(0)
		var tags: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var hung := {}
		for i in tags.size():
			if roundi(tags[i].y) == Airframe.Air.STORE:
				var key := snappedf(tags[i].x, 0.0001)
				hung[key] = hung[key].expand(points[i]) if hung.has(key) else AABB(points[i], Vector3.ZERO)
		var limits := hung.keys()
		limits.sort()
		_check(limits.size() == row[1], "A %s carries %d" % [row[0], limits.size()])
		for left in row[1] + 1:
			_check(limits.filter(func(limit: float) -> bool: return limit <= float(left) / row[1]).size() == left, "%d left on a %s don't look like it" % [left, row[0]])
		var places := Aircraft.points(row[0], "arms")
		_check(places.size() == row[1], "A %s drops from %d places" % [row[0], places.size()])
		for i in mini(places.size(), limits.size()):
			# The first to go is the last that is hung up again.
			_check(hung[limits[-1 - i]].grow(0.012).has_point(places[i]), "Number %d of a %s leaves from %s, and hangs in %s" % [i, row[0], places[i], hung[limits[-1 - i]]])


## Sixty of them over a battle are six draws.
func _rows() -> void:
	var herd := Herd.new()
	root.add_child(herd)
	var stalls := []
	for i in 60:
		var kind: String = Aircraft.KINDS[i % 3]
		var style: String = ["vale", "cinder"][i / 3 % 2]
		var stall := Herd.Stall.new([herd.pen_for(Aircraft.mesh(kind, SIDES[style], style), false)] as Array[Herd.Pen])
		stall.poses[0] = Transform3D(Aircraft.lean(kind, 2.0, 0.5, 1.0), Vector3(i, 2, 0))
		stall.motion = Aircraft.motion(kind, 2.0, 1.0, 1.0, 1.0, 5.0)
		herd.enter(stall)
		stalls.append(stall)
	herd.finish(5.0)
	_check(herd.count() == 6 and herd.rows() == 60, "60 aircraft take %d draws" % herd.count())
	for pen: MultiMeshInstance3D in herd.get_children():
		_check(pen.multimesh.use_custom_data and not pen.material_override.shader.code.contains("instance uniform"), "The rows don't pose their aircraft")
		_check(pen.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "A flight of aircraft casts shadows")
	herd.free()


func _track() -> void:
	var tank := Library.unit("tank")
	var hull: AABB = tank.get_node("Body").mesh.get_aabb()
	for style: String in SIDES:
		for level in [1, 2, 3]:
			var model := Library.unit("flaktrack", level, style)
			var label := "A level %d Flak Track of %s" % [level, style]
			_check(["Body", "Turret", "Gear"].all(func(part: String) -> bool: return model.has_node(part)) and model.get_child_count() == 3, label + " isn't a vehicle")
			_check(model.get_node("Body").mesh.get_aabb().size.x < hull.size.x * 0.85, label + " is as long as a Tank")
			var triangles: int = model.get_children().reduce(func(sum: int, part: MeshInstance3D) -> int: return sum + part.mesh.get_faces().size() / 3, 0)
			_check(triangles < 12000, "%s costs %d triangles" % [label, triangles])
			var bores := Bores.of(model.get_node("Turret").mesh)
			_check(bores.size() == 2, "%s has %d barrels" % [label, bores.size()])
			for bore in bores:
				_check(bore.y > bore.x * 1.2, label + " doesn't aim at the sky")
			Library.animate_unit(model, {"aim": 1.1, "walked": 0.4, "speed": 1.0, "shot_age": 0.05}, 2.0, 0.05)
			_check(absf(model.get_node("Turret").rotation.y - 1.1) < 0.001, label + " doesn't turn its guns")
			model.free()
	var first := Library.unit("flaktrack", 1)
	var last := Library.unit("flaktrack", 3)
	_check(first.get_node("Body").mesh != last.get_node("Body").mesh and first.get_node("Turret").mesh != last.get_node("Turret").mesh, "A refit changes nothing")
	for model: Node3D in [tank, first, last]:
		model.free()


func _cards() -> void:
	var cards := Portraits.new()
	root.add_child(cards)
	for kind: String in Aircraft.KINDS + ["flaktrack"]:
		cards.soldier(kind)
		cards._process(0.0)
		_check(cards.soldier(kind) != null, "No picture of a " + kind)
	cards.free()
