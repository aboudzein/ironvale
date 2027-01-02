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
func site(owner: String, kind: String, x: float, y: float, work: float, level := 1, angle := 0.0) -> Dictionary:
	var b: Dictionary
	if level == 1:
		b = game.structure(side(owner), kind, middle + Vector2(x, y), angle, false)
	else:
		b = put(owner, kind, x, y, level - 1, {"angle": angle})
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


## An aircraft in the air, without a pad. Give it an order before the scene opens, or
## it looks for one.
func craft(owner: String, kind: String, x: float, y: float, more := {}) -> Dictionary:
	return unit(owner, kind, x, y, more)


## An aircraft that belongs to an Airfield, on its pad or in the air above `at`.
func based(home: Dictionary, kind: String, pad: int, at := Vector2.INF, more := {}) -> Dictionary:
	var u := game.spawn(side(home.owner), kind, game.Pads.spot(home, pad), game.Pads.heading(home))
	game.Pads.bind(u, home, pad)
	if at == Vector2.INF:
		game.Flight._park(game, u, home)
	else:
		u.pos = middle + at
	u.merge(more, true)
	return u


## One of a side's hackers at any point of an operation: a new one in a Bureau's
## seat, or the one a Field Operator brings. Place everything else first.
func hacker(from: Dictionary, op := "", target := {}, state := "idle", work := 1.0, trace := 0.0) -> Dictionary:
	var s = side(from.owner)
	var record := {}
	if from.has("order"):
		record = s.hackers.filter(func(h: Dictionary) -> bool: return h.unit == from.id)[0]
	else:
		game.Hack.create(game, s, from.id, 0)
		record = s.hackers[-1]
	record.merge({"op": op, "target": target.get("id", 0), "state": state, "work": work if op != "" else 0.0, "trace": trace}, true)
	# One who joins a scene that is already open has to be counted in.
	if target.get("powered", false) and (from.has("order") or from.working):
		game.Hack.sync(game)
	return record


## Everything this side could have explored, as late in a match.
func explore(owner: String) -> void:
	var intel = side(owner).intel
	for i in intel.coverage.size():
		intel._remembered[i] = intel.MEMORY
		intel.coverage[i] = mini(intel.coverage[i], intel.MEMORY)
	intel.full_refresh = true
	intel.revision += 1


## Put one of a Terminal's trucks on the road with its goods paid for. Open the
## scene and explore the map first. From here on it finds its own way.
func freight(terminal: Dictionary, which: int, x: float, y: float, state: String, way: String, angle := 0.0) -> Dictionary:
	var t := game.find(terminal.freight[which])
	t.rig.merge({"pos": middle + Vector2(x, y), "angle": angle, "state": state, "layout": -1,
		"cargo": float((way == "sell") == (state == "outbound")),
		"bill": {"id": terminal.id, "way": way, "amount": terminal.stats[way], "alloy": terminal.stats.lot}}, true)
	game.fleet._sync(t)
	return t


## Settle the grid, the walls and what each side can see.
func open(war := false) -> void:
	if war:
		game.phase = "combat"
	# A hacker leaves a target without power, so both grids have to stand first.
	for s in game.sides:
		game.Power.refresh(game, s)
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


## So many aircraft in the air around a place, and a third as many guns that shoot at
## them without ever bringing one down. Half of everything is hostile.
func scramble(count: int, at := Vector2.ZERO) -> void:
	for s in 2:
		for i in 6:
			put(["player", "rival"][s], "power", (-1 if s == 0 else 1) * (900 + i * 170), 1100, 3)
	for i in count / 3:
		put("player" if i % 2 else "rival", "skyguard" if i % 4 == 0 else "flak", at.x - 700 + (i % 10) * 150, at.y - 420 + (i / 10) * 800, 2)
	for i in count:
		var u := craft("player" if i % 2 else "rival", ["jet", "gunship", "jet", "drone"][i % 4], at.x - 560 + (i % 10) * 120, at.y - 300 + (i / 10) * 110)
		u.merge({"flight": "circling", "left": 3500, "post": u.pos, "retreating": true, "max_hp": 1000000, "hp": 1000000 - (i % 4) * 230000}, true)


## A fleet of both sides that sails up and down in the middle of the view and is hard to
## sink. Every kind has as many, and each ship draws its wake. Needs open sea and, before
## open(), a headquarters for each side. Returns what starts it, for after open().
func flotilla(count: int) -> Callable:
	var ships := []
	for i in count:
		var owner := "player" if i % 2 else "rival"
		var u := unit(owner, ["boat", "lander", "submarine", "frigate"][(i / 2) % 4], -560 + (i % 8) * 160, -300 + (i / 8) * 150,
			{"max_hp": 1000000, "hp": 1000000 - (i % 4) * 230000})
		if u.kind == "submarine":
			u.merge({"hidden": false, "shown": 1000000}, true)
		ships.append(u)
	return func() -> void:
		for i in ships.size():
			var way := Vector2(900 if i % 16 < 8 else -900, 120)
			side(ships[i].owner).patrol([ships[i].id], ships[i].pos + way, ships[i].pos - way)


# Strategic weapons ------------------------------------------------------------

## A missile in the air with so many ticks left, without the Silo it came from. `seen` is
## whether the other side saw it leave. Only a war moves it.
func launch(owner: String, from: Vector2, to: Vector2, seen := true, left := 720) -> int:
	var id: int = game._next_id
	game._next_id += 1
	game.strategic.launches.append({"side": owner, "id": id, "to": to, "from": from, "left": left, "seen": seen, "kind": "silo", "level": 1})
	return id


## A shield that stands for so many seconds, over a place or over these units.
func shield(owner: String, pos: Vector2, lasts: float, ids := [], id := 9001) -> int:
	game.strategic.shields.append({"side": owner, "id": id, "pos": pos, "radius": 350.0, "left": roundi(lasts * 60.0), "ids": ids})
	game.event(side(owner), "dome", {"id": id, "pos": pos, "lasts": lasts})
	return id


## What a station of the player's looks at. Without a radius it is the whole map.
func scan(pos: Vector2, lasts: float, radius := 450.0, id := 9002) -> int:
	game.strategic.sweeps.append({"side": "player", "id": id, "pos": pos, "radius": radius, "left": roundi(lasts * 60.0)})
	game.player.intel.satellite(game.player)
	game._observe()
	game.event(game.player, "scan", {"id": id, "pos": pos, "lasts": lasts})
	return id
