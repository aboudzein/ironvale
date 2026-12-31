extends "res://client/models/running_gear.gd"
## Vehicle local +X points forward. Gun assembly and hull can turn separately.
## Mark 1 is the bare production vehicle, Mark 2 adds applique armor and optics,
## and Mark 3 carries reactive bricks, active protection and heavier weapons.

const DECK_LINE := 0.302


## Extra assemblies for Arsenal. Every mark shares the same suspension mesh.
static var _suspension := {}


static func parts(kind: String, friendly: bool, _level: int) -> Array:
	var key := "%s/%s" % [kind, friendly]
	if not _suspension.has(key):
		var assembly := new(BLUE if friendly else CRIMSON)
		assembly.gear(kind, friendly)
		_suspension[key] = assembly.finish()
	return [{"name": "Gear", "mesh": _suspension[key], "pos": Vector3.ZERO, "yaw": 0.0}]


func chassis(kind: String, friendly: bool) -> void:
	match kind:
		"scout":
			if friendly:
				_recon_car()
			else:
				_armored_car()
		"siege": _siege_hull(friendly)
		_:
			if friendly:
				_tank_hull()
			else:
				_raider_hull()


func turret(kind: String, friendly: bool = false) -> void:
	match kind:
		"scout":
			if friendly:
				_recon_mount()
			else:
				_car_turret()
		"siege":
			if friendly:
				_howitzers()
			else:
				_twin_guns()
		_:
			if friendly:
				_tank_turret()
			else:
				_dome_turret()


# --- Shared hull fittings ---------------------------------------------------

## Tub, sponsons, fenders and axle arms. nose is the tip, brow where the deck begins.
func _hull(plan: Dictionary, half: float, nose: float, brow: float, tail: float) -> void:
	var inner: float = plan.z - plan.width * 0.5 - 0.006
	var line := 0.206
	prism([Vector2(tail + 0.03, 0.09), Vector2(tail + 0.07, 0.066), Vector2(nose - 0.12, 0.066),
		Vector2(nose - 0.012, 0.15), Vector2(nose, 0.21), Vector2(tail, 0.21)], -inner, inner, shade)
	prism([Vector2(tail, line), Vector2(nose - 0.004, line), Vector2(nose, line + 0.012),
		Vector2(brow, DECK_LINE), Vector2(tail + 0.02, DECK_LINE), Vector2(tail, DECK_LINE - 0.014)], -half + 0.012, half - 0.012, coat)
	for s: float in [-1.0, 1.0]:
		# Thin fender lip, sprung mud flaps and their hinges.
		box(Vector3((nose + tail) * 0.5, line + 0.004, s * (half - 0.003)), Vector3(nose - tail + 0.02, 0.008, 0.026), shade)
		var guard: float = plan.z
		var flap := Basis(Z, -0.62)
		box(Vector3(nose + 0.016, line - 0.012, s * guard), Vector3(0.056, 0.007, plan.width + 0.006), shade, 0, flap)
		box(Vector3(tail - 0.013, line - 0.02, s * guard), Vector3(0.007, 0.05, plan.width + 0.004), TYRE)
		bolts(Vector3(nose + 0.002, line + 0.012, s * (guard - 0.035)), Vector3(nose + 0.002, line + 0.012, s * (guard + 0.035)), 3, Y)
		for x in plan.axles:
			bar(Vector3(x + 0.05, 0.085, s * inner), Vector3(x, plan.radius + 0.018, s * (inner + 0.012)), 0.018, GUNMETAL)
		bolts(Vector3(tail + 0.05, line + 0.022, s * (half - 0.012)), Vector3(nose - 0.12, line + 0.022, s * (half - 0.012)), 9, Z * s, 0.004)
		# Towing eyes at both ends of the lower hull.
		for x in [nose - 0.002, tail + 0.004]:
			var forward := signf(x)
			box(Vector3(x, 0.168, s * inner * 0.62), Vector3(0.03, 0.03, 0.012), GUNMETAL)
			tube(Vector3(x + forward * 0.016, 0.165, s * inner * 0.62 - 0.012), Vector3(x + forward * 0.016, 0.165, s * inner * 0.62 + 0.012), 0.009, BARE, 6)


func _glacis(half: float, nose: float, brow: float) -> Array:
	var z := half - 0.012
	return [Vector3(nose, 0.218, z), Vector3(nose, 0.218, -z), Vector3(brow, DECK_LINE, -z), Vector3(brow, DECK_LINE, z)]


func _headlamps(x: float, y: float, z: float) -> void:
	for s: float in [-1.0, 1.0]:
		var p := Vector3(x, y, s * z)
		box(p - Y * 0.014, Vector3(0.028, 0.012, 0.042), shade)
		lamp(p + X * 0.012, 0.011)
		disc(p + Vector3(0.006, 0, s * -0.02), X, 0.006, lens(BEACON.darkened(0.35)), 6)
		# Brush guard hoop.
		hose([p + Vector3(0.018, -0.016, -0.026), p + Vector3(0.022, 0.018, -0.026), p + Vector3(0.022, 0.018, 0.026),
			p + Vector3(0.018, -0.016, 0.026)], 0.0028, GUNMETAL, 4)


func _hatch(at: Vector3, r: float, scopes := 3, facing := 0.0) -> void:
	lathe(at, [Vector2(r * 1.16, -0.004), Vector2(r * 1.16, 0.004), Vector2(r, 0.005), Vector2(r * 0.97, 0.013), Vector2(r * 0.8, 0.017)],
		[shade, GUNMETAL, shade, coat], 14)
	box(at + Vector3(-r * 1.05, 0.009, 0), Vector3(r * 0.32, 0.012, r * 0.7), GUNMETAL)
	box(at + Vector3(r * 0.2, 0.021, 0), Vector3(0.007, 0.006, r * 0.7), BARE)
	for i in scopes:
		var axis := Basis(Y, facing + (i - (scopes - 1) * 0.5) * 0.62)
		_scope(at + axis * Vector3(r * 1.42, 0.007, 0), 0.02, axis)


func _scope(at: Vector3, size: float, axis := Basis.IDENTITY) -> void:
	box(at, Vector3(size * 0.8, size * 0.85, size * 1.15), shade, 0, axis)
	box(at + axis * Vector3(size * 0.41, size * 0.08, 0), Vector3(0.003, size * 0.45, size * 0.85), GLAZE, 0, axis)


func _engine_deck(tail: float, front: float, z: float) -> void:
	var y := DECK_LINE + 0.004
	var long := front - tail
	var middle := (front + tail) * 0.5
	box(Vector3(middle, y - 0.001, 0), Vector3(long, 0.006, z * 2.0), shade)
	for s: float in [-1.0, 1.0]:
		grate(Vector3(middle, y + 0.004, s * z * 0.56), long * 0.82, z * 0.72, 8)
		bolts(Vector3(tail + 0.01, y + 0.002, s * z * 0.95), Vector3(front - 0.01, y + 0.002, s * z * 0.95), 5, Y, 0.004)
	box(Vector3(middle, y + 0.007, 0), Vector3(long * 0.76, 0.01, z * 0.2), coat)
	bolts(Vector3(tail + long * 0.2, y + 0.012, 0), Vector3(front - long * 0.2, y + 0.012, 0), 3, Y, 0.004)


func _tail(x: float, half: float) -> void:
	# Radiator louvres, exhaust outlets, field telephone and convoy lamps.
	for i in 5:
		box(Vector3(x - 0.003, 0.226 + i * 0.012, 0), Vector3(0.012, 0.005, half * 0.9), GUNMETAL, 0, Basis(Z, 0.5))
	box(Vector3(x + 0.001, 0.25, 0), Vector3(0.006, 0.066, half * 0.98), VOID)
	for s: float in [-1.0, 1.0]:
		box(Vector3(x - 0.004, 0.268, s * (half - 0.045)), Vector3(0.014, 0.022, 0.034), shade)
		box(Vector3(x - 0.012, 0.268, s * (half - 0.045)), Vector3(0.003, 0.012, 0.024), lens(BEACON.darkened(0.2)))
		tube(Vector3(x + 0.01, 0.238, s * half * 0.62), Vector3(x - 0.035, 0.243, s * half * 0.62), 0.017, SOOT, 9, 0.019)
		disc(Vector3(x - 0.0352, 0.243, s * half * 0.62), -X, 0.014, VOID, 9)


func _tow_cable(x0: float, x1: float, y: float, z: float) -> void:
	var points := []
	for i in 7:
		points.append(Vector3(lerpf(x0, x1, i / 6.0), y - 0.008 * sin(PI * i / 6.0) + (0.004 if i % 2 else 0.0), z))
	hose(points, 0.0045, GUNMETAL.darkened(0.15), 5)
	for p: Vector3 in [points[0], points[-1]]:
		box(p, Vector3(0.022, 0.012, 0.007), BARE)


func _tools(x: float, z: float) -> void:
	var y := DECK_LINE + 0.006
	tube(Vector3(x - 0.07, y, z), Vector3(x + 0.045, y, z), 0.0035, Color("76603f"), 5)
	box(Vector3(x + 0.06, y, z), Vector3(0.034, 0.005, 0.024), GUNMETAL)
	for dx in [-0.045, 0.02]:
		box(Vector3(x + dx, y, z), Vector3(0.007, 0.011, 0.014), shade)


func _jerrycan(at: Vector3, color: Color) -> void:
	box(at, Vector3(0.022, 0.05, 0.038), color, 0.004)
	box(at + Y * 0.028, Vector3(0.009, 0.007, 0.026), GUNMETAL)
	bar(at + Vector3(-0.0115, -0.016, -0.012), at + Vector3(-0.0115, 0.016, 0.012), 0.002, shade)


func _bin(at: Vector3, size: Vector3, color: Color, s: float) -> void:
	box(at, size, color, 0.005)
	box(at + Y * (size.y * 0.5), Vector3(size.x * 1.02, 0.004, size.z * 1.03), shade)
	for dx in [-0.28, 0.28]:
		box(at + Vector3(dx * size.x, size.y * 0.18, s * (size.z * 0.5 + 0.002)), Vector3(0.008, 0.018, 0.005), BARE)


func _roll(a: Vector3, b: Vector3, r: float, color := CANVAS) -> void:
	tube(a, b, r, color, 9)
	for t in [0.22, 0.78]:
		var p := a.lerp(b, t)
		var along := a.direction_to(b) * 0.004
		tube(p - along, p + along, r * 1.08, SOOT, 9)


func _bank(at: Vector3, s: float, count: int, lift := 0.55) -> void:
	# Smoke dischargers fan outward from one bracket.
	box(at, Vector3(0.018 * count, 0.014, 0.018), shade, 0, Basis(Y, -s * 0.5))
	for i in count:
		var way := Vector3(1, lift, s * (0.35 + 0.28 * i)).normalized()
		var p := at + Basis(Y, -s * 0.5) * Vector3((i - (count - 1) * 0.5) * 0.017, 0.007, 0)
		tube(p, p + way * 0.036, 0.0085, GUNMETAL, 7)
		disc(p + way * 0.036, way, 0.006, VOID, 6)


func _machine_gun(at: Vector3, scale_by: float, shield := false) -> void:
	tube(at, at + Y * 0.024 * scale_by, 0.006, GUNMETAL, 6)
	var p := at + Y * 0.032 * scale_by
	box(p, Vector3(0.056, 0.017, 0.014) * scale_by, SOOT)
	box(p + Vector3(0.004, -0.002, 0.018) * scale_by, Vector3(0.026, 0.022, 0.02) * scale_by, shade)
	tube(p + X * 0.026 * scale_by, p + X * 0.064 * scale_by, 0.0065 * scale_by, GUNMETAL, 6)
	tube(p + X * 0.064 * scale_by, p + X * 0.112 * scale_by, 0.0038 * scale_by, SOOT, 5)
	tube(p + X * 0.106 * scale_by, p + X * 0.12 * scale_by, 0.0055 * scale_by, SOOT, 5)
	if shield:
		for s: float in [-1.0, 1.0]:
			box(p + Vector3(0.022, 0.002, s * 0.024) * scale_by, Vector3(0.005, 0.044, 0.03) * scale_by, coat, 0, Basis(Y, s * -0.3))


## Unit marks repeat as pale bars so upgrades read from the tactical camera.
func _marks(at: Vector3, axis := Basis.IDENTITY, size := 1.0) -> void:
	for i in rank:
		box(at + axis * Vector3((i - (rank - 1) * 0.5) * 0.021 * size, 0.0, 0), Vector3(0.01, 0.003, 0.046) * size, STENCIL, 0, axis)


func _basket(x0: float, x1: float, z: float, y0: float, y1: float) -> void:
	# Open tube rack behind a turret, filled with tarpaulins and ration boxes.
	for y in [y0, y1]:
		hose([Vector3(x1, y, -z), Vector3(x0, y, -z), Vector3(x0, y, z), Vector3(x1, y, z)], 0.0035, GUNMETAL, 4)
	for i in 6:
		var q := Vector3(x0, 0, lerpf(-z, z, i / 5.0))
		bar(q + Y * y0, q + Y * y1, 0.004, GUNMETAL)
	for s: float in [-1.0, 1.0]:
		bar(Vector3(x0, y0, s * z * 0.5), Vector3(x1, y0, s * z * 0.5), 0.004, GUNMETAL)
	var center := (x0 + x1) * 0.5
	var r := minf((x1 - x0) * 0.4, (y1 - y0) * 0.48)
	_roll(Vector3(center, y0 + r, -z * 0.92), Vector3(center, y0 + r, -z * 0.02), r)
	box(Vector3(center, y0 + r * 0.95, z * 0.26), Vector3(r * 1.7, r * 1.9, z * 0.4), Color("59604d"), 0.004)
	box(Vector3(center, y0 + r * 0.75, z * 0.7), Vector3(r * 1.6, r * 1.5, z * 0.36), CANVAS.darkened(0.2), 0.006)


## Rifled tube with an optional sleeve, evacuator and baffled brake. It recoils
## as a unit, sliding through whichever mantlet was built around it.
func _cannon(from: Vector3, way: Vector3, length: float, r: float, stroke: float,
		sleeve: bool, evacuator: float, baffles: int) -> void:
	_move(Motion.RECOIL, stroke, Vector2(way.x, way.y))
	var axis := Basis(way.cross(Z), way, Z)
	var e := length * evacuator
	lathe(from, [Vector2(r * 1.32, 0), Vector2(r * 1.26, length * 0.2), Vector2(r * 1.04, length * 0.22),
		Vector2(r * 0.96, e - 0.045), Vector2(r * 1.5, e - 0.034), Vector2(r * 1.5, e + 0.026), Vector2(r * 0.93, e + 0.038),
		Vector2(r * 0.86, length)], [coat, shade, GUNMETAL, shade, coat, shade, GUNMETAL], 12, axis)
	if sleeve:
		for t in [0.28, 0.4, 0.74, 0.86]:
			tube(from + way * length * t, from + way * (length * t + 0.012), r * 1.14, BARE.darkened(0.2), 12)
	var muzzle := from + way * length
	if baffles > 0:
		var long := 0.026 + baffles * 0.024
		lathe(muzzle - way * long, [Vector2(r, -0.006), Vector2(r * 1.36, 0.002), Vector2(r * 1.42, long * 0.9), Vector2(r * 1.24, long + 0.004)],
			[GUNMETAL, SOOT, SOOT], 10, axis)
		for i in baffles:
			var p := muzzle - way * (long - 0.021 - i * 0.024)
			box(p, Vector3(0.011, r * 1.3, r * 3.0), VOID, 0, Basis(way, Z.cross(way), Z))
		disc(muzzle + way * 0.004, way, r * 0.82, VOID, 10)
	else:
		tube(muzzle - way * 0.014, muzzle, r * 1.12, SOOT, 12)
		disc(muzzle, way, r * 0.66, VOID, 10)
	_still()


# --- Vanguard main battle tank ----------------------------------------------

func _tank_hull() -> void:
	var plan := layout("tank", true)
	var half := 0.252
	var nose := 0.44
	var brow := 0.215
	var tail := -0.435
	_hull(plan, half, nose, brow, tail)
	var slope := _glacis(half, nose, brow)
	# Splash board, weld seams and driver's station on the glacis.
	for s: float in [-1.0, 1.0]:
		var u: float = 0.5 - s * 0.16
		applique(slope, Vector2(minf(u, u - s * 0.018), maxf(u, u - s * 0.018)), Vector2(0.12, 0.92), 0.004, shade)
	_hatch(Vector3(0.196, DECK_LINE + 0.002, 0.0), 0.038)
	_headlamps(0.39, 0.262, 0.176)
	_engine_deck(-0.41, -0.215, 0.185)
	_tail(tail, half)
	_tools(0.02, half - 0.026)
	_tow_cable(-0.3, 0.14, 0.247, -half + 0.004)
	for s: float in [-1.0, 1.0]:
		applique(slope, Vector2(0.5 - s * 0.47, 0.5 - s * 0.37), Vector2(0.55, 0.98), 0.004, accent)
		# Grab rails, filler caps and lifting eyes break up the sponson.
		hose([Vector3(-0.17, 0.262, s * (half - 0.012)), Vector3(-0.165, 0.27, s * (half + 0.004)),
			Vector3(0.0, 0.27, s * (half + 0.004)), Vector3(0.005, 0.262, s * (half - 0.012))], 0.0035, GUNMETAL, 5)
		box(Vector3(0.09, 0.258, s * (half - 0.01)), Vector3(0.1, 0.046, 0.012), coat, 0)
		bolts(Vector3(0.05, 0.274, s * (half - 0.004)), Vector3(0.13, 0.274, s * (half - 0.004)), 4, Z * s, 0.004)
		drum(Vector3(-0.17, DECK_LINE + 0.003, s * 0.215), 0.019, 0.008, shade, 10)
		if rank < 3:
			_bin(Vector3(-0.29, DECK_LINE - 0.036, s * (half + 0.004)), Vector3(0.13, 0.05, 0.03), coat, s)
	_side_armor(plan, half, 0.385, -0.385)
	if rank == 1:
		# Spare links double as extra protection on early production hulls.
		for i in 5:
			applique(slope, Vector2(0.32 + i * 0.075, 0.38 + i * 0.075), Vector2(0.06, 0.34), 0.011, GUNMETAL, 0.004)
	elif rank == 2:
		for i in 3:
			applique(slope, Vector2(0.17 + i * 0.225, 0.38 + i * 0.225), Vector2(0.05, 0.5), 0.015, accent if i == 1 else coat, 0.006)
	else:
		bricks(slope.map(func(p: Vector3): return Vector3(p.x, p.y, p.z * 0.74)), 7, 3, 0.021, coat, accent)
		_cage(tail - 0.045, half, 0.15, 0.31)
	if rank > 1:
		_jerrycan(Vector3(tail - 0.014, 0.30, 0.1), Color("58604a"))
		_jerrycan(Vector3(tail - 0.014, 0.30, 0.055), Color("6b5940"))


## Mark 1 has a short rubber skirt. Later marks hang steel plates, then bricks.
func _side_armor(plan: Dictionary, half: float, front: float, back: float) -> void:
	var count := 7 if front > 0.4 else 6
	var pitch := (front - back) / count
	for s: float in [-1.0, 1.0]:
		var z: float = s * (half + 0.004)
		for i in count:
			var x := back + pitch * (i + 0.5)
			if rank == 1:
				box(Vector3(x, 0.186, z), Vector3(pitch * 0.95, 0.044, 0.007), TYRE.lightened(0.08))
				box(Vector3(x, 0.207, z + s * 0.002), Vector3(pitch * 0.92, 0.012, 0.008), GUNMETAL)
				continue
			var strong := i >= count - 3
			var tint := accent if i == count - 2 or (rank == 3 and i == 1) else coat
			box(Vector3(x, 0.178, z + s * 0.002), Vector3(pitch * 0.95, 0.092, 0.011), tint if rank == 2 else shade)
			box(Vector3(x, 0.121, z), Vector3(pitch * 0.9, 0.028, 0.006), TYRE)
			if rank == 2:
				bolts(Vector3(x - pitch * 0.42, 0.213, z + s * 0.007), Vector3(x + pitch * 0.42, 0.213, z + s * 0.007), 3, Z * s, 0.0045)
				if strong:
					box(Vector3(x, 0.166, z + s * 0.011), Vector3(pitch * 0.72, 0.05, 0.01), tint.lightened(0.05), 0.004)
			else:
				# Two staggered rows of reactive cassettes stand off the plate.
				for j in 2:
					for k in 2:
						var p := Vector3(x + (k - 0.5) * pitch * 0.47, 0.155 + j * 0.044, z + s * 0.017)
						box(p, Vector3(pitch * 0.42, 0.038, 0.02), tint if (i + j + k) % 4 else tint.lightened(0.06), 0, Basis(X, s * -0.12))
	if rank == 3:
		for s: float in [-1.0, 1.0]:
			bar(Vector3(back, 0.226, s * (half + 0.018)), Vector3(front, 0.226, s * (half + 0.018)), 0.007, GUNMETAL)


func _cage(x: float, half: float, y0: float, y1: float) -> void:
	# Stand-off bars around the engine compartment.
	var rows := 7
	for i in rows:
		var y := lerpf(y0, y1, i / float(rows - 1))
		bar(Vector3(x, y, -half), Vector3(x, y, half), 0.005, GUNMETAL, 0.003)
		for s: float in [-1.0, 1.0]:
			bar(Vector3(x, y, s * half), Vector3(x + 0.06, y, s * half), 0.005, GUNMETAL, 0.003)
	for i in 5:
		var z := lerpf(-half, half, i / 4.0)
		bar(Vector3(x + 0.004, y0, z), Vector3(x + 0.004, y1, z), 0.005, shade)
	for s: float in [-1.0, 1.0]:
		bar(Vector3(x + 0.004, y1 - 0.03, s * half * 0.6), Vector3(x + 0.055, y1 - 0.05, s * half * 0.6), 0.006, GUNMETAL)


func _tank_turret() -> void:
	drum(Vector3(0, -0.012, 0), 0.15, 0.026, SOOT, 20)
	var low := [Vector2(0.155, 0.052), Vector2(0.135, 0.105), Vector2(0.015, 0.166), Vector2(-0.17, 0.158), Vector2(-0.2, 0.135)]
	var high := [Vector2(0.105, 0.05), Vector2(0.09, 0.09), Vector2(0.0, 0.133), Vector2(-0.172, 0.13), Vector2(-0.19, 0.115)]
	tower([Vector2(0.13, 0.05), Vector2(0.11, 0.09), Vector2(0.01, 0.14), Vector2(-0.16, 0.134), Vector2(-0.18, 0.12)], -0.004, low, 0.026, shade)
	tower(low, 0.026, high, 0.108, coat)
	var roof := 0.108
	# Mantlet, coaxial gun and the main armament.
	box(Vector3(0.146, 0.054, 0), Vector3(0.075, 0.074, 0.098), shade, 0.014)
	box(Vector3(0.186, 0.054, 0), Vector3(0.022, 0.056, 0.066), coat, 0.008)
	tube(Vector3(0.18, 0.062, 0.041), Vector3(0.202, 0.062, 0.041), 0.005, SOOT, 6)
	_cannon(Vector3(0.18, 0.054, 0), X, [0.42, 0.48, 0.545][rank - 1], [0.0165, 0.0175, 0.02][rank - 1], 0.062, rank > 1, 0.52, rank)
	for s: float in [-1.0, 1.0]:
		var cheek := [Vector3(0.135, 0.026, s * 0.105), Vector3(0.015, 0.026, s * 0.166), Vector3(0.0, roof, s * 0.133), Vector3(0.09, roof, s * 0.09)]
		var flank := [Vector3(0.015, 0.026, s * 0.166), Vector3(-0.17, 0.026, s * 0.158), Vector3(-0.172, roof, s * 0.13), Vector3(0.0, roof, s * 0.133)]
		if s < 0:
			cheek = [cheek[1], cheek[0], cheek[3], cheek[2]]
			flank = [flank[1], flank[0], flank[3], flank[2]]
		# Outlines were ordered for outward normals on the right side only.
		if (cheek[1] - cheek[0]).cross(cheek[3] - cheek[0]).z * s < 0:
			cheek = [cheek[1], cheek[0], cheek[3], cheek[2]]
			flank = [flank[1], flank[0], flank[3], flank[2]]
		if rank == 1:
			applique(cheek, Vector2(0.08, 0.92), Vector2(0.1, 0.86), 0.004, accent, 0.003)
			applique(flank, Vector2(0.08, 0.46), Vector2(0.18, 0.8), 0.018, coat, 0.004)
		elif rank == 2:
			applique(cheek, Vector2(-0.02, 1.02), Vector2(0.0, 0.94), 0.026, accent, 0.014)
			applique(flank, Vector2(0.03, 0.47), Vector2(0.06, 0.86), 0.016, coat, 0.005)
			applique(flank, Vector2(0.53, 0.97), Vector2(0.06, 0.86), 0.016, accent, 0.005)
		else:
			applique(cheek, Vector2(-0.03, 1.03), Vector2(-0.02, 0.96), 0.022, shade, 0.008)
			var outer := cheek.map(func(p: Vector3): return p + (cheek[1] - cheek[0]).cross(cheek[3] - cheek[0]).normalized() * 0.022)
			bricks(outer, 3, 2, 0.018, accent, coat)
			bricks(flank, 5, 2, 0.022, coat, accent)
		_bank(Vector3(0.005 if rank < 3 else -0.02, roof - 0.012, s * 0.15), s, 2 + rank, 0.6)
		whip(Vector3(-0.178, roof, s * 0.1), 0.2 if s > 0 else 0.15)
		bar(Vector3(-0.09, roof + 0.006, s * 0.121), Vector3(-0.04, roof + 0.006, s * 0.121), 0.004, BARE)
	_basket(-0.275, -0.19, 0.125, 0.03, 0.09)
	# Commander's cupola, loader's hatch and the armored gunner's sight.
	drum(Vector3(-0.055, roof + 0.008, 0.062), 0.05, 0.02, shade, 16, 0.047)
	for i in 8:
		var axis := Basis(Y, i * TAU / 8)
		_scope(Vector3(-0.055, roof + 0.017, 0.062) + axis * X * 0.043, 0.015, axis)
	_hatch(Vector3(-0.055, roof + 0.022, 0.062), 0.031, 0)
	_hatch(Vector3(-0.065, roof + 0.003, -0.06), 0.036, 1)
	box(Vector3(0.042, roof + 0.014, 0.062), Vector3(0.05, 0.034, 0.042), coat, 0.006)
	box(Vector3(0.068, roof + 0.017, 0.062), Vector3(0.004, 0.02, 0.03), GLAZE)
	_marks(Vector3(-0.142, roof + 0.0015, 0.0))
	livery(Vector3(0.035, roof + 0.002, -0.012), 0.36, Basis(Y, PI * 0.5))
	if rank < 3:
		_machine_gun(Vector3(-0.005, roof, -0.062), 1.0, rank == 2)
	if rank >= 2:
		_panorama(Vector3(0.022, roof, -0.098 if rank == 2 else 0.1), 1.0)
	if rank == 3:
		_weapon_station(Vector3(-0.02, roof, -0.045))
		for s: float in [-1.0, 1.0]:
			_protector(Vector3(-0.115, roof, s * 0.106), s)
	else:
		tube(Vector3(-0.182, roof, 0), Vector3(-0.182, roof + 0.036, 0), 0.0035, GUNMETAL, 5)
		tube(Vector3(-0.182, roof + 0.036, 0), Vector3(-0.182, roof + 0.05, 0), 0.006, BARE, 6)


## Independent thermal sight which searches slowly while the turret stays put.
func _panorama(at: Vector3, size: float) -> void:
	drum(at + Y * 0.008 * size, 0.022 * size, 0.018 * size, shade, 12)
	_move(Motion.SPIN, 0.55, Vector2(at.x, at.z))
	lathe(at + Y * 0.016 * size, [Vector2(0.019, 0) * size, Vector2(0.02, 0.034) * size, Vector2(0.014, 0.042) * size], [coat, shade], 12)
	box(at + Vector3(0.017, 0.035, 0) * size, Vector3(0.009, 0.021, 0.024) * size, shade)
	box(at + Vector3(0.0222, 0.036, 0) * size, Vector3(0.003, 0.015, 0.018) * size, lens(CYAN.darkened(0.45)))
	_still()


func _weapon_station(at: Vector3) -> void:
	drum(at + Y * 0.008, 0.032, 0.016, shade, 12)
	box(at + Y * 0.028, Vector3(0.03, 0.03, 0.026), GUNMETAL)
	box(at + Vector3(0.004, 0.044, -0.031), Vector3(0.044, 0.032, 0.026), coat, 0.004)
	box(at + Vector3(0.027, 0.045, -0.031), Vector3(0.003, 0.018, 0.018), lens(Color("b0442e")))
	box(at + Vector3(-0.006, 0.042, 0.03), Vector3(0.05, 0.034, 0.028), Color("5b614c"), 0.003)
	_machine_gun(at + Y * 0.02, 1.35)


## Active protection: flat radar faces above a pair of interceptor tubes.
func _protector(at: Vector3, s: float) -> void:
	box(at + Y * 0.02, Vector3(0.054, 0.04, 0.034), shade, 0.005)
	for dx: float in [-1.0, 1.0]:
		var axis := Basis(Y, -s * (PI * 0.5 - dx * 0.6))
		box(at + Vector3(dx * 0.017, 0.022, s * 0.018), Vector3(0.006, 0.03, 0.026), coat, 0, axis)
		box(at + Vector3(dx * 0.017, 0.022, s * 0.018) + axis * X * 0.004, Vector3(0.003, 0.021, 0.018), SOOT, 0, axis)
		var way := Vector3(dx * 0.35, 0.65, s).normalized()
		tube(at + Vector3(dx * 0.014, 0.038, 0), at + Vector3(dx * 0.014, 0.038, 0) + way * 0.03, 0.01, GUNMETAL, 8)
		disc(at + Vector3(dx * 0.014, 0.038, 0) + way * 0.03, way, 0.007, VOID, 8)


# --- Raider medium tank -----------------------------------------------------

func _raider_hull() -> void:
	var plan := layout("tank", false)
	var half := 0.238
	var nose := 0.402
	var brow := 0.17
	var tail := -0.398
	_hull(plan, half, nose, brow, tail)
	var slope := _glacis(half, nose, brow)
	# Turned-up splash board forms the familiar shallow V.
	for s: float in [-1.0, 1.0]:
		bar(Vector3(0.27, 0.277, 0), Vector3(0.23, 0.292, s * 0.15), 0.022, shade, 0.006)
		applique(slope, Vector2(0.5 - s * 0.48, 0.5 - s * 0.36), Vector2(0.45, 0.96), 0.004, accent)
		# External fuel cells ride outside the sponsons.
		for i in 3:
			_bin(Vector3(-0.27 + i * 0.13, 0.244, s * (half + 0.006)), Vector3(0.118, 0.052, 0.036), accent if i == 1 and rank < 3 else coat, s)
	_hatch(Vector3(0.145, DECK_LINE + 0.002, 0.09), 0.034, 2)
	_headlamps(0.335, 0.27, 0.155)
	_engine_deck(-0.38, -0.2, 0.17)
	_tail(tail, half)
	_tow_cable(-0.05, 0.2, DECK_LINE + 0.006, half - 0.03)
	# Unditching log and twin range drums.
	tube(Vector3(tail - 0.022, 0.21, -0.19), Vector3(tail - 0.022, 0.215, 0.19), 0.017, Color("6b5237"), 8)
	for z in [-0.14, 0.14]:
		box(Vector3(tail - 0.02, 0.212, z), Vector3(0.042, 0.04, 0.007), GUNMETAL)
	for s: float in [-1.0, 1.0]:
		var a := Vector3(tail - 0.012, 0.302, s * 0.022)
		tube(a, a + Z * s * 0.16, 0.034, coat if rank < 3 else shade, 14)
		for t in [0.03, 0.13]:
			tube(a + Z * s * t, a + Z * s * (t + 0.007), 0.036, GUNMETAL, 14)
	_side_armor(plan, half + (0.018 if rank > 1 else 0.0), 0.345, -0.345)
	if rank == 1:
		for i in 4:
			applique(slope, Vector2(0.3 + i * 0.1, 0.385 + i * 0.1), Vector2(0.08, 0.36), 0.011, GUNMETAL, 0.004)
	else:
		bricks(slope.map(func(p: Vector3): return Vector3(p.x, p.y, p.z * 0.72)), 6, 2 if rank == 2 else 3, 0.018, coat, accent)


func _dome_turret() -> void:
	drum(Vector3(0, -0.012, 0), 0.142, 0.026, SOOT, 20)
	# A low cast shell with a thick, rounded shoulder.
	lathe(Y * -0.002, [Vector2(0.148, 0), Vector2(0.163, 0.02), Vector2(0.158, 0.043), Vector2(0.138, 0.07), Vector2(0.105, 0.09), Vector2(0.055, 0.1)],
		[shade, coat, coat, coat, coat], 24)
	var roof := 0.096
	box(Vector3(0.142, 0.045, 0), Vector3(0.055, 0.062, 0.088), shade, 0.016)
	box(Vector3(0.172, 0.045, 0), Vector3(0.02, 0.046, 0.054), TYRE, 0.012)
	_cannon(Vector3(0.166, 0.045, 0), X, [0.4, 0.455, 0.51][rank - 1], [0.0155, 0.0165, 0.0185][rank - 1], 0.058, rank == 3, 0.68, rank - 1)
	# Infrared searchlight beside the gun, with a wire running back to the shell.
	tube(Vector3(0.135, 0.078, -0.064), Vector3(0.168, 0.078, -0.064), 0.021, SOOT, 12, 0.024)
	disc(Vector3(0.168, 0.078, -0.064), X, 0.02, lens(Color("7c2a20")), 12)
	hose([Vector3(0.137, 0.078, -0.07), Vector3(0.115, 0.09, -0.08), Vector3(0.075, 0.09, -0.085)], 0.0025, SOOT, 4)
	_hatch(Vector3(-0.03, roof + 0.004, 0.056), 0.038, 3)
	_hatch(Vector3(-0.035, roof + 0.001, -0.05), 0.033, 1)
	_machine_gun(Vector3(-0.062, roof + 0.006, 0.02), 1.15 + rank * 0.1)
	_scope(Vector3(0.055, roof + 0.004, 0.045), 0.026)
	# Deep-wading snorkel, handrails and bedrolls.
	_roll(Vector3(-0.158, 0.056, -0.11), Vector3(-0.158, 0.056, 0.1), 0.021, GUNMETAL)
	_roll(Vector3(-0.14, 0.091, -0.075), Vector3(-0.14, 0.091, 0.075), 0.015)
	for s: float in [-1.0, 1.0]:
		var rail := []
		for i in 4:
			rail.append(Vector3(0, 0.066, s * 0.158).rotated(Y, s * (0.25 - i * 0.24)))
		hose(rail, 0.0035, GUNMETAL, 5)
		whip(Vector3(-0.1, 0.086, s * 0.062), 0.19 if s < 0 else 0.13)
		if rank == 1:
			var a := Basis(Y, -s * 1.0)
			box(a * Vector3(0.155, 0.044, 0), Vector3(0.012, 0.034, 0.082), accent, 0.0, a * Basis(Z, 0.32))
		else:
			# Wedges of reactive armor open like a clam around the mantlet.
			for i in 3 + rank:
				var a := Basis(Y, -s * (0.42 + i * 0.36))
				for j in 2:
					box(a * Vector3(0.168 - j * 0.02, 0.026 + j * 0.036, 0), Vector3(0.036, 0.029, 0.05),
						accent if (i + j) % 3 == 0 else coat, 0, a * Basis(Z, 0.15 + j * 0.35))
			_bank(Vector3(-0.045, 0.068, s * 0.15), s, 3 + rank, 0.45)
		if rank == 3:
			# Twin infrared jammers, unmistakable even at a distance.
			box(Vector3(0.15, 0.092, s * 0.092), Vector3(0.04, 0.036, 0.04), shade, 0.006)
			disc(Vector3(0.17, 0.092, s * 0.092), X, 0.015, lens(Color("e2472c")), 12)
	_marks(Vector3(-0.09, roof - 0.003, 0.0), Basis(Z, 0.12))
	if rank == 3:
		_panorama(Vector3(0.026, roof, -0.012), 1.05)


# --- Siege vehicles ---------------------------------------------------------

func _siege_hull(friendly: bool) -> void:
	var plan := layout("siege", friendly)
	var half := 0.304
	var nose := 0.505 if friendly else 0.492
	var brow := 0.29 if friendly else 0.24
	var tail := -0.5 if friendly else -0.49
	_hull(plan, half, nose, brow, tail)
	var slope := _glacis(half, nose, brow)
	_hatch(Vector3(brow - 0.028, DECK_LINE + 0.002, 0.15), 0.036)
	_headlamps(nose - 0.07, 0.262, 0.215)
	_engine_deck(tail + 0.02, -0.28, 0.2)
	_tail(tail, half)
	_side_armor(plan, half, 0.45, -0.45)
	_tow_cable(-0.16, 0.2, 0.25, -half + 0.004)
	for s: float in [-1.0, 1.0]:
		applique(slope, Vector2(0.5 - s * 0.47, 0.5 - s * 0.36), Vector2(0.4, 0.97), 0.004, accent)
	if rank == 1:
		grate(Vector3(brow - 0.035, DECK_LINE + 0.004, -0.12), 0.09, 0.15, 6)
	elif rank == 2:
		for i in 4:
			applique(slope, Vector2(0.17 + i * 0.17, 0.32 + i * 0.17), Vector2(0.05, 0.62), 0.016, accent if i in [1, 2] else coat, 0.006)
	else:
		bricks(slope.map(func(p: Vector3): return Vector3(p.x, p.y, p.z * 0.74)), 8, 3, 0.022, coat, accent)
	if friendly:
		_spades(tail, half)
		# Travel lock folded over the nose.
		for s: float in [-1.0, 1.0]:
			bar(Vector3(nose - 0.09, 0.262, s * 0.1), Vector3(nose - 0.02, 0.322, s * 0.03), 0.012, GUNMETAL)
		bar(Vector3(nose - 0.02, 0.322, -0.036), Vector3(nose - 0.02, 0.322, 0.036), 0.014, BARE)
		return
	bar(Vector3(nose + 0.045, 0.12, -0.09 - rank * 0.05), Vector3(nose + 0.045, 0.12, 0.09 + rank * 0.05), 0.016, GUNMETAL)
	# The raider assault tank pushes a mine plough and carries tall exhausts.
	for s: float in [-1.0, 1.0]:
		var stack := Vector3(-0.38, 0.305, s * 0.245)
		drum(stack + Y * 0.045, 0.024, 0.09, GUNMETAL, 10)
		for i in 4:
			drum(stack + Y * (0.02 + i * 0.018), 0.0265, 0.006, SOOT, 10)
		tube(stack + Y * 0.09, stack + Vector3(-0.026, 0.118, 0), 0.018, SOOT, 9)
		disc(stack + Vector3(-0.026, 0.118, 0), Vector3(-0.68, 0.73, 0), 0.014, VOID, 9)
		bar(Vector3(nose - 0.03, 0.16, s * 0.17), Vector3(nose + 0.052, 0.12, s * 0.17), 0.016, GUNMETAL)
		for i in 1 + rank:
			var z: float = s * (0.055 + i * 0.07)
			box(Vector3(nose + 0.055 - i * 0.008, 0.092, z), Vector3(0.012, 0.085, 0.062), shade if i % 2 else accent, 0, Basis(Y, -s * 0.18) * Basis(Z, 0.3))
			box(Vector3(nose + 0.074 - i * 0.008, 0.044, z), Vector3(0.034, 0.008, 0.02), BARE, 0, Basis(Z, -0.6))


func _spades(tail: float, half: float) -> void:
	# Hydraulic recoil spades and outriggers brace the heavy howitzers.
	for s: float in [-1.0, 1.0]:
		var root := Vector3(tail + 0.01, 0.19, s * 0.16)
		var foot := Vector3(tail - 0.07, 0.105, s * 0.16)
		bar(root, foot, 0.024, shade)
		tube(root + Vector3(0, 0.055, 0), root.lerp(foot, 0.6) + Y * 0.012, 0.009, BARE, 7)
		tube(root + Vector3(0, 0.055, 0), root.lerp(foot, 0.3) + Y * 0.035, 0.014, GUNMETAL, 8)
		box(foot + Vector3(-0.008, -0.015, 0), Vector3(0.016, 0.1, 0.16), shade, 0, Basis(Z, -0.32))
		box(foot + Vector3(-0.024, 0.02, 0), Vector3(0.004, 0.022, 0.15), accent, 0, Basis(Z, -0.32))
		for i in 4:
			box(foot + Vector3(0.012, -0.064, (i - 1.5) * 0.04), Vector3(0.012, 0.03, 0.018), BARE, 0, Basis(Z, -0.32))
		box(Vector3(tail + 0.055, 0.25, s * (half + 0.012)), Vector3(0.08, 0.075, 0.034), coat, 0.006)
		tube(Vector3(tail + 0.055, 0.21, s * (half + 0.012)), Vector3(tail + 0.055, 0.12, s * (half + 0.012)), 0.012, BARE, 8)


func _howitzers() -> void:
	# Paired high-angle guns distinguish the siege chassis from a tank at distance.
	drum(Vector3(0, -0.012, 0), 0.19, 0.026, SOOT, 22)
	var low := [Vector2(0.15, 0.16), Vector2(0.09, 0.216), Vector2(-0.22, 0.216), Vector2(-0.25, 0.19)]
	var high := [Vector2(0.055, 0.145), Vector2(0.02, 0.176), Vector2(-0.205, 0.176), Vector2(-0.225, 0.16)]
	var roof := 0.158 + (rank - 1) * 0.008
	tower([Vector2(0.13, 0.15), Vector2(0.07, 0.19), Vector2(-0.2, 0.19), Vector2(-0.23, 0.17)], -0.002, low, 0.03, shade)
	tower(low, 0.03, high, roof, coat)
	var way := Vector3(cos(0.386), sin(0.386), 0)
	var axis := Basis(Z, 0.386)
	for s: float in [-1.0, 1.0]:
		var pivot := Vector3(0.085, 0.082, s * 0.082)
		# Curved cradle shield and hydraulic elevation rams.
		tube(pivot - Z * 0.058, pivot + Z * 0.058, 0.064, shade, 16)
		tube(pivot + Z * s * 0.059, pivot + Z * s * 0.07, 0.03, GUNMETAL, 10)
		box(pivot + axis * Vector3(0.062, 0, 0), Vector3(0.075, 0.084, 0.09), coat, 0.012, axis)
		tube(pivot + axis * Vector3(0.05, -0.052, 0), pivot + axis * Vector3(0.17, -0.034, 0), 0.01, BARE, 7)
		_cannon(pivot + way * 0.08, way, [0.32, 0.37, 0.42][rank - 1], [0.026, 0.028, 0.031][rank - 1], 0.09, rank == 3, 0.5, rank)
		# Recuperator cylinders stay with the cradle while the barrel slides.
		for z in [-0.02, 0.02]:
			var a := pivot + axis * Vector3(0.07, 0.042, z)
			tube(a, a + way * 0.15, 0.0125, GUNMETAL, 8)
			tube(a + way * 0.15, a + way * 0.162, 0.009, BARE, 8)
		var flank := [Vector3(0.09, 0.03, s * 0.216), Vector3(-0.22, 0.03, s * 0.216), Vector3(-0.205, roof, s * 0.176), Vector3(0.02, roof, s * 0.176)]
		if (flank[1] - flank[0]).cross(flank[3] - flank[0]).z * s < 0:
			flank = [flank[1], flank[0], flank[3], flank[2]]
		if rank == 1:
			applique(flank, Vector2(0.1, 0.9), Vector2(0.34, 0.68), 0.003, accent)
			applique(flank, Vector2(0.36, 0.64), Vector2(0.08, 0.9), 0.008, coat, 0.003)
		elif rank == 2:
			for i in 3:
				applique(flank, Vector2(i + 0.05, i + 0.95) / 3.0, Vector2(0.04, 0.9), 0.02, accent if i == 1 else coat, 0.006)
		else:
			bricks(flank, 6, 3, 0.022, coat, accent)
		_bank(Vector3(0.018, roof - 0.004, s * 0.166), s, 2 + rank, 0.8)
		whip(Vector3(-0.212, roof, s * 0.145), 0.22 if s > 0 else 0.16)
	_hatch(Vector3(-0.06, roof + 0.003, 0.105), 0.038, 3)
	_hatch(Vector3(-0.07, roof + 0.003, -0.1), 0.036, 1)
	livery(Vector3(-0.055, roof + 0.002, 0), 0.5, Basis(Y, PI * 0.5))
	_marks(Vector3(-0.15, roof + 0.0015, 0.0), Basis.IDENTITY, 1.4)
	_basket(-0.315, -0.235, 0.165, 0.02, 0.095)
	if rank == 1:
		_machine_gun(Vector3(-0.012, roof, 0.105), 1.1)
	else:
		_panorama(Vector3(-0.005, roof, -0.03), 1.15)
		# Powered shell hoist over the autoloader door.
		box(Vector3(-0.178, roof + 0.016, -0.1), Vector3(0.05, 0.03, 0.05), shade, 0.005)
		bar(Vector3(-0.178, roof + 0.03, -0.1), Vector3(-0.275, roof + 0.075, -0.1), 0.013, Color("a87b30"))
		tube(Vector3(-0.27, roof + 0.07, -0.1), Vector3(-0.27, roof + 0.015, -0.1), 0.003, SOOT, 4)
		box(Vector3(-0.27, roof + 0.012, -0.1), Vector3(0.016, 0.02, 0.012), BARE)
		if rank == 2:
			_machine_gun(Vector3(-0.012, roof, 0.105), 1.2, true)
	if rank == 3:
		_weapon_station(Vector3(-0.0, roof, 0.115))
		for s: float in [-1.0, 1.0]:
			_rockets(Vector3(-0.13, roof + 0.045, s * 0.186), axis, 2, 3, 0.2)


## Armored pod of guided rockets. Tubes remain open and dark at the muzzle.
func _rockets(at: Vector3, axis: Basis, columns: int, rows: int, length: float) -> void:
	var cell := 0.031
	var size := Vector3(length, rows * cell + 0.012, columns * cell + 0.012)
	box(at, size, coat, 0.004, axis)
	box(at + axis * Vector3(length * 0.28, 0, 0), Vector3(0.018, size.y + 0.006, size.z + 0.006), accent, 0, axis)
	box(at - axis * Vector3(length * 0.32, 0, 0), Vector3(0.012, size.y + 0.006, size.z + 0.006), GUNMETAL, 0, axis)
	box(at + axis * Vector3(0, -size.y * 0.5 - 0.012, 0), Vector3(length * 0.4, 0.026, size.z * 0.55), shade, 0, axis)
	for i in columns:
		for j in rows:
			var p := at + axis * Vector3(length * 0.5, (j - (rows - 1) * 0.5) * cell, (i - (columns - 1) * 0.5) * cell)
			tube(p, p + axis.x * 0.008, 0.0132, GUNMETAL, 9)
			disc(p + axis.x * 0.008, axis.x, 0.011, VOID, 9)
			tube(p + axis.x * 0.0105, p + axis.x * 0.013, 0.0065, Color("9a5a35"), 7, 0.003)


func _twin_guns() -> void:
	drum(Vector3(0, -0.012, 0), 0.185, 0.026, SOOT, 22)
	var low := [Vector2(0.18, 0.085), Vector2(0.1, 0.18), Vector2(-0.12, 0.2), Vector2(-0.225, 0.125)]
	var high := [Vector2(0.095, 0.08), Vector2(0.045, 0.135), Vector2(-0.11, 0.15), Vector2(-0.195, 0.1)]
	var roof := 0.126 + (rank - 1) * 0.006
	tower([Vector2(0.15, 0.08), Vector2(0.08, 0.155), Vector2(-0.11, 0.17), Vector2(-0.2, 0.11)], -0.002, low, 0.034, shade)
	tower(low, 0.034, high, roof, coat)
	box(Vector3(0.158, 0.066, 0), Vector3(0.09, 0.085, 0.17), shade, 0.018)
	var way := Vector3(cos(0.07), sin(0.07), 0)
	for s: float in [-1.0, 1.0]:
		var root := Vector3(0.195, 0.066, s * 0.045)
		tube(root - way * 0.01, root + way * 0.03, 0.036, coat, 12, 0.028)
		_cannon(root, way, [0.35, 0.4, 0.45][rank - 1], [0.0195, 0.021, 0.0235][rank - 1], 0.075, rank > 1, 0.55, rank)
		var cheek := [Vector3(0.18, 0.034, s * 0.085), Vector3(0.1, 0.034, s * 0.18), Vector3(0.045, roof, s * 0.135), Vector3(0.095, roof, s * 0.08)]
		var flank := [Vector3(0.1, 0.034, s * 0.18), Vector3(-0.12, 0.034, s * 0.2), Vector3(-0.11, roof, s * 0.15), Vector3(0.045, roof, s * 0.135)]
		if (flank[1] - flank[0]).cross(flank[3] - flank[0]).z * s < 0:
			cheek = [cheek[1], cheek[0], cheek[3], cheek[2]]
			flank = [flank[1], flank[0], flank[3], flank[2]]
		if rank == 1:
			applique(cheek, Vector2(0.06, 0.94), Vector2(0.08, 0.88), 0.005, accent, 0.003)
			applique(flank, Vector2(0.1, 0.9), Vector2(0.12, 0.8), 0.014, coat, 0.005)
		else:
			bricks(cheek, 3, rank, 0.024, accent, coat)
			bricks(flank, 5, rank, 0.022, coat, accent)
		_bank(Vector3(-0.0, roof - 0.004, s * 0.146), s, 2 + rank, 0.5)
		whip(Vector3(-0.17, roof, s * 0.085), 0.2 if s < 0 else 0.14)
		if rank == 3:
			_rockets(Vector3(-0.045, roof + 0.012, s * 0.215), Basis(Z, 0.2), 2, 2, 0.22)
	_hatch(Vector3(-0.045, roof + 0.004, 0.075), 0.04, 3)
	_hatch(Vector3(-0.05, roof + 0.004, -0.07), 0.035, 1)
	_scope(Vector3(0.055, roof + 0.01, 0.055), 0.03)
	_machine_gun(Vector3(0.012, roof, -0.03), 1.2 + rank * 0.1, rank > 1)
	_basket(-0.285, -0.205, 0.12, 0.025, 0.085)
	_marks(Vector3(-0.135, roof + 0.0015, 0.0), Basis.IDENTITY, 1.25)
	if rank > 1:
		_panorama(Vector3(0.05, roof, -0.09), 1.1)


# --- Scout cars -------------------------------------------------------------

func _axles(plan: Dictionary) -> void:
	for x in plan.axles:
		tube(Vector3(x, plan.radius, -plan.z), Vector3(x, plan.radius, plan.z), 0.013, SOOT, 7)
		drum(Vector3(x, plan.radius, 0), 0.03, 0.04, GUNMETAL, 9)
		for s: float in [-1.0, 1.0]:
			# Coil-over struts sit inside the wheel arches.
			tube(Vector3(x, 0.09, s * 0.105), Vector3(x, 0.18, s * 0.09), 0.012, BARE, 7)
			bar(Vector3(x, plan.radius, s * 0.11), Vector3(x + 0.07, 0.115, s * 0.07), 0.012, GUNMETAL)
	tube(Vector3(-0.2, 0.09, 0), Vector3(0.2, 0.09, 0), 0.01, GUNMETAL, 6)


func _arches(plan: Dictionary, color: Color) -> void:
	for x in plan.axles:
		for s: float in [-1.0, 1.0]:
			var z: float = s * (plan.z + 0.004)
			var last := Vector3.ZERO
			for i in 6:
				var angle := lerpf(0.22, PI - 0.22, i / 5.0)
				var p := Vector3(x + cos(angle) * 0.112, plan.radius + sin(angle) * 0.108, z)
				if i > 0:
					bar(last, p, 0.007, color, plan.width + 0.014)
				last = p
			box(Vector3(x - 0.108, plan.radius + 0.01, z), Vector3(0.005, 0.045, plan.width), TYRE)


func _recon_car() -> void:
	var plan := layout("scout", true)
	_axles(plan)
	_arches(plan, shade)
	# V-shaped belly, sloped bonnet and a faceted armored cabin.
	prism([Vector2(-0.31, 0.125), Vector2(-0.24, 0.1), Vector2(0.25, 0.1), Vector2(0.318, 0.14), Vector2(0.318, 0.17), Vector2(-0.318, 0.17)], -0.098, 0.098, shade)
	prism([Vector2(-0.318, 0.168), Vector2(0.322, 0.168), Vector2(0.318, 0.206), Vector2(0.13, 0.246), Vector2(-0.31, 0.246)], -0.132, 0.132, coat)
	var low := [Vector2(0.142, 0.144), Vector2(-0.175, 0.144)]
	var high := [Vector2(0.062, 0.112), Vector2(-0.165, 0.112)]
	loft(_plan([Vector2(0.142, 0.128), Vector2(-0.175, 0.128)], 0.18), _plan(low, 0.24), coat)
	loft(_plan(low, 0.24), _plan(high, 0.344), coat)
	var windshield := [Vector3(0.142, 0.24, 0.144), Vector3(0.142, 0.24, -0.144), Vector3(0.062, 0.344, -0.112), Vector3(0.062, 0.344, 0.112)]
	for u: Vector2 in [Vector2(0.07, 0.475), Vector2(0.525, 0.93)]:
		applique(windshield, u + Vector2(-0.02, 0.02), Vector2(0.14, 0.88), 0.004, shade)
		applique(windshield, u, Vector2(0.2, 0.82), 0.006, GLAZE)
	for s: float in [-1.0, 1.0]:
		var side := [Vector3(0.142, 0.24, s * 0.144), Vector3(-0.175, 0.24, s * 0.144), Vector3(-0.165, 0.344, s * 0.112), Vector3(0.062, 0.344, s * 0.112)]
		if (side[1] - side[0]).cross(side[3] - side[0]).z * s < 0:
			side = [side[1], side[0], side[3], side[2]]
		var flip: bool = s < 0
		for u: Vector2 in [Vector2(0.16, 0.42), Vector2(0.54, 0.86)]:
			var v: Vector2 = Vector2(1.0 - u.y, 1.0 - u.x) if flip else u
			if side[0].x < side[1].x and not flip:
				v = Vector2(1.0 - u.y, 1.0 - u.x)
			applique(side, v + Vector2(-0.025, 0.025), Vector2(0.17, 0.86), 0.004, shade)
			applique(side, v, Vector2(0.27, 0.76), 0.006, GLAZE)
		# Door panels, hinges, handles, mirrors and rocker step.
		for x in [0.06, -0.07]:
			box(Vector3(x, 0.212, s * 0.142), Vector3(0.118, 0.06, 0.007), accent if x > 0 else coat)
			box(Vector3(x - 0.04, 0.222, s * 0.147), Vector3(0.018, 0.005, 0.005), BARE)
			bolts(Vector3(x + 0.052, 0.192, s * 0.146), Vector3(x + 0.052, 0.236, s * 0.146), 2, Z * s, 0.005)
		box(Vector3(0, 0.122, s * 0.135), Vector3(0.17, 0.008, 0.034), GUNMETAL)
		bar(Vector3(0.12, 0.252, s * 0.14), Vector3(0.14, 0.27, s * 0.172), 0.004, SOOT)
		box(Vector3(0.142, 0.28, s * 0.174), Vector3(0.008, 0.032, 0.018), SOOT)
		lamp(Vector3(0.327, 0.19, s * 0.094), 0.0135)
		box(Vector3(0.322, 0.19, s * 0.12), Vector3(0.008, 0.016, 0.012), lens(Color("c9761f")))
		box(Vector3(-0.321, 0.2, s * 0.108), Vector3(0.006, 0.018, 0.02), lens(BEACON.darkened(0.25)))
		whip(Vector3(-0.29, 0.246, s * 0.112), 0.24 if s > 0 else 0.17)
	# Radiator slots, bonnet vents, winch bumper and lifting eyes.
	for i in 5:
		box(Vector3(0.323, 0.19, (i - 2) * 0.026), Vector3(0.004, 0.026, 0.014), VOID)
	grate(Vector3(0.22, 0.2285, 0), 0.07, 0.12, 5, Basis(Z, -0.21))
	box(Vector3(0.336, 0.142, 0), Vector3(0.026, 0.034, 0.25), GUNMETAL, 0.006)
	tube(Vector3(0.353, 0.143, -0.035), Vector3(0.353, 0.143, 0.035), 0.012, BARE, 9)
	for s: float in [-1.0, 1.0]:
		box(Vector3(0.352, 0.135, s * 0.085), Vector3(0.018, 0.014, 0.01), BARE)
	# Expedition stowage over the rear deck.
	tube(Vector3(-0.327, 0.232, -0.03), Vector3(-0.375, 0.232, -0.03), 0.062, TYRE, 16)
	tube(Vector3(-0.375, 0.232, -0.03), Vector3(-0.379, 0.232, -0.03), 0.036, shade, 12)
	_jerrycan(Vector3(-0.337, 0.215, 0.066), Color("58604a"))
	_jerrycan(Vector3(-0.337, 0.215, 0.11), Color("6b5940"))
	_roll(Vector3(-0.215, 0.268, -0.1), Vector3(-0.215, 0.268, 0.06), 0.023)
	_bin(Vector3(-0.268, 0.266, 0.02), Vector3(0.06, 0.04, 0.15), Color("59604d"), 1.0)
	hose([Vector3(0.1, 0.244, 0.135), Vector3(0.1, 0.32, 0.14), Vector3(0.088, 0.36, 0.14)], 0.009, SOOT, 7)
	applique([Vector3(0.318, 0.206, 0.128), Vector3(0.318, 0.206, -0.128), Vector3(0.13, 0.246, -0.128), Vector3(0.13, 0.246, 0.128)],
		Vector2(0.06, 0.2), Vector2(0.06, 0.94), 0.003, accent)
	_marks(Vector3(0.265, 0.2205, -0.012), Basis(Z, -0.21))
	if rank == 1:
		return
	# Mark 2 gains door armor, a brush guard and roof lamps.
	for y in [0.165, 0.2, 0.232]:
		bar(Vector3(0.362, y, -0.11), Vector3(0.362, y, 0.11), 0.007, GUNMETAL)
	for s: float in [-1.0, 1.0]:
		bar(Vector3(0.35, 0.14, s * 0.075), Vector3(0.362, 0.24, s * 0.075), 0.009, GUNMETAL)
		for i in 3:
			var x := 0.082 - i * 0.076
			box(Vector3(x, 0.209, s * 0.154), Vector3(0.071, 0.07, 0.016), accent if i == 1 else coat, 0.004)
			bolts(Vector3(x - 0.025, 0.235, s * 0.162), Vector3(x + 0.025, 0.235, s * 0.162), 2, Z * s)
		lamp(Vector3(0.066, 0.358, s * 0.085), 0.011)
		_bank(Vector3(0.165, 0.252, s * 0.12), s, 3)
	if rank == 3:
		# Reactive roof edge, stand-off cage and a searching ground radar.
		for s: float in [-1.0, 1.0]:
			for i in 4:
				box(Vector3(0.085 - i * 0.057, 0.206, s * 0.172), Vector3(0.05, 0.056, 0.018), accent if i % 3 == 0 else coat, 0, Basis(X, s * -0.14))
				bar(Vector3(-0.32, 0.18 + i * 0.026, s * 0.165), Vector3(-0.16, 0.18 + i * 0.026, s * 0.165), 0.005, GUNMETAL, 0.003)
			for x in [-0.32, -0.24, -0.16]:
				bar(Vector3(x, 0.172, s * 0.163), Vector3(x, 0.268, s * 0.163), 0.005, shade)
		var mast := Vector3(-0.268, 0.286, -0.075)
		tube(mast, mast + Y * 0.12, 0.009, GUNMETAL, 8)
		tube(mast + Y * 0.12, mast + Y * 0.215, 0.006, BARE, 8)
		_move(Motion.SPIN, 1.9, Vector2(mast.x, mast.z))
		box(mast + Y * 0.225, Vector3(0.026, 0.02, 0.034), shade)
		box(mast + Vector3(0.02, 0.247, 0), Vector3(0.012, 0.056, 0.13), coat, 0, Basis(Z, 0.16))
		box(mast + Vector3(0.027, 0.248, 0), Vector3(0.003, 0.046, 0.118), SOOT, 0, Basis(Z, 0.16))
		_still()


func _recon_mount() -> void:
	drum(Y * -0.006, 0.068, 0.022, SOOT, 16)
	lathe(Y * 0.004, [Vector2(0.062, 0), Vector2(0.058, 0.014), Vector2(0.03, 0.018)], [shade, GUNMETAL], 14)
	# Unmanned mount with separate gun, feed and sighting units.
	box(Vector3(-0.012, 0.04, 0), Vector3(0.09, 0.044, 0.05), coat, 0.008)
	box(Vector3(0.0, 0.042, 0.043), Vector3(0.062, 0.045, 0.032), accent, 0.005)
	box(Vector3(0.0335, 0.046, 0.043), Vector3(0.004, 0.026, 0.021), lens(CYAN.darkened(0.45)))
	box(Vector3(-0.014, 0.038, -0.042), Vector3(0.066, 0.036, 0.03), Color("5b614c"), 0.004)
	hose([Vector3(-0.045, 0.05, -0.036), Vector3(-0.058, 0.064, -0.012), Vector3(-0.04, 0.064, 0.004)], 0.006, SOOT, 5)
	box(Vector3(0.038, 0.044, 0), Vector3(0.034, 0.03, 0.03), GUNMETAL, 0.005)
	_cannon(Vector3(0.05, 0.044, 0), X, [0.15, 0.2, 0.225][rank - 1], [0.0065, 0.008, 0.0095][rank - 1], 0.02, false, 0.55, 1)
	_marks(Vector3(-0.03, 0.0635, 0.0), Basis.IDENTITY, 0.7)
	if rank == 2:
		_panorama(Vector3(-0.038, 0.06, 0.026), 1.05)
	elif rank == 3:
		_panorama(Vector3(-0.034, 0.064, 0), 1.1)
	if rank > 1:
		for s: float in ([-1.0] if rank == 2 else [-1.0, 1.0]):
			# Anti-tank missiles in sealed launch tubes.
			for j in rank - 1:
				var p := Vector3(-0.07, 0.036 + j * 0.034, s * 0.083)
				box(p + X * 0.07, Vector3(0.05, 0.036, 0.034), shade)
				tube(p, p + X * 0.15, 0.0155, coat, 10)
				for t in [0.012, 0.132]:
					tube(p + X * t, p + X * (t + 0.01), 0.0175, accent, 10)
				disc(p + X * 0.15, X, 0.012, VOID, 10)
			bar(Vector3(0, 0.036, s * 0.045), Vector3(0, 0.036, s * 0.075), 0.014, GUNMETAL)


func _armored_car() -> void:
	var plan := layout("scout", false)
	_axles(plan)
	_arches(plan, shade)
	# Boat-shaped amphibious hull with a sharp prow and narrow firing ports.
	var keel := [Vector2(0.27, 0.06), Vector2(0.18, 0.1), Vector2(-0.27, 0.1), Vector2(-0.29, 0.08)]
	var belt := [Vector2(0.345, 0.062), Vector2(0.2, 0.142), Vector2(-0.285, 0.142), Vector2(-0.325, 0.11)]
	var roof := [Vector2(0.1, 0.06), Vector2(0.06, 0.094), Vector2(-0.2, 0.1), Vector2(-0.225, 0.08)]
	tower(keel, 0.1, belt, 0.205, shade)
	tower(belt, 0.205, roof, 0.336, coat)
	var prow := [Vector3(0.345, 0.205, 0.062), Vector3(0.345, 0.205, -0.062), Vector3(0.1, 0.336, -0.06), Vector3(0.1, 0.336, 0.06)]
	for u: Vector2 in [Vector2(0.08, 0.46), Vector2(0.54, 0.92)]:
		applique(prow, u, Vector2(0.68, 0.94), 0.01, shade, 0.003)
		applique(prow, u + Vector2(0.06, -0.06), Vector2(0.75, 0.88), 0.013, GLAZE)
	applique(prow, Vector2(0.06, 0.94), Vector2(0.1, 0.24), 0.004, accent)
	applique(prow, Vector2(0.1, 0.9), Vector2(0.32, 0.6), 0.008, coat, 0.003)
	for s: float in [-1.0, 1.0]:
		var side := [Vector3(0.2, 0.205, s * 0.142), Vector3(-0.285, 0.205, s * 0.142), Vector3(-0.2, 0.336, s * 0.1), Vector3(0.06, 0.336, s * 0.094)]
		if (side[1] - side[0]).cross(side[3] - side[0]).z * s < 0:
			side = [side[1], side[0], side[3], side[2]]
		for i in 3:
			applique(side, Vector2(0.26 + i * 0.17, 0.37 + i * 0.17), Vector2(0.6, 0.82), 0.008, shade, 0.002)
			applique(side, Vector2(0.285 + i * 0.17, 0.345 + i * 0.17), Vector2(0.66, 0.76), 0.011, GLAZE)
		if rank == 1:
			applique(side, Vector2(0.3, 0.7), Vector2(0.12, 0.46), 0.004, accent)
		elif rank == 2:
			for i in 4:
				applique(side, Vector2(0.14 + i * 0.18, 0.31 + i * 0.18), Vector2(0.04, 0.52), 0.016, accent if i in [1, 2] else coat, 0.005)
		else:
			bricks([side[0].lerp(side[1], 0.1), side[0].lerp(side[1], 0.9), side[1].lerp(side[2], 0.56).lerp(side[0].lerp(side[3], 0.56), 0.1),
				side[0].lerp(side[3], 0.56).lerp(side[1].lerp(side[2], 0.56), 0.1)], 6, 2, 0.022, coat, accent)
		lamp(Vector3(0.292, 0.244, s * 0.085), 0.013)
		hose([Vector3(0.27, 0.232, s * 0.105), Vector3(0.31, 0.262, s * 0.1), Vector3(0.31, 0.262, s * 0.07), Vector3(0.285, 0.24, s * 0.06)], 0.003, GUNMETAL, 4)
		tube(Vector3(-0.14, 0.253, s * 0.143), Vector3(-0.285, 0.253, s * 0.143), 0.013, SOOT, 8)
		disc(Vector3(-0.285, 0.253, s * 0.143), -X, 0.009, VOID, 8)
		box(Vector3(-0.322, 0.215, s * 0.085), Vector3(0.008, 0.016, 0.02), lens(BEACON.darkened(0.25)))
		bolts(Vector3(-0.24, 0.206, s * 0.142), Vector3(0.18, 0.206, s * 0.142), 8, Z * s, 0.0045)
		bar(Vector3(0.31, 0.16, s * 0.05), Vector3(0.345, 0.15, s * 0.05), 0.014, BARE)
	grate(Vector3(-0.16, 0.34, 0), 0.075, 0.13, 6)
	tube(Vector3(-0.323, 0.165, 0), Vector3(-0.34, 0.165, 0), 0.036, GUNMETAL, 12)
	disc(Vector3(-0.34, 0.165, 0), -X, 0.028, VOID, 12)
	_roll(Vector3(-0.26, 0.302, -0.08), Vector3(-0.26, 0.302, 0.08), 0.02)
	whip(Vector3(-0.2, 0.336, 0.08), 0.24)
	if rank > 1:
		# Trim vane folded into an extra spaced plate at the nose.
		box(Vector3(0.352, 0.19, 0), Vector3(0.01, 0.075, 0.21), coat, 0, Basis(Z, 0.35))
		for i in 3:
			box(Vector3(0.36, 0.193, (i - 1) * 0.066), Vector3(0.008, 0.052, 0.054), accent if i == 1 else shade, 0, Basis(Z, 0.35))
		for s: float in [-1.0, 1.0]:
			_bank(Vector3(0.075, 0.325, s * 0.095), s, 2 + rank)
	if rank == 3:
		_cage(-0.38, 0.135, 0.16, 0.29)


func _car_turret() -> void:
	drum(Y * -0.008, 0.088, 0.02, SOOT, 18)
	lathe(Y * -0.002, [Vector2(0.085, 0), Vector2(0.09, 0.012), Vector2(0.068, 0.062), Vector2(0.05, 0.07)], [shade, coat, coat], 12)
	box(Vector3(0.066, 0.034, 0), Vector3(0.044, 0.04, 0.05), shade, 0.008)
	_cannon(Vector3(0.08, 0.034, 0), X, [0.16, 0.215, 0.25][rank - 1], [0.0075, 0.009, 0.0105][rank - 1], 0.024, false, 0.45, rank)
	tube(Vector3(0.085, 0.038, 0.02), Vector3(0.135, 0.038, 0.02), 0.004, SOOT, 5)
	_hatch(Vector3(-0.018, 0.07, 0.0), 0.034, 1)
	_scope(Vector3(0.04, 0.07, -0.034), 0.02)
	tube(Vector3(0.05, 0.075, 0.042), Vector3(0.072, 0.075, 0.042), 0.013, SOOT, 9)
	disc(Vector3(0.072, 0.075, 0.042), X, 0.011, lens(Color("7c2a20")), 9)
	for s: float in [-1.0, 1.0]:
		if rank == 1:
			var a := Basis(Y, -s * PI * 0.5)
			box(a * Vector3(0.079, 0.034, 0), Vector3(0.007, 0.034, 0.055), accent, 0, a * Basis(Z, 0.42))
		else:
			for i in 3:
				var a := Basis(Y, -s * (0.72 + i * 0.6))
				box(a * Vector3(0.09, 0.032, 0), Vector3(0.018, 0.038, 0.042), accent if i == 1 else coat, 0, a * Basis(Z, 0.42))
		if rank == 3:
			# Rails for a pair of wire-guided missiles.
			var p := Vector3(-0.07, 0.092, s * 0.078)
			bar(Vector3(-0.01, 0.055, s * 0.055), Vector3(-0.01, 0.08, s * 0.078), 0.012, GUNMETAL)
			tube(p, p + X * 0.16, 0.0165, coat, 10)
			tube(p + X * 0.11, p + X * 0.122, 0.0185, accent, 10)
			disc(p + X * 0.16, X, 0.0125, VOID, 10)
	_marks(Vector3(-0.0605, 0.05, 0.0), Basis(Z, 1.0), 0.7)
	if rank > 1:
		_panorama(Vector3(0.006, 0.066, -0.048), 0.85)
