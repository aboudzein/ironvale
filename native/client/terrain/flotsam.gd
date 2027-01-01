extends "res://client/models/forge.gd"
## What a coast collects: a freighter broken on a reef, a lighthouse whose lamp nobody
## has lit for years, and buoys over the offshore deposits. Scenery only. It stands
## where the map lets nobody drive, sail or build. Water lies at -0.085.
const RUST := Color("7d4a30", 0.96)
const OXIDE := Color("5b3626", 0.96)
const FADED := Color("8f8d84", 0.96)
const DEAD := Color("23292b", 0.98)
const LIME := Color("c9c5b8", 0.96)
const WASHED := Color("a5483a", 0.96)
const YELLOW := Color("cf9a2b")


## Plates a hull between cross sections, each [x, half width at the deck, half width at
## the keel, deck height, keel height], and closes both ends.
func _hull(sections: Array, side: Color, below: Color, axis: Transform3D) -> void:
	var loops := []
	for s: Array in sections:
		var line := lerpf(s[4], s[3], 0.52)
		var girth := lerpf(s[2], s[1], 0.80)
		loops.append([Vector3(s[0], s[3], s[1]), Vector3(s[0], line, girth), Vector3(s[0], s[4], s[2]),
			Vector3(s[0], s[4], -s[2]), Vector3(s[0], line, -girth), Vector3(s[0], s[3], -s[1])].map(func(p: Vector3) -> Vector3: return axis * p))
	for i in loops.size() - 1:
		for k in 5:
			_face([loops[i][k], loops[i + 1][k], loops[i + 1][k + 1], loops[i][k + 1]], side if k in [0, 4] else below)
	_face(loops[0], DEAD)
	var last: Array = loops[-1].duplicate()
	last.reverse()
	_face(last, DEAD)


## A coaster that broke its back. The bow hangs on the rocks and the stern lies over.
func wreck() -> void:
	var bow := Transform3D(Basis(Y, 0.16) * Basis(X, -0.16) * Basis(Z, 0.15), Vector3(0.52, 0.06, 0.03))
	_hull([[-0.42, 0.185, 0.15, 0.17, -0.20], [-0.05, 0.19, 0.15, 0.17, -0.20], [0.24, 0.15, 0.08, 0.19, -0.19], [0.46, 0.025, 0.012, 0.25, -0.12]], RUST, OXIDE, bow)
	box(bow * Vector3(-0.06, 0.168, 0), Vector3(0.70, 0.014, 0.366), OCHRE.darkened(0.25), 0.0, bow.basis)
	for x in [-0.27, 0.0]:
		box(bow * Vector3(x, 0.185, 0), Vector3(0.20, 0.030, 0.20), DEAD, 0.01, bow.basis)
		box(bow * Vector3(x + 0.02, 0.208, 0.03), Vector3(0.18, 0.012, 0.15), FADED.darkened(0.2), 0.0, bow.basis * Basis(X, 0.2))
	box(bow * Vector3(0.26, 0.215, 0), Vector3(0.16, 0.05, 0.18), RUST.darkened(0.15), 0.02, bow.basis)
	bar(bow * Vector3(0.13, 0.18, 0), bow * Vector3(0.10, 0.58, 0.05), 0.016, OXIDE)
	bar(bow * Vector3(0.10, 0.56, 0.05), bow * Vector3(-0.20, 0.34, -0.10), 0.010, OXIDE)
	bar(bow * Vector3(0.10, 0.56, 0.05), bow * Vector3(0.44, 0.25, 0.0), 0.004, DARK)
	var stern := Transform3D(Basis(Y, -0.20) * Basis(X, 0.34) * Basis(Z, 0.10), Vector3(-0.48, -0.10, -0.10))
	_hull([[-0.44, 0.13, 0.05, 0.19, -0.04], [-0.33, 0.175, 0.12, 0.18, -0.18], [0.0, 0.19, 0.15, 0.17, -0.20], [0.30, 0.185, 0.15, 0.17, -0.20]], RUST.darkened(0.08), OXIDE, stern)
	box(stern * Vector3(-0.05, 0.168, 0), Vector3(0.70, 0.014, 0.366), OCHRE.darkened(0.3), 0.0, stern.basis)
	box(stern * Vector3(-0.22, 0.255, 0), Vector3(0.22, 0.17, 0.27), FADED, 0.012, stern.basis)
	box(stern * Vector3(-0.20, 0.385, 0), Vector3(0.15, 0.09, 0.30), FADED.lightened(0.06), 0.01, stern.basis)
	box(stern * Vector3(-0.122, 0.392, 0), Vector3(0.006, 0.040, 0.26), BLACK, 0.0, stern.basis)
	for z in [-0.08, 0.0, 0.08]:
		box(stern * Vector3(-0.108, 0.27, z), Vector3(0.006, 0.035, 0.04), BLACK, 0.0, stern.basis)
	lathe(stern * Vector3(-0.30, 0.34, 0), [Vector2(0.050, 0.0), Vector2(0.045, 0.17)], [WASHED.darkened(0.25)], 10, stern.basis)
	lathe(stern * Vector3(-0.30, 0.34, 0) + stern.basis.y * 0.17, [Vector2(0.046, 0.0), Vector2(0.044, 0.03)], [DEAD], 10, stern.basis)
	box(stern * Vector3(0.14, 0.185, 0), Vector3(0.18, 0.03, 0.20), DEAD, 0.01, stern.basis)
	# Ribs where she broke, and a plate that came off.
	for i in 4:
		var z := (i - 1.5) * 0.09
		bar(stern * Vector3(0.29, -0.10, z), stern * Vector3(0.40 - absf(z) * 0.5, 0.10 + 0.05 * (i % 2), z * 1.15), 0.012, OXIDE)
		bar(bow * Vector3(-0.41, -0.10, z), bow * Vector3(-0.50 + absf(z) * 0.4, 0.08 + 0.05 * ((i + 1) % 2), z * 1.1), 0.012, OXIDE)
	box(Vector3(0.04, -0.07, 0.30), Vector3(0.24, 0.012, 0.14), RUST, 0.0, Basis(Y, 0.7) * Basis(X, 0.25))


## Lime-washed stone with two red bands, a cold lantern and the keeper's empty house.
func lighthouse() -> void:
	lathe(Vector3(0, -0.25, 0), [Vector2(0.30, 0.0), Vector2(0.28, 0.27), Vector2(0.24, 0.31)], [STONE.darkened(0.2)], 10)
	var rings := [Vector2(0.172, 0.05), Vector2(0.158, 0.35), Vector2(0.148, 0.60), Vector2(0.136, 0.88), Vector2(0.128, 1.08), Vector2(0.118, 1.34)]
	lathe(Vector3.ZERO, rings, [LIME, WASHED, LIME, WASHED, LIME], 16)
	# Plaster has come off in places and shows the brick.
	for patch: Array in [[0.5, 0.22, 0.10], [2.6, 0.47, 0.07], [4.4, 1.17, 0.06], [1.5, 1.22, 0.05]]:
		var out := Vector3(cos(patch[0]), 0, sin(patch[0]))
		box(out * (0.170 - patch[1] * 0.034) + Y * patch[1], Vector3(patch[2], patch[2] * 0.9, 0.012), OCHRE.darkened(0.1), 0.0, Basis(Y.cross(out), Y, out))
	for i in 3:
		var turn := 0.9 + i * 1.3
		var out := Vector3(cos(turn), 0, sin(turn))
		box(out * (0.160 - i * 0.012) + Y * (0.42 + i * 0.34), Vector3(0.035, 0.065, 0.012), BLACK, 0.0, Basis(Y.cross(out), Y, out))
	kit_door(Vector3(0, 0.05, 0.168))
	lathe(Y * 1.34, [Vector2(0.12, 0.0), Vector2(0.178, 0.035), Vector2(0.178, 0.055)], [DARK], 16)
	for i in 12:
		var out := Vector3(cos(i * TAU / 12), 0, sin(i * TAU / 12)) * 0.17
		bar(Y * 1.39 + out, Y * 1.47 + out, 0.007, DEAD)
	for i in 12:
		if i != 4:
			var a := Vector3(cos(i * TAU / 12), 0, sin(i * TAU / 12)) * 0.17
			var b := Vector3(cos((i + 1) * TAU / 12), 0, sin((i + 1) * TAU / 12)) * 0.17
			bar(Y * 1.47 + a, Y * 1.47 + b, 0.008, DEAD)
	lathe(Y * 1.39, [Vector2(0.088, 0.0), Vector2(0.088, 0.14)], [GLASS], 8)
	for i in 8:
		var out := Vector3(cos((i + 0.5) * TAU / 8), 0, sin((i + 0.5) * TAU / 8)) * 0.090
		bar(Y * 1.39 + out, Y * 1.53 + out, 0.009, DEAD)
	lathe(Y * 1.53, [Vector2(0.115, 0.0), Vector2(0.060, 0.062), Vector2(0.016, 0.082), Vector2(0.010, 0.15)], [WASHED.darkened(0.15)], 12)
	# The house, with a hole in its roof.
	var home := Basis(Y, -0.5)
	var at := Vector3(-0.36, 0.0, 0.10)
	box(at + Y * 0.06, Vector3(0.30, 0.24, 0.24), LIME.darkened(0.08), 0.0, home)
	for s in [-1, 1]:
		box(at + home * Vector3(0, 0.215, s * 0.066), Vector3(0.34, 0.016, 0.165), OCHRE.darkened(0.18), 0.0, home * Basis(X, s * 0.62))
	box(at + home * Vector3(0.05, 0.235, 0.062), Vector3(0.09, 0.018, 0.07), BLACK, 0.0, home * Basis(X, 0.62))
	box(at + home * Vector3(-0.10, 0.28, 0), Vector3(0.05, 0.12, 0.05), OCHRE.darkened(0.3), 0.0, home)
	box(at + home * Vector3(0.05, 0.06, 0.122), Vector3(0.055, 0.12, 0.008), DEAD, 0.0, home)
	box(at + home * Vector3(-0.06, 0.09, 0.122), Vector3(0.055, 0.05, 0.008), BLACK, 0.0, home)


## Marks an offshore deposit. The cage on top can be told from a reef at any distance.
func buoy() -> void:
	lathe(Y * -0.09, [Vector2(0.05, 0.0), Vector2(0.115, 0.05), Vector2(0.118, 0.10), Vector2(0.095, 0.125)], [BLACK, YELLOW, YELLOW], 12)
	for i in 4:
		var out := Vector3(cos(i * TAU / 4 + 0.4), 0, sin(i * TAU / 4 + 0.4))
		bar(out * 0.085 + Y * 0.03, out * 0.030 + Y * 0.25, 0.011, YELLOW)
		bar(out * 0.062 + Y * 0.13, Vector3(-out.z, 0, out.x) * 0.062 + Y * 0.13, 0.008, DARK)
	box(Y * 0.255, Vector3(0.075, 0.014, 0.075), DARK)
	for s in [-1, 1]:
		box(Y * 0.315, Vector3(0.105, 0.105, 0.010), BLACK if s < 0 else YELLOW, 0.0, Basis(Y, s * PI * 0.25) * Basis(Z, PI * 0.25))
