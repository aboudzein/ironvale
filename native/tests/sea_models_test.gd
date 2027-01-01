extends SceneTree
## What a player has to see on a ship, how it lies in the water and goes under, and
## what it may cost to draw.
const Aircraft = preload("res://client/models/aircraft.gd")
const Airframe = preload("res://client/models/airframe.gd")
const Forge = preload("res://client/models/forge.gd")
const Herd = preload("res://client/skirmish/herd.gd")
const Library = preload("res://client/models/library.gd")
const Portraits = preload("res://client/ui/portraits.gd")
const Ships = preload("res://client/models/ships.gd")
const SIDES := {"vale": Forge.BLUE, "cinder": Forge.CRIMSON}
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
	for kind: String in Ships.KINDS:
		for style: String in SIDES:
			_mesh(kind, style)
			_node(kind, style)
		_lie(kind)
		_numbers(kind)
	_hold()
	_ramp()
	_mouths()
	_dive()
	_rows()
	_cards()
	print("Sea models: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed else 0)


## The box around the parts that move in one of these ways, or around everything.
func _box(kind: String, ways := [], amount := -1.0) -> AABB:
	var arrays := Ships.mesh(kind, Forge.BLUE).surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var tags: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var box := AABB()
	var first := true
	for i in points.size():
		if tags[i].y > CONTOUR - 1 or (not ways.is_empty() and roundi(tags[i].y) not in ways) or (amount >= 0.0 and absf(tags[i].x - amount) > 0.01):
			continue
		box = AABB(points[i], Vector3.ZERO) if first else box.expand(points[i])
		first = false
	return box


func _mesh(kind: String, style: String) -> void:
	var label := "%s of %s" % [kind, style]
	var mesh := Ships.mesh(kind, SIDES[style], style)
	_check(mesh == Ships.mesh(kind, SIDES[style], style), label + " is built twice")
	_check(mesh.get_surface_count() == 1, label + " takes more than one draw")
	# The graphics chip compiles a program for each shader and each layout of a mesh.
	var plane := Aircraft.mesh("jet", Forge.BLUE)
	_check(mesh.surface_get_material(0).shader == plane.surface_get_material(0).shader and mesh.surface_get_format(0) == plane.surface_get_format(0), label + " brings a shader of its own")
	var faces := mesh.get_faces()
	_check(faces.size() / 3 < 6500, "%s costs %d triangles" % [label, faces.size() / 3])
	var sound := true
	for i in range(0, faces.size(), 3):
		sound = sound and (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i]).length_squared() > 1e-18
	_check(sound, label + " has broken faces")
	var look := Ships.file(kind)
	var box := _box(kind)
	_check(absf(box.size.x - look.LENGTH) < 0.06 and absf(box.get_center().x) < 0.03 and absf(box.get_center().z) < 0.01, "%s is not as long as it says: %s" % [label, box])
	_check(box.end.y <= look.TALL and box.end.y > look.TALL - 0.06 and box.position.y < -0.02, "%s is not as tall as it says, or has no hull: %s" % [label, box])
	# Its owner's colour covers enough of what the camera sees.
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var tags: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var corners: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var own := 0.0
	var all := 0.0
	for i in range(0, corners.size(), 3):
		var a := points[corners[i]]
		if tags[corners[i]].y > CONTOUR - 1 or roundi(tags[corners[i]].y) == Airframe.Air.CARGO or a.y < 0.0:
			continue
		var normal := (points[corners[i + 2]] - a).cross(points[corners[i + 1]] - a)
		var seen := maxf(normal.y, 0.0) + absf(normal.z) * 0.5
		var color := colors[corners[i]]
		all += seen
		if color.s > 0.6 and absf(wrapf(color.h - SIDES[style].h, -0.5, 0.5)) < 0.05:
			own += seen
	_check(own / all > 0.14, "%s shows %.2f of its owner's colour" % [label, own / all])


func _node(kind: String, style: String) -> void:
	var model := Library.unit(kind, 1, style)
	var body: MeshInstance3D = model.get_node("Body")
	_check(model.get_child_count() == 1 and body.mesh == Ships.mesh(kind, SIDES[style], style), "A %s on a card is another one" % kind)
	_check(body.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, kind + " casts a shadow of its own")
	Library.animate_unit(model, {"speed": 1.0, "turn": 0.3, "aim": 0.7, "open": 0.4, "kick": 0.2, "risen": 0.6, "carry": ["tank"], "health": 0.5, "swell": 0.8}, 4.0, 0.05)
	var want := Ships.motion(kind, 0.7, 0.4, 0.2, 0.6, Ships.hold(["tank"]), 0.5)
	_check(is_equal_approx(body.get_instance_shader_parameter("travel"), want.r) and is_equal_approx(body.get_instance_shader_parameter("recoil"), want.g)
		and is_equal_approx(body.get_instance_shader_parameter("pace"), want.b), "A %s is posed in two different ways" % kind)
	_check(body.transform.is_equal_approx(Ships.lie(kind, 1.0, 0.3, 0.5, 0.0, 0.8, 4.0)), kind + " lies in the water in two different ways")
	# On the slip it grows from the stern, and is whole at the end.
	var before := 100.0
	for i in 20:
		Ships.pose(model, {"built": i / 20.0}, 0.0)
		var built: float = body.get_instance_shader_parameter("travel")
		_check(built >= before and built < 200.0, "The hull of a %s shrinks on the slip" % kind)
		before = built
	Ships.pose(model, {"built": 1.0}, 0.0)
	_check(body.get_instance_shader_parameter("travel") < 1.0, "The hull of a %s is never finished" % kind)
	model.free()


func _numbers(kind: String) -> void:
	var dives := kind == "submarine"
	_check(Ships.motion(kind, 0.0, 0.0, 0.0, 1.0, 0, 1.0) == Color(0, 0, 1 if dives else 0, 0), kind + " fidgets at the quay")
	for i in 16:
		var aim := (i - 8) * PI / 8.0
		var told := Ships.motion(kind, aim, 0.0, 0.0, 1.0, 0, 1.0).r
		_check(told >= 0.0 and told < 1.0 and absf(angle_difference(told * TAU, aim)) < 0.01, "%s looks %.2f instead of %.2f" % [kind, told * TAU, aim])
	for row: Array in [[1.0, 0], [0.67, 0], [0.65, 1], [0.34, 1], [0.32, 2], [0.0, 2]]:
		var told := Ships.motion(kind, 0.0, 0.5, 0.0, 1.0, 0, row[0]).g
		_check(floori(told / 2.0) == row[1] and is_equal_approx(fmod(told, 2.0), 0.5), "%s looks wrong at a health of %.2f" % [kind, row[0]])


func _lie(kind: String) -> void:
	var look := Ships.file(kind)
	_check(Ships.lie(kind, 0.0, 0.0, 1.0, 0.0, 0.0, 3.0) == Transform3D.IDENTITY and Ships.lie(kind, 0.0, 0.0, 1.0, 0.0, 0.0, 9.0) == Transform3D.IDENTITY, kind + " rolls in the harbor")
	_check(Ships.lie(kind, 0.0, 0.0, 1.0, 0.0, 1.0, 3.0) != Ships.lie(kind, 0.0, 0.0, 1.0, 0.0, 1.0, 3.5), kind + " lies still on the open sea")
	_check(Ships.lie(kind, 1.0, 0.2, 0.8, 0.0, 1.0, 3.0) == Ships.lie(kind, 1.0, 0.2, 0.8, 0.0, 1.0, 3.0), kind + " doesn't hold still with the clock")
	var box := _box(kind)
	for i in 60:
		var at := Ships.lie(kind, look.TOP, look.TURN * sin(i), 1.0, 0.0, 1.0, i * 0.37)
		_check((at.basis * Vector3.UP).angle_to(Vector3.UP) < 0.35 and absf(at.origin.y) < 0.02, kind + " capsizes")
	var bow := Vector3(box.end.x, 0, 0)
	var stern := Vector3(box.position.x, 0, 0)
	var before := Ships.lie(kind, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
	for i in range(1, 101):
		var at := Ships.lie(kind, 0.0, 0.0, 0.0, i / 100.0, 0.0, 0.0)
		_check((at * stern).y < (at * bow).y and (at * stern).y < (before * stern).y + 0.001, kind + " doesn't go down by the stern")
		_check((at * bow).distance_to(before * bow) < 0.08, "%s jumps while it sinks, at %d" % [kind, i])
		before = at
	_check((Ships.lie(kind, 0.0, 0.0, 0.0, 0.5, 0.0, 0.0) * bow).y > 0.05, kind + " is gone before anyone has seen it sink")
	var highest := -INF
	for corner in 8:
		highest = maxf(highest, (before * box.get_endpoint(corner)).y)
	_check(highest < 0.0, "%.2f m of a sunken %s still show" % [highest, kind])


## Whoever goes on board is seen there, on a place of their own.
func _hold() -> void:
	var codes := {}
	for a in 3:
		for b in 3:
			for c in 3:
				for d in 3:
					var kinds := [a, b, c, d].map(func(n: int) -> String: return ["", "rifle", "tank"][n])
					while not kinds.is_empty() and kinds[-1] == "":
						kinds.pop_back()
					if "" not in kinds:
						codes[Ships.hold(kinds)] = kinds
	_check(codes.size() == 1 + 2 + 4 + 8 + 16 and codes.keys().max() == 80, "Two loads look the same")
	_check(Ships.hold([]) == 0 and Ships.hold(["rifle", "rifle", "rifle", "rifle", "tank"]) == 40, "A fifth unit got on board")
	var well := _box("lander")
	for place in Ships.PLACES:
		var spot: Vector3 = Ships.points("lander", "hold")[place]
		for who in [1, 2]:
			var box := _box("lander", [Airframe.Air.CARGO], place * 4 + who)
			_check(box.size.y > 0.05 and absf(box.get_center().x - spot.x) < 0.04 and absf(box.get_center().z - spot.z) < 0.02 and absf(box.position.y - spot.y) < 0.02, "Place %d is not where it says" % place)
			_check(well.encloses(box) and absf(box.get_center().z) + box.size.z * 0.5 < 0.165, "Somebody stands in the wall of a Landing Craft")
	for a in 4:
		for b in a:
			_check(not _box("lander", [Airframe.Air.CARGO], a * 4 + 2).intersects(_box("lander", [Airframe.Air.CARGO], b * 4 + 2)), "Two vehicles stand in each other")


func _ramp() -> void:
	var look := Ships.file("lander")
	var shut := _box("lander", [Airframe.Air.HINGE])
	_check(shut.size.y > shut.size.x * 4.0, "The ramp is never closed")
	var top := Vector2(shut.get_center().x, shut.end.y)
	var open: Vector2 = look.HINGE + (top - look.HINGE).rotated(look.DROP)
	var foot: Vector3 = Ships.points("lander", "ramp")[0]
	_check(open.distance_to(Vector2(foot.x, foot.y)) < 0.03 and absf(open.y) < 0.03 and open.x > look.LENGTH * 0.5 + 0.08, "The ramp ends at %s" % open)


## Shots leave the mouths one sees, wherever those look.
func _mouths() -> void:
	var gun := _box("boat", [Airframe.Air.BARREL])
	_check(Ships.muzzle("boat", 0.0, 0.0, 0).distance_to(Vector3(gun.end.x, gun.get_center().y, 0)) < 0.01, "A Patrol Boat fires from somewhere else")
	var aside := Ships.muzzle("boat", PI * 0.5, 0.0, 0)
	_check(aside.z < -0.15 and absf(aside.x - Ships.file("boat").GUN.x) < 0.001, "The shot of a Patrol Boat doesn't turn with its gun")
	var tubes := _box("frigate", [Airframe.Air.RACK])
	var mouths := {}
	for shot in 6:
		var low := Ships.muzzle("frigate", 0.0, 0.0, shot)
		var high := Ships.muzzle("frigate", 0.0, 1.0, shot)
		mouths[low.snapped(Vector3.ONE * 0.001)] = true
		_check(tubes.grow(0.012).has_point(low) and high.y > low.y + 0.08, "A missile leaves from %s, and the tubes are in %s" % [low, tubes])
		_check(Ships.muzzle("frigate", 0.8, 1.0, shot).distance_to(high) > 0.02, "The tubes of a Frigate turn and the missiles don't")
	_check(mouths.size() == 6, "Two missiles leave from the same tube")
	_check(Ships.muzzle("frigate", 0.0, 1.0, 6) == Ships.muzzle("frigate", 0.0, 1.0, 0), "A Frigate runs out of tubes")
	_check(Ships.muzzle("submarine", 0.0, 0.0, 0).y < 0.0 and Ships.muzzle("submarine", 0.0, 0.0, 0).x > 0.38, "A torpedo leaves above the water")


func _dive() -> void:
	var box := _box("submarine")
	var draught: float = Ships.file("submarine").DRAUGHT
	_check(box.end.y < draught, "A periscope gives a submarine away")
	var half := draught * pow(0.5, 1.8)
	_check(box.end.y - half > 0.12 and 0.057 - half < 0.0, "Half risen, a submarine shows more or less than its tower")
	_check(Ships.mesh("submarine", Forge.BLUE).surface_get_material(0).get_shader_parameter("draught") == draught, "A submarine can't dive")
	for kind in ["boat", "lander", "frigate"]:
		_check(Ships.mesh(kind, Forge.BLUE).surface_get_material(0).get_shader_parameter("draught") == 0.0, "A %s dives" % kind)


## Forty ships of both sides are eight draws.
func _rows() -> void:
	var herd := Herd.new()
	root.add_child(herd)
	for i in 40:
		var kind: String = Ships.KINDS[i % 4]
		var style: String = ["vale", "cinder"][i / 4 % 2]
		var stall := Herd.Stall.new([herd.pen_for(Ships.mesh(kind, SIDES[style], style), false)] as Array[Herd.Pen])
		stall.poses[0] = Transform3D(Basis.IDENTITY, Vector3(i, 0, 0)) * Ships.lie(kind, 1.0, 0.2, 1.0, 0.0, 1.0, 3.0)
		stall.motion = Ships.motion(kind, 0.3, 0.0, 0.0, 1.0, 0, 1.0)
		herd.enter(stall)
	herd.finish(3.0)
	_check(herd.count() == 8 and herd.rows() == 40, "40 ships take %d draws" % herd.count())
	var shaders := {}
	for pen: MultiMeshInstance3D in herd.get_children():
		shaders[pen.material_override.shader] = true
		_check(pen.multimesh.use_custom_data and not pen.material_override.shader.code.contains("instance uniform"), "The rows don't pose their ships")
	_check(shaders.size() == 1, "The ships of a fleet need %d shaders" % shaders.size())
	herd.free()


func _cards() -> void:
	var cards := Portraits.new()
	root.add_child(cards)
	for kind: String in Ships.KINDS:
		cards.soldier(kind)
		cards._process(0.0)
		_check(cards.soldier(kind) != null, "No picture of a " + kind)
	cards.free()
