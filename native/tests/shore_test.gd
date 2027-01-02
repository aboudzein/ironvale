extends SceneTree
## What stands in the sea has to stand where the rules think it does. They reserve a
## hall on land and a slip in the water and put a new ship 190 units out. The model
## draws all three, turned by the coast and by nothing else.
const Arsenal = preload("res://client/models/arsenal.gd")
const Camera = preload("res://client/input/camera.gd")
const Coastal = preload("res://client/models/structures/coastal.gd")
const Harbor = preload("res://game/skirmish/jobs/harbor.gd")
const Library = preload("res://client/models/library.gd")
const Offshore = preload("res://client/models/structures/offshore.gd")
const Ships = preload("res://client/models/ships.gd")
const Shipyard = preload("res://client/models/structures/shipyard.gd")
const Structures = preload("res://game/catalogs/structures.gd")
const Terrain = preload("res://game/terrain.gd")
const Units = preload("res://game/catalogs/units.gd")
var _passed := 0
var _failed := 0


func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error(message)


func _initialize() -> void:
	_turned()
	_plot()
	_launch()
	_growth()
	_rig()
	_battery()
	print("Shore: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed else 0)


## On every coast the model's hall, slip and launch lie on those of the rules.
func _turned() -> void:
	Terrain.use_map(Terrain.decode(load("res://maps/kestrel-sound.json").data))
	var coasts := [[Vector2(3000, 2000), 0.0], [Vector2(3000, 2000), 1.1], [Vector2(3000, 2000), -2.6]]
	for i in 12:
		var shore := Terrain.shore(Terrain.WORLD * Vector2(0.08 + 0.077 * i, 0.5))
		coasts.append([shore.pos, shore.normal.angle()])
	for coast in coasts:
		var pos: Vector2 = coast[0]
		var normal := Vector2.from_angle(coast[1])
		var stands := Transform3D(Basis(Vector3.UP, Library.heading("shipyard", coast[1])), Camera.ground(pos))
		for place in [[Vector3(-0.50, 0, 0), pos - normal * 50 / Terrain.GROUND, "hall"], [Vector3(0.60, 0, 0), pos + normal * 60 / Terrain.GROUND, "slip"],
			[Vector3(Shipyard.AFLOAT, 0, 0), Harbor.slip(pos, coast[1]), "launch"]]:
			_check((stands * place[0]).distance_to(Camera.ground(place[1])) < 0.002, "The %s lies elsewhere on a coast that looks %.2f" % [place[2], coast[1]])
	for kind in ["airfield", "flak", "coastal", "offshore", "power"]:
		_check(Library.heading(kind, 0.0) == Arsenal.YAW and Library.heading(kind, 1.3) == Arsenal.YAW - 1.3, "The %s doesn't turn with its angle" % kind)
		_check(Library.turned(kind, 1.3) == 1.3, "The yard of the %s stays behind" % kind)
	_check(Library.heading("wall", 1.3) == -1.3, "A wall leaves its line")
	_check(Library.turned("shipyard", 1.3) == 0.0 and Library.turned("wall", 1.3) == 0.0, "A coast or a line is taken for a turn of the player")


## Nothing of it stands outside the circles that were checked for it.
func _plot() -> void:
	var radius: float = Structures.spec("shipyard").radius / Camera.UNITS
	for level in [1, 2, 3]:
		var model := Library.structure("shipyard", level)
		var reach := 0.0
		var hall := 0.0
		for point in (model.get_node("Body") as MeshInstance3D).mesh.get_faces():
			reach = maxf(reach, Vector2(point.x, point.z).length())
			if point.x < -0.51:
				hall = maxf(hall, Vector2(point.x + 0.50, point.z).length())
		_check(reach <= radius + 0.01, "The Shipyard of level %d reaches %.3f from the coast" % [level, reach])
		_check(hall <= 0.61, "Its hall of level %d reaches %.3f around its middle" % [level, hall])
		model.free()
	for kind in ["offshore", "coastal"]:
		for level in [1, 2, 3]:
			var model := Library.structure(kind, level)
			var reach := 0.0
			for point in (model.get_node("Body") as MeshInstance3D).mesh.get_faces():
				if point.y < 0.3:
					reach = maxf(reach, Vector2(point.x, point.z).length())
			_check(reach <= Structures.spec(kind).radius / Camera.UNITS + 0.06, "The %s of level %d reaches %.3f" % [kind, level, reach])
			model.free()


## Every ship lies on the slip between the piers, slides down without a jump and floats
## where the rules put it.
func _launch() -> void:
	for kind: String in Units.ids("shipyard"):
		var level: int = Units.spec(kind).level
		var long: float = Ships.file(kind).LENGTH
		_check(Ships.file(kind).BEAM * 0.5 < Shipyard.PIER - 0.07, "The %s is too wide for the piers" % kind)
		var before := Shipyard.berth(kind, level, 0.0)
		_check(before.origin.x - long * 0.5 > Shipyard.HEAD.x and before.origin.x + long * 0.5 < Shipyard.REACH[level - 1] + 0.10, "The %s does not fit on the slip" % kind)
		for i in range(1, 401):
			var at := Shipyard.berth(kind, level, i / 400.0)
			_check(at.origin.x >= before.origin.x and at.origin.distance_to(before.origin) < 0.068, "The %s jumps at %.4f" % [kind, i / 400.0])
			for end: float in [-0.45, 0.0, 0.45]:
				var keel := at * Vector3(long * end, -Shipyard.keel(kind), 0)
				if keel.x < Shipyard.REACH[level - 1]:
					_check(keel.y > Shipyard.slip(keel.x) - 0.045, "The %s cuts into the slip at %.4f" % [kind, i / 400.0])
			before = at
		_check(before.is_equal_approx(Transform3D(Basis.IDENTITY, Vector3(Harbor.SLIP / Camera.UNITS, Shipyard.WATER, 0))), "The %s does not end up afloat where it is launched" % kind)


func _growth() -> void:
	for style in ["vale", "cinder"]:
		for level in [1, 2, 3]:
			var yard := Library.structure("shipyard", level, style)
			Library.animate(yard, 2.0, {"working": true})
			_check(not yard.has_node("Workpiece") and yard.get_node("Section").visible, "An idle Shipyard has nothing in its crane")
			for kind: String in Units.ids("shipyard"):
				if Units.spec(kind).level > level:
					continue
				Library.animate(yard, 2.0, {"working": true, "busy": kind, "progress": 0.4})
				_check(yard.has_node("Workpiece") and yard.get_node("Workpiece").get_meta(&"kind") == kind, "No %s grows on the slip" % kind)
				Library.animate(yard, 2.0, {"working": true, "busy": kind, "progress": 1.0})
				_check(not yard.get_node("Section").visible, "A section still hangs over a finished %s" % kind)
			Library.animate(yard, 2.0, {"working": true, "busy": "", "progress": 0.0})
			_check(not yard.has_node("Workpiece"), "A launched ship stayed on the slip")
			yard.free()


func _rig() -> void:
	for level in [1, 2, 3]:
		var rig := Library.structure("offshore", level)
		for on in [true, false]:
			Library.animate(rig, 2.0, {"working": on})
			_check(rig.get_node("Flame0").visible == on and rig.get_node("Pilot").visible != on, "The flare does not say whether the rig earns")
		_check(Offshore.fires(level).size() > 3, "A rig that burns for so long has too few fires")
		rig.free()


## The barrel sleeps under its shutters, comes up before a shot, and shots leave its mouth.
func _battery() -> void:
	for level in [1, 2, 3]:
		var gun := Library.structure("coastal", level)
		var barrels: int = Structures.stats("coastal", level).barrels
		_check(gun.has_node("Barrel%d" % (barrels - 1)) and not gun.has_node("Barrel%d" % barrels), "A Coastal Battery of level %d has another number of barrels" % level)
		Library.animate(gun, 2.0, {"working": true})
		var lid: Node3D = gun.get_node("Shutter1")
		var shut := lid.position.z
		var low: float = gun.get_node("Barrel0").transform.basis.x.y
		_check(low < 0.0, "The barrel does not sleep")
		Library.animate(gun, 2.0, {"working": true, "open": 0.3})
		_check(lid.position.z > shut + 0.05 and is_equal_approx(gun.get_node("Barrel0").transform.basis.x.y, low), "The barrel rises before the shutters are open")
		(gun.get_node("Turret") as Node3D).rotation.y = 0.8
		Library.animate(gun, 2.0, {"working": true, "open": 1.0})
		for i in barrels:
			var mouth: Vector3 = gun.get_node("Barrel%d" % i).transform * Vector3(Coastal.LONG, 0, 0)
			_check(mouth.distance_to(gun.get_node("Turret").transform * Coastal.muzzle(level, i)) < 0.001, "Shot %d does not leave the barrel" % i)
		Library.animate(gun, 2.0, {"working": true, "shot_age": 1.0})
		_check(gun.get_node("Barrel0").transform.basis.x.y > 0.3, "The barrel is down right after its shot")
		gun.free()
