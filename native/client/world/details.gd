extends RefCounted
## Contact shading and industrial exhaust are local to the model that owns them.
const Footing = preload("res://client/world/footing.gdshader")
const Arsenal = preload("res://client/models/arsenal.gd")
const Twin = preload("res://client/models/twin.gd")
static var _pads := {}
static var _mist: QuadMesh


static func ground(model: Node3D, radius: float, kind: String) -> void:
	var vehicle := kind == "vehicle"
	var shape := "vehicle" if vehicle else ("pad" if kind in ["power", "hq", "refinery", "district", "factory"] else "round")
	if not _pads.has(shape):
		var pad := PlaneMesh.new()
		var shader := ShaderMaterial.new()
		shader.shader = Footing
		shader.set_shader_parameter("paved", shape == "pad")
		shader.set_shader_parameter("vehicle", vehicle)
		pad.material = shader
		_pads[shape] = pad
	# Vehicles are drawn in rows of their own, which copy this patch.
	var contact: MeshInstance3D = MeshInstance3D.new() if vehicle else Twin.new()
	contact.name = "Contact"
	contact.mesh = _pads[shape]
	contact.position.y = 0.009 if vehicle else 0.005
	contact.scale = Vector3(1.55, 1.0, 1.07) * radius if vehicle else Vector3.ONE * radius * 1.72
	contact.rotation.y = 0.0 if vehicle else Arsenal.YAW
	contact.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.add_child(contact)


static func vents(model: Node3D, kind: String, level: int) -> Array[CPUParticles3D]:
	var emitters: Array[CPUParticles3D] = []
	if kind not in ["power", "refinery", "factory"]:
		return emitters
	if _mist == null:
		var cloud := GradientTexture2D.new()
		cloud.fill = GradientTexture2D.FILL_RADIAL
		cloud.fill_from = Vector2(0.5, 0.5)
		cloud.fill_to = Vector2(1, 0.5)
		cloud.width = 64
		cloud.height = 64
		cloud.gradient = Gradient.new()
		cloud.gradient.colors = PackedColorArray([Color.WHITE, Color(1,1,1,0)])
		cloud.gradient.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
		var material := StandardMaterial3D.new()
		material.albedo_texture = cloud
		material.vertex_color_use_as_albedo = true
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		material.billboard_keep_scale = true
		_mist = QuadMesh.new()
		_mist.material = material
	var steam := kind == "power"
	var stacks := 1 if kind == "factory" and level == 1 else 2
	for i in stacks:
		var emitter := CPUParticles3D.new()
		emitter.mesh = _mist
		emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		emitter.amount = 13
		emitter.lifetime = 1.65
		emitter.randomness = 0.33
		emitter.direction = Vector3(0.4,1.0,-0.16)
		emitter.spread = 12.0
		emitter.initial_velocity_min = 0.48
		emitter.initial_velocity_max = 0.78
		emitter.gravity = Vector3(0.42,0.1,0.0)
		emitter.scale_amount_min = 0.42
		emitter.scale_amount_max = 0.68
		emitter.scale_amount_curve = Curve.new()
		emitter.scale_amount_curve.add_point(Vector2(0,0.28))
		emitter.scale_amount_curve.add_point(Vector2(1,1))
		var color := Color("deeeee") if steam else Color("63594e")
		emitter.color_ramp = Gradient.new()
		emitter.color_ramp.offsets = PackedFloat32Array([0.0,0.22,1.0])
		emitter.color_ramp.colors = PackedColorArray([Color(color,0.08),Color(color,0.25),Color(color,0)])
		var stack := Vector3((i * 2 - 1) * 0.269, 1.04, -0.105) if steam else Vector3(-0.052 + i * 0.323, 1.14 - i * 0.213 + level * 0.04, -0.38)
		if kind == "factory":
			stack = Vector3(0.593, 0.94 + 0.211 * (level-1) - 0.084 * i, -0.464 + 0.241 * i)
			emitter.emitting = false
		emitter.position = stack.rotated(Vector3.UP, Arsenal.YAW)
		model.add_child(emitter)
		emitters.append(emitter)
	return emitters
