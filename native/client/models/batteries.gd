extends "res://client/models/defense.gd"
## Support batteries: a stacked rocket barrage, a rotary sentry and a siege mortar.
## Every armament stays in one Turret mesh. Barrels, recoiling masses and loaded
## rockets are posed on the GPU, so portraits and construction see the whole model.

const Emblem = preload("res://client/models/emblem.gd")
## Who carries which sign. Its rockets point upward, and without one people took the Rocket
## Rack for a weapon against aircraft.
const SIGNS := {"barrage": &"tank"}
## Where the sign stands: the side that faces the player, whatever the gun does.
const FRONT := 0.47
const TIP := Color("c4622b")
const SHELL := Color("6d7048")
const BAND := Color("d9b23c")
const GUN := Color("42474a", 0.99)
const BORE := Color("0b0c0d")

# Motion tags travel beside the finish in UV2.y. Rockets use ROCKET + 0..1,
# their place in the ripple.
const FIXED := 0.0
const KICK := 1.0
const SPIN := 2.0
const ROCKET := 8.0
const MOUNTS := {"barrage": 0.247, "gatling": 0.205, "mortar": 0.165}
const TILT := {"barrage": 0.62, "gatling": 0.07, "mortar": 1.02}
const SPIN_RATE := 27.0
const MOTION := """
instance uniform float shot = 100.0;
instance uniform float spin = 0.0;
uniform vec3 way = vec3(1.0, 0.0, 0.0);
uniform vec3 axles[2];
uniform float stroke = 0.0;
uniform float settle = 0.5;

vec3 swung(vec3 v, float angle) {
	return v * cos(angle) + cross(way, v) * sin(angle) + way * dot(way, v) * (1.0 - cos(angle));
}

void vertex() {
	float tag = UV2.y;
	if (tag > 0.5) {
		float kick = smoothstep(0.0, 0.045, shot) * (1.0 - smoothstep(0.07, settle, shot));
		VERTEX -= way * stroke * kick;
		if (tag > 7.5) {
			float turn = tag - 8.0;
			float away = step(turn * 0.45 + 0.001, shot) * (1.0 - smoothstep(0.8 + turn * 0.3, 1.0 + turn * 0.3, shot));
			VERTEX -= way * 0.135 * away;
		} else if (tag > 1.5) {
			vec3 axle = axles[int(tag - 1.5)];
			VERTEX = axle + swung(VERTEX - axle, spin);
			NORMAL = swung(NORMAL, spin);
			TANGENT = swung(TANGENT, spin);
			BINORMAL = swung(BINORMAL, spin);
		}
	}
"""

static var _moving: Shader
var _tag := FIXED
var _rig := Transform3D.IDENTITY


## Body and Turret for Arsenal. Turret yaw belongs to the battlefield.
static func parts(kind: String, level: int, team: Color) -> Array:
	var tier := clampi(level, 1, 3)
	var base := new(team, tier)
	var weapon := new(team, tier)
	var tilt := Basis(Z, TILT[kind])
	var axles := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
	var stroke := 0.0
	var settle := 0.5
	match kind:
		"barrage":
			base._barrage_base()
			weapon._barrage(tilt)
			stroke = 0.022
			settle = 0.7
		"gatling":
			base._gatling_base()
			axles = weapon._gatling(tilt)
			stroke = 0.012
			settle = 0.13
		"mortar":
			base._mortar_base()
			weapon._mortar(tilt)
			stroke = 0.105
			settle = 0.85
	var mesh := weapon.finish()
	mesh.surface_set_material(0, _mechanism(tilt.x, axles, stroke, settle))
	return [{"name": "Body", "mesh": base.finish(), "pos": Vector3.ZERO, "yaw": -0.47},
		{"name": "Turret", "mesh": mesh, "pos": Y * MOUNTS[kind], "yaw": 0.0}]


## Call every frame. shot_age is seconds since the last shot; use INF or a
## negative age when it has never fired. Only the Turret's pose is touched.
static func animate(model: Node3D, clock: float, shot_age: float) -> void:
	var turret := model.get_node_or_null("Turret") as MeshInstance3D
	if not turret:
		return
	var age := 100.0 if shot_age < 0.0 else minf(shot_age, 100.0)
	turret.set_instance_shader_parameter("shot", age)
	# Barrels coast down after the last round. A paused clock holds them still.
	var dt := clampf(clock - float(turret.get_meta("clock", clock)), 0.0, 0.1)
	var spin: float = turret.get_meta("spin", 0.0)
	spin = fmod(spin + dt * SPIN_RATE * (1.0 - smoothstep(0.3, 1.8, age)), TAU)
	turret.set_meta("clock", clock)
	turret.set_meta("spin", spin)
	turret.set_instance_shader_parameter("spin", spin)


# The shared enamel gains a posing step and keeps its weathering at rest pose.
static func _mechanism(way: Vector3, axles: PackedVector3Array, stroke: float, settle: float) -> ShaderMaterial:
	if not _moving:
		_moving = Shader.new()
		_moving.code = _material.shader.code.replace("void vertex() {", MOTION)
	var material := ShaderMaterial.new()
	material.shader = _moving
	material.set_shader_parameter("grain", _material.get_shader_parameter("grain"))
	material.set_shader_parameter("way", way)
	material.set_shader_parameter("axles", axles)
	material.set_shader_parameter("stroke", stroke)
	material.set_shader_parameter("settle", settle)
	return material


func _face(vertices: PackedVector3Array, color: Color) -> void:
	var first := _finish.size()
	super(vertices, color)
	_mark(first)


func _turned(lower: PackedVector3Array, upper: PackedVector3Array, c: Color, axis: Basis) -> void:
	var first := _finish.size()
	super(lower, upper, c, axis)
	_mark(first)


func _mark(first: int) -> void:
	if _tag != FIXED:
		for i in range(first, _finish.size()):
			_finish[i].y = _tag


# --- Fittings in the elevated frame: local +X follows the bore ---------------

func _plate(at: Vector3, size: Vector3, color: Color, cut := 0.0, slope := 0.0) -> void:
	box(_rig * at, size, color, cut, _rig.basis, slope)


func _pipe(a: Vector3, b: Vector3, r: float, color: Color, sides := 10, end := -1.0) -> void:
	tube(_rig * a, _rig * b, r, color, sides, end)


## Turned part along the bore. Curves hold (radius, distance) pairs.
func _spun(at: Vector3, curve: Array, colors: Array, sides := 16) -> void:
	lathe(_rig * at, curve, colors, sides, Basis(_rig.basis.y, _rig.basis.x, -_rig.basis.z))


## Open sleeve whose inner wall is really there to look into.
func _sleeve(at: Vector3, length: float, r: float, inner: float, depth: float, color: Color, sides := 12) -> void:
	_spun(at, [Vector2(r, 0), Vector2(r, length), Vector2(inner, length), Vector2(inner * 0.97, length - depth)],
		[color, ALLOY, BORE, BORE], sides)


func _bolts(center: Vector3, radius: float, count: int, size := 0.008) -> void:
	for i in count:
		var ray := Basis(Y, (i + 0.5) * TAU / count).x
		drum(center + ray * radius, size, 0.014, ALLOY, 6)


func _hazard(at: Vector3, length: float, axis := Basis.IDENTITY) -> void:
	var count := maxi(3, roundi(length / 0.034))
	for i in count:
		box(at + axis.x * ((i + 0.5) / count - 0.5) * length, Vector3(length / count, 0.006, 0.026),
			BAND if i % 2 else BLACK, 0, axis)


func _round(at: Vector3, height: float, r: float, color: Color) -> void:
	# Upright stored shell with a driving band and fuze.
	lathe(at, [Vector2(r, 0), Vector2(r, height * 0.5), Vector2(r * 1.05, height * 0.52), Vector2(r * 1.05, height * 0.58),
		Vector2(r * 0.94, height * 0.6), Vector2(r * 0.6, height * 0.84), Vector2(r * 0.26, height * 0.9), Vector2(r * 0.12, height)],
		[color, BRASS, BRASS, BRASS, color, BAND, ALLOY], 10)


# --- Barrage -----------------------------------------------------------------

func _barrage_base() -> void:
	# Octagonal launch apron with jacks, flame vents and reload pallets.
	drum(Y * 0.03, 0.63, 0.09, FOOTING, 8, 0.615)
	lathe(Vector3.ZERO, [Vector2(0.585, 0.07), Vector2(0.57, 0.13), Vector2(0.47, 0.17)], [BUNKER], 8)
	drum(Y * 0.187, 0.43, 0.04, trim, 24)
	drum(Y * 0.212, 0.41, 0.034, paint, 24, 0.395)
	drum(Y * 0.236, 0.365, 0.022, STEEL, 24)
	_bolts(Y * 0.232, 0.385, 20)
	for i in 8:
		var axis := Basis(Y, i * TAU / 8)
		var ray := axis.x
		if i == 7:
			# The sign stands here.
			continue
		if i % 2:
			# Hydraulic jack on a spread foot.
			drum(ray * 0.545 + Y * 0.095, 0.072, 0.04, DECK, 12, 0.06)
			tube(ray * 0.545 + Y * 0.11, ray * 0.545 + Y * 0.23, 0.026, ALLOY, 10)
			tube(ray * 0.545 + Y * 0.165, ray * 0.545 + Y * 0.262, 0.04, paint, 12)
			drum(ray * 0.545 + Y * 0.268, 0.032, 0.014, BRASS, 8)
			box(ray * 0.475 + Y * 0.21, Vector3(0.13, 0.05, 0.062), trim, 0.008, axis)
		else:
			box(ray * 0.522 + Y * 0.158, Vector3(0.09, 0.02, 0.27), DECK, 0.006, axis * Basis(Z, -0.36))
			grate(ray * 0.522 + Y * 0.168, 0.075, 0.23, 3, axis * Basis(Z, -0.36))
			_hazard(ray * 0.598 + Y * 0.079, 0.24, axis * Basis(Y, PI * 0.5))
	var turn := Basis(Y, FRONT)
	Emblem.tank(self, Emblem.board(self, turn.z * 0.604 + Y * 0.082, 0.400, 0.235, paint, turn, 0.86), 0.166)
	# Spare rockets wait in open cradles behind the launcher.
	for s: int in ([-1, 1] if rank > 1 else [1]):
		var axis := Basis(Y, s * 1.96)
		var at := axis.x * 0.55 + Y * 0.12
		box(at, Vector3(0.12, 0.03, 0.31), OCHRE, 0.004, axis)
		for j in 5:
			var row := 0 if j < 3 else 1
			var x := (j - 1) * 0.038 if row == 0 else (j - 3.5) * 0.038
			var a := at + axis * Vector3(x, 0.034 + row * 0.033, -0.13)
			tube(a, a + axis.z * 0.2, 0.0175, PALE, 10)
			tube(a + axis.z * 0.2, a + axis.z * 0.262, 0.0175, TIP, 10, 0.004)
		for z in [-0.07, 0.05]:
			box(at + axis * Vector3(0, 0.05, z), Vector3(0.122, 0.09, 0.011), DARK, 0, axis)
	if rank > 2:
		for i in 4:
			var axis := Basis(Y, i * PI / 2 + PI / 4 + 0.27)
			box(axis.x * 0.535 + Y * 0.19, Vector3(0.035, 0.15, 0.13), paint, 0.01, axis * Basis(Z, 0.16))
			box(axis.x * 0.553 + Y * 0.2, Vector3(0.012, 0.03, 0.09), kit_coat(WHITE, FINISH_MATTE), 0, axis * Basis(Z, 0.16))


func _barrage(tilt: Basis) -> void:
	# Banks climb like organ pipes inside a tall forked mount.
	drum(Y * 0.018, 0.35, 0.036, DARK, 24)
	drum(Y * 0.046, 0.33, 0.024, trim, 24, 0.315)
	box(Vector3(-0.225, 0.125, 0), Vector3(0.15, 0.14, 0.36), DECK, 0.016, Basis.IDENTITY, 0.012)
	grate(Vector3(-0.245, 0.199, 0.075), 0.075, 0.13, 4)
	box(Vector3(-0.232, 0.205, -0.09), Vector3(0.08, 0.022, 0.1), PALE, 0.004)
	var hinge := Vector3(-0.02, 0.35, 0)
	for s in [-1, 1]:
		var z: float = s * 0.335
		bar(Vector3(0.19, 0.045, z), hinge + Vector3(0.02, 0, z), 0.055, trim, 0.044)
		bar(Vector3(-0.21, 0.045, z), hinge + Vector3(-0.02, 0, z), 0.055, trim, 0.044)
		box(Vector3(-0.015, 0.15, z), Vector3(0.25, 0.19, 0.03), paint, 0.03, Basis.IDENTITY, 0.0)
		box(Vector3(-0.015, 0.15, z + s * 0.017), Vector3(0.12, 0.09, 0.008), DECK, 0.004)
		tube(hinge + Z * (z - 0.036), hinge + Z * (z + 0.036), 0.062, STEEL, 16)
		tube(hinge + Z * (z + s * 0.034), hinge + Z * (z + s * 0.046), 0.034, BRASS, 12)
		# Twin elevation rams.
		var top := hinge + tilt * Vector3(0.1, -0.105, s * 0.2)
		var foot := Vector3(0.25, 0.05, s * 0.2)
		box(foot + Y * 0.01, Vector3(0.07, 0.04, 0.07), DARK, 0.008)
		tube(foot, foot.lerp(top, 0.62), 0.026, DECK, 12)
		tube(foot.lerp(top, 0.58), top, 0.014, ALLOY, 10)
	_rig = Transform3D(tilt, hinge)
	_tag = KICK
	_pipe(Vector3(0, 0, -0.34), Vector3(0, 0, 0.34), 0.036, STEEL, 14)
	var banks := 3 if rank > 2 else 2
	var total := banks * 12 + (6 if rank > 1 else 0)
	var used := 0
	for level in banks:
		var y := level * 0.212
		var x := -level * 0.058
		_plate(Vector3(x - 0.02, y, 0), Vector3(0.37, 0.15, 0.05), DARK)
		for s in [-1, 1]:
			used = _pod(Vector3(x, y, s * 0.156), 2, 3, used, total)
	# The hood carries the owner's chevrons and the lifting rail.
	var lid := Vector3(-(banks - 1) * 0.058, (banks - 1) * 0.212 + 0.107, 0)
	_plate(lid - X * 0.01, Vector3(0.33, 0.022, 0.5), trim, 0.012)
	for s in [-1, 1]:
		livery(_rig * (lid + Vector3(0.02, 0.0145, s * 0.15)), 0.62, _rig.basis * Basis(Y, PI * 0.5))
		_plate(lid + Vector3(-0.01, 0.018, s * 0.26), Vector3(0.28, 0.012, 0.012), ALLOY)
	if rank > 1:
		for s in [-1, 1]:
			# Outboard triple packs hang from braced shoulder brackets.
			_pipe(Vector3(-0.02, 0.1, s * 0.27), Vector3(-0.02, 0.1, s * 0.44), 0.03, STEEL, 12)
			used = _pod(Vector3(-0.03, 0.1, s * 0.45), 3, 1, used, total)
	_tag = FIXED
	_rig = Transform3D.IDENTITY
	# Fire control stands apart from the banks on its own post.
	var post := Vector3(0.23, 0.05, -0.02)
	drum(post + Y * 0.035, 0.034, 0.07, DECK, 12)
	box(post + Y * 0.095, Vector3(0.075, 0.06, 0.1), DARK, 0.01)
	for s in [-1, 1]:
		tube(post + Vector3(0.035, 0.097, s * 0.026), post + Vector3(0.052, 0.097, s * 0.026), 0.017, STEEL, 12)
		tube(post + Vector3(0.05, 0.097, s * 0.026), post + Vector3(0.0535, 0.097, s * 0.026), 0.0125, lens(TEAL), 12)
	aerial(Vector3(-0.27, 0.19, 0.14), 0.38 + rank * 0.12)
	if rank > 2:
		# Lattice tracking array behind the third bank.
		var mast := Vector3(-0.29, 0.18, -0.13)
		tube(mast, mast + Y * 0.67, 0.02, DECK, 10, 0.014)
		var face := Transform3D(Basis(Z, 0.2), mast + Vector3(0.025, 0.72, 0))
		box(face.origin, Vector3(0.025, 0.14, 0.25), DARK, 0.008, face.basis)
		for i in 5:
			box(face * Vector3(0.016, (i - 2) * 0.025, 0), Vector3(0.009, 0.013, 0.23), PALE, 0, face.basis)
		box(face * Vector3(0.0, 0.083, 0), Vector3(0.03, 0.012, 0.26), paint, 0, face.basis)
		drum(mast + Y * 0.81, 0.012, 0.022, lens(BEACON), 8)


func _pod(at: Vector3, rows: int, cols: int, used: int, total: int) -> int:
	const PITCH := 0.084
	var size := Vector3(0.38, rows * PITCH + 0.028, cols * PITCH + 0.026)
	_plate(at, size, paint, 0.012)
	for x in [-0.15, -0.03, 0.09]:
		_plate(at + X * x, size * Vector3(0, 1, 1) + Vector3(0.016, 0.011, 0.011), trim, 0.012)
	_plate(at + X * 0.186, size * Vector3(0, 1, 1) + Vector3(0.03, 0.016, 0.016), DECK, 0.012)
	_plate(at - X * 0.19, size * Vector3(0, 1, 1) + Vector3(0.02, -0.014, -0.014), DARK)
	for s in [-1, 1]:
		_plate(at + Vector3(0.03, 0.01, s * (size.z * 0.5 + 0.001)), Vector3(0.075, 0.034, 0.006), kit_coat(WHITE, FINISH_MATTE))
	for row in rows:
		for col in cols:
			var cell := at + Vector3(0, ((rows - 1) * 0.5 - row) * PITCH, (col - (cols - 1) * 0.5) * PITCH)
			_sleeve(cell + X * 0.195, 0.062, 0.0385, 0.0325, 0.052, STEEL, 12)
			_pipe(cell - X * 0.198, cell - X * 0.222, 0.026, GUN, 10, 0.034)
			_pipe(cell - X * 0.222, cell - X * 0.224, 0.027, BORE, 10)
			_tag = ROCKET + float(used) / total
			_spun(cell + X * 0.205, [Vector2(0.024, 0), Vector2(0.024, 0.056), Vector2(0.0255, 0.057), Vector2(0.0255, 0.066),
				Vector2(0.024, 0.067), Vector2(0.0185, 0.093), Vector2(0.009, 0.113), Vector2(0.003, 0.12)],
				[PALE, DARK, DARK, TIP, TIP, TIP, ALLOY], 10)
			_tag = KICK
			used += 1
	return used


# --- Gatling -----------------------------------------------------------------

func _gatling_base() -> void:
	# A shallow armored dish with a scalloped parapet, kept below the barrels.
	drum(Y * 0.022, 0.585, 0.075, FOOTING, 20, 0.572)
	lathe(Vector3.ZERO, [Vector2(0.545, 0.055), Vector2(0.52, 0.105), Vector2(0.43, 0.128)], [BUNKER], 20)
	drum(Y * 0.142, 0.375, 0.034, trim, 24)
	drum(Y * 0.166, 0.345, 0.03, STEEL, 24, 0.335)
	drum(Y * 0.186, 0.3, 0.03, DARK, 24)
	_bolts(Y * 0.162, 0.36, 18, 0.007)
	for i in 6:
		var axis := Basis(Y, (i + 0.5) * TAU / 6)
		var lean := axis * Basis(Z, 0.42)
		box(axis.x * 0.488 + Y * 0.142, Vector3(0.042, 0.135, 0.36), paint, 0.022, lean)
		box(axis.x * 0.509 + Y * 0.132, Vector3(0.012, 0.03, 0.29), trim, 0, lean)
		for s in [-1, 1]:
			drum(axis * Vector3(0.505, 0.178, s * 0.13), 0.008, 0.026, ALLOY, 6)
			box(axis * Vector3(0.43, 0.13, s * 0.1), Vector3(0.09, 0.05, 0.022), DECK, 0, axis)
		var gap := Basis(Y, i * TAU / 6)
		drum(gap.x * 0.515 + Y * 0.105, 0.036, 0.08, DECK, 10, 0.028)
		drum(gap.x * 0.515 + Y * 0.15, 0.018, 0.014, lens(WHITE_LIGHT) if i % 3 == 0 else BRASS, 8)
	# Spent brass gathers in the dish.
	for i in 22 + rank * 8:
		var ray := Basis(Y, 0.4 + i * 2.399)
		var at := ray.x * (0.392 + fmod(i * 0.0137, 0.05)) + Y * 0.141
		var lie := Basis(Y, i * 1.7).x * 0.017
		tube(at - lie, at + lie, 0.0062, BRASS, 6, 0.005)
	if rank > 1:
		for s in [-1, 1]:
			var axis := Basis(Y, s * 2.62)
			box(axis * Vector3(0.44, 0.19, 0), Vector3(0.1, 0.1, 0.17), DECK, 0.008, axis)
			box(axis * Vector3(0.44, 0.244, 0), Vector3(0.11, 0.014, 0.18), trim, 0.004, axis)
			_hazard(axis * Vector3(0.44, 0.253, 0), 0.15, axis * Basis(Y, PI * 0.5))


func _gatling(tilt: Basis) -> PackedVector3Array:
	var twin := rank > 2
	var width := 0.3 if twin else 0.2
	drum(Y * 0.014, 0.27, 0.03, STEEL, 24)
	drum(Y * 0.04, 0.245, 0.03, trim, 24, 0.23)
	# Wedge receiver sits low between two trunnion cheeks.
	_rig = Transform3D(tilt, Vector3(0, 0.158, 0))
	for s in [-1, 1]:
		box(Vector3(0.015, 0.115, s * (width * 0.5 + 0.022)), Vector3(0.23, 0.15, 0.035), paint, 0.034)
		tube(Vector3(0.03, 0.152, s * (width * 0.5 + 0.036)), Vector3(0.03, 0.152, s * (width * 0.5 + 0.05)), 0.038, STEEL, 14)
		tube(Vector3(0.03, 0.152, s * (width * 0.5 + 0.05)), Vector3(0.03, 0.152, s * (width * 0.5 + 0.056)), 0.018, BRASS, 10)
	_plate(Vector3(-0.045, 0, 0), Vector3(0.31, 0.145, width), trim, 0.022, 0.0)
	_plate(Vector3(-0.06, 0.082, 0), Vector3(0.25, 0.03, width * 0.9), paint, 0.02, 0.012)
	_plate(Vector3(-0.215, -0.005, 0), Vector3(0.05, 0.11, width * 0.72), DECK, 0.012)
	grate(_rig * Vector3(-0.125, 0.1, 0), 0.08, width * 0.5, 4, _rig.basis)
	livery(_rig * Vector3(0.0, 0.099, 0), 0.5, _rig.basis * Basis(Y, PI * 0.5))
	var axles := PackedVector3Array()
	for i in 2:
		var side := 0.0 if not twin else (0.074 if i else -0.074)
		axles.append(_rig * Vector3(0, 0.005, side))
		if i == 0 or twin:
			_cluster(Vector3(0.105, 0.005, side), SPIN + i)
	# Supply drums hang outboard; articulated chutes carry visible rounds inboard.
	for s: int in ([1, -1] if rank > 1 else [1]):
		_supply(s, width)
	# Stabilised optic, offset opposite the first drum.
	var eye := Vector3(0.02, 0.29, -0.05)
	drum(eye - Y * 0.035, 0.026, 0.06, DECK, 12)
	box(eye + Y * 0.022, Vector3(0.085, 0.062, 0.09), DARK, 0.014)
	box(eye + Vector3(0.012, 0.057, 0), Vector3(0.1, 0.01, 0.1), paint, 0.004)
	tube(eye + Vector3(0.04, 0.024, 0.016), eye + Vector3(0.06, 0.024, 0.016), 0.024, STEEL, 14)
	tube(eye + Vector3(0.058, 0.024, 0.016), eye + Vector3(0.062, 0.024, 0.016), 0.0185, lens(CYAN), 14)
	box(eye + Vector3(0.044, 0.024, -0.026), Vector3(0.006, 0.022, 0.02), lens(BEACON))
	if rank > 1:
		# Sloped splinter shields flank the muzzle opening.
		for s in [-1, 1]:
			var lean := Basis(Y, -s * 0.42) * Basis(Z, 0.3)
			box(Vector3(0.155, 0.15, s * (width * 0.5 + 0.082)), Vector3(0.024, 0.19, 0.15), paint, 0.01, lean)
			box(Vector3(0.168, 0.155, s * (width * 0.5 + 0.084)), Vector3(0.012, 0.03, 0.11), trim, 0, lean)
	if twin:
		# Small tracking dish on the receiver's tail.
		var mast := Vector3(-0.16, 0.24, 0.05)
		tube(mast, mast + Y * 0.13, 0.016, DECK, 10)
		var dish := Transform3D(Basis(Z, 0.3), mast + Vector3(0.01, 0.17, 0))
		lathe(dish.origin, [Vector2(0.02, -0.012), Vector2(0.078, 0.022), Vector2(0.072, 0.024), Vector2(0.02, 0.0)],
			[paint, ALLOY, PALE, PALE], 18, Basis(dish.basis.y, dish.basis.x, -dish.basis.z))
		tube(dish.origin, dish * Vector3(0.05, 0, 0), 0.006, STEEL, 6)
		drum(dish * Vector3(0.052, 0, 0), 0.01, 0.018, BRASS, 8)
	aerial(Vector3(-0.17, 0.2, -0.075), 0.13 + rank * 0.03)
	_rig = Transform3D.IDENTITY
	return axles


func _cluster(at: Vector3, motion: float) -> void:
	var count := 6 if rank == 1 else 8
	var ring := 0.043 if rank == 1 else 0.048
	var length := 0.43 + rank * 0.025
	_pipe(at - X * 0.02, at + X * 0.05, 0.074, DECK, 18, 0.07)
	_pipe(at + X * 0.045, at + X * 0.058, 0.073, STEEL, 18)
	_tag = motion
	_pipe(at + X * 0.055, at + X * 0.1, ring + 0.02, GUN, 16)
	_pipe(at + X * 0.1, at + X * (length - 0.02), 0.013, DARK, 8)
	for i in count:
		var angle := i * TAU / count
		var p := at + Vector3(0, cos(angle), sin(angle)) * ring
		_pipe(p + X * 0.09, p + X * 0.2, 0.0165, DECK, 8)
		_pipe(p + X * 0.2, p + X * length, 0.0125, STEEL, 8)
		_sleeve(p + X * length, 0.03, 0.0155, 0.009, 0.02, GUN, 8)
	for x in [0.21, 0.33, length - 0.03]:
		_pipe(at + X * x, at + X * (x + 0.018), ring + 0.018, DARK, 16)
		_pipe(at + X * (x + 0.005), at + X * (x + 0.012), ring + 0.0195, BRASS if x > 0.35 else ALLOY, 16)
	_tag = FIXED


func _supply(s: int, width: float) -> void:
	var hub := Vector3(-0.075, 0.148, s * (width * 0.5 + 0.06))
	var out := Z * s
	tube(hub, hub + out * 0.125, 0.112, DECK, 20)
	for t in [0.004, 0.056, 0.108]:
		tube(hub + out * t, hub + out * (t + 0.014), 0.117, paint, 20)
	tube(hub + out * 0.124, hub + out * 0.13, 0.088, trim, 20)
	tube(hub + out * 0.128, hub + out * 0.142, 0.03, STEEL, 12)
	for i in 6:
		var angle := i * TAU / 6
		var ray := Vector3(cos(angle), sin(angle), 0)
		bar(hub + out * 0.133 + ray * 0.03, hub + out * 0.133 + ray * 0.082, 0.009, ALLOY)
	# Belt arches from the drum mouth into the receiver roof.
	var a := hub + Vector3(0.045, 0.095, s * 0.05)
	var b := Vector3(0.055, 0.247, s * width * 0.24)
	var last := a
	for i in range(1, 12):
		var t := i / 11.0
		var p := a.lerp(b, t) + Y * sin(t * PI) * 0.062
		var run := last.direction_to(p)
		var side := run.cross(X).normalized()
		var axis := Basis(run, side.cross(run).normalized(), side)
		# Rounds lie across the belt, nose forward.
		var nose := axis.z * signf(axis.z.dot(X)) if absf(axis.z.dot(X)) > 0.5 else X
		box(p, Vector3(0.012, 0.012, 0.012), DARK, 0, axis)
		tube(p - nose * 0.032, p + nose * 0.018, 0.0085, BRASS, 8)
		tube(p + nose * 0.018, p + nose * 0.038, 0.0075, TIP, 8, 0.002)
		bar(last - X * 0.02, p - X * 0.02, 0.011, STEEL)
		last = p
	box(b - Y * 0.006, Vector3(0.09, 0.03, 0.05), DARK, 0.006)
	# Ejection port and catch tray.
	box(Vector3(0.085, 0.07, s * (width * 0.5 + 0.056)), Vector3(0.075, 0.012, 0.06), DECK)
	for i in 5:
		var p := Vector3(0.06 + i * 0.012, 0.082 + (i % 2) * 0.007, s * (width * 0.5 + 0.052))
		tube(p - out * 0.017, p + out * 0.017, 0.0065, BRASS, 6, 0.005)


# --- Mortar ------------------------------------------------------------------

func _mortar_base() -> void:
	# Horseshoe revetment: heavy cast walls around a sunken working floor.
	drum(Y * 0.025, 0.655, 0.085, FOOTING, 16, 0.64)
	drum(Y * 0.078, 0.6, 0.03, kit_coat(STONE.darkened(0.2), FINISH_CONCRETE), 16)
	drum(Y * 0.105, 0.42, 0.04, trim, 24)
	drum(Y * 0.13, 0.4, 0.03, STEEL, 24)
	drum(Y * 0.15, 0.37, 0.02, DARK, 24)
	_bolts(Y * 0.142, 0.385, 24, 0.007)
	for i in 9:
		# The opening faces the back of the pit.
		var axis := Basis(Y, (i - 4) * 0.56)
		var tall := 0.225 if i % 2 == 0 else 0.185
		box(axis * Vector3(0.542, 0.08 + tall * 0.5, 0), Vector3(0.13, tall, 0.325), BUNKER, 0.014, axis, 0.016)
		if i % 2 == 0:
			box(axis * Vector3(0.545, 0.087 + tall, 0), Vector3(0.115, 0.022, 0.28), paint, 0.01, axis)
			box(axis * Vector3(0.608, 0.19, 0), Vector3(0.018, 0.1, 0.2), trim, 0.004, axis)
			for s in [-1, 1]:
				drum(axis * Vector3(0.545, 0.105 + tall, s * 0.105), 0.009, 0.016, ALLOY, 6)
		else:
			for j in 3:
				box(axis * Vector3(0.545, 0.094 + tall, (j - 1) * 0.094), Vector3(0.105, 0.045, 0.088), SANDBAG, 0.02,
					axis * Basis(Y, 0.1 * (j - 1)))
	# Ready rounds and a loading step fill the open side.
	for i in 5 if rank == 1 else 7:
		var angle := PI + (i - (2 if rank == 1 else 3)) * 0.135
		_round(Basis(Y, angle).x * 0.525 + Y * 0.092, 0.17, 0.031, SHELL)
	box(Vector3(-0.595, 0.1, 0), Vector3(0.05, 0.05, 0.4), DECK, 0.006)
	_hazard(Vector3(-0.595, 0.128, 0), 0.36, Basis(Y, PI * 0.5))
	if rank > 1:
		for s in [-1, 1]:
			var axis := Basis(Y, s * 1.12)
			box(axis * Vector3(0.555, 0.355, 0), Vector3(0.05, 0.12, 0.27), paint, 0.014, axis * Basis(Z, 0.2))
			box(axis * Vector3(0.578, 0.35, 0), Vector3(0.016, 0.03, 0.19), trim, 0, axis * Basis(Z, 0.2))
	if rank > 2:
		var axis := Basis(Y, 0.0)
		box(axis * Vector3(0.565, 0.355, 0), Vector3(0.05, 0.12, 0.27), paint, 0.014, axis * Basis(Z, 0.2))
		for s in [-1, 1]:
			var lamp := Basis(Y, s * 2.24).x * 0.545 + Y * 0.33
			drum(lamp, 0.022, 0.05, DECK, 10)
			drum(lamp + Y * 0.032, 0.018, 0.02, lens(WHITE_LIGHT), 10)


func _mortar(tilt: Basis) -> void:
	var r := 0.098 + rank * 0.007
	var length := 0.47 + rank * 0.035
	drum(Y * 0.02, 0.35, 0.04, DECK, 24, 0.34)
	drum(Y * 0.046, 0.29, 0.02, trim, 24)
	for i in 12:
		var ray := Basis(Y, i * TAU / 12)
		box(ray.x * 0.318 + Y * 0.043, Vector3(0.035, 0.008, 0.07), STEEL, 0, ray)
	var hinge := Vector3(-0.03, 0.27, 0)
	for s in [-1, 1]:
		# Boxed cheeks with a buttress and a toothed elevation quadrant.
		var z: float = s * 0.178
		box(Vector3(-0.03, 0.155, z), Vector3(0.32, 0.22, 0.055), trim, 0.05)
		box(Vector3(-0.03, 0.165, z + s * 0.03), Vector3(0.24, 0.16, 0.016), paint, 0.045)
		bar(Vector3(0.2, 0.05, z), hinge + Vector3(0.04, -0.03, z), 0.05, trim, 0.045)
		tube(hinge + Z * (z - 0.03), hinge + Z * (z + s * 0.052), 0.07, STEEL, 18)
		tube(hinge + Z * (z + s * 0.05), hinge + Z * (z + s * 0.062), 0.042, BRASS, 14)
		for i in 9:
			var angle := -2.5 + i * 0.2
			var ray := Vector3(cos(angle), sin(angle), 0)
			box(hinge + ray * 0.135 + Z * s * 0.13, Vector3(0.018, 0.026, 0.024), ALLOY, 0, Basis(Z, angle))
	_rig = Transform3D(tilt, hinge)
	# Fixed cradle and paired recuperators; the tube slides through the collar.
	_plate(Vector3(0.06, -r - 0.018, 0), Vector3(0.34, 0.045, 0.17), DECK, 0.012)
	for s in [-1, 1]:
		_plate(Vector3(0.05, 0, s * (r + 0.018)), Vector3(0.24, 0.15, 0.032), paint, 0.018)
	_spun(Vector3(0.12, 0, 0), [Vector2(r + 0.036, 0), Vector2(r + 0.036, 0.05), Vector2(r + 0.012, 0.062)], [trim, STEEL], 20)
	var pairs := [-1, 1] if rank == 1 else [-1, 0, 1]
	for s: int in pairs:
		var p := Vector3(-0.05, r + 0.052 - absf(s) * 0.012, s * 0.066)
		_pipe(p, p + X * 0.27, 0.032, DECK, 14)
		_pipe(p + X * 0.262, p + X * 0.28, 0.035, BRASS, 14)
		_pipe(p - X * 0.012, p + X * 0.008, 0.035, STEEL, 14)
		_tag = KICK
		_pipe(p + X * 0.27, p + X * 0.375, 0.014, ALLOY, 10)
		_tag = FIXED
	_tag = KICK
	# Stubby tube, hollow at the muzzle, with a stepped breech ring.
	var curve := [Vector2(r * 0.8, -0.2), Vector2(r * 1.16, -0.17), Vector2(r * 1.16, -0.06), Vector2(r, -0.045),
		Vector2(r * 0.95, length - 0.13), Vector2(r * 1.13, length - 0.115), Vector2(r * 1.13, length - 0.02),
		Vector2(r * 1.05, length), Vector2(r * 0.76, length), Vector2(r * 0.72, length - 0.12)]
	_spun(Vector3.ZERO, curve, [DECK, DECK, STEEL, GUN, STEEL, paint, STEEL, ALLOY, BORE, BORE], 24)
	for x in [0.225, 0.255]:
		_pipe(X * x, X * (x + 0.012), r * 1.03, STEEL, 24)
	_plate(Vector3(0.335, r + 0.028, 0), Vector3(0.03, 0.05, 0.18), STEEL, 0.008)
	_plate(Vector3(-0.19, 0, 0), Vector3(0.06, r * 1.7, r * 1.7), DARK, 0.02)
	_plate(Vector3(-0.2, 0.03, r + 0.012), Vector3(0.02, 0.018, 0.07), BRASS)
	if rank > 1:
		for i in 10:
			var angle := i * TAU / 10
			var ray := Vector3(0, cos(angle), sin(angle))
			_pipe(ray * r * 1.1 + X * (length - 0.068), ray * r * 1.155 + X * (length - 0.068), 0.014, BORE, 8)
	if rank > 2:
		_spun(Vector3(length - 0.165, 0, 0), [Vector2(r * 0.97, 0), Vector2(r * 1.2, 0.008), Vector2(r * 1.2, 0.03), Vector2(r * 0.97, 0.038)],
			[BRASS], 24)
	_tag = FIXED
	_rig = Transform3D.IDENTITY
	# Elevation screw between the bed and cradle.
	var nut := hinge + tilt * Vector3(0.17, -r - 0.04, 0)
	tube(Vector3(0.24, 0.05, 0), Vector3(0.24, 0.05, 0).lerp(nut, 0.6), 0.034, DARK, 12)
	tube(Vector3(0.24, 0.05, 0).lerp(nut, 0.55), nut, 0.019, ALLOY, 10)
	# Armored aiming cab with a slit, panoramic head and handwheel.
	var cab := Vector3(0.0, 0.055, -0.275)
	box(cab + Y * 0.12, Vector3(0.23, 0.24, 0.13), paint, 0.026, Basis.IDENTITY, 0.014)
	box(cab + Y * 0.246, Vector3(0.18, 0.018, 0.095), trim, 0.014)
	box(cab + Vector3(0.108, 0.165, 0), Vector3(0.02, 0.05, 0.095), DARK, 0.004)
	box(cab + Vector3(0.119, 0.166, 0), Vector3(0.006, 0.022, 0.072), lens(TEAL))
	drum(cab + Y * 0.28, 0.026, 0.06, DECK, 12)
	box(cab + Vector3(0.006, 0.325, 0), Vector3(0.062, 0.045, 0.052), DARK, 0.008)
	box(cab + Vector3(0.039, 0.326, 0), Vector3(0.005, 0.027, 0.034), lens(CYAN))
	tube(cab + Vector3(-0.04, 0.12, -0.068), cab + Vector3(-0.04, 0.12, -0.082), 0.044, ALLOY, 14)
	tube(cab + Vector3(-0.04, 0.12, -0.08), cab + Vector3(-0.04, 0.12, -0.085), 0.032, BLACK, 14)
	livery(cab + Vector3(-0.035, 0.258, 0), 0.4, Basis(Y, PI * 0.5))
	# Shell tray and rammer at the breech.
	box(Vector3(-0.27, 0.085, 0.17), Vector3(0.12, 0.05, 0.16), DECK, 0.008)
	for i in 2 if rank < 3 else 3:
		_round(Vector3(-0.3 + i * 0.045, 0.11, 0.135 + (i % 2) * 0.065), 0.14, 0.026, SHELL)
	if rank > 1:
		# Curved gun shield, open above so the barrel can reach full elevation.
		for i in 5:
			if i == 2:
				continue
			var axis := Basis(Y, (i - 2) * 0.44)
			box(axis * Vector3(0.292, 0.165, 0), Vector3(0.03, 0.23, 0.14), paint, 0.012, axis * Basis(Z, 0.16))
			box(axis * Vector3(0.311, 0.13, 0), Vector3(0.012, 0.03, 0.115), trim, 0, axis * Basis(Z, 0.16))
	if rank > 2:
		# Coincidence rangefinder spans the cab roof beside an ammunition lift.
		var eye := cab + Vector3(-0.06, 0.31, 0)
		tube(eye - X * 0.13, eye + X * 0.02, 0.02, STEEL, 12)
		var lift := Vector3(-0.16, 0.05, 0.28)
		box(lift + Y * 0.16, Vector3(0.12, 0.32, 0.1), trim, 0.012)
		box(lift + Y * 0.33, Vector3(0.14, 0.026, 0.12), paint, 0.01)
		for i in 4:
			box(lift + Vector3(0, 0.07 + i * 0.06, 0.052), Vector3(0.085, 0.012, 0.006), BAND if i % 2 else STEEL)
		aerial(lift + Y * 0.35, 0.3)
	else:
		aerial(cab + Vector3(-0.075, 0.25, 0.02), 0.16 + rank * 0.05)
