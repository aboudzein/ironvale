extends RefCounted
## A Skirmish that stands still. It answers every field and command the 0.11
## contract lists for the screen, with a believable base on Highland Reach, so
## the console can be drawn and tested without the real simulation.
##
## Scenes: "opening" is the first minute, "base" a busy war with 30 buildings,
## "blackout" the same base after losing its plants, "poor" the same with an
## empty bank. `complete` adds every building and unit planned after 0.11.
const Roster = preload("res://tests/support/roster.gd")
const Recon = preload("res://game/recon.gd")
const Terrain = preload("res://game/terrain.gd")
const NOWHERE := Vector2(-1, -1)
const UNION := Vector2(9030, 1700)
const BASE := [
	["hq", 2, 0, 0], ["power", 3, -330, -150], ["power", 2, -500, 60], ["power", 1, -330, 250], ["power", 1, -660, -110],
	["refinery", 2, 420, 170], ["refinery", 1, -520, -460], ["district", 2, 300, -250], ["district", 1, 80, -330],
	["district", 1, -140, -380], ["district", 1, 470, -80], ["yard", 1, 130, 300], ["yard", 1, -160, 260], ["barracks", 2, 620, -240],
	["barracks", 3, 760, 60], ["factory", 2, 560, 330], ["radar", 1, -90, 420], ["cannon", 2, 900, -330],
	["cannon", 1, 960, -60], ["cannon", 1, 930, 230], ["gatling", 1, 860, 420], ["gatling", 1, 1010, 90],
	["missile", 1, 690, 560], ["tesla", 1, 820, -170], ["barrage", 1, 430, 560], ["mortar", 1, 250, 480],
	["shield", 2, 700, 230], ["bunker", 2, 1060, -210], ["depot", 1, 280, 90], ["gate", 1, 1150, 0], ["cannon", 1, -880, 80],
]
## Kinds that arrive after 0.11, so a complete roster has some of each to show.
const MORE := [["lab", 1, -760, 330], ["airfield", 2, -560, 520], ["shipyard", 1, -860, -330], ["bureau", 1, -300, -620], ["satellite", 1, -980, -120]]


class Orders extends RefCounted:
	const GROUPS := ["research", "hackers", "trade", "production", "radar", "shields", "guns"]
	var owner
	var state := {
		"enabled": true, "reserve": 300, "alloy": 10, "priority": "city", "targets": {}, "levels": {},
		"rebuild": true, "repair": true, "replace": false, "fill": true, "retreat": 40,
		"marked": [], "cuts": GROUPS.duplicate(), "plans": 2, "rally": Vector2(6500, 3700), "last": "Queued Tank    −450 credits    −6 alloy",
	}

	func report() -> Dictionary:
		var data := state.duplicate(true)
		var side = owner.get_ref()
		var g = side.game
		data.merge({"active": {}, "queued": {}, "sites": {}})
		for u in g.units:
			if u.owner == side.id:
				data.active[u.kind] = data.active.get(u.kind, 0) + 1
		for b in g.structures:
			if b.owner != side.id:
				continue
			data.sites[b.kind] = data.sites.get(b.kind, 0) + 1
			for kind in b.queue:
				data.queued[kind] = data.queued.get(kind, 0) + 1
		data.reason = "Saving 240 more credits for Radar Station" if data.enabled else "Spending paused. Paid orders still finish."
		return data

	func change(key: String) -> String:
		var parts := key.split("/")
		var what := parts[1]
		var which := parts[2] if parts.size() > 2 else ""
		match what:
			"toggle": state.enabled = not state.enabled
			"rebuild", "repair", "replace", "fill": state[what] = not state[what]
			"priority": state.priority = which
			"tier": state.levels[which] = int(parts[3])
			"undo": state.plans = maxi(0, state.plans - 1)
			"clear_rally": state.rally = NOWHERE
			"cut":
				var at: int = state.cuts.find(which)
				var to := clampi(at + (-1 if parts[3] == "up" else 1), 0, state.cuts.size() - 1)
				state.cuts.remove_at(at)
				state.cuts.insert(to, which)
			"more", "less":
				var step := 1 if what == "more" else -1
				match which:
					"reserve": state.reserve = clampi(state.reserve + step * 100, 0, 10000)
					"alloy": state.alloy = clampi(state.alloy + step * 5, 0, 500)
					"retreat": state.retreat = clampi(state.retreat + step * 5, 0, 80)
					_: state.targets[which] = clampi(state.targets.get(which, 0) + step, 0, 99)
			"preset": state.enabled = true
			_: return "Unknown standing order"
		return ""


class Party extends RefCounted:
	var _game: WeakRef
	var game:
		get: return _game.get_ref()
	var id := ""
	var name := ""
	var hq := 0
	var credits := 4820
	var alloy := 64
	var supply := 0
	var demand := 0
	var dark := []
	var crew_used := 0
	var crew_total := 0
	var builders_used := 0
	var builders_total := 0
	var earned := 21460
	var per_minute := 0
	var rate := 1.0
	var size := 0
	var orders := Orders.new()
	## Not in the contract yet. The console copes without them.
	var strike_ticks := 0
	var lost := {}
	## Every accepted command, for tests that press buttons.
	var log := []

	func _init(g, side: String, title: String) -> void:
		_game = weakref(g)
		id = side
		name = title
		orders.owner = weakref(self)

	func _do(command: Array) -> String:
		log.append(command)
		return ""

	func missing(kind: String) -> Array:
		var needs: Array = game.book.spec(kind).get("needs", []).duplicate()
		for b in game.structures:
			if b.owner == id and b.ready:
				needs.erase(b.kind)
		return needs

	func waiting(site: int) -> String:
		return game.find(site).get("why", "")

	func problem(kind: String, _pos: Vector2, _angle := 0.0) -> String:
		var needs := missing(kind)
		if not needs.is_empty():
			return "Requires " + game.book.spec(needs[0]).name
		if builders_used >= builders_total:
			return "All construction crews are busy"
		return "Insufficient credits" if credits < game.book.price(kind) else ""

	func place(kind: String, pos: Vector2, angle := 0.0) -> String:
		var error := problem(kind, pos, angle)
		return error if error != "" else _do(["place", kind, pos, angle])

	func wall_line(from: Vector2, to: Vector2) -> Array: return [from, to]
	func place_wall(from: Vector2, to: Vector2) -> String: return _do(["place_wall", from, to])
	func upgrade(site: int) -> String: return _do(["upgrade", site])
	func cancel(site: int) -> String: return _do(["cancel", site])
	func sell(site: int) -> String: return _do(["sell", site])
	func rebuild(ruin: int) -> String: return _do(["rebuild", ruin])
	func repair(site: int) -> String: return _do(["repair", site])
	func train(site: int, unit: String) -> String: return _do(["train", site, unit])
	func untrain(site: int) -> String: return _do(["untrain", site])
	func rally(site: int, pos: Vector2) -> String: return _do(["rally", site, pos])
	func move(ids: Array, pos: Vector2) -> String: return _do(["move", ids, pos])
	func attack(ids: Array, target: int) -> String: return _do(["attack", ids, target])
	func guard(ids: Array, pos: Vector2) -> String: return _do(["guard", ids, pos])
	func hold(ids: Array) -> String: return _do(["hold", ids])
	func enter(ids: Array, bunker: int) -> String: return _do(["enter", ids, bunker])
	func leave(bunker: int) -> String: return _do(["leave", bunker])
	func mend(ids: Array, target: int) -> String: return _do(["mend", ids, target])
	func capture(ids: Array, target: int) -> String: return _do(["capture", ids, target])
	func refit(unit: int) -> String: return _do(["refit", unit])

	func refit_cost(unit: int) -> Dictionary:
		var u: Dictionary = game.find(unit)
		var spec: Dictionary = game.roster.spec(u.kind)
		var part := 0.5 if u.level == 1 else 1.0
		return {"credits": ceili(spec.price * part), "alloy": ceili(spec.alloy * part), "seconds": 4}
	func declare_war() -> String: return _do(["declare_war"])
	func strike(pos: Vector2) -> String: return _do(["strike", pos])

	func switch(site: int) -> String:
		var b: Dictionary = game.find(site)
		b.on = not b.on
		game.refresh()
		return _do(["switch", site])


const Combat := {"STRIKE_RADIUS": 190.0}
var mode := "skirmish"
var phase := "prep"
var time := 0.0
var config := {"seed": 7, "rival_size": "medium", "style": "armor", "outpost": true}
var book
var roster
var player: Party
var rival: Party
var structures := []
var units := []
var ruins := []
var trucks := []
var shots := []
var events := []
var intel := Recon.new()
var scouted := {}
var claimed := []
var outposts := [0]
var _ids := 0


func _init(scene := "base", complete := false) -> void:
	book = Roster.structures(complete)
	roster = Roster.units(complete)
	player = Party.new(self, "player", "Vale Command")
	rival = Party.new(self, "rival", "Cinder Union")
	for kind in book.ids():
		player.orders.state.levels[kind] = 3 if kind in ["refinery", "power"] else (2 if kind in ["district", "barracks", "cannon"] else 1)
	for i in roster.ids().size():
		if roster.spec(roster.ids()[i]).price > 0:
			player.orders.state.targets[roster.ids()[i]] = [0, 4, 2, 1, 2, 6, 0, 1][i % 8]
	if scene == "opening":
		_opening()
	else:
		_base(complete)
	_union()
	refresh()
	match scene:
		"blackout":
			for b in structures.duplicate():
				if b.owner == "player" and b.kind == "power" and b.level != 2:
					collapse(b)
			refresh()
		"poor":
			player.credits = 120
			player.alloy = 1
	_scout()


func update(_dt: float) -> void:
	pass


func find(id: int) -> Dictionary:
	for thing in structures + units:
		if thing.id == id:
			return thing
	return {}


func sees(pos: Vector2) -> bool:
	return intel.visible(pos)


func detected(pos: Vector2) -> bool:
	return sees(pos) or structures.any(func(b): return b.owner == "player" and b.kind == "radar" and b.working and Terrain.distance(b.pos, pos) < b.stats.range)


func of(kind: String, owner := "player") -> Dictionary:
	for thing in structures + units:
		if thing.kind == kind and thing.owner == owner:
			return thing
	return {}


func player_units() -> Array:
	return units.filter(func(u): return u.owner == "player").map(func(u): return u.id)


func build(side: Party, kind: String, level: int, pos: Vector2) -> Dictionary:
	_ids += 1
	var stats: Dictionary = book.stats(kind, level)
	var b := {
		"id": _ids, "kind": kind, "owner": side.id, "pos": pos, "angle": 0.0, "radius": book.spec(kind).radius, "level": level,
		"hp": stats.health, "max_hp": stats.health, "ready": true, "work": 1.0, "raising": 0, "on": true, "powered": true,
		"working": true, "why": "", "stats": stats, "jobs": book.spec(kind).jobs, "cooldown": 0.0, "charge": stats.shield, "queue": [], "progress": range(stats.get("lines", 0)).map(func(_i): return 0.0), "spent": book.price(kind),
		"garrison": [], "links": [], "open": 0.0, "rally": NOWHERE, "mending": false, "style": "vale" if side == player else "cinder",
	}
	structures.append(b)
	if kind == "hq":
		side.hq = b.id
	return b


## A new site, or an upgrade when the building is already there.
func raise(b: Dictionary, level: int, work: float) -> void:
	b.ready = level > 1
	b.raising = level
	b.work = work
	b.hp = roundi(b.max_hp * work) if level == 1 else b.hp
	b.why = "Under construction" if level == 1 else ""


func spawn(side: Party, kind: String, pos: Vector2, level := 1) -> Dictionary:
	_ids += 1
	var s: Dictionary = roster.stats(kind, level)
	var u := {
		"id": _ids, "kind": kind, "owner": side.id, "layer": s.layer, "pos": pos, "angle": 0.0, "aim": 0.0, "hp": s.health,
		"max_hp": s.health, "level": level, "moving": false, "path": [], "destination": NOWHERE,
		"order": {"type": "hold", "target": 0, "pos": NOWHERE}, "post": pos, "inside": 0, "refitting": false, "refit_progress": 0.0,
		"mending": false, "retreating": false,
	}
	u.merge(s)
	units.append(u)
	return u


func collapse(b: Dictionary) -> void:
	structures.erase(b)
	ruins.append({"id": b.id, "kind": b.kind, "owner": b.owner, "pos": b.pos, "radius": b.radius, "angle": 0.0, "level": b.level, "at": time})
	alert("lost", b)


func alert(kind: String, thing: Dictionary) -> void:
	events.append({"type": "alert", "side": "player", "kind": kind, "id": thing.id, "pos": thing.pos})


## The grid, the crews and the bill, worked out the way the contract describes.
func refresh() -> void:
	for side: Party in [player, rival]:
		side.supply = 0
		side.demand = 0
		side.dark = []
		side.crew_total = 0
		side.crew_used = 0
		side.builders_used = 0
		side.builders_total = 0
		side.size = 0
		var mine := structures.filter(func(b): return b.owner == side.id)
		for b in mine:
			b.powered = true
			side.size += int(b.kind not in ["wall", "gate"])
			if b.ready and b.on:
				side.supply += maxi(0, -b.stats.power)
				side.demand += maxi(0, b.stats.power)
		var over := side.demand - side.supply
		for group in [["lab"], ["bureau"], ["freight"], ["barracks", "factory", "yard", "depot", "refinery", "district"], ["radar"], ["shield"], ["mortar", "missile", "tesla", "barrage", "cannon", "gatling"]]:
			for b in mine:
				if over > 0 and b.kind in group and b.on and b.ready:
					b.powered = false
					side.dark.append(b.id)
					over -= b.stats.power
		side.builders_total = mini(3, side.builders_total)
		side.per_minute = 0
		for b in mine:
			b.working = b.ready and b.on and b.powered
			if b.ready and not b.working:
				b.why = "Low power" if b.on else "Switched off"
			if b.working:
				side.crew_total += b.stats.get("crew", 0)
				side.builders_total = mini(3, side.builders_total + b.stats.get("builders", 0))
				side.per_minute += b.stats.get("income", 0)
				if b.kind == "refinery":
					side.per_minute += b.stats.load * 5
			for kind in b.queue:
				side.crew_used += roster.spec(kind).crew
		side.builders_used = mini(side.builders_total, mine.filter(func(b): return b.raising > 0).size())
		for u in units:
			side.crew_used += u.crew if u.owner == side.id else 0


func _place(side: Party, rows: Array, origin: Vector2, turn := 1.0) -> void:
	for row in rows:
		if not book.spec(row[0]).is_empty():
			build(side, row[0], row[1], origin + Vector2(row[2], row[3]) * turn)


func _opening() -> void:
	var home: Vector2 = Terrain.START[0]
	player.credits = 850
	player.alloy = 12
	player.earned = 0
	player.orders.state.enabled = false
	for kind in player.orders.state.targets:
		player.orders.state.targets[kind] = 0
	for kind in player.orders.state.levels:
		player.orders.state.levels[kind] = 1
	player.orders.state.merge({"plans": 0, "rally": NOWHERE, "last": ""}, true)
	_place(player, [["hq", 1, 0, 0]], home)
	for i in 4:
		build(player, ["cannon", "tesla", "power", "refinery"][i], 1, Terrain.START[i + 1])
	spawn(player, "vanguard", Terrain.TANK_START)
	_trucks()


func _trucks() -> void:
	for b in structures:
		if b.kind == "refinery":
			_ids += 1
			var states := ["outbound", "returning", "loading", "unloading"]
			var i := trucks.size()
			trucks.append({"id": _ids, "owner": b.owner, "home": b.id, "pos": b.pos + Vector2(160, 90), "angle": 0.4, "level": b.level,
				"hp": 200, "max_hp": 200, "state": states[i % 4], "progress": 0.4, "cargo": [0.0, 1.0, 0.6, 0.3][i % 4], "dock": b.pos, "ore": Terrain.ORE[i]})


func _base(complete: bool) -> void:
	var home: Vector2 = Terrain.START[0]
	phase = "combat"
	time = 742.0
	_place(player, BASE, home)
	if complete:
		_place(player, MORE, home)
	for i in 6:
		var section := build(player, "wall", 1 + i % 2, home + Vector2(1150, -330 + i * 52))
		section.hp = roundi(section.max_hp * (1.0 - i * 0.13))
	# Two new sites and one upgrade share the crews.
	raise(build(player, "missile", 1, home + Vector2(1010, -430)), 1, 0.35)
	raise(build(player, "district", 1, home + Vector2(-260, 560)), 1, 0.72)
	raise(of("factory"), 3, 0.48)
	var waiting := build(player, "cannon", 1, home + Vector2(-980, -260))
	raise(waiting, 1, 0.0)
	waiting.hp = 60
	waiting.why = "Waiting for a construction crew"
	var works := of("factory")
	works.queue = ["tank", "tank", "scout"]
	works.progress = [0.61]
	works.rally = home + Vector2(800, 200)
	var hall: Dictionary = structures.filter(func(b): return b.kind == "barracks")[1]
	hall.queue = ["rifle", "engineer", "rocket", "rifle"]
	hall.progress = [0.28, 0.83]
	for pair in [["refinery", 0.42], ["shield", 0.81], ["bunker", 0.55], ["barracks", 0.9], ["tesla", 0.24]]:
		var b := of(pair[0])
		b.hp = roundi(b.max_hp * pair[1])
	of("refinery").mending = true
	of("shield").charge = 1
	var army := ["rifle", "rifle", "rifle", "rocket", "rocket", "engineer", "scout", "scout", "tank", "tank", "tank", "tank", "siege"]
	if complete:
		army.append_array(["flaktrack", "drone", "jet", "gunship", "patrol", "operator"])
	spawn(player, "vanguard", home + Vector2(1240, 40), 2)
	for i in army.size():
		var u := spawn(player, army[i], home + Vector2(1200 + (i % 4) * 90, -150 + floori(i / 4.0) * 90), 1 + int(i % 5 == 4))
		u.hp = roundi(u.max_hp * [1.0, 0.82, 0.55, 1.0, 0.37][i % 5])
	for u in units.slice(1, 3):
		u.inside = of("bunker").id
		of("bunker").garrison.append(u.id)
	var tank := of("tank")
	tank.order = {"type": "guard", "target": 0, "pos": tank.pos}
	_trucks()
	player.strike_ticks = 1510
	player.lost = {"scout": 3, "tank": 2, "rifle": 4, "cannon": 1, "truck": 1}
	rival.lost = {"scout": 6, "tank": 5, "rifle": 2, "barracks": 1}


func _union() -> void:
	var there: Vector2 = UNION
	_place(rival, [["hq", 1, 0, 0], ["power", 1, 330, -120], ["refinery", 1, 420, 230], ["barracks", 1, -300, -260],
		["factory", 2, -380, 180], ["cannon", 1, -640, 60], ["gatling", 1, -560, -200], ["cannon", 1, -470, 420]], there)
	if phase == "combat":
		for i in 5:
			var u := spawn(rival, ["tank", "tank", "rifle", "scout", "siege"][i], Terrain.START[0] + Vector2(1480 + i * 70, -240 + i * 60))
			u.hp = roundi(u.max_hp * 0.7)
		for kind in ["factory", "cannon", "hq"]:
			var b := of(kind, "rival")
			scouted[b.id] = b.duplicate(true)


## Recon still speaks of sprites, so hand it a copy it understands.
func _scout() -> void:
	var seen := []
	for b in structures:
		if b.owner == "player" and b.ready:
			seen.append({"sprite": "radar", "kind": b.kind, "pos": b.pos, "level": b.level, "stats": {"range": 0}})
	var eyes := units.filter(func(u): return u.owner == "player")
	intel.rebuild(seen, outposts, eyes[0].pos, eyes.slice(1))
