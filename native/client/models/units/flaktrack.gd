extends RefCounted
## Flak Track: a light tracked hull with a small open mount, whose two barrels point
## at the sky. An ordinary vehicle of three parts, so ranks.gd drives it like a Tank.
const Emblem = preload("res://client/models/emblem.gd")
## The sign it carries, so that a test can hold it against what it shoots at.
const SIGN := &"aircraft"
const Forge = preload("res://client/models/forge.gd")
const Gear = preload("res://client/models/running_gear.gd")
const Vehicles = preload("res://client/models/vehicles.gd")
const CONTACT := 0.34
## Refits give it a second and a third mark.
const LEVELS := 3
const MOUNT := Vector3(-0.115, 0.194, 0)

static var _meshes := {}


static func create(team: Color, style := "vale", level := 1) -> Node3D:
	var key := [team, style, level]
	if not _meshes.has(key):
		var hull := Kit.new(team, level)
		hull._hull_of_track()
		var mount := Kit.new(team, level)
		mount._mount()
		var tracks := Kit.new(team, level)
		tracks.gear("flaktrack", style != "cinder")
		_meshes[key] = {"Body": hull.finish(), "Turret": mount.finish(), "Gear": tracks.finish()}
	var model := Node3D.new()
	model.name = "FlakTrack"
	for part: String in _meshes[key]:
		var node := MeshInstance3D.new()
		node.name = part
		node.mesh = _meshes[key][part]
		model.add_child(node)
	model.get_node(^"Turret").position = MOUNT
	return model


static func animate(model: Node3D, state: Dictionary, time: float, _dt: float) -> void:
	model.get_node(^"Turret").rotation.y = state.get("aim", 0.0)
	Gear.drive(model, state.get("walked", 0.0), state.get("speed", 0.0), 1.0 - smoothstep(0.0, 0.20, state.get("shot_age", 100.0)), time)


static func portrait(model: Node3D) -> void:
	model.rotation.y = PI


class Kit extends Vehicles:
	const LINE := 0.168
	const BED := 0.186
	const HALF := 0.186
	const NOSE := 0.318
	const TAIL := -0.322
	const CAB := 0.085
	## The barrels rise this steeply and turn about this point of the mount.
	const RISE := 0.98
	const PIVOT := Vector3(-0.030, 0.118, 0)
	const STEELY := Color(0.74, 0.74, 0.70, 0.85)
	const SHELLS := Color(0.66, 0.50, 0.20, 0.85)


	func _hull_of_track() -> void:
		var inner := 0.148 - 0.034 - 0.006
		prism([Vector2(TAIL + 0.04, 0.085), Vector2(TAIL + 0.07, 0.064), Vector2(NOSE - 0.10, 0.064), Vector2(NOSE - 0.006, 0.128),
			Vector2(NOSE - 0.006, LINE), Vector2(TAIL, LINE)], -inner, inner, shade)
		# A flat deck over the tracks, level from end to end.
		box(Vector3((NOSE + TAIL) * 0.5 - 0.004, LINE + 0.006, 0), Vector3(NOSE - TAIL - 0.004, 0.018, HALF * 2.0), coat)
		for s: float in [-1.0, 1.0]:
			box(Vector3(0.0, LINE - 0.008, s * (HALF - 0.003)), Vector3(NOSE - TAIL - 0.02, 0.018, 0.008), TYRE)
			box(Vector3(NOSE + 0.008, LINE - 0.006, s * 0.148), Vector3(0.040, 0.007, 0.074), shade, 0, Basis(Z, -0.55))
			box(Vector3(TAIL - 0.008, LINE - 0.020, s * 0.148), Vector3(0.007, 0.046, 0.072), TYRE)
		_cab()
		_bed()


	## The crew sits in a narrow armoured cab right at the front. No Tank has that, and
	## no Scout has tracks.
	func _cab() -> void:
		var half := 0.128
		prism([Vector2(CAB, BED - 0.006), Vector2(NOSE - 0.014, BED - 0.006), Vector2(NOSE - 0.006, BED + 0.016), Vector2(NOSE - 0.044, BED + 0.052),
			Vector2(NOSE - 0.082, BED + 0.100), Vector2(CAB + 0.006, BED + 0.100), Vector2(CAB, BED + 0.092)], -half, half, coat)
		box(Vector3((CAB + NOSE - 0.082) * 0.5, BED + 0.103, 0), Vector3(NOSE - 0.082 - CAB - 0.014, 0.008, half * 2.0 - 0.016), accent)
		# Two panes look out over the sloping front.
		var slope := Basis(Z, atan2(0.048, -0.038))
		for s: float in [-1.0, 1.0]:
			box(Vector3(NOSE - 0.061, BED + 0.078, s * 0.056), Vector3(0.040, 0.008, 0.088), GLAZE, 0, slope)
			box(Vector3(0.165, BED + 0.070, s * half), Vector3(0.060, 0.032, 0.006), GLAZE)
			box(Vector3(0.150, BED + 0.028, s * (half + 0.001)), Vector3(0.112, 0.030, 0.005), accent)
			lamp(Vector3(NOSE + 0.004, BED + 0.012, s * 0.094), 0.013)
			box(Vector3(NOSE - 0.030, BED + 0.006, s * 0.160), Vector3(0.052, 0.022, 0.036), shade, 0.004)
		box(Vector3(NOSE - 0.002, BED - 0.006, 0), Vector3(0.016, 0.014, 0.250), SOOT, 0.003)
		# The sign of all air defense covers the roof, its jet flying the way one drives.
		Emblem.aircraft(self, Transform3D(Basis(Y, -PI * 0.5), Vector3((CAB + NOSE - 0.082) * 0.5, BED + 0.107, -0.046)), 0.071)
		_marks(Vector3(0.126, BED + 0.1085, 0.078), Basis.IDENTITY, 0.95)
		whip(Vector3(0.094, BED + 0.100, 0.108), 0.16)
		if rank == 3:
			# The third mark finds its targets by itself.
			drum(Vector3(0.198, BED + 0.112, 0.074), 0.014, 0.018, SOOT, 8)
			_move(Motion.SPIN, 1.6, Vector2(0.198, 0.074))
			box(Vector3(0.198, BED + 0.136, 0.074), Vector3(0.012, 0.030, 0.076), coat, 0.004)
			box(Vector3(0.205, BED + 0.136, 0.074), Vector3(0.003, 0.022, 0.066), SOOT)
			_still()


	## Behind it lies an open bed with low walls, let down where nothing is stowed.
	func _bed() -> void:
		var middle := (CAB + TAIL) * 0.5
		box(Vector3(middle, BED + 0.001, 0), Vector3(CAB - TAIL - 0.024, 0.006, HALF * 2.0 - 0.030), SOOT)
		for i in 7:
			box(Vector3(TAIL + 0.040 + i * 0.054, BED + 0.005, 0), Vector3(0.007, 0.004, HALF * 2.0 - 0.050), GUNMETAL)
		for s: float in [-1.0, 1.0]:
			var tall := 0.040 if rank == 1 else 0.056
			for i in 3:
				box(Vector3(TAIL + 0.074 + i * 0.129, BED + tall * 0.5, s * (HALF - 0.004)), Vector3(0.121, tall, 0.010), accent if i != 1 else coat, 0, Basis(X, s * 0.16))
			if rank > 1:
				for i in 3:
					bolts(Vector3(TAIL + 0.030 + i * 0.129, BED + 0.030, s * (HALF + 0.004)), Vector3(TAIL + 0.118 + i * 0.129, BED + 0.030, s * (HALF + 0.004)), 4, Z * s, 0.004)
			# Boxes of ammunition stand in the corners, one of them open.
			box(Vector3(TAIL + 0.046, BED + 0.022, s * 0.128), Vector3(0.056, 0.040, 0.062), Color("59604d"), 0.004)
			for i in 4:
				tube(Vector3(TAIL + 0.028 + i * 0.012, BED + 0.036, s * 0.128 - 0.018), Vector3(TAIL + 0.028 + i * 0.012, BED + 0.050, s * 0.128 - 0.018), 0.0042, SHELLS, 6, 0.0015)
			box(Vector3(TAIL - 0.004, LINE - 0.004, s * 0.150), Vector3(0.006, 0.014, 0.026), lens(BEACON.darkened(0.2)))
		box(Vector3(TAIL + 0.004, BED + 0.018, 0), Vector3(0.010, 0.036, HALF * 2.0 - 0.050), coat, 0, Basis(Z, 0.16))
		drum(Vector3(MOUNT.x, BED + 0.006, 0), 0.122, 0.010, GUNMETAL, 20)
		_jerrycan(Vector3(TAIL - 0.016, LINE - 0.030, 0.045), Color("58604a"))
		_jerrycan(Vector3(TAIL - 0.016, LINE - 0.030, -0.005), Color("6b5940"))
		_roll(Vector3(CAB - 0.022, BED + 0.018, -0.120), Vector3(CAB - 0.022, BED + 0.018, 0.120), 0.016)


	## Two long thin barrels on an open cradle, a seat behind them and nothing overhead.
	func _mount() -> void:
		drum(Y * 0.008, 0.108, 0.014, shade, 18, 0.104)
		box(Vector3(0.0, 0.016, 0), Vector3(0.150, 0.006, 0.100), coat)
		for s: float in [-1.0, 1.0]:
			# Arms that carry the cradle.
			prism([Vector2(-0.064, 0.014), Vector2(0.030, 0.014), Vector2(-0.008, 0.136), Vector2(-0.050, 0.136)], s * 0.066 - 0.006, s * 0.066 + 0.006, accent)
			tube(Vector3(PIVOT.x, PIVOT.y, s * 0.058), Vector3(PIVOT.x, PIVOT.y, s * 0.082), 0.016, GUNMETAL, 10)
			# Drums of shells feed in from both sides.
			tube(Vector3(-0.052, 0.090, s * 0.082), Vector3(-0.052, 0.090, s * 0.122), 0.035, SHELLS, 12)
			tube(Vector3(-0.052, 0.090, s * 0.122), Vector3(-0.052, 0.090, s * 0.127), 0.026, SOOT, 12)
		# The gunner's seat, footrests and handwheel.
		box(Vector3(-0.108, 0.046, 0), Vector3(0.036, 0.008, 0.044), CANVAS)
		box(Vector3(-0.128, 0.070, 0), Vector3(0.008, 0.044, 0.044), CANVAS, 0, Basis(Z, 0.18))
		bar(Vector3(-0.108, 0.016, 0), Vector3(-0.108, 0.044, 0), 0.010, GUNMETAL)
		var way := Vector3(cos(RISE), sin(RISE), 0)
		var over := Vector3(-sin(RISE), cos(RISE), 0)
		var axis := Basis(way, over, Z)
		box(PIVOT + way * 0.004, Vector3(0.120, 0.042, 0.104), shade, 0.006, axis)
		box(PIVOT + way * 0.004 + over * 0.023, Vector3(0.090, 0.006, 0.070), accent, 0, axis)
		var long: float = [0.350, 0.370, 0.395][rank - 1]
		for s: float in [-1.0, 1.0]:
			# Bright steel and a flared black mouth. Guns on this field are dark and level,
			# so a pale pair against the sky is what one knows this vehicle by.
			var at := PIVOT + way * 0.050 + Z * s * 0.046
			var up := Basis(way.cross(Z), way, Z)
			_move(Motion.RECOIL, 0.034, Vector2(way.x, way.y))
			lathe(at, [Vector2(0.019, 0.0), Vector2(0.018, 0.085), Vector2(0.0125, 0.092), Vector2(0.0115, long - 0.045)], [coat, GUNMETAL, STEELY], 10, up)
			tube(at + way * 0.150, at + way * 0.170, 0.0150, accent, 10)
			lathe(at + way * (long - 0.045), [Vector2(0.012, 0.0), Vector2(0.024, 0.040), Vector2(0.019, 0.045)], [SOOT, VOID], 10, up)
			_still()
			# A shield to either side of the barrels, leaning with them.
			box(PIVOT + way * 0.074 + Z * s * 0.100 + over * 0.006, Vector3(0.007, 0.096 if rank == 1 else 0.124, 0.066), coat, 0, axis)
			box(PIVOT + way * 0.079 + Z * s * 0.100 + over * 0.006, Vector3(0.004, 0.024, 0.066), accent, 0, axis)
		# The ring sight: a hoop on a stalk, seen against the sky.
		var eye := PIVOT + way * 0.020 + over * 0.058
		bar(PIVOT + over * 0.020, eye - over * 0.020, 0.005, GUNMETAL)
		for i in 10:
			var a := i * TAU / 10
			var b := (i + 1) * TAU / 10
			bar(eye + (over * sin(a) + Z * cos(a)) * 0.021, eye + (over * sin(b) + Z * cos(b)) * 0.021, 0.004, SOOT)
		bar(eye - Z * 0.020, eye + Z * 0.020, 0.0022, SOOT)
		bar(eye - over * 0.020, eye + over * 0.020, 0.0022, SOOT)
