extends SceneTree
## Where an aircraft is drawn is asked by many, so there is one answer.
const Arsenal = preload("res://client/models/arsenal.gd")
const Camera = preload("res://client/input/camera.gd")
const Library = preload("res://client/models/library.gd")
const Aloft = preload("res://client/skirmish/sky.gd")
const Pads = preload("res://game/skirmish/jobs/pads.gd")
const Structures = preload("res://game/catalogs/structures.gd")
var _passed := 0
var _failed := 0


func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error(message)


func _initialize() -> void:
	_heights()
	_views()
	_pads()
	print("Sky: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed else 0)


func _heights() -> void:
	var tank := {"kind": "tank", "pos": Vector2(900, 700)}
	_check(Aloft.lift(tank) == 0.0 and Aloft.place(tank) == Camera.ground(tank.pos) and not Aloft.flies(tank), "A tank flies")
	var roof := 0.0
	for kind: String in Structures.ids():
		for level in [1, 2, 3]:
			roof = maxf(roof, Library.height(kind, level))
	for kind in ["drone", "gunship", "jet"]:
		var craft := {"kind": kind, "pos": Vector2(900, 700), "height": 0.0}
		_check(is_equal_approx(Aloft.lift(craft), Aloft.DECK), "A parked %s doesn't stand on its pad" % kind)
		var last := 0.0
		for i in 21:
			craft.height = i / 20.0
			_check(Aloft.lift(craft) > last, "A %s sinks while it climbs" % kind)
			last = Aloft.lift(craft)
		_check(last > roof, "A %s flies into a roof %.2f m high" % [kind, roof])
		_check(Aloft.place(craft) == Camera.ground(craft.pos, last), "A %s is drawn beside itself" % kind)
		_check(Aloft.lift(craft, 0.0) == Aloft.DECK and Aloft.place(craft, Vector2(5, 5)).x < 0.1, "The drawn spot and height of a %s are ignored" % kind)
	_check(Aloft.lift({"kind": "balloon", "pos": Vector2.ZERO, "height": 1.0}) == Aloft.USUAL, "A kind nobody has heard of falls out of the sky")


## Straight above its place on the ground, at every turn and zoom.
func _views() -> void:
	var camera := Camera.new()
	camera.center = Vector2(1900, 1300)
	var jet := {"kind": "jet", "pos": Vector2(2050, 1180), "height": 1.0}
	for turn in 8:
		camera.yaw = turn * PI / 4.0
		for zoom: float in [0.3, 0.97, 8.0]:
			camera.zoom = zoom
			var foot := camera.to_screen(jet.pos)
			var drawn := Aloft.to_screen(camera, jet)
			_check(absf(drawn.x - foot.x) < 0.01 and foot.y - drawn.y > 30.0 * zoom, "A jet isn't drawn above its shadow, turn %d, zoom %.2f" % [turn, zoom])


## The rules know where the pads are, and the library turns the model they belong to.
func _pads() -> void:
	var b := {"pos": Vector2(2400, 1700), "angle": 0.0, "stats": Structures.stats("airfield", 3)}
	for i in 6:
		var pair: Array = b.stats.spots[i]
		var drawn := Camera.ground(b.pos) + Vector3(pair[0], 0, pair[1]).rotated(Vector3.UP, Arsenal.YAW) / Camera.UNITS
		_check(drawn.distance_to(Camera.ground(Pads.spot(b, i))) < 0.001, "Pad %d isn't where the model has it" % i)
	var way := Vector3.RIGHT.rotated(Vector3.UP, Arsenal.YAW)
	var nose := Vector3.RIGHT.rotated(Vector3.UP, -Pads.heading(b))
	_check(way.distance_to(nose) < 0.001, "The runway points somewhere else")
