extends "res://client/models/running_gear.gd"
## Ore harvester. Local +X points at the mining face and the bed tips over -X.
## A picked drum breaks the vein, a pan gathers it and a chain conveyor throws
## it over the headboard. Ore is one mesh, heaped and moved on the GPU, so every
## truck shares all meshes and only differs by its instance parameters.
##
## animate() is a pure function of its arguments. Holding time holds the pose.
##
## Two meshes draw all of it: Body, whose parts rig.gd swings on the GPU, and Load,
## the heap on the bed with the stones that are on their way in or out.

const Rig = preload("res://client/models/rig.gd")
const YELLOW := Color("e8a51f")
const CHASSIS := Color("4b4a45")
const COBALT := Color("2c5fb4")
const HAZARD := Color("26262a")
const AMBER := Color("ffa51f")
const WINDOW := Color(0.13, 0.25, 0.32, 0.55)
const AXLES: Array[float] = [-0.32, -0.115, 0.222]
const TYRE_RADIUS := 0.095
const TYRE_WIDTH := 0.09
const TRACK := 0.19

# Mechanism pivots, all in model space with the bed down and the cutter level.
const TAIL_PIVOT := Vector3(-0.40, 0.235, 0)
const GATE_HINGE := Vector3(-0.105, 0.178, 0)
const BOOM_PIVOT := Vector3(0.345, 0.16, 0)
const DRUM := Vector2(0.12, -0.05)
const BELT_FOOT := Vector3(0.362, 0.105, 0.055)
const BELT_HEAD := Vector3(0.078, 0.478, 0.055)
const RAM_FOOT := Vector3(-0.12, 0.165, 0)
const RAM_EYE := Vector3(0.40, 0.008, 0)
const DUMP_ANGLE := 0.90
const TRAVEL_ANGLE := 0.31
const CLEAT_PITCH := 0.042
const ORE_CHUNKS := 118
const LOOSE_CHUNKS := 96

const ORE_COAT := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// The heap on the bed and the stones in the air are one mesh, posed apart.
instance uniform vec4 ride = vec4(0.0);
instance uniform float fill = 0.0;
instance uniform float slump = 0.0;
instance uniform float cycle = 0.0;
instance uniform float strength = 0.0;
instance uniform float tilt = 0.0;
instance uniform float pour = 0.0;
uniform vec3 foot;
uniform vec3 head;
uniform vec3 pivot;

varying vec3 rest;

// Height of the heap over the bed. The pile starts beneath the conveyor and
// spreads to the walls, then runs toward the tailgate as the bed lifts.
vec3 heap(vec2 p, float lump) {
	float spread = smoothstep(0.0, 0.42, fill);
	float middle = mix(0.40, -0.66, slump);
	float u = mix(middle + (p.x - middle) * 0.36, p.x, spread);
	float bed = 0.021 + 0.122 * smoothstep(0.12, 1.0, fill);
	float peak = mix(0.32, -0.40, slump);
	float away = (p.x - peak) / (1.0 + abs(peak));
	float dome = (1.0 - away * away) * (1.0 - p.y * p.y * 0.92);
	float mound = 0.098 * pow(clamp(fill, 0.0, 1.0), 0.6) * max(dome, 0.0);
	float y = bed + mound + (lump - 0.5) * 0.022 * smoothstep(0.0, 0.2, fill);
	y -= slump * p.x * 0.052 * smoothstep(0.0, 0.5, fill);
	y = max(y, 0.021);
	float wall = 0.158 + clamp(y, 0.0, 0.175) * 0.27;
	return vec3(mix(-0.086, 0.408, u * 0.5 + 0.5), y, p.y * wall * mix(0.5, 1.0, spread));
}

vec3 tumble(vec3 v, float a, float b) {
	v.xy = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * v.xy;
	v.yz = mat2(vec2(cos(b), sin(b)), vec2(-sin(b), cos(b))) * v.yz;
	return v;
}

vec3 mined(float t, vec2 at, float spare) {
	if (spare > 0.72) {
		// Splinters thrown out of the face, falling just ahead of the pan.
		return vec3(0.535 + 0.045 * t * at.y, 0.13 + 0.34 * t * (0.45 + at.y) - 0.62 * t * t, at.x * 0.19);
	}
	vec3 start = vec3(0.45, 0.055, at.x * 0.17);
	vec3 toe = foot + vec3(0.012, 0.012, at.x * 0.036);
	vec3 crown = head + vec3(0.012, 0.014, at.x * 0.036);
	if (t < 0.18) {
		return mix(start, toe, smoothstep(0.0, 0.18, t));
	}
	if (t < 0.74) {
		return mix(toe, crown, (t - 0.18) / 0.56);
	}
	float q = (t - 0.74) / 0.26;
	vec3 land = vec3(-0.07 - 0.07 * at.y, pivot.y + 0.03 + 0.2 * fill, 0.02 + at.x * 0.07);
	return mix(crown, land, q) + vec3(0.0, 0.17 * q * (1.0 - q), 0.0);
}

vec3 dumped(float t, vec2 at) {
	float c = cos(tilt);
	float s = sin(tilt);
	mat2 lifted = mat2(vec2(c, s), vec2(-s, c));
	vec2 lip = pivot.xy + lifted * vec2(-0.106, 0.032 + 0.05 * at.y * fill);
	if (t < 0.4) {
		float q = t / 0.4;
		vec2 back = pivot.xy + lifted * vec2(0.10, 0.035 + 0.09 * at.y * fill);
		return vec3(mix(back, lip, q * q), at.x * 0.145);
	}
	float q = (t - 0.4) / 0.6;
	return vec3(lip.x - 0.13 * q * (0.35 + at.y), mix(lip.y, 0.022, q * q), at.x * mix(0.145, 0.185, q));
}

vec2 turned(vec2 v, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return vec2(c * v.x - s * v.y, s * v.x + c * v.y);
}

void vertex() {
	int kind = int(CUSTOM0.w + 0.5);
	rest = kind < 3 ? VERTEX - pivot : VERTEX;
	if (kind == 0) {
		VERTEX = heap(UV, UV2.x);
	} else if (kind == 1) {
		VERTEX = heap(UV, UV2.x);
		VERTEX.z *= 0.162 / (0.158 + clamp(VERTEX.y, 0.0, 0.175) * 0.27);
		VERTEX.y = 0.014;
	} else if (kind == 2) {
		float grown = smoothstep(UV2.y, UV2.y + 0.09, fill);
		VERTEX = heap(UV, 0.5) + CUSTOM0.xyz * grown + vec3(0.0, (UV2.x - 0.35) * 0.012, 0.0);
	} else {
		float t = fract(cycle + UV.x);
		float size = smoothstep(0.0, 0.05, t) * (1.0 - smoothstep(0.94, 1.0, t)) * step(fract(UV2.x * 7.31), strength);
		vec2 at = vec2(UV.y, UV2.x);
		vec3 place = pour > 0.5 ? dumped(t, at) : mined(t, at, UV2.y);
		float roll = pour > 0.5 ? 9.0 : (UV2.y > 0.72 ? 8.0 : 5.0 * smoothstep(0.7, 1.0, t));
		size *= pour > 0.5 ? 1.35 : (UV2.y > 0.72 ? 0.6 : 1.0);
		VERTEX = place + tumble(CUSTOM0.xyz * size, t * roll + UV.x * 6.3, t * roll * 0.7);
	}
	if (kind < 3) {
		VERTEX.xy = turned(VERTEX.xy, tilt);
		NORMAL.xy = turned(NORMAL.xy, tilt);
		VERTEX += pivot;
	}
	VERTEX.xy = turned(VERTEX.xy, ride.y);
	NORMAL.xy = turned(NORMAL.xy, ride.y);
	VERTEX.yz = turned(VERTEX.yz, ride.x);
	NORMAL.yz = turned(NORMAL.yz, ride.x);
	VERTEX.y += ride.z;
	if (kind < 3 ? fill <= 0.004 : strength <= 0.01) {
		VERTEX = vec3(0.0, 0.1, 0.0);
	}
}

float hash31(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1130, 0.1379));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

float cloud(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 a = vec4(hash31(i), hash31(i + vec3(1, 0, 0)), hash31(i + vec3(0, 1, 0)), hash31(i + vec3(1, 1, 0)));
	vec4 b = vec4(hash31(i + vec3(0, 0, 1)), hash31(i + vec3(1, 0, 1)), hash31(i + vec3(0, 1, 1)), hash31(i + vec3(1)));
	vec4 m = mix(a, b, f.z);
	return mix(mix(m.x, m.y, f.x), mix(m.z, m.w, f.x), f.y);
}

void fragment() {
	// Freshly broken stone is faceted. Its normal follows the posed triangle.
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	NORMAL = dot(n, VIEW) < 0.0 ? -n : n;
	float broad = cloud(rest * 46.0);
	float fine = cloud(rest * 170.0);
	float gold = max(COLOR.a, smoothstep(0.60, 0.70, broad * 0.75 + fine * 0.25));
	vec3 c = COLOR.rgb * (0.62 + 0.5 * broad + 0.3 * fine);
	c = mix(c, mix(vec3(0.62, 0.40, 0.10), vec3(0.98, 0.74, 0.28), fine), gold * 0.88);
	if (!OUTPUT_IS_SRGB) {
		c = pow((c + 0.055) / 1.055, vec3(2.4));
	}
	ALBEDO = c;
	METALLIC = gold * 0.4;
	ROUGHNESS = mix(0.9, 0.34, gold);
	EMISSION = vec3(0.16, 0.085, 0.012) * gold * 0.5;
}
"""

static var _models := {}
static var _ore_material: ShaderMaterial


func _init(team := BLUE, level := 1) -> void:
	super(team, level)
	coat = YELLOW
	shade = CHASSIS
	accent = COBALT
	deep = COBALT.darkened(0.35)


## Every direct child is a MeshInstance3D, as portraits and inspection expect.
static func create(level: int = 1) -> Node3D:
	level = clampi(level, 1, 3)
	if not _models.has(level):
		_models[level] = _assemble(level)
	var model := Node3D.new()
	model.name = "Harvester"
	for label: String in _models[level]:
		var part := MeshInstance3D.new()
		part.name = label
		part.mesh = _models[level][label]
		# The GPU moves tools and ore beyond the bounds of their resting mesh.
		part.extra_cull_margin = 0.3
		model.add_child(part)
	animate(model, 0.0, 0.0, "idle", 0.0, 0.0, 0.0)
	return model


static func _assemble(level: int) -> Dictionary:
	var pieces := []
	for part in 6:
		var piece := new(BLUE, level)
		match part:
			Rig.BODY: piece._body()
			Rig.GEAR: piece._wheels()
			Rig.BED: piece._bed()
			Rig.GATE: piece._gate()
			Rig.BOOM: piece._boom()
			Rig.RAM: piece._ram()
		pieces.append(piece)
	return {"Body": Rig.join(pieces, [Vector3.ZERO, Vector3.ZERO, TAIL_PIVOT, TAIL_PIVOT + GATE_HINGE, BOOM_PIVOT, RAM_FOOT]), "Load": _ore_mesh()}


## distance is cumulative metres, speed metres per second, time simulated seconds.
## state is outbound, loading, returning, unloading, blocked or idle.
static func animate(model: Node3D, distance: float, speed: float, state: String,
		progress: float, cargo: float, time: float) -> void:
	progress = clampf(progress, 0.0, 1.0)
	cargo = clampf(cargo, 0.0, 1.0)
	var loading := state == "loading"
	var unloading := state == "unloading"
	var pace := clampf(absf(speed) / 2.0, 0.0, 1.0)

	# The cutter comes down before it feeds and lifts clear before driving off.
	var reach := 0.0
	var lift := 0.0
	if loading:
		reach = smoothstep(0.0, 0.08, progress) * (1.0 - smoothstep(0.94, 1.0, progress))
	if unloading:
		lift = smoothstep(0.0, 0.24, progress) * (1.0 - smoothstep(0.84, 1.0, progress))
	var feeding := reach > 0.6
	var tip := lift * DUMP_ANGLE

	# A laden truck rides lower and rocks less on its springs.
	var soft := pace * lerpf(1.0, 0.6, cargo)
	var shake := reach * 0.0016 * sin(time * 47.0)
	var ride := Vector4((sin(distance * 7.3) + 0.6 * sin(distance * 12.7)) * 0.007 * soft + shake,
		(sin(distance * 5.1 + 0.8) + 0.5 * sin(distance * 10.9)) * 0.007 * soft - lift * 0.008,
		sin(distance * 9.7) * 0.0022 * soft - cargo * 0.004 + shake, Rig.ALL)

	# The gate hangs plumb from its top hinge and the escaping ore pushes it out.
	var push := 0.80 * smoothstep(0.3, 0.8, lift) * smoothstep(0.0, 0.25, cargo)
	# The ram follows the eye under the bed.
	var eye := Transform3D(Basis(Z, tip), TAIL_PIVOT) * RAM_EYE - RAM_FOOT
	var closed := (TAIL_PIVOT + RAM_EYE - RAM_FOOT).length()
	# While feeding, the drum shears slowly up and down the face.
	var shear := reach * 0.075 * (0.5 + 0.5 * sin(time * 1.9))

	var body := model.get_node(^"Body") as GeometryInstance3D
	body.set_instance_shader_parameter(&"ride", ride)
	body.set_instance_shader_parameter(&"tools", Vector4(tip, -tip - push, lerpf(TRAVEL_ANGLE, 0.0, reach) + shear, atan2(eye.y, eye.x)))
	body.set_instance_shader_parameter(&"run", Vector4(distance, time * 8.5 if loading else 0.0, fposmod(time * 6.6, 1.0) if feeding else 0.0, eye.length() - closed))
	body.set_instance_shader_parameter(&"clock", time if loading or unloading or pace > 0.0 else 0.0)

	var pour := smoothstep(0.45, 0.8, lift) * smoothstep(0.0, 0.12, cargo)
	var flow := smoothstep(0.6, 1.0, reach) if loading else pour
	var ore := model.get_node(^"Load") as GeometryInstance3D
	ore.visible = cargo > 0.004 or flow > 0.01
	if not ore.visible:
		return
	ore.set_instance_shader_parameter(&"ride", ride)
	ore.set_instance_shader_parameter(&"fill", cargo)
	ore.set_instance_shader_parameter(&"slump", smoothstep(0.35, 0.95, lift))
	ore.set_instance_shader_parameter(&"tilt", tip)
	ore.set_instance_shader_parameter(&"strength", flow)
	ore.set_instance_shader_parameter(&"pour", 1.0 if unloading else 0.0)
	ore.set_instance_shader_parameter(&"cycle", fposmod(time * (1.25 if unloading else 0.72), 1.0))


# --- Chassis ----------------------------------------------------------------

func _wheels() -> void:
	for x in AXLES:
		for s: float in [-1.0, 1.0]:
			_tyre(Vector3(x, TYRE_RADIUS, s * TRACK), TYRE_RADIUS, TYRE_WIDTH, s)


func _body() -> void:
	_frame()
	_cab()
	_power_pack()
	_conveyor()


func _frame() -> void:
	for s: float in [-1.0, 1.0]:
		# Ladder frame with fish plates, bogie beams and axle stubs.
		box(Vector3(-0.055, 0.166, s * 0.093), Vector3(0.75, 0.058, 0.03), CHASSIS, 0.004)
		box(Vector3(-0.055, 0.198, s * 0.093), Vector3(0.75, 0.007, 0.046), GUNMETAL)
		bolts(Vector3(-0.4, 0.17, s * 0.108), Vector3(0.1, 0.17, s * 0.108), 11, Z * s, 0.005)
		prism([Vector2(-0.33, 0.085), Vector2(-0.105, 0.085), Vector2(-0.165, 0.15), Vector2(-0.27, 0.15)],
			s * 0.112, s * 0.136, GUNMETAL)
		for x in AXLES:
			tube(Vector3(x, TYRE_RADIUS, 0), Vector3(x, TYRE_RADIUS, s * 0.152), 0.02, GUNMETAL, 10, 0.014)
		# Suspension strut on the steering axle.
		tube(Vector3(0.222, 0.1, s * 0.12), Vector3(0.235, 0.205, s * 0.112), 0.011, YELLOW, 8)
		tube(Vector3(0.222, 0.1, s * 0.12), Vector3(0.229, 0.155, s * 0.116), 0.0075, BARE, 8)
		# Tipping trunnion and its cheek plate.
		prism([Vector2(-0.43, 0.14), Vector2(-0.36, 0.14), Vector2(-0.38, 0.247), Vector2(-0.42, 0.247)],
			s * 0.1, s * 0.122, CHASSIS)
		tube(Vector3(-0.4, 0.235, s * 0.085), Vector3(-0.4, 0.235, s * 0.132), 0.012, BARE, 10)
		# Fuel and hydraulic tanks fill the long wheelbase gap.
		tube(Vector3(0.0, 0.142, s * 0.165), Vector3(0.108, 0.142, s * 0.165), 0.039, CHASSIS if s < 0 else COBALT, 14)
		for x in [0.02, 0.088]:
			tube(Vector3(x - 0.004, 0.142, s * 0.165), Vector3(x + 0.004, 0.142, s * 0.165), 0.0405, BARE, 14)
		disc(Vector3(0.108, 0.142, s * 0.165), X, 0.024, GUNMETAL)
		# Front fender with a rolled lip.
		var last := Vector3.ZERO
		for i in 6:
			var angle := lerpf(0.25, PI - 0.18, i / 5.0)
			var p := Vector3(0.222 + cos(angle) * 0.112, TYRE_RADIUS + sin(angle) * 0.112, s * 0.192)
			if i > 0:
				bar(last, p, 0.008, YELLOW, 0.1)
				bar(last + Z * s * 0.05, p + Z * s * 0.05, 0.013, HAZARD, 0.006)
			last = p
	for x in [-0.41, -0.215, 0.12]:
		box(Vector3(x, 0.166, 0), Vector3(0.032, 0.044, 0.18), CHASSIS)
	tube(Vector3(-0.12, 0.165, -0.082), Vector3(-0.12, 0.165, 0.082), 0.013, BARE, 10)
	# Drive line and transfer case.
	tube(Vector3(-0.32, 0.105, 0), Vector3(0.2, 0.125, 0), 0.0105, BARE, 8)
	box(Vector3(0.05, 0.128, 0), Vector3(0.085, 0.06, 0.075), GUNMETAL, 0.012)
	# Nose casting carries the cutter pivots either side of the conveyor throat.
	for z: Vector2 in [Vector2(-0.205, -0.03), Vector2(0.14, 0.205)]:
		prism([Vector2(0.3, 0.198), Vector2(0.323, 0.138), Vector2(0.356, 0.138), Vector2(0.362, 0.185), Vector2(0.34, 0.215), Vector2(0.3, 0.215)],
			z.x, z.y, YELLOW)
	# Rear bumper with convoy lamps and hazard board.
	box(Vector3(-0.438, 0.156, 0), Vector3(0.02, 0.036, 0.3), HAZARD, 0.003)
	_stripes(Vector3(-0.449, 0.156, 0), 0.29, 0.026, Basis(Y, -PI * 0.5), 9)
	for s: float in [-1.0, 1.0]:
		box(Vector3(-0.44, 0.187, s * 0.122), Vector3(0.018, 0.02, 0.045), SOOT)
		box(Vector3(-0.45, 0.187, s * 0.131), Vector3(0.004, 0.014, 0.018), lens(BEACON))
		box(Vector3(-0.45, 0.187, s * 0.112), Vector3(0.004, 0.014, 0.015), lens(AMBER))


## Slanted warning blocks on a board whose outward side is axis.z.
func _stripes(at: Vector3, width: float, height: float, axis: Basis, count: int) -> void:
	var step := width / count
	for i in count:
		var x := (i + 0.5) * step - width * 0.5
		var a := at + axis * Vector3(x - step * 0.38, -height * 0.5, 0.001)
		var b := at + axis * Vector3(x + step * 0.12, -height * 0.5, 0.001)
		var rise := axis * Vector3(step * 0.26, height, 0)
		var quad := PackedVector3Array([a, a + rise, b + rise, b])
		_face(quad, YELLOW)


## Pale tally bars for the mark, matching the combat vehicles.
func _marks(at: Vector3, axis: Basis, size: float) -> void:
	for i in rank:
		box(at + axis * Vector3((i - (rank - 1) * 0.5) * 0.021 * size, 0.0, 0), Vector3(0.01, 0.003, 0.046) * size, STENCIL, 0, axis)


func _cab() -> void:
	const Z0 := -0.212
	const Z1 := -0.034
	# Lower shell and rounded sill, glazed greenhouse, overhanging roof.
	prism([Vector2(0.112, 0.214), Vector2(0.322, 0.214), Vector2(0.33, 0.232), Vector2(0.322, 0.31), Vector2(0.112, 0.31)], Z0, Z1, YELLOW)
	prism([Vector2(0.12, 0.306), Vector2(0.314, 0.306), Vector2(0.284, 0.44), Vector2(0.12, 0.44)], Z0 + 0.008, Z1 - 0.008, WINDOW)
	prism([Vector2(0.1, 0.436), Vector2(0.302, 0.436), Vector2(0.31, 0.446), Vector2(0.29, 0.464), Vector2(0.108, 0.464)], Z0 - 0.006, Z1 + 0.006, YELLOW)
	box(Vector3(0.195, 0.467, -0.123), Vector3(0.12, 0.008, 0.11), COBALT, 0.01)
	for z: float in [Z0, Z1]:
		var s := -1.0 if z == Z0 else 1.0
		var skin := z - s * 0.004
		bar(Vector3(0.32, 0.306, skin), Vector3(0.289, 0.44, skin), 0.0125, YELLOW)
		bar(Vector3(0.12, 0.306, skin), Vector3(0.12, 0.44, skin), 0.016, YELLOW)
		bar(Vector3(0.212, 0.306, skin), Vector3(0.212, 0.44, skin), 0.009, HAZARD)
		bar(Vector3(0.115, 0.31, skin), Vector3(0.32, 0.31, skin), 0.009, HAZARD)
	# Windshield centre bar, wipers, grab rail and lettered visor band.
	bar(Vector3(0.317, 0.308, -0.123), Vector3(0.286, 0.438, -0.123), 0.005, HAZARD)
	for z in [-0.17, -0.083]:
		bar(Vector3(0.319, 0.314, z), Vector3(0.303, 0.38, z + 0.026), 0.0035, SOOT)
	# Operator's door: seam, cobalt fleet panel, handle and climbing steps.
	box(Vector3(0.262, 0.262, Z0 - 0.002), Vector3(0.09, 0.078, 0.006), YELLOW.lightened(0.08), 0)
	box(Vector3(0.165, 0.262, Z0 - 0.002), Vector3(0.084, 0.056, 0.006), COBALT)
	_marks(Vector3(0.165, 0.262, Z0 - 0.007), Basis(X, -PI * 0.5), 0.8)
	box(Vector3(0.232, 0.288, Z0 - 0.007), Vector3(0.02, 0.006, 0.006), BARE)
	bar(Vector3(0.108, 0.23, Z0 - 0.012), Vector3(0.108, 0.41, Z0 - 0.012), 0.0045, BARE)
	for i in 3:
		box(Vector3(0.1, 0.108 + i * 0.045, -0.212), Vector3(0.046, 0.006, 0.022), GUNMETAL)
	for x in [0.079, 0.121]:
		bar(Vector3(x, 0.1, -0.214), Vector3(x, 0.215, -0.214), 0.0045, GUNMETAL)
	# Wide mirrors and low headlamp clusters under the glass.
	bar(Vector3(0.302, 0.42, Z0), Vector3(0.326, 0.41, Z0 - 0.026), 0.0045, SOOT)
	box(Vector3(0.327, 0.385, Z0 - 0.026), Vector3(0.009, 0.056, 0.024), SOOT, 0.003)
	box(Vector3(0.3215, 0.385, Z0 - 0.026), Vector3(0.003, 0.046, 0.018), BARE)
	for z in [-0.186, -0.06]:
		box(Vector3(0.327, 0.258, z), Vector3(0.012, 0.03, 0.042), SOOT, 0.003)
		disc(Vector3(0.334, 0.258, z), X, 0.0125, lens(WHITE_LIGHT), 12)
	for i in 4:
		box(Vector3(0.329, 0.268 - i * 0.012, -0.123), Vector3(0.006, 0.005, 0.062), HAZARD)
	# Roof lamp bar and a turning amber beacon.
	bar(Vector3(0.3, 0.474, -0.2), Vector3(0.3, 0.474, -0.046), 0.007, SOOT)
	for z in [-0.19, -0.123, -0.056]:
		bar(Vector3(0.283, 0.458, z), Vector3(0.3, 0.474, z), 0.007, SOOT)
	for i in 2 + mini(rank, 2):
		var count := 1 + mini(rank, 2)
		lamp(Vector3(0.312, 0.478, lerpf(-0.193, -0.053, float(i) / count)), 0.0105)
	_beacon(Vector3(0.14, 0.466, -0.175))
	var aerial_at := Vector3(0.118, 0.464, -0.062)
	drum(aerial_at + Y * 0.008, 0.007, 0.018, SOOT, 7)
	tube(aerial_at, aerial_at + Vector3(-0.025, 0.115, 0), 0.0028, SOOT, 5, 0.0014)
	if rank == 3:
		# Heavy rock guard over the roof.
		for z in [-0.205, -0.164, -0.123, -0.082, -0.041]:
			bar(Vector3(0.1, 0.492, z), Vector3(0.292, 0.492, z), 0.006, GUNMETAL)
		for x in [0.1, 0.292]:
			bar(Vector3(x, 0.492, -0.212), Vector3(x, 0.492, -0.034), 0.009, CHASSIS)
			for z in [-0.205, -0.041]:
				bar(Vector3(x, 0.46, z), Vector3(x, 0.492, z), 0.008, CHASSIS)


func _beacon(at: Vector3) -> void:
	drum(at + Y * 0.004, 0.015, 0.009, SOOT, 10)
	lathe(at + Y * 0.008, [Vector2(0.012, 0), Vector2(0.012, 0.016), Vector2(0.007, 0.023)], [lens(AMBER)], 10)
	_move(Motion.SPIN, 6.0, Vector2(at.x, at.z))
	box(at + Vector3(0.0125, 0.017, 0), Vector3(0.003, 0.016, 0.014), lens(WHITE_LIGHT))
	box(at + Vector3(-0.0125, 0.017, 0), Vector3(0.003, 0.018, 0.018), HAZARD)
	_still()


func _power_pack() -> void:
	# A narrow engine house balances the offset cab across the conveyor.
	prism([Vector2(0.085, 0.214), Vector2(0.322, 0.214), Vector2(0.33, 0.232), Vector2(0.322, 0.305), Vector2(0.285, 0.352), Vector2(0.085, 0.352)], 0.13, 0.212, YELLOW)
	grate(Vector3(0.178, 0.298, 0.213), 0.13, 0.062, 9, Basis(X, PI * 0.5))
	box(Vector3(0.178, 0.24, 0.213), Vector3(0.17, 0.026, 0.006), COBALT)
	bolts(Vector3(0.1, 0.228, 0.213), Vector3(0.31, 0.228, 0.213), 7, Z, 0.004)
	grate(Vector3(0.205, 0.354, 0.171), 0.115, 0.056, 7)
	for i in 5:
		box(Vector3(0.327, 0.254 + i * 0.0105, 0.171), Vector3(0.008, 0.005, 0.058), HAZARD)
	box(Vector3(0.334, 0.232, 0.171), Vector3(0.01, 0.024, 0.036), SOOT, 0.003)
	disc(Vector3(0.34, 0.232, 0.171), X, 0.01, lens(WHITE_LIGHT), 12)
	# Air cleaner and shielded exhaust stacks.
	drum(Vector3(0.105, 0.38, 0.152), 0.02, 0.056, CHASSIS, 12)
	drum(Vector3(0.105, 0.413, 0.152), 0.025, 0.012, YELLOW, 12, 0.018)
	for i in 1 if rank == 1 else 2:
		var at := Vector3(0.108 + i * 0.038, 0.352, 0.192)
		tube(at, at + Y * 0.105, 0.0115, SOOT, 10)
		tube(at + Y * 0.018, at + Y * 0.084, 0.0145, BARE, 10)
		for k in 4:
			tube(at + Y * (0.026 + k * 0.015), at + Y * (0.031 + k * 0.015), 0.0155, GUNMETAL, 10)
		tube(at + Y * 0.102, at + Vector3(-0.015, 0.126, 0), 0.0105, SOOT, 9)
		disc(at + Vector3(-0.015, 0.126, 0), Vector3(-0.53, 0.85, 0).normalized(), 0.008, VOID, 9)
	bar(Vector3(0.302, 0.352, 0.2), Vector3(0.326, 0.41, 0.232), 0.0045, SOOT)
	box(Vector3(0.327, 0.4, 0.236), Vector3(0.009, 0.05, 0.022), SOOT, 0.003)
	# Hydraulic lines from the pump to the cutter.
	for i in 3:
		var z := 0.14 + i * 0.011
		hose([Vector3(0.32, 0.246, z), Vector3(0.352, 0.243, z), Vector3(0.36, 0.215, z), Vector3(0.35, 0.18, z)], 0.0042, SOOT, 6)


func _conveyor() -> void:
	var run := (BELT_HEAD - BELT_FOOT)
	var length := run.length()
	var along := run / length
	var out := Vector3(-along.y, along.x, 0) * -1.0
	var axis := Basis(along, out, along.cross(out))
	var middle := (BELT_FOOT + BELT_HEAD) * 0.5
	box(middle - out * 0.009, Vector3(length, 0.008, 0.112), SOOT, 0, axis)
	box(middle - out * 0.027, Vector3(length * 0.94, 0.018, 0.07), CHASSIS, 0, axis)
	for s: float in [-1.0, 1.0]:
		var edge := Z * s * 0.063
		box(middle + edge, Vector3(length + 0.012, 0.046, 0.009), YELLOW, 0, axis)
		box(middle + edge + out * 0.024, Vector3(length + 0.012, 0.007, 0.014), HAZARD, 0, axis)
		for i in 6:
			var p := BELT_FOOT.lerp(BELT_HEAD, (i + 0.5) / 6.0) + edge
			box(p + Z * s * 0.005, Vector3(0.007, 0.044, 0.006), CHASSIS, 0, axis)
		tube(BELT_HEAD + edge, BELT_HEAD + edge * 1.22, 0.017, COBALT, 12)
		tube(BELT_FOOT + edge, BELT_FOOT + edge * 1.16, 0.014, GUNMETAL, 12)
	tube(BELT_HEAD - Z * 0.056, BELT_HEAD + Z * 0.056, 0.014, BARE, 12)
	tube(BELT_FOOT - Z * 0.056, BELT_FOOT + Z * 0.056, 0.012, BARE, 12)
	# Upright props hold the head clear of the lifting bed.
	for z in [-0.012, 0.122]:
		bar(Vector3(0.112, 0.2, z), Vector3(0.098, 0.445, z), 0.013, CHASSIS)
		bar(Vector3(0.112, 0.24, z), Vector3(0.215, 0.292, z), 0.009, CHASSIS)
	# Chain flights advance exactly one pitch, hidden by the rollers at each end.
	_move(Motion.RECOIL, CLEAT_PITCH, Vector2(-along.x, -along.y))
	for i in int(length / CLEAT_PITCH):
		var p := BELT_FOOT + along * (i * CLEAT_PITCH + 0.004)
		box(p + out * 0.001, Vector3(0.006, 0.014, 0.106), BARE, 0, axis)
	_still()
	# Work lamp aimed at the pan.
	bar(BELT_HEAD + Vector3(0.012, 0.018, 0.066), BELT_HEAD + Vector3(0.018, 0.05, 0.066), 0.006, SOOT)
	lamp(BELT_HEAD + Vector3(0.032, 0.052, 0.066), 0.012)


# --- Dump body, local to its rear pivot --------------------------------------

func _bed() -> void:
	const BACK := -0.105
	const FRONT := 0.43
	const TOP := 0.178
	box(Vector3((BACK + FRONT) * 0.5, 0.007, 0), Vector3(FRONT - BACK, 0.014, 0.34), CHASSIS)
	box(Vector3((BACK + FRONT) * 0.5, 0.0155, 0), Vector3(FRONT - BACK - 0.01, 0.004, 0.32), BARE)
	for x in [0.02, 0.12, 0.22, 0.32]:
		box(Vector3(x, -0.004, 0), Vector3(0.022, 0.014, 0.32), CHASSIS)
	for s: float in [-1.0, 1.0]:
		# Flared side wall, its polished wear liner, stakes and coping.
		_wall(BACK, FRONT, s, 0.0, TOP, 0.0, 0.012, YELLOW)
		_wall(BACK + 0.004, FRONT - 0.004, s, 0.012, TOP - 0.014, -0.002, 0.003, GUNMETAL)
		_wall(0.026, 0.305, s, 0.062, 0.128, 0.0115, 0.004, COBALT)
		for x in [-0.096, 0.0, 0.106, 0.212, 0.318, 0.42]:
			_wall(x - 0.009, x + 0.009, s, 0.0, TOP, 0.0115, 0.013, YELLOW.darkened(0.1))
		bar(Vector3(BACK, TOP, s * 0.221), Vector3(FRONT + 0.006, TOP, s * 0.221), 0.017, YELLOW, 0.026)
		bar(Vector3(BACK + 0.01, TOP + 0.009, s * 0.221), Vector3(FRONT, TOP + 0.009, s * 0.221), 0.003, CHASSIS, 0.018)
		# Chevron on the cobalt fleet panel.
		var lean := Basis(X, s * (PI * 0.5 - 0.262))
		_marks(Vector3(0.159, 0.095, s * 0.2075), lean, 1.25)
		# Gate latch, hinge ears and reflectors.
		prism([Vector2(BACK - 0.012, TOP - 0.018), Vector2(BACK + 0.03, TOP - 0.018), Vector2(BACK + 0.02, TOP + 0.016), Vector2(BACK - 0.008, TOP + 0.016)],
			s * 0.21, s * 0.232, HAZARD)
		tube(Vector3(BACK, TOP, s * 0.205), Vector3(BACK, TOP, s * 0.238), 0.008, BARE, 9)
		for x in [0.053, 0.265, 0.369]:
			box(Vector3(x, 0.024, s * 0.184), Vector3(0.026, 0.01, 0.006), lens(AMBER.darkened(0.2)), 0, Basis(X, -s * 0.25))
	# Raked headboard with ribs and a low lip under the conveyor.
	loft(PackedVector3Array([Vector3(FRONT - 0.01, 0.0, 0.17), Vector3(FRONT - 0.01, 0.0, -0.17), Vector3(FRONT, TOP, -0.215), Vector3(FRONT, TOP, 0.215)]),
		PackedVector3Array([Vector3(FRONT + 0.003, 0.0, 0.17), Vector3(FRONT + 0.003, 0.0, -0.17), Vector3(FRONT + 0.013, TOP, -0.215), Vector3(FRONT + 0.013, TOP, 0.215)]), YELLOW)
	bar(Vector3(FRONT + 0.004, TOP, -0.226), Vector3(FRONT + 0.004, TOP, 0.226), 0.02, HAZARD)
	for z in [-0.13, 0.0, 0.13]:
		bar(Vector3(FRONT + 0.008, 0.01, z), Vector3(FRONT + 0.016, TOP - 0.01, z), 0.012, YELLOW.darkened(0.1))
	# Pivot knuckles and ram brackets below the floor.
	for s: float in [-1.0, 1.0]:
		tube(Vector3(0, 0, s * 0.05), Vector3(0, 0, s * 0.084), 0.016, GUNMETAL, 10)
		box(Vector3(0.4, 0.0, s * 0.06), Vector3(0.036, 0.018, 0.03), GUNMETAL)
	if rank >= 2:
		# Greedy boards raise the sides over the front half.
		for s: float in [-1.0, 1.0]:
			box(Vector3(0.17, TOP + 0.026, s * 0.224), Vector3(0.5, 0.036, 0.008), COBALT)
			for x in [-0.06, 0.055, 0.17, 0.285, 0.4]:
				box(Vector3(x, TOP + 0.024, s * 0.23), Vector3(0.012, 0.042, 0.006), YELLOW)


## Strip of the flared side between two heights, offset outward and thickened.
func _wall(x0: float, x1: float, s: float, y0: float, y1: float, offset: float, thick: float, color: Color) -> void:
	var inner := PackedVector3Array()
	var outer := PackedVector3Array()
	for p: Vector2 in [Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)]:
		var z := 0.166 + p.y * 0.27 + offset
		inner.append(Vector3(p.x, p.y, s * z))
		outer.append(Vector3(p.x, p.y, s * (z + thick)))
	loft(inner, outer, color)


## Top-hung tailgate, drawn hanging from the hinge at the origin.
func _gate() -> void:
	var near := PackedVector3Array()
	var far := PackedVector3Array()
	for p: Vector2 in [Vector2(-0.162, -0.168), Vector2(-0.162, 0.168), Vector2(-0.004, 0.209), Vector2(-0.004, -0.209)]:
		near.append(Vector3(0.0, p.x, p.y))
		far.append(Vector3(-0.012, p.x, p.y))
	loft(near, far, YELLOW)
	tube(Vector3(0, 0, -0.2), Vector3(0, 0, 0.2), 0.0075, GUNMETAL, 9)
	for z in [-0.12, 0.0, 0.12]:
		bar(Vector3(-0.015, -0.006, z), Vector3(-0.015, -0.158, z * 0.96), 0.014, CHASSIS)
	box(Vector3(-0.0155, -0.142, 0), Vector3(0.009, 0.032, 0.33), HAZARD)
	_stripes(Vector3(-0.0205, -0.142, 0), 0.32, 0.028, Basis(Y, -PI * 0.5), 9)
	box(Vector3(-0.015, -0.068, 0.06), Vector3(0.006, 0.042, 0.078), COBALT)
	box(Vector3(-0.015, -0.068, -0.06), Vector3(0.006, 0.042, 0.078), COBALT)


# --- Cutter head, local to the boom pivot -------------------------------------

func _boom() -> void:
	var hub := Vector3(DRUM.x, DRUM.y, 0)
	for s: float in [-1.0, 1.0]:
		var z := s * 0.207
		# Boxed lift arm, drive motor and cheek of the gathering pan.
		prism([Vector2(-0.018, 0.016), Vector2(-0.016, -0.02), Vector2(0.1, -0.078), Vector2(0.142, -0.066), Vector2(0.138, -0.03), Vector2(0.05, 0.022)],
			z - 0.008, z + 0.01, YELLOW)
		tube(Vector3(0, 0, s * 0.18), Vector3(0, 0, s * 0.224), 0.019, GUNMETAL, 12)
		tube(hub + Z * s * 0.197, hub + Z * s * 0.23, 0.032, COBALT, 14, 0.026)
		tube(hub + Z * s * 0.23, hub + Z * s * 0.235, 0.014, BARE, 10)
		bolts(Vector3(0.02, 0.004, s * 0.217), Vector3(0.082, -0.03, s * 0.217), 4, Z * s, 0.0045)
		prism([Vector2(0.0, -0.03), Vector2(0.0, -0.132), Vector2(0.09, -0.142), Vector2(0.105, -0.12), Vector2(0.07, -0.065)],
			s * 0.194, s * 0.201, CHASSIS)
	# Curved pan and its sharpened lip.
	var last := Vector3(-0.012, -0.09, 0)
	for p: Vector2 in [Vector2(0.004, -0.121), Vector2(0.034, -0.138), Vector2(0.078, -0.146)]:
		var next := Vector3(p.x, p.y, 0)
		bar(last, next, 0.007, GUNMETAL, 0.39)
		last = next
	bar(last, last + Vector3(0.024, -0.002, 0), 0.005, BARE, 0.39)
	# Rear spill hood, bonded to the arms and open at the conveyor throat.
	for span: Vector2 in [Vector2(-0.207, -0.02), Vector2(0.132, 0.207)]:
		var middle := (span.x + span.y) * 0.5
		var before := Vector3.ZERO
		for i in 4:
			var angle := lerpf(2.0, 3.1, i / 3.0)
			var p := hub + Vector3(cos(angle), sin(angle), 0) * 0.101 + Z * middle
			if i > 0:
				bar(before, p, 0.007, YELLOW, span.y - span.x)
			before = p
	_cutter(hub)


func _cutter(hub: Vector3) -> void:
	# Two opposed scrolls of tungsten picks draw ore toward the belt.
	_move(Motion.WHEEL, 1.0, DRUM)
	var axis := Basis(X, Z, X.cross(Z))
	lathe(hub, [Vector2(0.05, -0.192), Vector2(0.056, -0.186), Vector2(0.056, 0.186), Vector2(0.05, 0.192)], [BARE, GUNMETAL, BARE], 16, axis)
	for z in [-0.19, 0.055, 0.19]:
		tube(hub + Z * (z - 0.004), hub + Z * (z + 0.004), 0.065, BARE, 16)
	const PICKS := 17
	for start in 3:
		for i in PICKS:
			var z := lerpf(-0.18, 0.18, (i + 0.5) / PICKS)
			var angle: float = start * TAU / 3.0 + absf(z - 0.055) * 15.0
			var radial := Vector3(cos(angle), sin(angle), 0)
			var lead := Vector3(sin(angle), -cos(angle), 0)
			var root := hub + radial * 0.052 + Z * z
			var tip := hub + radial * 0.086 + lead * 0.016 + Z * z
			var neck := root.lerp(tip, 0.6)
			box(root + radial * 0.008, Vector3(0.02, 0.022, 0.02), CHASSIS, 0, Basis(radial, lead, radial.cross(lead)))
			tube(root, neck, 0.0075, GUNMETAL, 6)
			tube(neck, tip, 0.0065, BARE.lightened(0.2), 6, 0.0015)
	_still()


## Paired three-stage hoist rams drawn along +X at their closed length.
func _ram() -> void:
	for z in [-0.06, 0.06]:
		var at := Vector3(0, 0, z)
		tube(at - X * 0.008, at + X * 0.128, 0.0175, YELLOW, 12)
		tube(at + X * 0.12, at + X * 0.13, 0.02, GUNMETAL, 12)
		_move(Motion.RECOIL, 0.5, Vector2(-1, 0))
		tube(at + X * 0.008, at + X * 0.134, 0.013, BARE, 12)
		_move(Motion.RECOIL, 1.0, Vector2(-1, 0))
		tube(at + X * 0.01, at + X * 0.142, 0.0085, BARE.lightened(0.25), 10)
		tube(at + Vector3(0.142, 0, -0.014), at + Vector3(0.142, 0, 0.014), 0.012, GUNMETAL, 10)
		_still()


# --- Ore ----------------------------------------------------------------------

## Buffers for the ore shader. CUSTOM0 holds a chunk's own offset and its kind.
class Rubble:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var spot := PackedVector2Array()
	var traits := PackedVector2Array()
	var shape := PackedFloat32Array()
	var random := RandomNumberGenerator.new()

	func corner(at: Vector3, normal: Vector3, color: Color, uv: Vector2, extra: Vector2, offset: Vector3, kind: float) -> void:
		points.append(at)
		normals.append(normal)
		colors.append(color)
		spot.append(uv)
		traits.append(extra)
		shape.append_array([offset.x, offset.y, offset.z, kind])

	func color() -> Color:
		if random.randf() < 0.13:
			return Color(0.75, 0.52, 0.16, 0.85)
		return Color(Color("87674b").lerp(Color("4f4136"), random.randf()), 0.0)

	## An angular lump: an icosahedron with every corner knocked in or out.
	func chunk(at: Vector3, size: float, uv: Vector2, extra: Vector2, kind: float) -> void:
		var g := (1.0 + sqrt(5.0)) * 0.5
		var hull: Array[Vector3] = [Vector3(-1, g, 0), Vector3(1, g, 0), Vector3(-1, -g, 0), Vector3(1, -g, 0),
			Vector3(0, -1, g), Vector3(0, 1, g), Vector3(0, -1, -g), Vector3(0, 1, -g),
			Vector3(g, 0, -1), Vector3(g, 0, 1), Vector3(-g, 0, -1), Vector3(-g, 0, 1)]
		var turn := Basis.from_euler(Vector3(random.randf(), random.randf(), random.randf()) * TAU)
		var squash := Vector3(1.0, random.randf_range(0.62, 0.95), random.randf_range(0.7, 1.0))
		for i in 12:
			hull[i] = turn * (hull[i].normalized() * squash * size * random.randf_range(0.78, 1.16))
		var faces := [0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8,
			3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1]
		var tint := color()
		for i in range(0, 60, 3):
			var a := hull[faces[i]]
			var b := hull[faces[i + 1]]
			var c := hull[faces[i + 2]]
			var normal := (c - a).cross(b - a).normalized()
			if normal.dot(a + b + c) < 0.0:
				normal = -normal
				var swap := b
				b = c
				c = swap
			for p: Vector3 in [a, b, c]:
				corner(at + p, normal, tint, uv, extra, p, kind)

	func finish() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_TEX_UV] = spot
		arrays[Mesh.ARRAY_TEX_UV2] = traits
		arrays[Mesh.ARRAY_CUSTOM0] = shape
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
			Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		return mesh


static func _ore() -> ShaderMaterial:
	if not _ore_material:
		var shader := Shader.new()
		shader.code = ORE_COAT
		_ore_material = ShaderMaterial.new()
		_ore_material.shader = shader
		_ore_material.set_shader_parameter("foot", BELT_FOOT)
		_ore_material.set_shader_parameter("head", BELT_HEAD)
		_ore_material.set_shader_parameter("pivot", TAIL_PIVOT)
	return _ore_material


## The shader's heap() at full cargo, so the resting mesh has honest bounds.
static func _heaped(p: Vector2, lump: float) -> Vector3:
	var away := (p.x - 0.32) / 1.32
	var y := 0.143 + 0.098 * maxf((1.0 - away * away) * (1.0 - p.y * p.y * 0.92), 0.0) + (lump - 0.5) * 0.022
	return Vector3(lerpf(-0.086, 0.408, p.x * 0.5 + 0.5), y, p.y * (0.158 + minf(y, 0.175) * 0.27))


static func _ore_mesh() -> ArrayMesh:
	var rubble := Rubble.new()
	_heap(rubble)
	# The heap rests on the bed. What is in the air belongs to the truck.
	for i in rubble.points.size():
		rubble.points[i] += TAIL_PIVOT
	_loose(rubble)
	var mesh := rubble.finish()
	mesh.surface_set_material(0, _ore())
	return mesh


static func _heap(rubble: Rubble) -> void:
	const COLUMNS := 16
	const ROWS := 12
	rubble.random.seed = 4103
	var lumps := PackedFloat32Array()
	for i in (COLUMNS + 1) * (ROWS + 1):
		lumps.append(rubble.random.randf())
	for i in COLUMNS:
		for j in ROWS:
			var tint := Color(Color("745741").lerp(Color("614c3b"), rubble.random.randf()), 0.0)
			for k: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var at := Vector2i(i, j) + k
				var uv := Vector2(at.x * 2.0 / COLUMNS - 1.0, at.y * 2.0 / ROWS - 1.0)
				var lump := lumps[at.x * (ROWS + 1) + at.y]
				rubble.corner(_heaped(uv, lump), Y, tint, uv, Vector2(lump, 0), Vector3.ZERO, 0.0)
	# Skirt down to the floor closes the open edge of a partial load.
	var rim: Array[Vector2i] = []
	for i in COLUMNS:
		rim.append(Vector2i(i, 0))
	for j in ROWS:
		rim.append(Vector2i(COLUMNS, j))
	for i in COLUMNS:
		rim.append(Vector2i(COLUMNS - i, ROWS))
	for j in ROWS:
		rim.append(Vector2i(0, ROWS - j))
	for i in rim.size():
		var a := rim[i]
		var b := rim[(i + 1) % rim.size()]
		var tint := Color(Color("5c4a3c"), 0.0)
		for item: Array in [[a, 0.0], [b, 1.0], [b, 0.0], [a, 0.0], [a, 1.0], [b, 1.0]]:
			var at: Vector2i = item[0]
			var uv := Vector2(at.x * 2.0 / COLUMNS - 1.0, at.y * 2.0 / ROWS - 1.0)
			var lump := lumps[at.x * (ROWS + 1) + at.y]
			var point := _heaped(uv, lump)
			if item[1] > 0.5:
				point = Vector3(point.x, 0.014, uv.y * 0.162)
			rubble.corner(point, Y, tint, uv, Vector2(lump, 0), Vector3.ZERO, item[1])
	# Lumps surface one after another, the largest settling low on the pile.
	for i in ORE_CHUNKS:
		var uv := Vector2(rubble.random.randf_range(-0.93, 0.93), rubble.random.randf_range(-0.88, 0.88))
		var ripe := float(i) / ORE_CHUNKS * 0.86
		var size := rubble.random.randf_range(0.013, 0.031) * (1.0 - 0.25 * uv.length_squared() * 0.5)
		var seed_ := rubble.random.randf()
		rubble.chunk(_heaped(uv, 0.5) + Y * (seed_ - 0.35) * 0.012, size, uv, Vector2(seed_, ripe), 2.0)


static func _loose(rubble: Rubble) -> void:
	rubble.random.seed = 977
	for i in LOOSE_CHUNKS:
		var uv := Vector2((i + rubble.random.randf()) / LOOSE_CHUNKS, rubble.random.randf_range(-0.95, 0.95))
		var extra := Vector2(rubble.random.randf(), rubble.random.randf())
		# At rest the pieces lie along the belt, inside the vehicle's silhouette.
		var at := BELT_FOOT.lerp(BELT_HEAD, uv.x) + Z * uv.y * 0.035
		rubble.chunk(at, rubble.random.randf_range(0.009, 0.019), uv, extra, 3.0)
