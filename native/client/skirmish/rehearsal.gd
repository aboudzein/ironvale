extends SubViewport
## Draws everything a battle can ever show, once, before it is needed. The graphics chip
## compiles a shader the first time something with it is drawn, and on some machines
## that takes longer than ten frames. macOS forgets all of it when the program ends.
##
## Each step puts up one thing, built by the same code that builds it for the field, in
## a small picture of its own that nobody sees. It needs no match and no map. So most of
## it can happen while the player looks at the title or chooses a site:
##
##   var rehearsal := Rehearsal.new()
##   add_child(rehearsal)
##   rehearsal.idle(dt, pointer)      once a frame in a menu. It waits for a quiet moment
##
## field.gd does what is left behind its curtain: EARLY in any case, and then as much of
## the rest as fits into a few seconds. What remains after that comes in quiet moments
## of the match:
##
##   while rehearsal.step(): ...      once a frame
##
## What stands on a map has to wait for the map. field.gd hands over one of each kind with
## scenery(), and those come before all other steps.
##
## Godot compiles four programs for every shader object before it compiles the ones it
## really wants, and those four know every kind of light. So the number of shaders is
## what costs. Share one wherever only the numbers differ.
##
## Anything new that is drawn needs a step here. rehearsal_test.gd plays a long battle,
## and names what nobody rehearsed.
const Air = preload("res://client/world/wear/air.gd")
const Aircraft = preload("res://client/models/aircraft.gd")
const Coat = preload("res://client/models/coat.gd")
const Crowd = preload("crowd.gd")
const Daylight = preload("res://client/world/daylight.gd")
const Details = preload("res://client/world/details.gd")
const Domes = preload("domes.gd")
const Fire = preload("fire.gd")
const Flash = preload("flash.gd")
const Forge = preload("res://client/models/forge.gd")
const Freighter = preload("res://client/models/freighter.gd")
const Ghost = preload("ghost.gd")
const Grip = preload("grip.gd")
const Grounds = preload("grounds.gd")
const Harvester = preload("res://client/models/harvester.gd")
const Herd = preload("herd.gd")
const Installation = preload("res://client/world/installation.gd")
const Library = preload("res://client/models/library.gd")
const Ruin = preload("res://client/world/wear/ruin.gd")
const Scans = preload("scans.gd")
const Shelf = preload("shelf.gd")
const Ships = preload("res://client/models/ships.gd")
const Tracks = preload("tracks.gd")
const Veil = preload("veil.gd")
const Wear = preload("res://client/world/wear/wear.gd")
const Wing = preload("wing.gd")
const Structures = preload("res://game/catalogs/structures.gd")
const Wire = preload("wire.gd")
const Workshop = preload("res://client/world/workshop.gd")
## What a match shows within its first seconds: the outpost, the truck, and the first
## building the player chooses and puts up.
const EARLY := ["hall", "gun", "rows", "vehicle", "truck", "ore", "yard", "people", "air", "tracks", "flash", "ghost", "site"]
## Everything else. The slowest come first, so that little is left when the curtain
## opens. What only hackers and wrecks need can wait for a quiet moment.
const LATE := ["line", "squad", "union", "screens", "tracers", "rounds", "scars", "shield", "aircraft", "shade", "ship", "upgrade", "sparks",
	"refit", "wreck", "truck_wreck", "scorch", "grip", "edge", "glow", "wire", "veil", "dome", "scan"]
## The curtain starts nothing new after this many seconds, once EARLY is done.
static var patience := 2.7
## Seconds the pointer has to rest before a step, and between two of them.
const RESTS := 0.35
const APART := 0.25

## Without a screen nothing is ever compiled.
static var blind := DisplayServer.get_name() == "headless"
## How many steps are done, for as long as the program runs.
static var done := EARLY.size() + LATE.size() if blind else 0
## The ways of drawing that the scenery of any map has shown so far.
static var _met := {}
# What is still to be shown of this map: one stage for every shader.
var _scenes: Array[Node3D] = []
# The menus have made every building model there is.
static var _stocked := false
var _shelf: Shelf
var _workshop: Wear
var _stage: Node3D
var _flat: Node2D
var _pointer := Vector2.INF
var _still := 0.0


## Is anything left, or anything that a match can't start without?
static func needed(early := false) -> bool:
	return done < EARLY.size() + (0 if early else LATE.size())


## Is there anything to do in the menus? After the steps come the building models.
static func wanted() -> bool:
	return needed() or not blind and not _stocked


## How many steps are left to do, with those for the map.
func left() -> int:
	return _scenes.size() + EARLY.size() + LATE.size() - done


## Take one of everything that stands on this map. What looks like something that an
## earlier map has shown already is let go at once. This owns the pieces from here on.
func scenery(pieces: Array[MultiMeshInstance3D]) -> void:
	var stages := {}
	for piece in pieces:
		if blind:
			piece.free()
			continue
		var mesh := piece.multimesh.mesh
		var fresh := false
		var shader := 0
		for i in mesh.get_surface_count():
			var paint := mesh.surface_get_material(i) as ShaderMaterial
			shader = paint.shader.get_instance_id() if paint else 0
			var look := [shader, piece.cast_shadow, piece.multimesh.use_custom_data, (mesh as ArrayMesh).surface_get_format(i)]
			fresh = fresh or not _met.has(look)
			_met[look] = true
		if not fresh:
			piece.free()
			continue
		if not stages.has(shader):
			stages[shader] = Node3D.new()
			_scenes.append(stages[shader])
		stages[shader].add_child(piece)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for scene in _scenes:
			scene.free()


func _ready() -> void:
	size = Vector2i(128, 128)
	own_world_3d = true
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	# The chip also tells pictures apart by how smooth their edges are.
	msaa_3d = get_tree().root.msaa_3d
	var day := Node3D.new()
	add_child(day)
	Daylight.shine(day)
	var lens := Camera3D.new()
	lens.projection = Camera3D.PROJECTION_ORTHOGONAL
	lens.size = 12.0
	lens.position = Vector3(0, 20, 20)
	lens.rotation.x = -PI * 0.25
	lens.far = 60.0
	add_child(lens)
	lens.make_current()


## Put up the next thing. It is drawn with this frame, and taken down by the next call.
## False when nothing is left.
func step(early := false) -> bool:
	_clear()
	var scene: Node3D = _scenes.pop_front() if _scenes else null
	if scene == null and not needed(early):
		render_target_update_mode = SubViewport.UPDATE_DISABLED
		return false
	_stage = scene if scene else Node3D.new()
	add_child(_stage)
	_flat = Node2D.new()
	add_child(_flat)
	if scene:
		render_target_update_mode = SubViewport.UPDATE_ONCE
		return true
	call("_" + (EARLY + LATE)[done])
	render_target_update_mode = SubViewport.UPDATE_ONCE
	done += 1
	return true


## Call it on every frame while there is time. A step takes up to a tenth of a second,
## so none is taken while the pointer moves, and never two in a row.
func idle(dt: float, pointer: Vector2) -> void:
	_still = _still + minf(dt, 0.1) if pointer == _pointer else 0.0
	_pointer = pointer
	if _still < RESTS:
		return
	if needed() or _stage:
		step()
		_still = RESTS - APART
	elif not blind:
		_stock(dt)


## The models of all buildings, which a match would make while somebody plays it.
func _stock(dt: float) -> void:
	if _shelf == null:
		_shelf = Shelf.new()
		_shelf.fill(Structures.ids(), true)
		_workshop = Wear.new()
		add_child(_workshop)
	_shelf.work(_workshop, dt)
	_stocked = _shelf.left() == 0


func _clear() -> void:
	if _stage:
		_stage.free()
		_flat.free()
		_stage = null
		_flat = null


# What there is ----------------------------------------------------------------

func _put(model: Node3D, x := 0.0, z := 0.0) -> Node3D:
	model.position = Vector3(x, 0, z)
	_stage.add_child(model)
	return model


## The same meshes in the field's shared rows.
func _herd(model: Node3D, shadow := true) -> void:
	var herd := Herd.new()
	_stage.add_child(herd)
	var pens: Array[Herd.Pen] = []
	for part in model.get_children():
		if part is MeshInstance3D:
			pens.append(herd.pen_for(part.mesh, shadow and part.name != &"Contact"))
	herd.enter(Herd.Stall.new(pens))
	herd.finish(1.0)
	model.free()


func _hall() -> void:
	var model := _put(Library.structure("power"))
	Details.ground(model, 0.7, "hq")
	Library.animate(model, 1.0, {"working": true})


func _gun() -> void:
	_put(Library.structure("gatling"))


func _rows() -> void:
	_herd(Library.structure("wall"))


func _vehicle() -> void:
	var model := Library.unit("tank")
	Details.ground(model, 0.4, "vehicle")
	_herd(model)


func _truck() -> void:
	Details.ground(_put(Harvester.create(1)), 0.43, "vehicle")


func _ore() -> void:
	var model := _put(Harvester.create(1))
	Harvester.animate(model, 0.0, 0.0, "return", 0.0, 1.0, 1.0)


func _yard() -> void:
	var grounds := Grounds.new()
	_stage.add_child(grounds)
	grounds.sample()


func _people() -> void:
	var crowd := Crowd.new()
	_stage.add_child(crowd)
	crowd.sample()


func _union() -> void:
	Library.animate(_put(Library.structure("hq", 1, "cinder")), 1.0, {"working": true})


func _air() -> void:
	var air := Air.new()
	_stage.add_child(air)
	air.plume("flame", Vector3.ZERO, -INF)
	air.plume("smoke", Vector3.ZERO, -INF)
	air.throw(Vector3.ZERO, 0.0, 3, 1.0, Color.GRAY, 1.0)
	air.advance(0.5)


## A building as the field has it, for everything wear.gd does to one.
static func _record(kind: String, more := {}) -> Dictionary:
	var record := {"id": 1, "kind": kind, "level": 1, "radius": 90.0 if kind == "power" else 30.0, "hp": 50, "max_hp": 100, "ready": true, "work": 1.0,
		"raising": 0, "on": true, "powered": true, "mending": false, "style": "vale"}
	record.merge(more, true)
	return record


func _wear(record: Dictionary) -> void:
	var wear := Wear.new()
	_stage.add_child(wear)
	var model := _put(Library.structure(record.kind))
	wear.building(record, model, 1.0, {"links": [], "open": 0.0})
	wear.present(1.0)


func _site() -> void:
	_wear(_record("power", {"ready": false, "raising": 1, "work": 0.55}))


func _upgrade() -> void:
	_wear(_record("wall", {"raising": 2, "work": 0.5}))
	_wear(_record("gatling", {"hp": 20, "mending": true}))


func _tracers() -> void:
	_shoot("tracers")


func _rounds() -> void:
	_shoot("rounds")


func _scars() -> void:
	_shoot("scars")


func _shield() -> void:
	_shoot("shield")


func _shoot(what: String) -> void:
	var fire := Fire.new()
	_stage.add_child(fire)
	fire.setup(null)
	fire.sample(what)


func _tracks() -> void:
	var tracks := Tracks.new()
	_stage.add_child(tracks)
	for i in 4:
		tracks.begin(0.1)
		tracks.drive(1, "tank", Vector2(i * 20.0, 0), true, 0.1)
		tracks.finish()


func _flash() -> void:
	for model: Node3D in [Library.structure("power"), Library.structure("gate"), Library.unit("tank")]:
		Flash.sample(_put(model))


func _ghost() -> void:
	var ghost := Ghost.new()
	_stage.add_child(ghost)
	ghost.setup(null, null)
	ghost.sample()


func _squad() -> void:
	var squad := _put(Library.unit("rifle"))
	Library.animate_unit(squad, {"doing": "walk", "alive": 5, "walked": 1.0, "speed": 1.0, "phase": 0.0}, 1.0, 0.1)


func _sparks() -> void:
	_spark(_put(Library.structure("yard", 3)))


## Welders flicker. Here they all burn.
func _spark(model: Node3D) -> void:
	Library.animate(model, 1.0, {"working": true, "busy": "tank", "progress": 0.5})
	for part in model.get_children():
		if part.name.begins_with("Arc") or part.name.begins_with("Sparks"):
			part.visible = true


func _line() -> void:
	_spark(_put(Library.structure("factory")))
	# Whole again, as it stands on the line for its last moments.
	_put(Library.unit("tank"))


func _screens() -> void:
	Library.animate(_put(Library.structure("bureau")), 1.0, {"working": true, "hackers": 1})


func _aircraft() -> void:
	_herd(Aircraft.create("jet", Forge.BLUE), false)


func _ship() -> void:
	_herd(Ships.create("boat", Forge.BLUE), false)
	# On the slip it is a model of its own.
	Library.animate(_put(Library.structure("shipyard")), 1.0, {"working": true, "busy": "boat", "progress": 0.5})


func _shade() -> void:
	var patch := MeshInstance3D.new()
	patch.mesh = Wing.shade("jet")
	var holder := Node3D.new()
	holder.add_child(patch)
	_herd(holder, false)


func _refit() -> void:
	var old := _put(Library.unit("tank"))
	var next := Library.unit("tank", 2)
	var rig := Installation.new()
	old.add_child(next)
	old.add_child(rig)
	rig.setup(next, old, Workshop.SIZES.tank, 0)
	rig.advance(0.5, 1.02)


func _burnt(hull: Node3D) -> void:
	_stage.add_child(hull)
	Coat.new(hull, 1.3, false, 7.5, true).wear(1.0, 0.0, 1.0, 0.5)
	var gear := hull.get_node_or_null("Gear") as GeometryInstance3D
	if gear:
		# A wreck lies on the ground its tracks could shade.
		gear.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _wreck() -> void:
	_burnt(Library.unit("tank"))


func _truck_wreck() -> void:
	_burnt(Freighter.create(Forge.BLUE))


func _scorch() -> void:
	var mark := Ruin.scorch(Vector2.ONE)
	mark.mark = Color(0.5, 0, 0)
	_stage.add_child(mark)


func _grip() -> void:
	var grip := Grip.new()
	_stage.add_child(grip)
	grip.sample(_put(Library.structure("power")))


func _edge() -> void:
	var grip := Grip.new()
	_stage.add_child(grip)
	grip.sample(_put(Library.structure("gate")))


func _glow() -> void:
	var grip := Grip.new()
	_stage.add_child(grip)
	grip.sample_lights()


func _wire() -> void:
	var wire := Wire.new()
	_flat.add_child(wire)
	wire._take()


func _veil() -> void:
	var veil := Veil.new()
	_stage.add_child(veil)
	veil.present([{"id": 1, "pos": Vector2.ZERO, "stats": {"cover": 300.0}}], 2.0)


func _dome() -> void:
	var domes := Domes.new()
	_stage.add_child(domes)
	domes.sample()


func _scan() -> void:
	var scans := Scans.new()
	_flat.add_child(scans)
	scans.sample()
