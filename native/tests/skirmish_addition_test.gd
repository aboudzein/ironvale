extends SceneTree
## Add one building to a copy of the game with nothing but a rules file and a
## model file, then look for it everywhere a player would. test-native.sh makes
## the copy and both files. Here they are the Engineering Yard under a new name.
const Camera = preload("res://client/input/camera.gd")
const Commands = preload("res://client/skirmish/commands.gd")
const Field = preload("res://client/skirmish/field.gd")
const Hud = preload("res://client/ui/hud.gd")
const Save = preload("res://game/skirmish/save.gd")
const Skirmish = preload("res://game/skirmish/skirmish.gd")
const Terrain = preload("res://game/terrain.gd")
const NEW := "annex"
var _passed := 0
var _failed := 0


class Packs extends RefCounted:
	var packs := []
	var errors := []
	func structures() -> Dictionary: return {}
	func tips() -> Array: return []


func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error(message)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Terrain.use_map(Terrain.decode(load("res://maps/highland-reach.json").data))
	var game := Skirmish.new({"commander": false, "seed": 7})
	var mine = game.player
	mine.credits = 20000
	# One for the Union as well, where the player can see it.
	game.structure(game.rival, NEW, _lot(game))
	game.refresh(game.rival, true)
	game.update(0.1)
	var camera := Camera.new()
	camera.size = Vector2(1600, 900)
	camera.center = Terrain.START[0]
	var field := Field.new()
	root.add_child(field)
	field.setup(game, camera)
	var orders := Commands.new(game, camera)
	var hud := Hud.new()
	root.add_child(hud)
	hud.size = camera.size
	hud.setup(game, orders, camera, Packs.new())
	hud.console.open("city", 0)
	for i in 12:
		field.present(orders.view, [], 0.0)
		hud.queue_redraw()
		await process_frame
	_check(hud.regions.any(func(area: Array) -> bool: return area[1] == "build/" + NEW), "No card for the new building")
	_check(hud._portraits.building(NEW) != null, "Its card has no picture")
	var refusal: String = mine.place(NEW, _lot(game))
	_check(refusal == "", "It cannot be placed: " + refusal)
	var site: Dictionary = mine.buildings.back()
	for i in 100:
		game.update(1.0)
	_check(site.kind == NEW and site.working and mine.builders_total == 2, "It was built but does no work")
	field.present(orders.view, game.events.duplicate(), 0.1)
	game.events.clear()
	for owner in game.sides:
		for b: Dictionary in owner.buildings:
			if b.kind == NEW:
				var actor = field.estate.find(b.id)
				_check(actor != null and actor.node.get_meta("file").resource_path.ends_with(NEW + ".gd"), "%s has no model of its own" % owner.name)
	mine.orders.levels[NEW] = 2
	mine.orders.change("auto/toggle")
	game.update(120)
	_check(site.level == 2, "Standing orders cannot raise it")
	var copy := Save.restore(Save.capture(game))
	_check(copy != null and copy.find(site.id).get("kind") == NEW and copy.find(site.id).level == 2, "It does not survive a save")
	hud.free()
	field.free()
	await process_frame
	print("New building: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed else 0)


# The nearest free ground to headquarters that the player can see.
func _lot(game) -> Vector2:
	for ring in range(4, 14):
		for i in 24:
			var at: Vector2 = Terrain.START[0] + Vector2.from_angle(TAU * i / 24.0) * ring * 60.0
			if game.sees(at) and game.player.problem(NEW, at) == "":
				return at
	return Vector2.INF
