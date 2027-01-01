extends "res://client/models/forge.gd"
## Weathered military finish and moving parts for vehicles. Track links, wheels,
## recoiling guns and sensors are posed on the GPU, so each assembly stays one
## draw call and identical units keep sharing every mesh and material.

# Vertex alpha selects the finish. Forge.lens() keeps using zero for lamps.
const GUNMETAL := Color(0.30, 0.315, 0.325, 0.85)
const BARE := Color(0.50, 0.505, 0.49, 0.85)
const SOOT := Color(0.115, 0.12, 0.125, 0.85)
const TYRE := Color(0.135, 0.137, 0.135, 0.7)
const CANVAS := Color(0.42, 0.39, 0.29, 0.7)
const VOID := Color(0.035, 0.04, 0.045, 0.7)
const GLAZE := Color(0.10, 0.17, 0.20, 0.55)
const STENCIL := Color(0.80, 0.79, 0.71)

enum Motion { FIXED, LINK, WHEEL, RECOIL, SPIN, WHIP }

# Hardware smaller than this many metres is dropped once it covers under a pixel.
const FINE_DETAIL := 0.007
const SAMPLES := 64
const COAT := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

instance uniform float travel = 0.0;
instance uniform float recoil = 0.0;
instance uniform float clock = 0.0;
instance uniform float pace = 0.0;
uniform vec2 route[64];
uniform float circuit = 1.0;

varying vec3 rest;
varying vec3 face;
varying vec4 edges;
varying float height;

// The loop runs rearward under the wheels and forward over the return rollers.
void along(float s, out vec2 at, out vec2 tangent) {
	float f = fract(s / circuit) * 64.0;
	int i = int(f) & 63;
	vec2 a = route[(i + 63) & 63];
	vec2 b = route[i];
	vec2 c = route[(i + 1) & 63];
	vec2 d = route[(i + 2) & 63];
	at = mix(b, c, fract(f));
	tangent = normalize(mix(c - a, d - b, fract(f)));
}

vec2 turned(vec2 v, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return vec2(c * v.x - s * v.y, s * v.x + c * v.y);
}

void vertex() {
	rest = VERTEX;
	face = NORMAL;
	edges = CUSTOM0;
	int motion = int(UV.y + 0.5);
	if (motion == 1) {
		vec2 p0; vec2 t0; vec2 p1; vec2 t1;
		along(UV.x, p0, t0);
		along(UV.x + travel, p1, t1);
		vec2 n0 = vec2(-t0.y, t0.x);
		vec2 n1 = vec2(-t1.y, t1.x);
		vec2 v = VERTEX.xy - p0;
		VERTEX.xy = p1 + t1 * dot(v, t0) + n1 * dot(v, n0);
		NORMAL.xy = t1 * dot(NORMAL.xy, t0) + n1 * dot(NORMAL.xy, n0);
	} else if (motion == 2) {
		float angle = -mod(travel / UV.x, TAU);
		VERTEX.xy = UV2 + turned(VERTEX.xy - UV2, angle);
		NORMAL.xy = turned(NORMAL.xy, angle);
	} else if (motion == 3) {
		VERTEX.xy -= UV2 * UV.x * recoil;
	} else if (motion == 4) {
		float angle = mod(clock * UV.x, TAU);
		VERTEX.xz = UV2 + turned(VERTEX.xz - UV2, angle);
		NORMAL.xz = turned(NORMAL.xz, angle);
	} else if (motion == 5) {
		float h = max(VERTEX.y - UV.x, 0.0);
		float sway = sin(clock * 6.1 + UV2.x * 40.0) * (0.12 + pace * 0.25);
		VERTEX.x -= h * h * (pace * 0.9 + sway + recoil * 0.8);
		VERTEX.z += h * h * 0.6 * sway;
	}
	height = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

float hash21(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.11369, 0.13787));
	q += dot(q, q.yzx + 19.19);
	return fract((q.x + q.y) * q.z);
}

float cloud(vec2 p) {
	vec2 f = fract(p);
	vec2 cell = floor(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(cell), hash21(cell + vec2(1, 0)), f.x),
		mix(hash21(cell + vec2(0, 1)), hash21(cell + vec2(1)), f.x), f.y);
}

void fragment() {
	// Wear is attached to the rest pose and never swims across a moving part.
	vec3 n = abs(face);
	vec2 uv = n.y > max(n.x, n.z) ? rest.xz : vec2(n.x > n.z ? rest.z : rest.x, rest.y);
	float pixel = max(length(dFdx(rest)), length(dFdy(rest)));
	float fine = 1.0 - smoothstep(0.004, 0.016, pixel);
	float lamp = 1.0 - smoothstep(0.1, 0.4, COLOR.a);
	float glass = step(0.4, COLOR.a) * step(COLOR.a, 0.62);
	float matte = step(0.62, COLOR.a) * step(COLOR.a, 0.77);
	float metal = step(0.77, COLOR.a) * step(COLOR.a, 0.92);
	float paint = step(0.92, COLOR.a);
	float solid = (1.0 - lamp) * (1.0 - glass);

	float broad = cloud(uv * 7.0 + 3.7);
	float mottled = cloud(uv * 31.0) * 0.6 + cloud(uv * 74.0) * 0.4;
	float grain = hash21(floor(uv * 230.0)) - 0.5;
	float upright = 1.0 - smoothstep(0.35, 0.75, n.y);
	float streak = cloud(uv * vec2(85.0, 7.0)) * upright;

	vec3 c = COLOR.rgb;
	c *= 0.84 + broad * 0.2 + (mottled - 0.5) * 0.22 * solid + grain * 0.07 * fine * solid;
	// Soft-edged disruptive bands flow across neighbouring plates.
	float hue = max(max(COLOR.r, COLOR.g), COLOR.b) - min(min(COLOR.r, COLOR.g), COLOR.b);
	float bands = cloud(rest.xz * vec2(5.2, 4.1) + rest.y * vec2(3.0, 2.2) + 9.3) + (mottled - 0.5) * 0.07;
	c *= 1.0 - 0.27 * paint * smoothstep(0.50, 0.55, bands) * (1.0 - smoothstep(0.13, 0.17, hue));
	// Faded paint on horizontal plates, rust and oil runs on vertical ones.
	c = mix(c, vec3(dot(c, vec3(0.3, 0.59, 0.11))) * 1.16, paint * smoothstep(0.55, 1.0, face.y) * 0.24);
	c = mix(c, vec3(0.25, 0.165, 0.10), solid * smoothstep(0.66, 0.95, streak) * (0.18 + metal * 0.2));

	// Chipped edges reveal bright steel over a darker primer line.
	float rim = min(min(edges.x, edges.y), min(edges.z, edges.w));
	float width = 0.0022 + 0.0034 * mottled + pixel * 0.35;
	float worn = (1.0 - smoothstep(width * 0.35, width, rim)) * smoothstep(0.24, 0.62, mottled * 0.7 + broad * 0.3);
	float primer = (1.0 - smoothstep(width, width * 2.3, rim)) * (1.0 - worn);
	c *= 1.0 - 0.17 * primer * solid;
	float bright = worn * (paint * 0.62 + metal * 0.75 + matte * 0.12) * (0.7 + 0.3 * max(face.y, 0.0));
	c = mix(c, vec3(0.60, 0.59, 0.55), bright);

	// Dry mud climbs from the running gear, dust settles on decks.
	float mud = (1.0 - smoothstep(0.02, 0.27, height + (mottled - 0.5) * 0.12)) * (0.55 + 0.45 * broad);
	float settled = smoothstep(0.6, 1.0, face.y) * smoothstep(0.35, 0.85, broad * 0.6 + mottled * 0.4);
	c = mix(c, vec3(0.335, 0.285, 0.205), solid * (mud * 0.42 + settled * 0.15));
	c *= mix(1.0, 0.62, solid * smoothstep(0.1, 0.9, -face.y));
	// Bright daylight already lifts these pigments well above their swatches.
	c *= mix(0.58, 0.82, smoothstep(0.0, 0.2, height)) + lamp * 0.18;

	if (!OUTPUT_IS_SRGB) {
		c = pow((c + 0.055) / 1.055, vec3(2.4));
	}
	ALBEDO = c;
	METALLIC = metal * 0.5 + bright * 0.35;
	ROUGHNESS = clamp(0.61 * paint + 0.45 * metal + 0.88 * matte + 0.12 * glass + 0.3 * lamp
		+ solid * (mud * 0.25 + (broad - 0.5) * 0.16) - bright * 0.12, 0.08, 1.0);
	EMISSION = COLOR.rgb * lamp * 0.8;
}
"""

static var _shader: Shader
static var _plain: ShaderMaterial
static var _routes := {}

## Muted livery derived from the faction color over a weathered base coat.
var coat := Color("5c6462")
var shade := Color("3f4645")
var accent := BLUE
var deep := NAVY
var _edges := PackedFloat32Array()
var _uv := PackedVector2Array()
var _pivot := PackedVector2Array()
var _tag := Vector2.ZERO
var _center := Vector2.ZERO
var _route: Dictionary
var _hidden_base := false
var _minor := false
var _distant := PackedInt32Array()


func _init(team := BLUE, level := 1) -> void:
	super(team, clampi(level, 1, 3))
	if team.r > team.b:
		coat = Color("665d49")
		shade = Color("453f33")
	# A hull carries enough of its side's color to tell friend from foe at a
	# glance across the map. Panels in the full color still mark the edges.
	accent = team.lerp(coat, 0.10)
	coat = coat.lerp(team.darkened(0.14 if team.r > team.b else 0.0), 0.50)
	shade = shade.lerp(team.darkened(0.35), 0.34)
	deep = accent.darkened(0.3)


func finish() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	arrays[Mesh.ARRAY_TEX_UV2] = _pivot
	arrays[Mesh.ARRAY_CUSTOM0] = _edges
	arrays[Mesh.ARRAY_INDEX] = _indices
	var lods := {FINE_DETAIL: _distant} if _distant.size() < _indices.size() else {}
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods,
		Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	mesh.surface_set_material(0, _finish_coat())
	return mesh


func _finish_coat() -> ShaderMaterial:
	if not _shader:
		_shader = Shader.new()
		_shader.code = COAT
		_plain = ShaderMaterial.new()
		_plain.shader = _shader
	if _route.is_empty():
		return _plain
	if not _route.has("material"):
		var material := ShaderMaterial.new()
		material.shader = _shader
		material.set_shader_parameter("route", _route.points)
		material.set_shader_parameter("circuit", _route.length)
		_route.material = material
	return _route.material


## Everything built until rest() belongs to one moving mechanism.
func _move(motion: Motion, amount: float, center := Vector2.ZERO) -> void:
	_tag = Vector2(amount, motion)
	_center = center


func _still() -> void:
	_move(Motion.FIXED, 0.0)


# Each vertex carries its distance to up to four borders. Those distances are
# linear over a plane, which gives the shader exact panel edges to wear down.
func _face(vertices: PackedVector3Array, color: Color) -> void:
	var count := vertices.size()
	var n := (vertices[2] - vertices[0]).cross(vertices[1] - vertices[0]).normalized()
	var start := _points.size()
	_points.append_array(vertices)
	for i in count:
		_normals.append(n)
		_colors.append(color)
		if i >= 2:
			_triangle(start, start + i - 1, start + i)
	var borders: Array[int] = []
	if count <= 4:
		for i in count:
			borders.append(i)
	elif count == 8:
		borders = [1, 3, 5, 7]
	else:
		for i in 4:
			borders.append(i * count / 4)
	var first := _edges.size()
	_edges.resize(first + count * 4)
	for k in 4:
		if k >= borders.size() or count > 8:
			for i in count:
				_edges[first + i * 4 + k] = 1.0
			continue
		var a := vertices[borders[k]]
		var inward := n.cross(vertices[(borders[k] + 1) % count] - a).normalized()
		var side := signf(inward.dot(vertices[(borders[k] + count / 2) % count] - a))
		for i in count:
			_edges[first + i * 4 + k] = inward.dot(vertices[i] - a) * side
	_stamp(count)


func _triangle(a: int, b: int, c: int) -> void:
	_indices.append(a)
	_indices.append(b)
	_indices.append(c)
	if not _minor:
		_distant.append(a)
		_distant.append(b)
		_distant.append(c)


func _stamp(count: int) -> void:
	for i in count:
		_uv.append(_tag)
		_pivot.append(_center)


## Round parts receive smooth normals and only wear along their rims.
func lathe(at: Vector3, curve: Array, colors: Array, steps := 12, axis := Basis.IDENTITY) -> void:
	var spokes := PackedVector3Array()
	for i in steps:
		var angle := (i + 0.5) * TAU / steps
		spokes.append(axis.x * cos(angle) + axis.z * sin(angle))
	for k in range(1, curve.size()):
		var a: Vector2 = curve[k - 1]
		var b: Vector2 = curve[k]
		var tint: Color = colors[mini(k - 1, colors.size() - 1)]
		var run := a.distance_to(b)
		var first := _points.size()
		for spoke in spokes:
			var normal := (spoke * (b.y - a.y) - axis.y * (b.x - a.x)).normalized()
			_points.append(at + axis.y * a.y + spoke * a.x)
			_points.append(at + axis.y * b.y + spoke * b.x)
			_normals.append(normal)
			_normals.append(normal)
			_colors.append(tint)
			_colors.append(tint)
			_edges.append_array([0.0, run, 1.0, 1.0, run, 0.0, 1.0, 1.0])
		_stamp(steps * 2)
		for i in steps:
			var p := first + i * 2
			var q := first + (i + 1) % steps * 2
			_triangle(p, q, q + 1)
			_triangle(p, q + 1, p + 1)
	var bottom := PackedVector3Array()
	var top := PackedVector3Array()
	for i in steps:
		bottom.append(at + axis.y * curve[0].y + spokes[steps - 1 - i] * curve[0].x)
		top.append(at + axis.y * curve[-1].y + spokes[i] * curve[-1].x)
	if not _hidden_base:
		_face(bottom, colors[0])
	_face(top, colors[-1])


## Join two matching outlines, whichever way round they were drawn.
func loft(a: PackedVector3Array, b: PackedVector3Array, color: Color) -> void:
	var n := (b[2] - b[0]).cross(b[1] - b[0])
	if n.dot(b[0] - a[0]) < 0.0:
		a = a.duplicate()
		b = b.duplicate()
		a.reverse()
		b.reverse()
	_band(a, b, color)
	_face(b, color)
	var under := a.duplicate()
	under.reverse()
	_face(under, color)


## Side profile in x and y, extruded across the hull.
func prism(profile: Array, z0: float, z1: float, color: Color) -> void:
	var a := PackedVector3Array()
	var b := PackedVector3Array()
	for p: Vector2 in profile:
		a.append(Vector3(p.x, p.y, z0))
		b.append(Vector3(p.x, p.y, z1))
	loft(a, b, color)


## Symmetric armor from half plans in x and z, listed front to back.
func tower(low: Array, y0: float, high: Array, y1: float, color: Color) -> void:
	loft(_plan(low, y0), _plan(high, y1), color)


func _plan(half: Array, y: float) -> PackedVector3Array:
	var ring := PackedVector3Array()
	for p: Vector2 in half:
		ring.append(Vector3(p.x, y, p.y))
	for i in range(half.size() - 1, -1, -1):
		ring.append(Vector3(half[i].x, y, -half[i].y))
	return ring


## A plate laid over part of a sloped quad. u runs a to b and v runs a to d.
func applique(quad: Array, u: Vector2, v: Vector2, depth: float, color: Color, taper := 0.0) -> void:
	var normal: Vector3 = (quad[1] - quad[0]).cross(quad[3] - quad[0]).normalized()
	var under := PackedVector3Array()
	var over := PackedVector3Array()
	var middle := Vector3.ZERO
	for c in [Vector2(u.x, v.x), Vector2(u.y, v.x), Vector2(u.y, v.y), Vector2(u.x, v.y)]:
		var p: Vector3 = quad[0].lerp(quad[1], c.x).lerp(quad[3].lerp(quad[2], c.x), c.y)
		under.append(p)
		middle += p * 0.25
	for p in under:
		over.append(p.move_toward(middle, taper) + normal * depth)
	loft(under, over, color)


## Fine engine louvres, thinner than the vents used on buildings.
func grate(at: Vector3, width: float, depth: float, slats: int, axis := Basis.IDENTITY) -> void:
	box(at, Vector3(width, 0.008, depth), VOID, 0, axis)
	for i in slats:
		var dx := width * ((i + 0.5) / slats - 0.5)
		box(at + axis * Vector3(dx, 0.006, 0), Vector3(width * 0.45 / slats, 0.008, depth * 0.96), GUNMETAL, 0, axis * Basis(Z, 0.3))
	for s: float in [-1.0, 1.0]:
		box(at + axis * Vector3(0, 0.004, s * depth * 0.5), Vector3(width + 0.008, 0.013, 0.006), shade, 0, axis)
		box(at + axis * Vector3(s * width * 0.5, 0.004, 0), Vector3(0.006, 0.013, depth), shade, 0, axis)


## Explosive reactive bricks with visible gaps between them.
func bricks(quad: Array, columns: int, rows: int, depth: float, color: Color, other: Color) -> void:
	for i in columns:
		for j in rows:
			applique(quad, Vector2(i + 0.07, i + 0.93) / columns, Vector2(j + 0.07, j + 0.93) / rows,
				depth, other if (i + j * 2) % 5 == 2 else color, 0.003)


func bolts(a: Vector3, b: Vector3, count: int, normal: Vector3, r := 0.005) -> void:
	_hidden_base = true
	_minor = true
	for i in count:
		var p := a.lerp(b, (i + 0.5) / count)
		tube(p, p + normal * r, r, BARE if i % 3 == 0 else GUNMETAL, 5, r * 0.7)
	_hidden_base = false
	_minor = false


## A raised pad without the face it is bonded to. axis.y points outward.
func _cap(at: Vector3, size: Vector3, color: Color, axis: Basis) -> void:
	var low := _corners(at, size.x * 0.5, size.z * 0.5, 0.0, axis)
	var high := _corners(at + axis.y * size.y, size.x * 0.46, size.z * 0.48, 0.0, axis)
	_band(low, high, color)
	_face(high, color)


## A flat inlay facing one way.
func _spot(at: Vector3, normal: Vector3, r: float, color: Color, sides := 6) -> void:
	var right := (X if absf(normal.x) < 0.9 else Y).cross(normal).normalized()
	_face(_circle(at, r, sides, Basis(right, normal, right.cross(normal))), color)


func hose(points: Array, r: float, color: Color, sides := 5) -> void:
	for i in range(1, points.size()):
		tube(points[i - 1], points[i], r, color, sides)


func disc(a: Vector3, direction: Vector3, r: float, color: Color, sides := 10) -> void:
	_spot(a + direction * 0.002, direction, r, color, sides)


func lamp(at: Vector3, r: float, color := WHITE_LIGHT) -> void:
	tube(at - X * r * 1.3, at, r * 1.25, GUNMETAL, 8, r * 1.4)
	disc(at, X, r, lens(color), 8)


func whip(at: Vector3, length: float) -> void:
	drum(at + Y * 0.012, 0.011, 0.026, SOOT, 6, 0.007)
	_move(Motion.WHIP, at.y, Vector2(at.x + at.z, 0))
	for i in 4:
		var a := at + Y * (0.02 + length * i / 4.0)
		tube(a, a + Y * length / 4.0, 0.0036 - i * 0.0004, SOOT, 4)
	_still()


## Dimensions shared by a hull and its suspension. y values are axle heights.
static func layout(kind: String, friendly: bool) -> Dictionary:
	match kind:
		"scout":
			return {"axles": [-0.202, 0.202], "radius": 0.088, "z": 0.142, "width": 0.064}
		"siege":
			if friendly:
				return {"axles": [-0.324, -0.216, -0.108, 0.0, 0.108, 0.216, 0.324], "radius": 0.05,
					"z": 0.236, "width": 0.118, "front": Vector3(0.436, 0.139, 0.05),
					"rear": Vector3(-0.432, 0.122, 0.046), "drive": 1, "sag": 0.007, "links": 54,
					"rollers": [-0.24, -0.02, 0.21]}
			return {"axles": [-0.315, -0.189, -0.063, 0.063, 0.189, 0.315], "radius": 0.059,
				"z": 0.232, "width": 0.124, "front": Vector3(0.428, 0.132, 0.046),
				"rear": Vector3(-0.424, 0.137, 0.051), "drive": -1, "sag": 0.006, "links": 50,
				"rollers": [-0.2, 0.2]}
		"flaktrack":
			# Four large wheels to a side, each on its own arm. Short, narrow and quick.
			return {"axles": [-0.204, -0.073, 0.058, 0.189], "radius": 0.052, "z": 0.148, "width": 0.068,
				"front": Vector3(0.276, 0.118, 0.034), "rear": Vector3(-0.276, 0.112, 0.032), "drive": 1, "sag": 0.008, "links": 38,
				"rollers": []}
	if friendly:
		return {"axles": [-0.27, -0.18, -0.09, 0.0, 0.09, 0.18, 0.27], "radius": 0.043,
			"z": 0.197, "width": 0.098, "front": Vector3(0.373, 0.132, 0.04),
			"rear": Vector3(-0.372, 0.137, 0.045), "drive": -1, "sag": 0.007, "links": 48,
			"rollers": [-0.19, 0.0, 0.19]}
	return {"axles": [-0.236, -0.122, -0.006, 0.112, 0.23], "radius": 0.056,
		"z": 0.186, "width": 0.092, "front": Vector3(0.338, 0.122, 0.036),
		"rear": Vector3(-0.336, 0.13, 0.043), "drive": -1, "sag": 0.014, "links": 42, "rollers": []}


## Wrap a track around its wheels, then resample it at an even spacing.
static func _wrap(kind: String, friendly: bool, plan: Dictionary) -> Dictionary:
	var key := "%s/%s" % [kind, friendly]
	if _routes.has(key):
		return _routes[key]
	var wheels: Array = [plan.front, plan.rear]
	for x in plan.axles:
		wheels.append(Vector3(x, plan.radius + 0.018, plan.radius))
	var cloud := PackedVector2Array()
	for w: Vector3 in wheels:
		for i in 40:
			cloud.append(Vector2(w.x, w.y) + Vector2.from_angle(i * TAU / 40) * (w.z + 0.009))
	var hull := Geometry2D.convex_hull(cloud)
	if not Geometry2D.is_polygon_clockwise(hull):
		hull.reverse()
	if hull[0].is_equal_approx(hull[-1]):
		hull.remove_at(hull.size() - 1)
	# Godot's 2D test assumes y down, so confirm the ground run moves rearward.
	var low := 0
	for i in hull.size():
		var next := (i + 1) % hull.size()
		var floor_here := hull[i].y + hull[next].y < hull[low].y + hull[(low + 1) % hull.size()].y - 0.0001
		if floor_here:
			low = i
	if hull[(low + 1) % hull.size()].x > hull[low].x:
		hull.reverse()
	var sums := PackedFloat32Array([0.0])
	for i in hull.size():
		sums.append(sums[-1] + hull[i].distance_to(hull[(i + 1) % hull.size()]))
	var points := PackedVector2Array()
	var span: float = plan.front.x - plan.rear.x
	var segment := 0
	for i in SAMPLES:
		var s := sums[-1] * i / SAMPLES
		while sums[segment + 1] < s:
			segment += 1
		var t := (s - sums[segment]) / (sums[segment + 1] - sums[segment])
		var p := hull[segment].lerp(hull[(segment + 1) % hull.size()], t)
		var u: float = clampf((p.x - plan.rear.x) / span, 0.0, 1.0)
		if p.y > minf(plan.front.y, plan.rear.y) + 0.02:
			var waves := maxi(plan.rollers.size() + 1, 1)
			p.y -= plan.sag * sin(PI * u) * (0.55 + 0.45 * absf(sin(PI * u * waves)))
		points.append(p)
	_routes[key] = {"points": points, "length": sums[-1]}
	return _routes[key]


static func _along(route: Dictionary, s: float) -> Transform3D:
	var f := fposmod(s / route.length, 1.0) * SAMPLES
	var i := int(f) % SAMPLES
	var p: PackedVector2Array = route.points
	var c := p[(i + 1) % SAMPLES]
	var t := (c - p[(i + SAMPLES - 1) % SAMPLES]).lerp(p[(i + 2) % SAMPLES] - p[i], f - floorf(f)).normalized()
	var at := p[i].lerp(c, f - floorf(f))
	var x := Vector3(t.x, t.y, 0)
	var y := Vector3(-t.y, t.x, 0)
	return Transform3D(Basis(x, y, x.cross(y)), Vector3(at.x, at.y, 0))


## Both sides of the suspension form one mesh and one draw.
func gear(kind: String, friendly: bool) -> void:
	var plan := layout(kind, friendly)
	if kind == "scout":
		for x in plan.axles:
			for s: float in [-1.0, 1.0]:
				_tyre(Vector3(x, plan.radius, s * plan.z), plan.radius, plan.width, s)
		return
	_route = _wrap(kind, friendly, plan)
	for s: float in [-1.0, 1.0]:
		_links(plan, s)
		for i in plan.axles.size():
			_road_wheel(Vector3(plan.axles[i], plan.radius + 0.018, s * plan.z), plan.radius, plan.width, s, friendly)
		for x in plan.rollers:
			var top: float = lerpf(plan.rear.y + plan.rear.z, plan.front.y + plan.front.z, 0.5)
			_hub(Vector3(x, top - plan.sag - 0.019, s * plan.z), 0.014, plan.width * 0.6, s)
		_sprocket(plan.front, plan, s, plan.drive > 0)
		_sprocket(plan.rear, plan, s, plan.drive < 0)
	_still()


func _links(plan: Dictionary, s: float) -> void:
	var pitch: float = _route.length / plan.links
	var width: float = plan.width
	for i in int(plan.links):
		var at := i * pitch
		var frame := _along(_route, at)
		frame.origin.z = s * plan.z
		_move(Motion.LINK, at)
		var tint := GUNMETAL if i % 5 else GUNMETAL.lightened(0.08)
		# Steel shoe, twin rubber blocks, end connectors and the centre guide.
		box(frame * Vector3(0, 0, 0), Vector3(pitch * 0.86, 0.009, width), tint, 0, frame.basis)
		_minor = true
		for side: float in [-1.0, 1.0]:
			_cap(frame * Vector3(0, 0.0045, side * width * 0.24), Vector3(pitch * 0.56, 0.006, width * 0.4), TYRE, frame.basis)
			_cap(frame * Vector3(pitch * 0.5, -0.004, side * width * 0.46), Vector3(pitch * 0.52, 0.009, width * 0.1), BARE, frame.basis)
		if i % 2 == 0:
			_cap(frame * Vector3(0, -0.0045, 0), Vector3(pitch * 0.4, 0.012, 0.009), BARE,
				Basis(frame.basis.x, -frame.basis.y, -frame.basis.z))
		_minor = false


func _road_wheel(at: Vector3, r: float, width: float, s: float, friendly: bool) -> void:
	_move(Motion.WHEEL, r, Vector2(at.x, at.y))
	var out := Basis(X, Z * s, X.cross(Z * s))
	var rim := width * 0.44
	lathe(at, [Vector2(r, -rim), Vector2(r, -0.008)], [TYRE], 12, out)
	lathe(at, [Vector2(r, 0.008), Vector2(r, rim), Vector2(r * 0.8, rim + 0.002), Vector2(r * 0.72, rim - 0.009),
		Vector2(r * 0.4, rim - 0.006), Vector2(r * 0.32, rim + 0.007), Vector2(r * 0.2, rim + 0.009)],
		[TYRE, TYRE, shade, coat, GUNMETAL, BARE], 12, out)
	# Lightening holes make the rotation readable at close zoom.
	var holes := 6 if friendly else 5
	_minor = friendly
	for i in holes:
		var spoke := Vector3.RIGHT.rotated(Z, i * TAU / holes)
		var p := at + Z * s * (rim - 0.0075) + spoke * r * 0.57
		if friendly:
			_spot(p + Z * s * 0.002, Z * s, r * 0.12, VOID, 6)
		else:
			_cap(p, Vector3(r * 0.36, 0.007, r * 0.14), GUNMETAL, Basis(spoke, Z * s, spoke.cross(Z * s)))
	_minor = false


func _hub(at: Vector3, r: float, width: float, s: float) -> void:
	_move(Motion.WHEEL, r, Vector2(at.x, at.y))
	tube(at - Z * s * width * 0.5, at + Z * s * width * 0.5, r, GUNMETAL, 8)


func _sprocket(wheel: Vector3, plan: Dictionary, s: float, driven: bool) -> void:
	var at := Vector3(wheel.x, wheel.y, s * plan.z)
	var r := wheel.z
	_move(Motion.WHEEL, r, Vector2(at.x, at.y))
	var out := Basis(X, Z * s, X.cross(Z * s))
	var rim: float = plan.width * 0.46
	lathe(at, [Vector2(r * 0.8, -rim), Vector2(r * 0.8, rim - 0.01), Vector2(r * 0.9, rim - 0.01), Vector2(r * 0.9, rim),
		Vector2(r * 0.66, rim + 0.001), Vector2(r * 0.6, rim - 0.008), Vector2(r * 0.35, rim - 0.006), Vector2(r * 0.28, rim + 0.007)],
		[SOOT, GUNMETAL, GUNMETAL, coat, shade, shade, BARE], 14, out)
	for i in (11 if driven else 5):
		var spoke := Vector3.RIGHT.rotated(Z, i * TAU / (11 if driven else 5))
		var basis_ := Basis(spoke, Z * s, spoke.cross(Z * s))
		if driven:
			box(at + spoke * r * 0.94 + Z * s * (rim - 0.006), Vector3(r * 0.22, 0.008, r * 0.2), BARE, 0, basis_)
		else:
			box(at + spoke * r * 0.48 + Z * s * (rim - 0.004), Vector3(r * 0.36, 0.008, r * 0.14), GUNMETAL, 0, basis_)
	if driven:
		for i in 6:
			var spoke := Vector3.RIGHT.rotated(Z, i * TAU / 6)
			tube(at + spoke * r * 0.47 + Z * s * (rim - 0.007), at + spoke * r * 0.47 + Z * s * (rim - 0.001), r * 0.07, BARE, 5)


func _tyre(at: Vector3, r: float, width: float, s: float) -> void:
	_move(Motion.WHEEL, r, Vector2(at.x, at.y))
	var out := Basis(X, Z * s, X.cross(Z * s))
	var w := width * 0.5
	lathe(at, [Vector2(r * 0.72, -w), Vector2(r * 0.93, -w * 0.88), Vector2(r * 0.97, -w * 0.5), Vector2(r * 0.97, w * 0.5),
		Vector2(r * 0.93, w * 0.88), Vector2(r * 0.72, w), Vector2(r * 0.62, w * 0.98), Vector2(r * 0.55, w * 0.55),
		Vector2(r * 0.3, w * 0.62), Vector2(r * 0.26, w * 1.02), Vector2(r * 0.15, w * 1.08)],
		[TYRE, TYRE, TYRE, TYRE, TYRE, GUNMETAL, shade, coat, coat, GUNMETAL], 20, out)
	# Alternating tread lugs cut a rugged outline.
	for i in 18:
		var spoke := Vector3.RIGHT.rotated(Z, i * TAU / 18)
		var frame := Basis(spoke, spoke.cross(Z).normalized() * -1.0, Z)
		var offset := w * 0.44 * (1.0 if i % 2 else -1.0)
		box(at + spoke * r * 0.965 + Z * offset, Vector3(r * 0.07, r * 0.19, w * 1.0), TYRE.lightened(0.05), 0, frame)
	for i in 8:
		var spoke := Vector3.RIGHT.rotated(Z, i * TAU / 8)
		var p := at + spoke * r * 0.42 + Z * s * w * 0.58
		tube(p, p + Z * s * 0.006, 0.005, BARE, 5)
	for i in 4:
		var spoke := Vector3.RIGHT.rotated(Z, i * TAU / 4 + 0.4)
		tube(at + spoke * r * 0.51 + Z * s * w * 0.5, at + spoke * r * 0.51 + Z * s * w * 0.62, r * 0.05, VOID, 5)
	_still()


## Pose one spawned model. Distances are cumulative and time stops with the battle.
static func drive(model: Node3D, distance: float, speed: float, recoil: float, time: float) -> void:
	var body := model.get_node_or_null("Body") as GeometryInstance3D
	var turret := model.get_node_or_null("Turret") as GeometryInstance3D
	var pace := clampf(absf(speed) / 2.0, 0.0, 1.0)
	var kick := clampf(recoil, 0.0, 1.0)
	for part: GeometryInstance3D in [model.get_node_or_null("Gear"), body, turret]:
		if part:
			part.set_instance_shader_parameter("travel", distance)
			part.set_instance_shader_parameter("recoil", kick)
			part.set_instance_shader_parameter("clock", time)
			part.set_instance_shader_parameter("pace", pace)
	if body and turret:
		rock(body, turret, distance, pace, kick, time)


## Springs react to rough ground and to the direction the gun was fired. The
## turret keeps the yaw it was given.
static func rock(body: Node3D, turret: Node3D, distance: float, pace: float, kick: float, time: float) -> void:
	if not turret.has_meta("mount"):
		turret.set_meta("mount", turret.position)
	var aim := turret.rotation.y
	var rest := sway(distance, pace, kick, time, aim)
	var lift := Vector3(0, rest.y, 0)
	body.position = lift
	body.rotation = Vector3(rest.x, 0, rest.z)
	turret.position = body.basis * (turret.get_meta("mount") as Vector3) + lift
	turret.rotation = leaning(rest, aim)


## How a hull sits on its springs at this moment: roll, lift and pitch.
static func sway(distance: float, pace: float, kick: float, time: float, aim: float) -> Vector3:
	return Vector3((sin(distance * 7.3) + 0.6 * sin(distance * 12.7)) * 0.006 * pace + kick * 0.035 * sin(aim),
		(sin(distance * 9.7) * 0.0022 + 0.001) * pace + sin(time * 21.0) * 0.0005,
		(sin(distance * 5.1 + 0.8) + 0.5 * sin(distance * 10.9)) * 0.008 * pace + kick * 0.035 * cos(aim))


## The same tilt in the turret's own frame, so its commanded yaw is left untouched.
static func leaning(rest: Vector3, aim: float) -> Vector3:
	return Vector3(rest.x * cos(aim) - rest.z * sin(aim), aim, rest.x * sin(aim) + rest.z * cos(aim))
