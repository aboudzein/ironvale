extends "res://client/models/airframe.gd"
## Builds what floats, with the tools and the shader of what flies. A ship is one mesh
## with everything in it, and all of one kind and side are drawn in one call.
##
## Local +X is the bow, lengths are metres, and y = 0 is the water when it lies at rest.
## There is a whole hull below that, because a ship is built and launched on dry land.
##
## The numbers of a row mean something else than for an aircraft:
##
##   travel   the fraction is where its guns look, as a part of a full turn to the left.
##            The whole number says who stands in a hold, see cargo() in ships.gd. From
##            100 to 200 it is how much of the hull has been built
##   recoil   how far its ramp is down or its tubes are up, 0 to 1, plus 2 when it is
##            hurt and 4 when it is about to sink
##   pace     how far its guns are still pushed back by the last shot, 0 to 1. For a
##            submarine how far it has risen, 0 under water and 1 on the surface
##   clock    seconds. Radars and lamps follow it
##
## ships.gd works them out. Nobody else needs to know how they are packed.
const BOTTOM := Color("7a2f26")
const YELLOW := Color("e8b428")
## The band around the waterline that hides the oil.
const BOOT := 0.014

## Bone for the Union, white for the others: edges, stripes and whatever must shine.
var pale: Color
var deck: Color


func _init(team := BLUE, style := "vale") -> void:
	super(team, style)
	pale = Color("e0d2b0") if union else Color("f6f4ec")
	deck = Color("6b625c") if union else Color("aab3b6")


## A hull through stations from bow to stern, each one (x, height of the deck, half
## width there, half width at the water, depth of the keel, half width of the bottom).
## The owner's colour runs around under the deck, where every side of it shows.
func _form(stations: Array, sides: Color, floor: Color, band := 0.45) -> void:
	for k in range(1, stations.size()):
		var a: Array = stations[k - 1]
		var b: Array = stations[k]
		for s: float in [-1.0, 1.0]:
			var out := Vector3(0, 0, s)
			var rings := [_ribs(a, s, band), _ribs(b, s, band)]
			var tints := [pale, accent, sides, SOOT, BOTTOM]
			for i in tints.size():
				_strip(rings[0][i], rings[0][i + 1], rings[1][i + 1], rings[1][i], out if i < 4 else Vector3(0, -1, s * 0.4), tints[i])
			_strip(Vector3(a[0], -a[4], 0), Vector3(a[0], -a[4], s * a[5]), Vector3(b[0], -b[4], s * b[5]), Vector3(b[0], -b[4], 0), -Y, BOTTOM)
			_strip(Vector3(a[0], a[1], 0), Vector3(a[0], a[1], s * a[2]), Vector3(b[0], b[1], s * b[2]), Vector3(b[0], b[1], 0), Y, floor)
	# The transom.
	var last: Array = stations[-1]
	for s: float in [-1.0, 1.0]:
		var ribs := _ribs(last, s, band)
		var tints := [pale, accent, sides, SOOT, BOTTOM]
		for i in tints.size():
			_strip(ribs[i], ribs[i + 1], Vector3(last[0], ribs[i + 1].y, 0), Vector3(last[0], ribs[i].y, 0), -X, tints[i])


## Heights on one side of a station: rail, band, side, boot and bottom.
func _ribs(at: Array, s: float, band: float) -> Array:
	var tall: float = at[1]
	var wide := func(y: float) -> float: return lerpf(at[3], at[2], clampf(y / tall, 0.0, 1.0))
	var ribs := []
	for y: float in [tall, tall - 0.010, lerpf(tall - 0.010, BOOT, band), BOOT, -BOOT]:
		ribs.append(Vector3(at[0], y, s * wide.call(y)))
	ribs.append(Vector3(at[0], -at[4], s * at[5]))
	return ribs


## Four corners, or three where a bow comes to a point.
func _strip(a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3, color: Color) -> void:
	var corners := []
	for p: Vector3 in [a, b, c, d]:
		if corners.is_empty() or (p.distance_to(corners[-1]) > 0.0006 and p.distance_to(corners[0]) > 0.0006):
			corners.append(p)
	if corners.size() > 2:
		_plate(corners, out, color)


## The same from far away: the deck, its sides and nothing else.
func _block(stations: Array, floor: Color) -> void:
	for k in range(1, stations.size()):
		var a: Array = stations[k - 1]
		var b: Array = stations[k]
		_strip(Vector3(a[0], a[1], -a[2]), Vector3(a[0], a[1], a[2]), Vector3(b[0], b[1], b[2]), Vector3(b[0], b[1], -b[2]), Y, floor)
		for s: float in [-1.0, 1.0]:
			_strip(Vector3(a[0], a[1], s * a[2]), Vector3(a[0], 0, s * a[3]), Vector3(b[0], 0, s * b[3]), Vector3(b[0], b[1], s * b[2]), Z * s, accent)


## A cabin with leaning sides and a band of glass all around under its roof.
func _house(x0: float, x1: float, y0: float, y1: float, half: float, color: Color, roof: Color, glass := 0.5, z := 0.0) -> void:
	var tall := y1 - y0
	var lean := tall * 0.35
	prism([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1 - lean, y1), Vector2(x0 + lean * 0.3, y1)], z - half, z + half, color)
	var at := y1 - tall * 0.22
	var high := tall * glass * 0.6
	var front := x1 - lean * (at - y0) / tall
	box(Vector3(front + 0.002, at - high * 0.3, z), Vector3(0.006, high, half * 1.70), GLAZE, 0, Basis(Z, atan(lean / tall)))
	for s: float in [-1.0, 1.0]:
		box(Vector3(lerpf(x0, front, 0.56), at - high * 0.3, z + s * half), Vector3((front - x0) * 0.66, high, 0.005), GLAZE)
	box(Vector3((x0 + x1 - lean * 0.7) * 0.5, y1 + 0.004, z), Vector3(x1 - x0 - lean * 0.6, 0.010, half * 2.0 + 0.012), roof)


## One mesh, with its stern and bow for the slip.
func finish_afloat(look: GDScript) -> ArrayMesh:
	var plan := look.get_script_constant_map()
	if plan.get("DRAUGHT", 0.0) > 0.0:
		_top_first()
	var light := accent.srgb_to_linear() * 1.6
	return finish_aloft(PackedVector3Array(), plan.get("RACK", Vector2.ZERO), 0.0,
		{"draught": plan.get("DRAUGHT", 0.0), "keel": Vector2(-look.LENGTH * 0.5 - 0.02, look.LENGTH * 0.5 + 0.02),
			"owner": Vector3(light.r, light.g, light.b)})


## Under water a hull is laid flat and shows through itself unless what lies on top
## is drawn first.
func _top_first() -> void:
	var faces := []
	for i in range(0, _indices.size(), 3):
		faces.append([-(_points[_indices[i]].y + _points[_indices[i + 1]].y + _points[_indices[i + 2]].y), i])
	faces.sort()
	var sorted := PackedInt32Array()
	for row: Array in faces:
		for k in 3:
			sorted.append(_indices[row[1] + k])
	_indices = sorted
