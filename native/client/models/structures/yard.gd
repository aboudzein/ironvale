extends "res://client/models/machinery.gd"
## Engineering Yard. An open lot where portal cranes shuttle wall panels between
## the casting beds and a flatbed. A second, taller bay straddles the truck lane
## at level two. Level three roofs the back of the lot for welding.
##
## Positive Z faces the gate.

const HEIGHT := [0.92, 1.16, 1.24]
## The Union's flag stands in the back corner, clear of both cranes and the hall.
const MAST := [Vector3(0.755, 0.10, -0.66), 1.02, Vector2(0.42, 0.25)]
## Gone from a building site and a ruin.
const LOOSE := ["Panel*", "Hook*", "Cable*", "Trolley*"]
const GROUND := 0.124
## Kept just warm enough that the Union repaint does not read it as insignia.
const CASTING := Color("b8b09c", 0.93)
const OXIDE := Color("8d5437", 0.98)
const DUCTILE := Color("66757b", 0.98)
const GRAVEL := Color("7b6f59", 0.93)
const TIMBER := Color("93744c", 0.93)

const WEST := -0.70
const EAST := 0.10
const LANE := 0.47
## Rail height under the trolley wheels of each crane.
const LOW := 0.774
const TALL := 1.06
const SLING := 0.105
const SLAB := 0.032
## Seconds from one pick to the next.
const LIFT := 7.5
const DECKS := Vector3(LANE, 0.264, 0.19)
const HALL := Vector3(-0.31, 0, -0.455)
const SEAMS := [Vector3(-0.50, 0.30, -0.36), Vector3(-0.13, 0.30, -0.40)]


static func parts(level: int, team: Color) -> Array:
	var list := []
	var body = new(team, level)
	body._yard()
	add(list, "Body", body)
	for i in mini(level, 2):
		var crane = new(team, level)
		if i == 0:
			crane.portal(WEST, EAST, LOW - 0.074, WEST - 0.06, 0.64 if level == 1 else EAST + 0.05,
				0.155 if level == 1 else 0.13, 0.125 if level == 1 else 0.052)
			crane._cab(Vector3(WEST + 0.10, LOW - 0.15, 0.11))
		else:
			crane.portal(LANE - 0.27, LANE + 0.27, TALL - 0.074, LANE - 0.33, LANE + 0.33, 0.12)
			crane._cab(Vector3(LANE + 0.17, TALL - 0.15, 0.11))
		add(list, "Gantry%d" % i, crane)
		var carriage = new(team, level)
		carriage.trolley(0.104)
		add(list, "Trolley%d" % i, carriage)
		var rope = new(team, level)
		rope.cable()
		add(list, "Cable%d" % i, rope)
		var block = new(team, level)
		block.spreader(0.21, 0.065, SLING)
		add(list, "Hook%d" % i, block)
	for i in 2 if level == 1 else 3:
		var slab = new(team, level)
		slab._slab(Vector3.ZERO)
		add(list, "Panel%d" % i, slab)
	if level == 3:
		for i in 2:
			var flash = new(team, level)
			flash.arc()
			add(list, "Arc%d" % i, flash, SEAMS[i], 0.0, true)
			var spray = new(team, level)
			spray.sparks(i)
			add(list, "Sparks%d" % i, spray, SEAMS[i], 0.0, true)
	return list


## Where panels rest. The first crane works the first three places.
static func _places(level: int) -> Array:
	if level == 1:
		return [Vector3(-0.46, 0.284, 0.43), Vector3(-0.03, 0.206, -0.44), DECKS]
	if level == 2:
		return [Vector3(-0.46, 0.284, 0.43), Vector3(-0.03, 0.206, -0.44), Vector3(-0.09, 0.206, 0.43)]
	return [Vector3(-0.46, 0.284, 0.43), Vector3(-0.42, 0.206, 0.06), Vector3(-0.09, 0.206, 0.43)]


static func animate(model: Node3D, time: float, state: Dictionary) -> void:
	var level := 3 if model.has_node("Arc0") else (2 if model.has_node("Gantry1") else 1)
	var on := active(state)
	var at := _places(level)
	# Two panels share three places. Three lifts later both are home again.
	_shuttle(model, 0, LOW, time if on else 0.0, on, [[0, at[0], at[2]], [1, at[1], at[0]], [0, at[2], at[1]],
		[1, at[0], at[2]], [0, at[1], at[0]], [1, at[2], at[1]]], [at[0], at[1]])
	if level > 1:
		var store := Vector3(LANE, 0.244, -0.15)
		_shuttle(model, 1, TALL, time + 3.1 if on else 0.0, on, [[2, store, DECKS], [2, DECKS, store]], [null, null, store])
	if level == 3:
		for i in 2:
			# Each welder strikes, moves along the seam and lets it cool.
			var beat := fposmod(time * 0.31 + i * 0.47, 1.0)
			strike(model, i, SEAMS[i] + X * (beat * 0.14 - 0.07), time, on and beat < 0.78)


## Carry out the lifts in turn, forever. Panels not in hand wait where they were set.
static func _shuttle(model: Node3D, crane: int, rail: float, time: float, on: bool, lifts: Array, homes: Array) -> void:
	var turn := fposmod(time / LIFT, float(lifts.size()))
	var index := mini(int(turn), lifts.size() - 1)
	var q := turn - index
	var rest := homes.duplicate()
	for i in index:
		rest[lifts[i][0]] = lifts[i][2]
	var job: Array = lifts[index]
	var before: Vector3 = lifts[index - 1][2]
	var from: Vector3 = job[1]
	var to: Vector3 = job[2]
	var eye := SLING + SLAB * 0.5
	var high := rail - 0.16
	var way := before.lerp(from, smoothstep(0.0, 0.22, q))
	var hook := lerpf(high, from.y + eye, smoothstep(0.20, 0.32, q))
	if q > 0.34:
		way = from.lerp(to, smoothstep(0.44, 0.72, q))
		hook = lerpf(from.y + eye, high, smoothstep(0.36, 0.48, q))
		hook = lerpf(hook, to.y + eye, smoothstep(0.68, 0.84, q))
	if q > 0.87:
		hook = lerpf(to.y + eye, high, smoothstep(0.87, 1.0, q))
	if not on:
		way = homes[0] if homes[0] != null else homes[2]
		way.z = 0.10
		hook = high
	elif q > 0.34 and q < 0.87:
		rest[job[0]] = Vector3(way.x, hook - eye, way.z)
	elif q >= 0.87:
		rest[job[0]] = to
	put(model, "Gantry%d" % crane, Vector3(0, GROUND + 0.012, way.z))
	reeve(model, str(crane), Vector3(way.x, rail + GROUND + 0.012, way.z), hook)
	for i in rest.size():
		if rest[i] != null:
			put(model, "Panel%d" % i, rest[i])


static func vents(level: int) -> Array:
	if level < 3:
		return []
	return [[Vector3(-0.31, 1.20, -0.56), "smoke"]]


static func fires(level: int) -> Array[Vector3]:
	var office := Vector3(0.36, 0.34 + level * 0.196, -0.50)
	if level == 3:
		return [Vector3(-0.08, 0.30, 0.10), office, Vector3(-0.42, 1.06, -0.40)]
	return [Vector3(-0.15, 0.30, -0.06), office, Vector3(-0.42, 0.40, -0.493)]


func _yard() -> void:
	lot(1.64, 1.48, GRAVEL)
	_runways()
	_truck_lane()
	_office()
	_hoarding()
	_bed(Vector3(-0.46, 0, 0.43), 4)
	_truck(Vector3(LANE, GROUND, 0.19))
	_pipes(Vector3(-0.49, GROUND, 0.04) if rank < 3 else Vector3(-0.58, GROUND, 0.12))
	_girders(Vector3(-0.11, GROUND, -0.05) if rank < 3 else Vector3(-0.08, GROUND, 0.10))
	if rank == 1:
		_timber(Vector3(-0.09, GROUND, 0.43))
	else:
		_bed(Vector3(-0.09, 0, 0.43), 2)
		_bed(Vector3(LANE, 0, -0.15), 3)
	if rank < 3:
		_panel_rack(Vector3(-0.43, GROUND, -0.44))
		_bed(Vector3(-0.03, 0, -0.44), 2)
	else:
		_hall()


func _runways() -> void:
	var rear := -0.66 if rank < 3 else -0.16
	for x in [WEST, EAST]:
		_rail(x, rear, 0.66)
	if rank > 1:
		for x in [LANE - 0.27, LANE + 0.27]:
			_rail(x, -0.32, 0.66)


func _rail(x: float, from: float, to: float) -> void:
	var middle := (from + to) * 0.5
	box(Vector3(x, GROUND, middle), Vector3(0.07, 0.01, to - from), PRECAST)
	box(Vector3(x, GROUND + 0.008, middle), Vector3(0.016, 0.014, to - from), ALLOY)
	for z in [from, to]:
		box(Vector3(x, GROUND + 0.025, z), Vector3(0.05, 0.05, 0.022), SAFETY)


func _truck_lane() -> void:
	box(Vector3(LANE, GROUND - 0.002, 0.15), Vector3(0.34, 0.008, 1.06), TARMAC)
	for s in [-1, 1]:
		stripe(Vector3(LANE + s * 0.15, GROUND + 0.002, -0.28), Vector3(LANE + s * 0.15, GROUND + 0.002, 0.66), 0.012, SAFETY)
	hazard(Vector3(LANE, GROUND + 0.004, 0.655), 0.30, 0.03, 7)


## Level slabs on timber battens. The crane takes from and adds to the top.
func _bed(at: Vector3, count: int) -> void:
	box(at + Y * (GROUND + 0.006), Vector3(0.32, 0.014, 0.25), PLINTH)
	for i in count:
		var y := GROUND + 0.022 + 0.039 * i
		for s in [-1, 1]:
			box(at + Vector3(s * 0.08, y, 0), Vector3(0.016, 0.01, 0.20), TIMBER)
		_slab(at + Vector3(sin(i * 2.1) * 0.005, y + 0.02, cos(i * 1.7) * 0.004))


## Precast wall panel lying flat, with a window opening and lifting eyes.
func _slab(at: Vector3) -> void:
	box(at, Vector3(0.27, SLAB, 0.20), CASTING)
	box(at + Vector3(-0.045, 0.0165, 0.0), Vector3(0.09, 0.003, 0.10), SOOT)
	box(at + Vector3(0.07, 0.0165, 0.0), Vector3(0.05, 0.003, 0.10), SOOT)
	for s in [-1, 1]:
		box(at + Vector3(s * 0.097, 0.02, 0), Vector3(0.012, 0.012, 0.03), ZINC)


## Finished wall panels stand on edge in a steel rack, glazing already fitted.
func _panel_rack(at: Vector3) -> void:
	for s in [-1, 1]:
		box(at + Vector3(s * 0.15, 0.016, 0), Vector3(0.03, 0.03, 0.34), OXIDE)
		for z in [-0.155, 0.155]:
			bar(at + Vector3(s * 0.15, 0.02, z), at + Vector3(s * 0.15, 0.17, z), 0.018, OXIDE)
	for i in 5:
		var lean := Basis(X, -0.07)
		var wall := at + Vector3(0.008 * sin(i * 2.0), 0.155, 0.115 - i * 0.056)
		box(wall, Vector3(0.42, 0.25, 0.026), CASTING if i % 2 else CASTING.lightened(0.07), 0, lean)
		if i == 0:
			for j in 3:
				var pane := wall + lean * Vector3((j - 1) * 0.13, 0.02, 0.0135)
				box(pane, Vector3(0.082, 0.12, 0.004), GLASS, 0, lean)
				box(pane, Vector3(0.008, 0.12, 0.008), WHITE, 0, lean)
				box(pane - lean * Y * 0.064, Vector3(0.096, 0.01, 0.014), WHITE, 0, lean)
		for s in [-1, 1]:
			box(wall + Vector3(s * 0.13, 0.13, 0), Vector3(0.02, 0.014, 0.008), ZINC)


func _girders(at: Vector3) -> void:
	for z in [-0.14, 0.14]:
		box(at + Vector3(z, 0.01, 0), Vector3(0.022, 0.02, 0.23), TIMBER)
	for row in 3:
		for i in 4 - row:
			var beam := at + Vector3(0.006 * sin(row * 3 + i), 0.047 + row * 0.053, (i - (3 - row) * 0.5) * 0.054)
			girder(beam - X * 0.19, beam + X * 0.19, 0.052, 0.046, OXIDE)


func _pipes(at: Vector3) -> void:
	var r := 0.046 if rank < 3 else 0.036
	for s in [-1, 1]:
		box(at + Vector3(s * r * 3.2, 0.018, 0), Vector3(0.02, 0.036, 0.22), TIMBER)
	for row in 3:
		for i in 3 - row:
			var pipe := at + Vector3((i - (2 - row) * 0.5) * r * 2.02, r + row * r * 1.76, 0.008 * sin(row * 2 + i * 3))
			tube(pipe - Z * 0.16, pipe + Z * 0.13, r, DUCTILE, 10)
			tube(pipe + Z * 0.13, pipe + Z * 0.16, r * 1.0, ZINC, 10)
			for s in [-1, 1]:
				tube(pipe + Z * (s * 0.158), pipe + Z * (s * 0.1615), r * 0.78, BLACK, 10)


func _timber(at: Vector3) -> void:
	for row in 4:
		for i in 3:
			box(at + Vector3(0.0, 0.016 + row * 0.029, (i - 1) * 0.066), Vector3(0.30 - 0.02 * ((row + i) % 2), 0.025, 0.06), TIMBER.darkened(0.07 * ((row * 2 + i) % 3)))
	for s in [-1, 1]:
		box(at + Vector3(s * 0.09, 0.06, 0), Vector3(0.007, 0.126, 0.202), SOOT)


## Flatbed with a cab in the owner's colors, nose toward the gate.
func _truck(at: Vector3) -> void:
	for s in [-1, 1]:
		box(at + Vector3(s * 0.05, 0.062, 0.02), Vector3(0.022, 0.03, 0.60), SOOT)
		for z in [-0.20, -0.11, 0.26]:
			var wheel := at + Vector3(s * 0.098, 0.040, z)
			tube(wheel - X * 0.018, wheel + X * 0.018, 0.040, RUBBER, 10)
			tube(wheel + X * s * 0.014, wheel + X * s * 0.0205, 0.02, ZINC, 8)
		box(at + Vector3(s * 0.115, 0.092, -0.03), Vector3(0.01, 0.022, 0.40), accent)
		box(at + Vector3(s * 0.085, 0.073, -0.252), Vector3(0.03, 0.014, 0.01), lens(BEACON))
		box(at + Vector3(s * 0.08, 0.075, 0.338), Vector3(0.03, 0.018, 0.01), lens(WHITE_LIGHT))
		bar(at + Vector3(s * 0.07, 0.10, 0.165), at + Vector3(s * 0.07, 0.205, 0.165), 0.012, SOOT)
	box(at + Vector3(0, 0.092, -0.03), Vector3(0.22, 0.02, 0.41), TIMBER.darkened(0.25))
	for y in [0.15, 0.20]:
		box(at + Vector3(0, y, 0.165), Vector3(0.15, 0.009, 0.01), SOOT)
	var cab := at + Vector3(0, 0, 0.27)
	box(cab + Y * 0.095, Vector3(0.20, 0.085, 0.13), accent, 0.012)
	box(cab + Y * 0.165, Vector3(0.186, 0.075, 0.115), GLASS, 0.012, Basis.IDENTITY, 0.008)
	box(cab + Y * 0.206, Vector3(0.184, 0.016, 0.11), accent, 0.012)
	box(cab + Vector3(0, 0.07, 0.068), Vector3(0.10, 0.03, 0.006), SOOT)
	box(cab + Vector3(0, 0.22, -0.02), Vector3(0.05, 0.014, 0.018), lens(Color("e8902c")))
	# Battens leave room for the slings under every panel.
	for s in [-1, 1]:
		box(at + Vector3(s * 0.075, 0.112, -0.02), Vector3(0.02, 0.02, 0.2), TIMBER)


## Stacked site cabins with an outside stair.
func _office() -> void:
	var at := Vector3(0.455, GROUND, -0.515)
	var floors := rank + 1
	box(at + Y * 0.008, Vector3(0.52, 0.02, 0.33), PLINTH)
	for i in floors:
		var cabin := at + Y * (0.115 + i * 0.196)
		var glazed := i == 3
		box(cabin, Vector3(0.46, 0.172, 0.25), kit_coat(accent, FINISH_CLADDING) if not glazed else GLASS, 0.004)
		for s in [-1, 1]:
			box(cabin + Y * (s * 0.087), Vector3(0.476, 0.022, 0.266), SHEET if i == floors - 1 and s > 0 else WHITE)
			for z in [-1, 1]:
				box(cabin + Vector3(s * 0.229, 0, z * 0.124), Vector3(0.022, 0.18, 0.022), WHITE)
		if glazed:
			for j in 4:
				box(cabin + Vector3((j - 1.5) * 0.115, 0, 0.1275), Vector3(0.01, 0.16, 0.01), WHITE)
			box(cabin + Vector3(-0.06, -0.02, 0.126), Vector3(0.10, 0.10, 0.005), lens(TEAL))
			box(cabin + Vector3(0.231, 0, 0), Vector3(0.008, 0.16, 0.01), WHITE)
			box(cabin + Vector3(0.2305, -0.02, 0.055), Vector3(0.005, 0.10, 0.09), lens(TEAL))
			continue
		for j in 2:
			kit_window(cabin + Vector3(0.02 + j * 0.13, 0.012, 0.128), 0.09, 0.07, 2, Z, WHITE_LIGHT.darkened(0.15) if (i + j) % 2 else Color.TRANSPARENT)
		kit_window(cabin + Vector3(0.233, 0.012, 0), 0.13, 0.07, 2, X, WHITE_LIGHT.darkened(0.25) if i else Color.TRANSPARENT)
		box(cabin + Vector3(-0.155, -0.008, 0.128), Vector3(0.085, 0.145, 0.01), DECK.lightened(0.1))
	var top := at + Y * (0.212 + (floors - 1) * 0.196)
	kit_cooler(top + Vector3(0.12, 0.004, -0.02), Vector3(0.12, 0.05, 0.11))
	aerial(top + Vector3(-0.19, 0, -0.08), 0.24)
	# The stair climbs across the front to a landing at the upper door.
	var landing := at + Vector3(-0.155, 0.21, 0.165)
	box(landing, Vector3(0.12, 0.01, 0.07), DECK)
	kit_rail(landing + Vector3(-0.06, 0.005, 0.034), landing + Vector3(0.06, 0.005, 0.034), SAFETY, 0.07)
	bar(landing + Vector3(-0.055, 0, 0.03), landing + Vector3(-0.055, -0.205, 0.03), 0.01, ZINC)
	for i in 7:
		box(at + Vector3(0.195 - i * 0.042, 0.022 + i * 0.0285, 0.165), Vector3(0.045, 0.007, 0.06), ZINC)
	for z in [0.136, 0.196]:
		bar(at + Vector3(0.215, 0.01, z), at + Vector3(-0.095, 0.21, z), 0.012, SAFETY.darkened(0.1))
	bar(at + Vector3(0.215, 0.08, 0.196), at + Vector3(-0.095, 0.28, 0.196), 0.008, SAFETY)


## Painted site boards shut the lot in on its two far sides.
func _hoarding() -> void:
	var y := GROUND + 0.075
	for i in 8:
		var x := -0.685 + i * 0.196
		if x < 0.2:
			box(Vector3(x, y, -0.705), Vector3(0.184, 0.15, 0.014), paint if i % 2 else accent)
			box(Vector3(x, y + 0.045, -0.697), Vector3(0.184, 0.018, 0.006), MARK)
			bar(Vector3(x - 0.098, GROUND, -0.72), Vector3(x - 0.098, GROUND + 0.165, -0.72), 0.014, ZINC)
	for i in 5:
		var z := -0.60 + i * 0.196
		box(Vector3(-0.785, y, z), Vector3(0.014, 0.15, 0.184), paint if i % 2 else accent)
		box(Vector3(-0.777, y + 0.045, z), Vector3(0.006, 0.018, 0.184), MARK)
		bar(Vector3(-0.795, GROUND, z + 0.098), Vector3(-0.795, GROUND + 0.165, z + 0.098), 0.014, ZINC)


func _cab(at: Vector3) -> void:
	box(at, Vector3(0.10, 0.10, 0.08), GLASS, 0.008)
	for s in [-1, 1]:
		box(at + Y * (s * 0.052), Vector3(0.11, 0.014, 0.09), SAFETY.darkened(0.15))
		box(at + Vector3(s * 0.049, 0, 0.038), Vector3(0.01, 0.10, 0.01), SAFETY.darkened(0.15))


## Barrel-vaulted fabrication hall, open toward the yard.
func _hall() -> void:
	var half := 0.43
	var deep := 0.47
	var eaves := 0.76
	box(HALL + Y * GROUND, Vector3(half * 2 + 0.04, 0.012, deep), PLINTH.lightened(0.1))
	box(HALL + Vector3(0, 0.44, -deep * 0.5 + 0.02), Vector3(half * 2, 0.64, 0.02), SHEET)
	for s in [-1, 1]:
		box(HALL + Vector3(s * half, 0.19, 0), Vector3(0.05, 0.13, deep), PRECAST)
		box(HALL + Vector3(s * half, 0.50, 0), Vector3(0.028, 0.52, deep), SHEET)
		for i in 4:
			box(HALL + Vector3(s * (half + 0.016), 0.46, (i - 1.5) * 0.145), Vector3(0.024, 0.60, 0.026), paint)
		box(HALL + Vector3(s * half, eaves, 0), Vector3(0.07, 0.03, deep + 0.03), trim)
		# Task lighting hangs under the eaves.
		box(HALL + Vector3(s * 0.2, 0.735, 0.02), Vector3(0.03, 0.014, 0.30), lens(WHITE_LIGHT))
		box(HALL + Vector3(s * half, 0.44, deep * 0.5), Vector3(0.06, 0.64, 0.05), accent, 0.008)
	var rise := 0.30
	var r := (half * half + rise * rise) / (2.0 * rise)
	var hub := HALL + Y * (eaves + rise - r)
	var sweep := asin(half / r)
	var count := 11
	for i in count:
		var angle := lerpf(-sweep, sweep, (i + 0.5) / count)
		var axis := Basis(Z, -angle)
		var width := 2.0 * r * sin(sweep / count) + 0.006
		var clear: bool = i in [3, 7]
		box(hub + axis.y * r, Vector3(width, 0.018, deep), Color("4d6a70", 0.95) if clear else SHEET, 0, axis)
		# The owner's color edges the vault at both gables.
		for s in [-1, 1]:
			box(hub + axis.y * (r + 0.002) + Z * (s * (deep * 0.5 + 0.005)), Vector3(width, 0.05, 0.035), accent, 0, axis)
		if not clear:
			box(hub + axis.y * (r + 0.011), Vector3(width * 0.16, 0.012, deep - 0.05), ZINC, 0, axis)
	# Back gable, and tie rods across the open one.
	for i in 5:
		var angle := lerpf(-sweep, sweep, (i + 0.5) / 5.0) * 0.86
		var top := hub.y + r * cos(angle)
		box(Vector3(HALL.x + sin(angle) * r, (top + eaves) * 0.5, HALL.z - deep * 0.5 + 0.02), Vector3(0.17, maxf(top - eaves, 0.02), 0.018), SHEET)
	bar(HALL + Vector3(-half, eaves, deep * 0.5), HALL + Vector3(half, eaves, deep * 0.5), 0.016, ZINC)
	for s in [-1, 0, 1]:
		bar(HALL + Vector3(s * 0.2, eaves, deep * 0.5), HALL + Vector3(s * 0.12, eaves + (0.24 if s == 0 else 0.21), deep * 0.5), 0.01, ZINC)
	# Ridge extractor over the welding bay.
	var ridge := HALL + Vector3(0, eaves + rise + 0.03, -0.02)
	box(ridge, Vector3(0.16, 0.05, 0.30), DECK, 0.008)
	box(ridge + Y * 0.032, Vector3(0.21, 0.014, 0.33), ZINC, 0.004)
	drum(HALL + Vector3(0, eaves + rise + 0.07, -0.105), 0.034, 0.10, ZINC, 10)
	drum(HALL + Vector3(0, eaves + rise + 0.122, -0.105), 0.027, 0.006, BLACK, 10)
	# A roof truss lies on trestles under the torches.
	for x in [-0.27, 0.0, 0.27]:
		for s in [-1, 1]:
			bar(HALL + Vector3(x, GROUND, 0.07 + s * 0.05), HALL + Vector3(x, 0.24, 0.07 + s * 0.015), 0.014, SAFETY)
		box(HALL + Vector3(x, 0.245, 0.07), Vector3(0.03, 0.014, 0.16), ZINC)
	for z in [0.01, 0.13]:
		girder(HALL + Vector3(-0.34, 0.272, z), HALL + Vector3(0.34, 0.272, z), 0.036, 0.03, OXIDE)
	for i in 6:
		var x := (i - 2.5) * 0.112
		var flip := 1 if i % 2 else -1
		bar(HALL + Vector3(x - 0.056, 0.272, 0.07 - flip * 0.06), HALL + Vector3(x + 0.056, 0.272, 0.07 + flip * 0.06), 0.014, OXIDE)
	for i in 3:
		box(HALL + Vector3(0.25 - i * 0.16, 0.22, -0.18), Vector3(0.11, 0.18, 0.06), accent if i == 1 else DECK, 0.006)
