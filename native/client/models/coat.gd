extends RefCounted
## The shared enamel with a life: soot, embers, darkness, collapse, and a shape
## that exists only up to a given height. One material serves every building that
## needs it, and each mesh instance carries its own numbers, so a worn building
## costs no extra material. A sound one keeps the stock enamel untouched.
##
## worn.gdshaderinc explains the numbers. Make a Coat for a model, set what you
## need, and call off() to give the model its own surface back.
##
##   var coat := Coat.new(model)                    enamel only, for buildings
##   var coat := Coat.new(model, 1.3, false, 7.5, true)   every painted part, so
##                                                  vehicles char and install too
##   coat.wear(soot, fall, dark, embers)
##   coat.rise(clad, frame, paint, Coat.NEW)
##   coat.off()
##
## Parts whose look is not enamel, such as flags and slag, are listed as extras.
## They hide through their render layers, because animation owns `visible`.
##
## A model file names its own in `const LOOSE := ["Squad", "Hook*"]`: soldiers,
## cargo, hooks, anything that would not stand in a shell or lie on a ruin.
const Forge = preload("res://client/models/forge.gd")
const SURFACE = preload("res://client/models/worn.gdshaderinc")
enum { NEW, OLD, WORKS }
const WHOLE := 1000.0
## Poles and cloth go up last and come down first.
const SKIP := [&"Workpiece", &"Contact", &"ReceivingBay", &"Previous", &"NextMark", &"ServiceRig"]
const LOOSE := ["Mast", "Flag", "Fan", "Guard", "Skip"]
# What every finish needs declared. The enamel gets worn.gdshaderinc on top, and
# any other painted shader the few lines below.
const HEAD := """uniform float beat;
instance uniform vec4 hurt = vec4(0.0);
instance uniform vec4 works = vec4(1000.0, 1000.0, 0.0, 1000.0);
instance uniform vec4 body = vec4(1.3, 7.5, 0.0, 0.0);
varying vec3 stand;

float worn_hash(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

float worn_noise(vec3 p) {
	vec3 f = fract(p);
	vec3 c = floor(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(worn_hash(c), worn_hash(c + vec3(1, 0, 0)), f.x), mix(worn_hash(c + vec3(0, 1, 0)), worn_hash(c + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(worn_hash(c + vec3(0, 0, 1)), worn_hash(c + vec3(1, 0, 1)), f.x), mix(worn_hash(c + vec3(0, 1, 1)), worn_hash(c + vec3(1)), f.x), f.y), f.z);
}

void vertex() {"""
## Where a vertex stands on the field, once its part has moved there.
const STAND := "\n\tstand = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;"
const PLAIN := """
	if ((works.z < 0.5 && stand.y > works.x) || (works.z > 0.5 && stand.y <= works.x)) {
		discard;
	}
	if (hurt.x > 0.0) {
		float patchy = worn_noise(stand * 9.0) * 0.6 + worn_noise(stand * 27.0) * 0.4;
		float black = smoothstep(0.62 - hurt.x * 0.7, 0.95 - hurt.x * 0.5, patchy) * min(hurt.x * 2.0, 1.0);
		ALBEDO = mix(ALBEDO, vec3(0.055, 0.046, 0.042) + ALBEDO * 0.10, black);
		METALLIC *= 1.0 - black;
		ROUGHNESS = mix(ROUGHNESS, 0.95, black);
		EMISSION *= 1.0 - max(black, hurt.z);
		EMISSION += vec3(1.0, 0.24, 0.03) * hurt.w * 0.55 * smoothstep(0.58, 0.80, patchy) * (0.7 + 0.3 * sin(beat * 3.0 + stand.x * 9.0));
	}
"""
static var _paint: ShaderMaterial
static var _stock: ShaderMaterial
static var _variants := {}
static var _hulls := {}

var shells: Array[MeshInstance3D] = []
var extras: Array[MeshInstance3D] = []
var _wear := Vector4.ZERO
var _works := Vector4(WHOLE, WHOLE, NEW, WHOLE)
var _body := Vector4(1.3, 7.5, 0.0, 0.0)
var _bare := false
var _whole: MeshInstance3D


func _init(model: Node3D, roof := 1.3, rust := false, block := 7.5, all := false) -> void:
	_body = Vector4(roof, block, 0.0, 1.0 if rust else 0.0)
	_gather(model, all, loose(model))
	for part in shells:
		part.material_override = worn(part.mesh.surface_get_material(0))
		part.set_instance_shader_parameter("body", _body)


## Names of a model's loose parts, with * for any ending.
static func loose(model: Node3D) -> Array:
	var file: GDScript = model.get_meta("file") if model.has_meta("file") else null
	return LOOSE + (file.get_script_constant_map().get("LOOSE", []) if file else [])


static func is_loose(part: Node, free: Array) -> bool:
	var label := String(part.name)
	return free.any(func(pattern: String) -> bool: return label.match(pattern))


# A vehicle on the assembly line keeps its bare metal, and the ground shadow is
# not part of the building.
func _gather(node: Node, all: bool, free: Array) -> void:
	for child in node.get_children():
		if child.name in SKIP:
			continue
		if child.has_meta(&"joined"):
			# whole.gd draws this one, and wears the coat for it.
			continue
		if child.name == &"Whole":
			_whole = child
			shells.append(child)
			continue
		if child is MeshInstance3D and child.mesh:
			var finish: Material = child.mesh.surface_get_material(0) if child.mesh.get_surface_count() else null
			if not child.material_override and (finish == stock() or (all and worn(finish) != null)):
				shells.append(child)
				if is_loose(child, free):
					extras.append(child)
			else:
				extras.append(child)
		_gather(child, all, free)


func wear(soot: float, fall := 0.0, dark := 0.0, embers := 0.0) -> void:
	var now := Vector4(soot, fall, dark, embers)
	if now != _wear:
		_wear = now
		_tell(&"hurt", now)


## Show the building up to `clad`, its bare steel up to `frame` and its colours
## up to `paint`. OLD shows only what is still standing above `clad`.
func rise(clad: float, frame := WHOLE, paint := WHOLE, kind := NEW) -> void:
	var now := Vector4(clad, frame, kind, paint)
	if now != _works:
		_works = now
		_tell(&"works", now)


## Wear the stumps of a fallen building down to the ground.
func fade(amount: float) -> void:
	if amount != _body.z:
		_body.z = amount
		_tell(&"body", _body)


## Hide or show everything that isn't a wall.
func strip(bare: bool) -> void:
	if bare == _bare:
		return
	_bare = bare
	if is_instance_valid(_whole):
		_whole.strip(bare)
	for part in extras:
		if not is_instance_valid(part):
			continue
		if part.has_method(&"strip"):
			part.strip(bare)
		else:
			part.layers = 0 if bare else 1


## Molten slag is the Union's light. It cools with the rest of the building.
func cool(heat: float) -> void:
	for part in extras:
		if is_instance_valid(part) and part.name == &"Slag":
			part.set_instance_shader_parameter("heat", heat)


func _tell(key: StringName, value: Vector4) -> void:
	for part in shells:
		if is_instance_valid(part):
			part.set_instance_shader_parameter(key, value)


func off() -> void:
	strip(false)
	for part in shells:
		if is_instance_valid(part):
			part.material_override = null


# The material -----------------------------------------------------------------

## The enamel every finished mesh carries.
static func stock() -> ShaderMaterial:
	if not _stock:
		var probe := Forge.new()
		probe.box(Vector3.ZERO, Vector3.ONE, Forge.STEEL)
		_stock = probe.finish().surface_get_material(0)
	return _stock


## The worn enamel, for buildings.
static func material() -> ShaderMaterial:
	if not _paint:
		_paint = worn(stock())
	return _paint


## A worn twin of any painted material, shared by everything that wears it. It
## extends the finish rather than copying it, so later edits also show on a ruin.
static func worn(source: Material) -> ShaderMaterial:
	if not source is ShaderMaterial or not source.shader:
		return null
	if _hulls.has(source):
		return _hulls[source]
	var shader: Shader = source.shader
	if not _variants.has(shader):
		var code := shader.code
		if not code.contains("void vertex() {") or not code.contains("void fragment() {"):
			_variants[shader] = null
		else:
			var enamel: bool = source == stock() or source.has_meta(&"enamel")
			if enamel:
				code = code.replace("render_mode ", "render_mode cull_disabled, ")
			# whole.gd marks the place where a part has reached its spot.
			code = code.replace("// standing", STAND) if code.contains("// standing") else code.replace("void vertex() {", "void vertex() {" + STAND)
			code = code.replace("void vertex() {", HEAD)
			# The fragment function closes the file.
			code = code.insert(code.rfind("}"), SURFACE.code if enamel else PLAIN)
			_variants[shader] = Shader.new()
			_variants[shader].code = code
	var twin: ShaderMaterial = null
	if _variants[shader]:
		twin = source.duplicate()
		twin.shader = _variants[shader]
	_hulls[source] = twin
	return twin


## Embers breathe with the mission clock. Set it once a frame.
static func breathe(clock: float) -> void:
	material()
	for twin: ShaderMaterial in _hulls.values():
		if twin:
			twin.set_shader_parameter("beat", fmod(clock, 1000.0))
