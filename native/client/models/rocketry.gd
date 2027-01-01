extends "res://client/models/machinery.gd"
## The missiles of the third tier, for whoever shows one: the Silo that builds it, the
## battlefield that flies it, and the cards.
##
##   strategic(team, style) -> ArrayMesh     the big one, nose up along +Y, its tail at 0
##   dart(team, style) -> ArrayMesh          what an Interceptor sends, flying along +Z,
##                                           its tail at 0
##   points(name) -> Array                   [flame, tip] of "strategic" or "dart"
##   pieces(team, style) -> Array            the big one broken in three after it was met
##                                           in the air, as {"mesh", "at"}
##
## Meshes are shared and wear the enamel of the buildings, so they bring nothing new to
## draw, and a building may list one among its parts. It then asks for the "vale" one in
## its own team's color, as for all its parts. The Union's paint finds the same mesh.
const Forged = preload("res://client/models/cinder_forge.gd")
const CINDER := "cinder"
## Lengths and the radius of each body, in metres.
const TALL := 1.06
const GIRTH := 0.086
const LONG := 0.42
const SLIM := 0.021
const POINTS := {
	"strategic": [Vector3.ZERO, Vector3(0, TALL, 0)],
	"dart": [Vector3.ZERO, Vector3(0, 0, LONG)],
}
const SKIN := Color("dad7ca")
const YELLOW := Color("dba230", 0.93)
const BLACKED := Color("23282d")
## Where it breaks: between tail and body, and between body and nose.
const CUTS: Array[float] = [0.34, 0.72]

static var _made := {}


static func strategic(team: Color, style := "vale") -> ArrayMesh:
	return _mesh("strategic", team, style)


static func dart(team: Color, style := "vale") -> ArrayMesh:
	return _mesh("dart", team, style)


static func points(name: String) -> Array:
	return POINTS.get(name, [])


## Each piece has its own middle at 0, so that it can tumble. `at` puts it where it was
## in the whole missile.
static func pieces(team: Color, style := "vale") -> Array:
	var list := []
	for i in 3:
		var low: float = 0.0 if i == 0 else CUTS[i - 1]
		var high: float = TALL if i == 2 else CUTS[i]
		list.append({"mesh": _mesh("piece%d" % i, team, style), "at": Transform3D(Basis.IDENTITY, Vector3(0, (low + high) * 0.5, 0))})
	return list


static func _mesh(what: String, team: Color, style: String) -> ArrayMesh:
	var key := [what, team, style]
	if not _made.has(key):
		if style == CINDER:
			# The same mesh in the Union's paint, as every building gets it.
			_made[key] = Forged.repaint(_mesh(what, team, "vale"))
			return _made[key]
		var kit := new(team, 1)
		match what:
			"strategic":
				kit._tail()
				kit._body()
				kit._nose()
			"dart": kit._slim()
			"piece0": kit._tail()
			"piece1": kit._body()
			"piece2": kit._nose()
		if what.begins_with("piece"):
			kit._break(what.to_int())
		_made[key] = kit.finish()
	return _made[key]


# The big one ----------------------------------------------------------------------------

## Four swept fins around a short skirt, and the bell of the engine under it.
func _tail() -> void:
	lathe(Vector3.ZERO, [Vector2(0.060, 0.0), Vector2(0.040, 0.050), Vector2(0.040, 0.080)], [BLACKED, DARK], 14)
	lathe(Vector3.ZERO, [Vector2(GIRTH + 0.012, 0.046), Vector2(GIRTH, 0.120), Vector2(GIRTH, CUTS[0])], [paint, SKIN], 18)
	for i in 4:
		var turn := Basis(Y, (i + 0.5) * TAU / 4)
		_fin(turn, [Vector2(GIRTH - 0.004, 0.235), Vector2(0.178, 0.098), Vector2(0.186, 0.020), Vector2(GIRTH + 0.004, 0.060)], 0.013, accent)
		bar(turn.x * 0.183 + Y * 0.022, turn.x * 0.176 + Y * 0.098, 0.017, trim)
	tube(Y * 0.262, Y * 0.286, GIRTH * 1.03, accent, 18)


## A long pale body with cables in a duct along its side and a belt of warning paint.
func _body() -> void:
	tube(Y * CUTS[0], Y * CUTS[1], GIRTH, SKIN, 18)
	for y: float in [0.350, 0.535]:
		tube(Y * y, Y * (y + 0.012), GIRTH * 1.035, DARK, 18)
	for s: float in [-1.0, 1.0]:
		box(Vector3(0, 0.505, s * GIRTH), Vector3(0.024, 0.320, 0.018), DECK, 0.004)
		box(Vector3(s * GIRTH, 0.445, 0), Vector3(0.006, 0.110, 0.052), accent)
	# Yellow and black around the shoulder.
	tube(Y * 0.672, Y * 0.708, GIRTH * 1.025, BLACKED, 18)
	for i in 9:
		var turn := Basis(Y, (i + 0.5) * TAU / 9)
		box(turn.z * GIRTH * 1.020 + Y * 0.690, Vector3(0.030, 0.034, 0.010), YELLOW, 0, turn)


## A blunt shoulder, then a slender point in the owner's color.
func _nose() -> void:
	lathe(Vector3.ZERO, [Vector2(GIRTH, CUTS[1]), Vector2(GIRTH * 0.98, 0.780), Vector2(GIRTH * 0.86, 0.860), Vector2(GIRTH * 0.62, 0.940),
		Vector2(GIRTH * 0.30, 1.010), Vector2(0.006, TALL)], [SKIN, accent, accent, accent, BLACKED], 18)
	tube(Y * 0.776, Y * 0.788, GIRTH * 1.02, trim, 18)


func _fin(turn: Basis, outline: Array, thick: float, color: Color) -> void:
	var near := PackedVector3Array()
	var far := PackedVector3Array()
	for p: Vector2 in outline:
		near.append(turn * Vector3(p.x, p.y, thick * 0.5))
		far.append(turn * Vector3(p.x, p.y, -thick * 0.5))
	_plate(near, turn.z, color)
	_plate(far, -turn.z, color)
	var middle := (near[0] + near[2] + far[0] + far[2]) * 0.25
	for i in near.size():
		var j := (i + 1) % near.size()
		var rim := PackedVector3Array([near[i], near[j], far[j], far[i]])
		_plate(rim, (near[i] + far[j]) * 0.5 - middle, color)


## Corners facing one way, whichever way round they come.
func _plate(corners: PackedVector3Array, outward: Vector3, color: Color) -> void:
	if (corners[2] - corners[0]).cross(corners[1] - corners[0]).dot(outward) < 0.0:
		corners.reverse()
	_face(corners, color)


## Charred ends where it broke, and its middle at 0.
func _break(index: int) -> void:
	var low: float = 0.0 if index == 0 else CUTS[index - 1]
	var high: float = TALL if index == 2 else CUTS[index]
	for y: float in [low, high]:
		if y == 0.0 or y == TALL:
			continue
		var out := 1.0 if y == high else -1.0
		tube(Y * (y - 0.022), Y * (y + 0.022), GIRTH * 1.012, BLACKED, 11)
		for i in 7:
			# Torn sheet stands out around the edge.
			var turn := Basis(Y, i * TAU / 7 + index)
			box(turn.z * GIRTH * 0.94 + Y * (y + out * 0.030), Vector3(0.040, 0.034 + 0.016 * sin(i * 2.3), 0.007), BLACKED, 0, turn * Basis(X, out * 0.35 * sin(i * 1.7)))
	for i in _points.size():
		_points[i].y -= (low + high) * 0.5


# The slim one ---------------------------------------------------------------------------

func _slim() -> void:
	var ahead := Basis(X, Z, -Y)
	lathe(Vector3.ZERO, [Vector2(SLIM * 0.80, 0.0), Vector2(SLIM, 0.020), Vector2(SLIM, 0.290), Vector2(SLIM * 0.70, 0.350), Vector2(0.003, LONG)],
		[BLACKED, SKIN, accent, YELLOW], 10, ahead)
	tube(Z * 0.100, Z * 0.122, SLIM * 1.08, accent, 10)
	for i in 4:
		var turn := Basis(Z, (i + 0.5) * TAU / 4)
		for fin: Array in [[0.004, 0.074, 0.062, accent], [0.214, 0.252, 0.050, trim]]:
			var outline := [Vector2(SLIM * 0.8, fin[1]), Vector2(fin[2], fin[0] + 0.016), Vector2(fin[2], fin[0]), Vector2(SLIM * 0.8, fin[0])]
			_fin(turn * Basis(X, Z, -Y), outline, 0.005, fin[3])
