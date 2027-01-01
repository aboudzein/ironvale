extends RefCounted
## Sets up a real Skirmish in the middle of any situation, for tests and pictures
## of the field. It fills in records the way the game itself does, then the game
## runs as usual.
const Skirmish = preload("res://game/skirmish/skirmish.gd")
const Structures = preload("res://game/catalogs/structures.gd")
const Terrain = preload("res://game/terrain.gd")
var game: Skirmish
var middle := Vector2.ZERO


## An empty field with both commanders and nothing else, around `middle`.
func _init(map: String, center := Vector2.INF) -> void:
	Terrain.use_map(Terrain.decode(load("res://maps/%s.json" % map).data))
	game = Skirmish.new({"seed": 7})
	middle = Terrain.START[0] if center == Vector2.INF else center
	for list: Array in [game.units, game.structures]:
		for record: Dictionary in list.duplicate():
			if game.find(record.id):
				game.remove(record)
	for side in game.sides:
		# A scene is arranged, not played. Nobody may rearrange it.
		side.commander = null
		side.vanguard = 0
		side.recovery = 0
		side.scouted.clear()
		side.credits = 50000
		side.alloy = 500
	game.fleet.known.clear()


func side(owner: String):
	return game.side(owner)


func put(owner: String, kind: String, x: float, y: float, level := 1, more := {}) -> Dictionary:
	var b := game.structure(side(owner), kind, middle + Vector2(x, y), more.get("angle", 0.0))
	for next in range(2, level + 1):
		b.raising = next
		game.finish_site(b)
	b.merge(more, true)
	return b


## A building on its way up, at any point of the work.
func site(owner: String, kind: String, x: float, y: float, work: float, level := 1) -> Dictionary:
	var b: Dictionary
	if level == 1:
		b = game.structure(side(owner), kind, middle + Vector2(x, y), 0.0, false)
	else:
		b = put(owner, kind, x, y, level - 1)
		b.raising = level
	b.work = work
	side(owner).projects.append([b.id])
	return b


## A line of wall, with a gate in place of three sections around `gate`.
func wall(owner: String, from: Vector2, to: Vector2, level := 1, gate := -1) -> void:
	game.refresh(side(owner), true)
	from += middle
	to += middle
	var angle := ((to - from) * Terrain.GROUND).angle()
	var line: Array = side(owner).wall_line(from, to)
	for i in line.size():
		var at: Vector2 = line[i] - middle
		if gate >= 0 and absi(i - gate) <= 1:
			if i == gate:
				put(owner, "gate", at.x, at.y, level, {"angle": angle})
		else:
			put(owner, "wall", at.x, at.y, level, {"angle": angle})


func unit(owner: String, kind: String, x: float, y: float, more := {}) -> Dictionary:
	var u := game.spawn(side(owner), kind, middle + Vector2(x, y), 0.0 if owner == "player" else PI)
	u.merge(more, true)
	return u


## Settle the grid, the walls and what each side can see.
func open(war := false) -> void:
	if war:
		game.phase = "combat"
	for s in game.sides:
		game.refresh(s, true)
	game.fleet.discover(game)
	game.fleet.plan(game)
	game._observe()
	game.events.clear()


func hurt(record: Dictionary, health: float) -> Dictionary:
	record.hp = maxi(1, roundi(record.max_hp * health))
	return record


## Sixty buildings and a hundred and fifty units to a side, face to face.
func battlefield() -> void:
	var kinds := ["power", "district", "refinery", "factory", "barracks", "cannon", "depot", "radar", "gatling", "yard", "missile", "power",
		"bunker", "shield", "barrage", "tesla", "district", "mortar", "power", "cannon"]
	for s in 2:
		var owner: String = ["player", "rival"][s]
		var way := -1 if s == 0 else 1
		for i in 60:
			var b := put(owner, "hq" if i == 27 else kinds[i % kinds.size()], way * (900 + ((i % 8) - 3.5) * 232), ((i / 8) - 3.5) * 178, 1 + i % 3)
			if i % 5 == 0:
				hurt(b, 0.28)
		for i in 150:
			var kind: String = ["tank", "rifle", "scout", "rocket", "tank", "siege", "rifle", "engineer"][i % 8]
			unit(owner, kind, way * (170.0 + (i / 25) * 66), -620 + (i % 25) * 52)
