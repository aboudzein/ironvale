extends RefCounted
## Complete Cinder Union buildings, as Arsenal provides the player's. The HQ and
## refinery are original structures. The factory armors the stock assembly hall,
## which keeps its working line. Any other stock sprite is repainted and flagged.
const Arsenal = preload("res://client/models/arsenal.gd")
const Coat = preload("res://client/models/coat.gd")
const Forge = preload("res://client/models/cinder_forge.gd")
const CLOTH = preload("res://client/models/cinder_cloth.gdshader")
const MELT = preload("res://client/models/cinder_melt.gdshader")
const EMBLEM := Forge.EMBLEM
const YAW := Arsenal.YAW
const UP := Vector3.UP
const FAN := Forge.KEEP + Vector3(0, Forge.ROOF + 0.100, 0)

## Foot and free height of each flagpole, then the flag's fly and hoist.
const MASTS := {
	"hq": [Vector3(0.40, 1.29, -0.42), 0.92, Vector2(0.62, 0.36)],
	"refinery": [Vector3(-0.62, 0.09, -0.12), 1.32, Vector2(0.46, 0.27)],
	"factory": [Vector3(0.735, 0.62, -0.02), 0.98, Vector2(0.50, 0.29)],
	"": [Vector3(-0.42, 0.10, -0.42), 1.10, Vector2(0.42, 0.25)],
}

static var _cache := {}
static var _breath := -INF
static var _flag: ShaderMaterial
static var _banner: ShaderMaterial
static var _slag: ShaderMaterial


static func building(sprite: String, level: int) -> Node3D:
	var model: Node3D
	if sprite in ["hq", "refinery"]:
		model = Node3D.new()
		model.name = "Cinder" + sprite.capitalize()
		model.set_meta("sprite", sprite)
	else:
		model = Arsenal.building(sprite, level, Forge.CRIMSON)
		_repaint(model)
	match sprite:
		"hq":
			_part(model, "Body", "citadel", level)
			_part(model, "Slag", "moat", level).material_override = _molten()
			_part(model, "Fan", "fan", level, FAN)
			_part(model, "Guard", "guard", level, FAN + UP * 0.052)
			for i in 4:
				var turn := i * PI * 0.5
				var lip := Basis(UP, turn).z * (0.472 if i % 2 else 0.462)
				_cloth(model, "Banner%d" % i, Forge.KEEP + lip + UP * 1.15, Vector2(0.30, 0.50), turn)
		"refinery":
			_part(model, "Body", "smelter", level)
			_part(model, "Slag", "pour", level).material_override = _molten()
			_part(model, "Skip", "skip", level)
		"factory":
			_part(model, "Plating", "plating", level)
			_part(model, "Slag", "flues", level).material_override = _molten()
			var mark := _part(model, "Mark", "roof_mark", level)
			mark.reparent(model.get_node("RoofC"), false)
			mark.transform = Transform3D.IDENTITY
			for i in 2:
				_cloth(model, "Banner%d" % i, Vector3(-0.739 + i * 1.18, 0.92, 0.748), Vector2(0.17, 0.42))
	_fly(model, MASTS.get(sprite, MASTS[""]))
	animate(model, 0.0)
	return model


## Turn a building made from its own file into the Union's. Its meshes were built
## in crimson. The flag stands clear of the walls unless the file places it.
static func dress(model: Node3D, kind: String) -> void:
	_repaint(model)
	var file: GDScript = model.get_meta("file")
	var mast: Array = file.get_script_constant_map().get("MAST", MASTS[""])
	if mast.is_empty():
		return
	_fly(model, mast)
	# The file describes its parts in its own frame, so undo the stock turn.
	for label in ["Mast", "Flag"]:
		var node: Node3D = model.get_node(label)
		node.transform = Transform3D(Basis(UP, -YAW)) * node.transform
	model.set_meta("sprite", kind)


static func _repaint(model: Node3D) -> void:
	for part: MeshInstance3D in model.get_children():
		part.mesh = Forge.repaint(part.mesh)


static func _fly(model: Node3D, mast: Array) -> void:
	_part(model, "Mast", "mast", 1, mast[0], [mast[1]])
	_cloth(model, "Flag", mast[0] + UP * (mast[1] - mast[2].y * 0.5 - 0.035), mast[2])


static func _part(model: Node3D, label: String, method: String, level: int, at := Vector3.ZERO, args := []) -> MeshInstance3D:
	var key := [method, level, args]
	if not _cache.has(key):
		var piece := Forge.new(level)
		piece.callv(method, args)
		_cache[key] = piece.finish()
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = _cache[key]
	node.position = at.rotated(UP, YAW)
	node.rotation.y = YAW
	model.add_child(node)
	return node


## Banners hang from their top edge and face a side of the building. Flags fly
## from their hoist, all downwind.
static func _cloth(model: Node3D, label: String, at: Vector3, size: Vector2, turn := 0.0) -> void:
	var hanging := label != "Flag"
	var key := [size, hanging]
	if not _cache.has(key):
		var sheet := PlaneMesh.new()
		sheet.orientation = PlaneMesh.FACE_Z
		sheet.size = size
		sheet.subdivide_width = 3 if hanging else 14
		sheet.subdivide_depth = 12 if hanging else 4
		sheet.center_offset = Vector3(0, -size.y * 0.5, 0) if hanging else Vector3(size.x * 0.5, 0, 0)
		_cache[key] = sheet
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = _cache[key]
	node.material_override = _weave(hanging)
	node.position = at.rotated(UP, YAW)
	node.rotation.y = YAW + turn if hanging else 0.13
	node.set_instance_shader_parameter("size", size)
	node.set_instance_shader_parameter("seed", at.x * 7.0 + at.z * 3.0)
	model.add_child(node)


static func _weave(hanging: bool) -> ShaderMaterial:
	if not _flag:
		var blades := PackedVector2Array()
		for blade: Array in EMBLEM:
			blades.append_array(blade)
		_flag = ShaderMaterial.new()
		_flag.shader = CLOTH
		_flag.set_shader_parameter("blades", blades)
		_banner = _flag.duplicate()
		_banner.set_shader_parameter("hanging", true)
	return _banner if hanging else _flag


static func _molten() -> ShaderMaterial:
	if not _slag:
		_slag = ShaderMaterial.new()
		_slag.shader = MELT
		_slag.set_shader_parameter("grain", grain())
	return _slag


## The staining texture every finish shares, for surfaces that must match.
static func grain() -> Texture2D:
	return Forge.enamel().get_shader_parameter("grain")


# Motion -----------------------------------------------------------------------

## All cloth shares one wind and all slag one current. Set them once per frame
## from the mission clock, so both hold still while the game is paused.
static func breathe(clock: float) -> void:
	if clock == _breath:
		return
	_breath = clock
	for hanging: bool in [false, true]:
		_weave(hanging).set_shader_parameter("gust", fmod(clock * 1.3, TAU))
	_molten().set_shader_parameter("drift", Vector2(fmod(clock * 0.011, 1.0), fmod(clock * 0.017, 1.0)))


## Turn the HQ's blast fan and run the refinery's skip hoist. The factory poses
## its own line through Arsenal.production.
static func animate(model: Node3D, clock: float) -> void:
	if model.get_meta("sprite") not in ["hq", "refinery", "factory"]:
		Arsenal.animate(model, clock)
		return
	var blades := model.get_node_or_null("Fan") as Node3D
	if blades:
		blades.rotation.y = YAW - fmod(clock * 1.7, TAU)
	var car := model.get_node_or_null("Skip") as Node3D
	if car:
		# Climb loaded, tip into the bell, then run back to the pit.
		var u := fposmod(clock / 8.0, 1.0)
		var climb := smoothstep(0.08, 0.50, u) - smoothstep(0.60, 0.92, u)
		var way := Forge.SKIP_FOOT.direction_to(Forge.SKIP_HEAD)
		var side := way.cross(UP).normalized()
		var tip := Basis(side, -0.75 * smoothstep(0.90, 1.0, climb))
		car.transform = Transform3D(Basis(UP, YAW) * tip * Basis(way, side.cross(way), side),
			Forge.SKIP_FOOT.lerp(Forge.SKIP_HEAD, climb).rotated(UP, YAW))


# Damage -----------------------------------------------------------------------

## Heaped remains for a footprint of the given radius, in metres.
static func wreckage(radius: float) -> MeshInstance3D:
	var model := Node3D.new()
	var heap := _part(model, "Rubble", "rubble", 1, Vector3.ZERO, [Vector2(radius, radius * 0.88) * 0.80])
	model.remove_child(heap)
	model.free()
	return heap


## Blacken a damaged building. A sound one keeps the shared enamel.
static func scorch(model: Node3D, amount: float) -> void:
	_wear(model, amount, 0.0)


## Bring a building down. At one, only broken walls remain around any wreckage.
static func crumble(model: Node3D, amount: float) -> void:
	_wear(model, 1.0, amount)
	for part in model.get_children():
		var label := String(part.name)
		if label == "Slag":
			part.set_instance_shader_parameter("heat", 1.0 - smoothstep(0.0, 0.4, amount))
			part.visible = amount < 0.42
		elif label == "Flag" or label.begins_with("Banner"):
			part.visible = amount < 0.10
		elif label in ["Fan", "Guard", "Skip", "Mast"]:
			part.visible = amount < 0.30


## The building's own enamel. A vehicle on the line keeps its bare metal.
static func _wear(model: Node3D, soot: float, fall: float) -> void:
	var parts := model.get_children()
	parts.append(model.get_node_or_null("RoofC/Mark"))
	for part in parts:
		if not part is MeshInstance3D or part.name == "Slag" or part.mesh.surface_get_material(0) != Forge.enamel():
			continue
		var heap: bool = part.name == "Rubble"
		part.material_override = Coat.material() if soot > 0.0 else null
		part.set_instance_shader_parameter("hurt", Vector4(0.30 if heap else soot, 0.0 if heap else fall, 0.0, 0.0))
