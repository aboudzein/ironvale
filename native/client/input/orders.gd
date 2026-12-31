extends RefCounted
## Translates a player's selection into mission orders. Never spends resources directly.
const Terrain = preload("res://game/terrain.gd")
const HEIGHT := {"hq": 1.42, "cannon": 0.65, "tesla": 1.28, "missile": 0.83, "power": 1.22, "refinery": 1.13}
signal message(text: String, bad: bool)
var game
var camera
var view := {
	"selected": -1, "tank_selected": false, "placing": "", "targeting": false,
	"pointer": Vector2(-1,-1), "valid": false, "hover": -1
}

func _init(mission, viewport) -> void:
	game = mission
	camera = viewport

func cancel() -> void:
	view.selected = -1
	view.tank_selected = false
	view.placing = ""
	view.targeting = false

func busy() -> bool:
	return view.selected >= 0 or view.tank_selected or view.placing != "" or view.targeting

func _distance(pos: Vector2, point: Vector2, radius: float, height: float) -> float:
	# Project a vertical capsule for picking from any angle, including roof clicks.
	var top: Vector2 = camera.to_screen(point, height)
	var bottom: Vector2 = camera.to_screen(point)
	var cursor: Vector2 = camera.to_screen(pos)
	var nearest := Geometry2D.get_closest_point_to_segment(cursor, bottom, top)
	var offset: Vector2 = (cursor - nearest) * Terrain.GROUND / (radius * camera.zoom)
	return offset.length_squared()


func hit(pos: Vector2) -> int:
	var best := 1.0
	var index := -1
	for i in game.buildings.size():
		var b: Dictionary = game.buildings[i]
		var score := _distance(pos, b.pos, b.radius * 0.95, HEIGHT[b.sprite] * 0.75)
		if score < best:
			best = score
			index = i
	return index


func track(pos: Vector2) -> void:
	view.pointer = pos
	view.hover = -1
	view.valid = false
	if pos.x < 0 or pos.y < 0:
		return
	if view.placing != "":
		view.valid = game.can_build(view.placing, pos).is_empty()
	elif not view.targeting:
		view.hover = hit(pos)

func choose(kind: String) -> void:
	if view.placing == kind:
		cancel()
		return
	var spec: Dictionary = game.catalog[kind]
	if game.credits < spec.cost:
		message.emit("Insufficient credits", true)
	elif game.used() + spec.power > game.capacity():
		message.emit("Add power capacity first", true)
	else:
		cancel()
		view.placing = kind

func tank() -> void:
	cancel()
	view.tank_selected = true
	camera.focus(game.tank.pos)

func _supply(pos: Vector2) -> int:
	for i in Terrain.SUPPLIES.size():
		if not game.claimed.has(i) and game.intel.known(Terrain.SUPPLIES[i]) and _distance(pos, Terrain.SUPPLIES[i], 47, 0.65) < 1.0:
			return i
	return -1

func _lookout(pos: Vector2) -> int:
	for i in Terrain.CAMPS.size():
		var site: Vector2 = Terrain.CAMPS[i]
		if game.intel.known(site) and _distance(pos, site, 50, 0.87) < 1.0:
			return i
	return -1


func move(pos: Vector2) -> void:
	var post := _lookout(pos)
	if post >= 0:
		pos = Terrain.CAMPS[post]
	var cache := _supply(pos)
	var error: String = game.order(Terrain.SUPPLIES[cache] if cache >= 0 else pos)
	if error != "":
		message.emit(error, true)

func click(pos: Vector2, repeat: bool) -> void:
	var error := ""
	if view.targeting:
		error = game.strike(pos)
		if error == "":
			cancel()
	elif view.placing != "":
		var kind: String = view.placing
		error = game.build(kind, pos)
		if error == "":
			if kind == "refinery" and game.ore_bonus(pos) > 0:
				message.emit("Ore connected   +%d credits per wave" % game.ore_bonus(pos), false)
			if not repeat or game.credits < game.catalog[kind].cost:
				cancel()
	elif _distance(pos, game.tank.pos, 47, 0.44) < 1.0:
		var was_selected: bool = view.tank_selected
		cancel()
		view.tank_selected = not was_selected
	else:
		var site := hit(pos)
		if site < 0 and (view.tank_selected or _supply(pos) >= 0 or _lookout(pos) >= 0):
			move(pos)
			return
		var previous: int = view.selected
		cancel()
		if previous != site:
			view.selected = site
	if error != "":
		message.emit(error, true)

func primary() -> void:
	if game.phase == "prep":
		cancel()
		game.start_wave()
	elif game.phase == "combat" and game.strike_ready:
		var armed: bool = not view.targeting
		cancel()
		view.targeting = armed

func alter(selling: bool) -> void:
	var i: int = view.selected
	if i < 0 or i >= game.buildings.size():
		return
	var error: String = game.sell(i) if selling else game.upgrade(i)
	if error != "":
		message.emit(error, true)
	elif selling:
		cancel()
