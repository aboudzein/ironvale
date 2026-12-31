extends RefCounted
## Translates a player's selection into mission orders. Never spends resources directly.
const Terrain = preload("res://game/terrain.gd")
const Sprites = preload("res://client/world/sprites.gd")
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

func hit(pos: Vector2) -> int:
	var best := 0.33
	var index := -1
	for i in game.buildings.size():
		var b: Dictionary = game.buildings[i]
		var sprite: String = game.catalog[b.kind].sprite
		var width := float(Sprites.WIDTH[sprite])
		var rect: Rect2 = Sprites.BUILDINGS[sprite]
		var p := (pos - b.pos) / Vector2(width, width * rect.size.y / rect.size.x) as Vector2
		p.y += 0.29
		if p.length_squared() < best:
			best = p.length_squared()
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
		if not game.claimed.has(i) and pos.distance_to(Terrain.SUPPLIES[i] - Vector2(0,23)) < 52:
			return i
	return -1

func move(pos: Vector2) -> void:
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
	elif pos.distance_to(game.tank.pos - Vector2(0, 19)) < 56:
		var was_selected: bool = view.tank_selected
		cancel()
		view.tank_selected = not was_selected
	else:
		var site := hit(pos)
		if site < 0 and (view.tank_selected or _supply(pos) >= 0):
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
