extends "res://client/models/running_gear.gd"
## Builds what flies. An aircraft is one mesh with everything in it, and all of one
## kind and side are drawn in one call. So every moving part is posed on the GPU,
## from the same four numbers that move the tracks and guns of a vehicle:
##
##   travel   the fraction is the turn of the rotors, or the flicker of the exhaust.
##            The whole number is its speed, from 0 to PACES: rotors lean and the
##            exhaust grows
##   recoil   how far it is armed, 0 to 1, plus 2 when it is hurt and 4 when it is
##            about to fall
##   pace     its height, 0 to 1: gear, wings and rotors go from the pad to the sky
##   clock    seconds, the same for all. Only the lights blink by it
##
## aircraft.gd works them out. Nobody else needs to know how they are packed.
##
## Ships are built with the same tools and drawn with the same shader, so the graphics
## chip has nothing new to learn for them. hull.gd says what the numbers mean there.

## Kinds of motion, in the place where running_gear.gd keeps its own. Those from GUN
## on belong to ships.
enum Air { FIXED, ROTOR, LEG, STORE, NACELLE, DISC, FLAME, WING, BLINK, BEAM, GUN, BARREL, HINGE, RADAR, CARGO, RACK }
## Metres that must be a pixel before the finer shape is drawn. Below that the whole
## aircraft is a few dozen triangles.
const AFAR := 0.021
const PACES := 32.0
const VERTEX := """
uniform vec3 hubs[4];
// The axle the rotors lean about, and how far at full speed.
uniform vec2 axle = vec2(0.0);
uniform float leaning = 0.0;
// How deep a submarine goes, and the stern and bow of a hull that is being built.
uniform float draught = 0.0;
uniform vec2 keel = vec2(0.0);
uniform vec3 owner = vec3(0.0);
varying float deep;
varying float line;
varying float grown;
varying float film;
varying float glow;
varying float harm;

vec2 turned(vec2 v, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return vec2(c * v.x - s * v.y, s * v.x + c * v.y);
}

void vertex() {
	rest = VERTEX;
	face = NORMAL;
	edges = CUSTOM0;
	film = 1.0;
	glow = 1.0;
	deep = 0.0;
	line = 0.0;
	// From 100 on the first number says how much of a hull has been built.
	grown = travel > 99.5 ? mix(keel.x, keel.y, travel * 0.01 - 1.0) : 1000.0;
	int motion = int(UV.y + 0.5);
	if (motion >= 16) {
		// The contour. One pixel wide, and never so wide that it swallows a shape.
		motion -= 16;
		line = 1.0;
		float pixels = abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y * 0.5;
		VERTEX += NORMAL * min(1.1 / pixels, 0.008);
	}
	float up = clamp(pace, 0.0, 1.0);
	float fast = clamp(floor(travel) / 32.0, 0.0, 1.0) * up;
	float turn = travel > 99.5 ? 0.0 : fract(travel);
	float armed = mod(recoil, 2.0);
	harm = floor(recoil * 0.5 + 0.01);
	float spun = smoothstep(0.15, 0.75, up);
	if (motion == 1 || motion == 5) {
		// Blades fade while their disc comes up. Neighbours turn against each other.
		int hub = int(UV.x + 0.5);
		float angle = turn * TAU * ((hub & 1) == 0 ? 1.0 : -1.0);
		VERTEX.xz = hubs[hub].xz + turned(VERTEX.xz - hubs[hub].xz, angle);
		NORMAL.xz = turned(NORMAL.xz, angle);
		film = motion == 1 ? 1.0 - 0.40 * spun : UV2.x * spun;
	}
	if (motion == 1 || motion == 5 || motion == 4) {
		VERTEX.xy = axle + turned(VERTEX.xy - axle, -leaning * fast);
		NORMAL.xy = turned(NORMAL.xy, -leaning * fast);
	} else if (motion == 2) {
		// Legs draw into the belly.
		VERTEX = mix(VERTEX, vec3(UV2.x, UV.x, UV2.y), smoothstep(0.25, 0.7, up));
	} else if (motion == 3) {
		if (armed < UV.x) {
			VERTEX = vec3(0.0, 0.1, 0.0);
		}
	} else if (motion == 6) {
		float power = up * (0.30 + 0.70 * fast) * (1.0 + 0.10 * sin(turn * TAU) + 0.06 * sin(turn * TAU * 3.0));
		VERTEX.x = UV2.x + (VERTEX.x - UV2.x) * power;
		film = (1.0 - UV.x) * smoothstep(0.0, 0.2, up);
	} else if (motion == 7) {
		// Outer wings stand folded on the pad and swing out on the way up.
		float side = sign(UV2.y);
		float fold = UV.x * (1.0 - smoothstep(0.05, 0.60, up));
		vec2 arm = turned(vec2((VERTEX.z - UV2.y) * side, VERTEX.y - UV2.x), fold);
		VERTEX.z = UV2.y + arm.x * side;
		VERTEX.y = UV2.x + arm.y;
		vec2 way = turned(vec2(NORMAL.z * side, NORMAL.y), fold);
		NORMAL.z = way.x * side;
		NORMAL.y = way.y;
	} else if (motion == 8) {
		glow = 0.25 + 1.75 * step(0.82, fract(clock * 0.8 + UV.x));
	} else if (motion == 9) {
		film = (1.0 - UV.x) * (1.0 - UV.x) * 0.55 * smoothstep(0.4, 1.0, up);
	} else if (motion >= 10) {
		if (motion == 12 || motion == 15) {
			// A ramp falls and a rack of tubes rises, each about its own hinge.
			vec2 pin = motion == 12 ? UV2 : vec2(UV2.x + axle.x, axle.y);
			VERTEX.xy = pin + turned(VERTEX.xy - pin, UV.x * armed);
			NORMAL.xy = turned(NORMAL.xy, UV.x * armed);
		}
		if (motion == 14) {
			// Who stands in a hold: for each place 0 nobody, 1 soldiers, 2 a vehicle.
			float place = floor(UV.x * 0.25);
			if (abs(mod(floor(floor(travel) / pow(3.0, place) + 0.001), 3.0) - (UV.x - place * 4.0)) > 0.5) {
				VERTEX = vec3(0.0, 0.05, 0.0);
			}
		} else if (motion != 12) {
			VERTEX.x -= motion == 11 ? UV.x * up : 0.0;
			float bearing = motion == 13 ? mod(clock * UV.x, TAU) : -turn * TAU;
			VERTEX.xz = UV2 + turned(VERTEX.xz - UV2, bearing);
			NORMAL.xz = turned(NORMAL.xz, bearing);
		}
	}
	if (draught > 0.0 && up < 0.999) {
		// What lies under water is laid flat on it, as a dark shape. The sea hides
		// everything below itself, and its owner has to see a submarine all the same.
		// Its tower is out long before its back is.
		VERTEX.y -= draught * pow(1.0 - up, 1.8);
		if (VERTEX.y < 0.0) {
			deep = clamp(-VERTEX.y / (draught + 0.15), 0.0, 1.0);
			film = mix(mix(0.80, 0.45, deep), 0.85, line);
			VERTEX.y = 0.010 - 0.005 * deep - 0.002 * line;
		}
	}
	height = 1.0;
}

"""
## Soot in patches on a hurt one. On one about to fall there is more of it, and it
## smoulders near the tail. Neither may hide whose it is.
const HARM := """
	if (film < 0.02) {
		// A disc at rest and a cold exhaust would still hide what is behind them.
		discard;
	}
	if (rest.x > grown) {
		// A hull on the slip grows from its stern.
		discard;
	}
	float dusk = smoothstep(0.0, 0.10, deep);
	ALBEDO = mix(ALBEDO, vec3(0.004, 0.016, 0.022), dusk * 0.90);
	// A thin line in its owner's colour, or dark water would hide it from them too.
	EMISSION = mix(EMISSION, owner * line, dusk);
	if (harm > 0.5) {
		// A ship is larger, and so are its burns.
		vec2 spot = rest.xz * (keel.y > 0.0 ? 0.5 : 1.0);
		float patchy = cloud(spot * 17.0 + 1.3) * 0.65 + cloud(spot * 46.0) * 0.35;
		float hull = step(0.99, film) * (1.0 - lamp);
		float black = smoothstep(0.66 - 0.09 * harm, 0.74 - 0.09 * harm, patchy) * 0.86 * hull;
		ALBEDO = mix(ALBEDO, vec3(0.018, 0.015, 0.013), black);
		METALLIC *= 1.0 - black;
		float ember = step(1.5, harm) * smoothstep(0.74, 0.84, cloud(rest.xz * 60.0 + 5.0)) * smoothstep(0.02, -0.08, rest.x) * black;
		EMISSION += vec3(1.0, 0.30, 0.04) * ember * (0.8 + 0.2 * sin(rest.x * 90.0));
	}
	ALPHA = film;
"""
## wreck.gd lets go of a torn piece this far above the ground, which suits a turret. A
## wing is flat, so it hangs below its own middle by as much.
const LAND := 0.085
const CONTOUR := Color(0.045, 0.050, 0.065, 0.7)
static var _sky: Shader

var union := false
var _faraway := PackedInt32Array()
var _simple := false


func _init(team := BLUE, style := "vale") -> void:
	super(team, 1)
	union = style == "cinder"
	# Brighter than anything on the ground. An aircraft has no shadow of its own to
	# stand out by, and passes over grass, sand, concrete and water in one flight.
	accent = Color.from_hsv(team.h, 0.80, 0.86 if union else 0.90)
	deep = Color.from_hsv(team.h, 0.80, 0.42)
	coat = Color("4a4545") if union else Color("e4e2d8")
	shade = Color("2b2828") if union else Color("69747c")


## Everything built until _still() moves this way. See VERTEX for the numbers.
func _fly(motion: Air, amount := 0.0, center := Vector2.ZERO) -> void:
	_tag = Vector2(amount, motion)
	_center = center


## What is built between these is only drawn from far away.
func _from_afar(on: bool) -> void:
	_simple = on


## A wreck doesn't move. Its pieces are ordinary painted metal.
func _settle() -> void:
	_uv.fill(Vector2.ZERO)
	_pivot.fill(Vector2.ZERO)


# Shapes -------------------------------------------------------------------------------

## A flat piece facing one way, whichever way round its corners come.
func _plate(corners: Array, outward: Vector3, color: Color) -> void:
	var flat := PackedVector3Array(corners)
	if (flat[2] - flat[0]).cross(flat[1] - flat[0]).dot(outward) < 0.0:
		flat.reverse()
	_face(flat, color)


## A thin plate cut to an outline in x and z, such as a wing or a fin. `frame` stands
## it up or leans it.
func _slab(outline: Array, y: float, thick: float, color: Color, frame := Transform3D.IDENTITY) -> void:
	var low := PackedVector3Array()
	var high := PackedVector3Array()
	for p: Vector2 in outline:
		low.append(frame * Vector3(p.x, y - thick * 0.5, p.y))
		high.append(frame * Vector3(p.x, y + thick * 0.5, p.y))
	loft(low, high, color)


## A body lofted along x through sections of (x, middle, half width, half height).
## `top` colours its upper half and `belly` the rest. `z` is how far it lies off the
## middle.
func _skin(sections: Array, top: Color, belly: Color, z := 0.0) -> void:
	# Eight corners: flat on top and below, steep at the sides.
	const RING: Array[Vector2] = [Vector2(0.45, 1.0), Vector2(1.0, 0.30), Vector2(1.0, -0.35), Vector2(0.50, -1.0),
		Vector2(-0.50, -1.0), Vector2(-1.0, -0.35), Vector2(-1.0, 0.30), Vector2(-0.45, 1.0)]
	for k in range(1, sections.size()):
		var a: Vector4 = sections[k - 1]
		var b: Vector4 = sections[k]
		for i in 8:
			var p := RING[i]
			var q := RING[(i + 1) % 8]
			var middle := (p + q) * 0.5
			_plate([Vector3(a.x, a.y + p.y * a.w, z + p.x * a.z), Vector3(a.x, a.y + q.y * a.w, z + q.x * a.z),
				Vector3(b.x, b.y + q.y * b.w, z + q.x * b.z), Vector3(b.x, b.y + p.y * b.w, z + p.x * b.z)],
				Vector3(0, middle.y, middle.x), top if i in [0, 6, 7] else belly)
	for end: int in [0, sections.size() - 1]:
		var s: Vector4 = sections[end]
		_plate(RING.map(func(p: Vector2) -> Vector3: return Vector3(s.x, s.y + p.y * s.w, z + p.x * s.z)), X if s.x > sections[sections.size() / 2].x else -X, belly)


## Exhaust behind a nozzle at full power. It thins out toward its end.
func _plume(nozzle: Vector3, long: float, r: float, color: Color) -> void:
	_fly(Air.FLAME, 0.0, Vector2(nozzle.x, 0))
	var first := _points.size()
	lathe(nozzle, [Vector2(r * 0.95, 0.0), Vector2(r * 1.05, long * 0.18), Vector2(r * 0.70, long * 0.55), Vector2(r * 0.10, long)], [lens(color)], 8, Basis(Y, -X, Z))
	for i in range(first, _points.size()):
		_uv[i].x = clampf((nozzle.x - _points[i].x) / long, 0.0, 1.0)
	_still()


## A cone of light that fades as it leaves `at`.
func _beam(at: Vector3, way: Vector3, r0: float, r1: float, long: float, color: Color) -> void:
	_fly(Air.BEAM)
	var first := _points.size()
	var side := way.cross(Z).normalized()
	lathe(at, [Vector2(r0, 0.0), Vector2(r1, long)], [lens(color)], 14, Basis(side, way, side.cross(way)))
	for i in range(first, _points.size()):
		_uv[i].x = clampf((_points[i] - at).dot(way) / long, 0.0, 1.0)
	_still()


## A band that stands around a hole one can see through.
func _ring(at: Vector3, r: float, wide: float, high: float, color: Color, steps := 20) -> void:
	for i in steps:
		var a := Basis(Y, i * TAU / steps).x
		var b := Basis(Y, (i + 1) * TAU / steps).x
		var up := Y * high
		_plate([at + a * (r + wide), at + b * (r + wide), at + b * (r + wide) + up, at + a * (r + wide) + up], a + b, color)
		_plate([at + a * r, at + b * r, at + b * r + up, at + a * r + up], -a - b, color)
		_plate([at + a * r + up, at + b * r + up, at + b * (r + wide) + up, at + a * (r + wide) + up], Y, color)


## A leg with a wheel, drawn into the hull at `belly` once it is up.
func _leg(at: Vector3, belly: float, r := 0.012) -> void:
	_fly(Air.LEG, belly, Vector2(at.x, at.z))
	tube(Vector3(at.x, belly, at.z), at + Y * r, 0.0045, BARE, 5)
	tube(at + Vector3(0, r, -0.006), at + Vector3(0, r, 0.006), r, TYRE, 9)
	_still()


## Rotor blades around a hub, and the disc they blur into.
func _blades(hub: int, at: Vector3, r: float, count: int, width: float, color: Color, tip: Color) -> void:
	_fly(Air.ROTOR, hub)
	for i in count:
		var turn := Basis(Y, i * TAU / count)
		for s: float in [0.0, 1.0]:
			var from := lerpf(r * 0.10, r * 0.80, s)
			var to := lerpf(r * 0.80, r, s)
			box(at + turn * Vector3((from + to) * 0.5, 0, 0), Vector3(to - from, 0.004, width), tip if s > 0.0 else color, 0, turn * Basis(X, 0.16))
	drum(at + Y * 0.004, r * 0.13, 0.016, GUNMETAL, 8, r * 0.08)
	_still()


## Draw discs after everything solid. What shows through them has to be there already.
func _disc(hub: int, at: Vector3, r: float, inner: Color, rim: Color) -> void:
	var steps := 24
	for i in steps:
		var a := Basis(Y, i * TAU / steps).x
		var b := Basis(Y, (i + 1) * TAU / steps).x
		_fly(Air.DISC, hub, Vector2(0.34, 0))
		_plate([at + a * r * 0.12, at + b * r * 0.12, at + b * r * 0.90, at + a * r * 0.90], Y, inner)
		_fly(Air.DISC, hub, Vector2(0.85, 0))
		_plate([at + a * r * 0.90, at + b * r * 0.90, at + b * r, at + a * r], Y, rim)
	_still()


func _triangle(a: int, b: int, c: int) -> void:
	if _simple:
		_faraway.append_array([a, b, c])
	else:
		super(a, b, c)


## One mesh with its own finish. `hubs`, `axle` and `leaning` are for rotors. A ship
## tells more about itself, by the names of the uniforms.
func finish_aloft(hubs: PackedVector3Array, axle: Vector2, leaning: float, more := {}) -> ArrayMesh:
	_outline()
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
	if not _faraway.is_empty():
		lods[AFAR] = _faraway
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods,
		Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	var finish_coat := ShaderMaterial.new()
	finish_coat.shader = _coat_aloft()
	var places := hubs.duplicate()
	places.resize(4)
	finish_coat.set_shader_parameter("hubs", places)
	finish_coat.set_shader_parameter("axle", axle)
	finish_coat.set_shader_parameter("leaning", leaning)
	for name: String in more:
		finish_coat.set_shader_parameter(name, more[name])
	mesh.surface_set_material(0, finish_coat)
	return mesh


## A dark line around everything solid. An aircraft passes over roofs of its own
## colour, and without a shadow nothing else would lift it off them. It is the hull
## once more, turned inside out and a little larger, so it takes no draw of its own.
func _outline() -> void:
	const SOLID := [Air.FIXED, Air.STORE, Air.NACELLE, Air.WING, Air.GUN, Air.BARREL, Air.HINGE, Air.RADAR, Air.CARGO, Air.RACK]
	var normals := {}
	var keys := []
	for i in _points.size():
		var key := [_points[i].snapped(Vector3.ONE * 0.0004), _uv[i]]
		keys.append(key)
		normals[key] = normals.get(key, Vector3.ZERO) + _normals[i]
	var twins := {}
	var corners := _indices.duplicate()
	for i in range(0, corners.size(), 3):
		if roundi(_uv[corners[i]].y) not in SOLID or _colors[corners[i]].a < 0.1:
			continue
		for k: int in [0, 2, 1]:
			var from := corners[i + k]
			var key: Array = keys[from]
			if not twins.has(key):
				twins[key] = _points.size()
				_points.append(_points[from])
				_normals.append((normals[key] as Vector3).normalized())
				_colors.append(CONTOUR)
				_uv.append(_uv[from] + Vector2(0, 16))
				_pivot.append(_pivot[from])
				_edges.append_array([1.0, 1.0, 1.0, 1.0])
			_indices.append(twins[key])
	_distant = _indices


## The vehicles' finish with other joints, so later edits to its paint show here too.
## Mud and the gloom near the ground are left out.
static func _coat_aloft() -> Shader:
	if not _sky:
		var code: String = COAT
		var from := code.find("// The loop runs rearward")
		code = code.substr(0, from) + VERTEX + code.substr(code.find("float hash21"))
		code = code.replace("render_mode ", "render_mode blend_mix, depth_draw_always, ")
		code = code.replace("* lamp * 0.8;", "* lamp * 1.05 * glow;")
		# Lights keep their own hue in full sun, and aircraft are washed more often
		# than tanks. Chipped edges on shapes this small would leave no paint at all.
		code = code.replace("	ALBEDO = c;", "	ALBEDO = c * (1.0 - lamp * 0.85);")
		code = code.replace("smoothstep(0.24, 0.62, mottled * 0.7 + broad * 0.3);", "smoothstep(0.24, 0.62, mottled * 0.7 + broad * 0.3) * 0.3;")
		code = code.replace("* (1.0 - worn);", "* (1.0 - worn) * 0.5;")
		code = code.insert(code.rfind("}"), HARM)
		_sky = Shader.new()
		_sky.code = code
	return _sky
