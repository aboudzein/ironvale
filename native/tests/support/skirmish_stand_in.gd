extends RefCounted
## A Skirmish that stands still. It answers every field and command the contracts
## from 0.11 to 0.14 list for the screen, with a believable base on Highland
## Reach, so the console can be drawn and tested without the real simulation.
##
## Scenes: "opening" is the first minute, "base" a busy war with 30 buildings,
## "blackout" the same base after losing its plants, "poor" the same with an
## empty bank, "signals" the base with a Bureau, a Lab, a Terminal and hackers
## at work on both sides, "air" the base with two Airfields, a wing in every
## state of flight and guns that aim up, "sea" the base with a harbor, ships, a
## landing and a hidden enemy, "arsenal" the base with a Reactor, a Silo and the rest
## of the third tier on both sides. `complete` builds some of everything at a coast.
##
## Only "sea" and the complete roster lie at a coast. `coast()` puts a sea into the
## map or takes it away. Everything that belongs to it is in the books either way.
const Roster = preload("res://tests/support/roster.gd")
const Operations = preload("res://game/catalogs/operations.gd")
const Projects = preload("res://game/catalogs/projects.gd")
const Recon = preload("res://game/recon.gd")
const Terrain = preload("res://game/terrain.gd")
const Pads = preload("res://game/skirmish/jobs/pads.gd")
const Refit = preload("res://game/skirmish/refit.gd")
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
const MORE := [["lab", 1, -760, 330], ["bureau", 1, -300, -620], ["satellite", 1, -980, -120], ["interceptor", 1, -560, 560]]
## What stands at the water, and a sea for it south of the first start.
const HARBOR := [["shipyard", 3, -200, 1400], ["offshore", 2, 500, 2050], ["offshore", 1, -900, 2250], ["coastal", 2, 700, 1290],
	["power", 3, -900, 420], ["power", 3, -1050, 300], ["power", 3, -900, -420], ["district", 3, -700, -600], ["district", 3, -860, -560]]
const SEA := [[-300, 4870], [2400, 4790], [4700, 4830], [5600, 4770], [6600, 4760], [8800, 4880], [11800, 4800], [11800, 7980], [-300, 7980]]
const DEPOSITS := [[6090, 5210], [5160, 5340], [3900, 5500], [8100, 5600], [7000, 6400]]
## The third tier and what it needs, far enough apart that one blast isn't the end.
const ARSENAL := [["lab", 3, -760, 330], ["reactor", 2, -1500, 200], ["satellite", 2, -1180, -380], ["silo", 2, -1060, 760], ["bastion", 1, 120, -700],
	["interceptor", 2, -240, 640], ["interceptor", 1, 980, -620]]
const SIGNALS := [["bureau", 3, -300, -620], ["lab", 2, -760, 330], ["freight", 2, -560, 620], ["veil", 1, -60, -520], ["power", 3, -900, 420], ["power", 3, -1050, 300]]

const WING := [["airfield", 3, -620, 760], ["airfield", 1, -1020, 620], ["flak", 2, 1080, 340], ["skyguard", 2, 200, -520], ["skyguard", 1, 980, -560],
	["power", 3, -900, 420], ["power", 3, -1050, 300], ["power", 3, -900, -420], ["district", 3, -700, -600], ["district", 3, -860, -560]]


class Orders extends RefCounted:
	const GROUPS := ["research", "hackers", "trade", "production", "radar", "shields", "guns"]
	var owner
	var state := {
		"enabled": true, "reserve": 300, "alloy": 10, "priority": "city", "targets": {}, "levels": {},
		"rebuild": true, "repair": true, "replace": false, "fill": true, "retreat": 40,
		"hackers": 2, "watch": true, "guard": true, "strike": false, "siphon": 1500, "stock": [40, 200], "projects": ["mining", "ghost"],
		"watch_at": Vector2(7600, 2400), "marks": [], "cover": 2, "rigs": 2, "scan": "hq", "dome": "both",
		"marked": [], "cuts": GROUPS.duplicate(), "plans": 2, "rally": Vector2(6500, 3700), "last": "Queued Tank    −450 credits    −6 alloy",
	}

	var marks: Array:
		get: return state.marks
	var enabled: bool:
		get: return state.enabled
	var retreat: int:
		get: return state.retreat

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
		data.notes = {
			"hackers": "Waiting for a Signals Bureau", "watch": "Inside Headquarters", "guard": "Waiting for a free hacker",
			"strike": "", "siphon": "Bank is above the limit", "stock": "Selling above 200", "projects": "Saving for Ghost Protocols",
			"air_watch": "A drone is on its way", "marks": "Two jets on their way", "cover": "2 armed jets stay home",
			"rigs": "Waiting for a free crew",
			"scan": "Next scan in 42 s", "dome": "Waiting for an attack",
		}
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
			"watch_at": state.watch_at = NOWHERE
			"cover": state.cover = clampi(int(which), 0, 6)
			"rigs": state.rigs = clampi(int(which), 0, Terrain.DEPOSITS.size())
			"scan", "dome":
				if which not in {"scan": ["off", "hq", "attack"], "dome": ["off", "hq", "army", "both"]}[what]:
					return "Unknown standing order"
				state[what] = which
			"mark":
				if int(which) in state.marks:
					state.marks.erase(int(which))
				else:
					state.marks.append(int(which))
			"hack":
				match which:
					"watch", "guard", "strike": state[which] = not state[which]
					"siphon": state.siphon = clampi(int(parts[3]), 0, 5000)
					"count": state.hackers = clampi(int(parts[3]), 0, 12)
			"stock":
				var to := clampi(int(parts[3]), 0, 500)
				if which == "low" and to > state.stock[1] - 10 or which == "high" and to < state.stock[0] + 10:
					return "Keep 10 alloy between the two"
				state.stock[0 if which == "low" else 1] = to
			"project":
				if which in state.projects:
					state.projects.erase(which)
				else:
					state.projects.append(which)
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
	var lost := {}
	## The sites with a crew at work.
	var active := []
	var hackers := []
	var researched := []
	var flows := {"siphoned": 0, "stolen": 0, "sold": 0, "bought": 0}
	## What a connected investigator reads, until a test says otherwise.
	var intercept := {}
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

	func problem(kind: String, _pos: Vector2, _angle := 0.0, _preview := false) -> String:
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

	func patrol(ids: Array, from: Vector2, to: Vector2) -> String: return _do(["patrol", ids, from, to])
	func home(ids: Array) -> String: return _do(["home", ids])

	func mark(target: int) -> String:
		orders.state.marks.append(target)
		return _do(["mark", target])

	func unmark(target: int) -> String:
		orders.state.marks.erase(target)
		return _do(["unmark", target])

	func watch_over(pos: Vector2) -> String:
		orders.state.watch_at = pos
		return _do(["watch_over", pos])

	func armed_in(aircraft) -> int:
		var u: Dictionary = game.find(aircraft) if aircraft is int else aircraft
		if u.get("flight") != "parked":
			return -1
		if u.arms >= 1.0:
			return 0
		var field: Dictionary = game.find(u.home)
		return ceili((u.cooldown if u.kind == "jet" else (1.0 - u.arms) * u.arm) - 1e-9) if field.get("working", false) and not field.spell.has("lock") else -1

	func load(craft: int, ids: Array) -> String: return _do(["load", craft, ids])
	func unload(craft: int, pos: Vector2) -> String: return _do(["unload", craft, pos])

	## Free places for a rig that the player has seen.
	func offshore_deposits() -> Array:
		return range(mini(4, Terrain.DEPOSITS.size())).filter(func(i): return not game.structures.any(func(b): return b.pos.distance_to(Terrain.DEPOSITS[i]) < 120))

	func in_reach(unit: int) -> int:
		var u: Dictionary = game.find(unit)
		if u.is_empty():
			return 0
		var found: Array = game.structures.filter(func(b): return b.owner != id and Terrain.distance(b.pos, u.pos) < u.range + b.radius)
		return found[0].id if found else 0

	# --- Strategic weapons. Checks and questions as the contract for 0.15 has them.

	# The reasons are in the words of the rules, so that their length is true too.
	func _still(b: Dictionary) -> String:
		return b.why if b.why != "" else ("" if b.working else "Low power")

	func scannable(station: int, _pos: Vector2) -> String:
		var b: Dictionary = game.find(station)
		var why := _still(b)
		return why if why != "" else ("Recharging for %d seconds" % ceili(b.ready_in / 60.0) if b.ready_in else "")

	func fireable(silo: int, _pos: Vector2) -> String:
		if game.phase != "combat":
			return "Wait for the ceasefire to end"
		var b: Dictionary = game.find(silo)
		var why := _still(b)
		return why if why != "" else ("Missile under construction" if b.clock else "")

	func protectable(projector: int, pos: Vector2, _ids := []) -> String:
		var why := scannable(projector, pos)
		if why == "" and Terrain.distance(pos, game.find(projector).pos) > game.find(projector).stats.away:
			return "Out of projector range"
		return why if why != "" or game.sees(pos) else "Scout the shield location first"

	func scan(station: int, pos: Vector2) -> String: return _do(["scan", station, pos])
	func fire_silo(silo: int, pos: Vector2) -> String: return _do(["fire_silo", silo, pos])
	func protect(projector: int, pos: Vector2, ids := []) -> String: return _do(["protect", projector, pos, ids])
	func ration(battery: int, on: bool) -> String:
		game.find(battery).ration = on
		return _do(["ration", battery, on])

	## Every Silo on the map. Where the enemy's stands only if it was scouted.
	func countdowns() -> Array:
		return game.structures.filter(func(b): return b.ready and b.jobs.has("silo")).map(func(b):
			var row := {"id": b.id, "side": b.owner, "left": b.clock, "runs": b.clock > 0 and b.working and b.paid and game.phase == "combat"}
			if b.owner == id or game.scouted.has(b.id):
				row.pos = b.pos
			return row)

	func missiles() -> Array: return game.missiles
	func scans() -> Array: return game.scans
	func domes() -> Array: return game.domes

	func caught(pos: Vector2, reach: float) -> Array:
		return game.structures.filter(func(b): return b.owner == id and Terrain.distance(b.pos, pos) <= reach).map(func(b): return b.id)

	func strike_ready() -> String:
		if game.phase == "prep":
			return "Declare war first"
		var times: Array = game.units.filter(func(u): return u.owner == id and u.kind == "jet" and not Pads.below_line(self, u)).map(armed_in).filter(func(left): return left >= 0)
		times.sort()
		if times.size() < 2:
			return "Needs two jets on their pads"
		return "Jets armed in %d s" % times[1] if times[1] else ""

	func refit_cost(unit: int) -> Dictionary:
		return Refit.cost(game.find(unit))
	func declare_war() -> String: return _do(["declare_war"])
	func strike(pos: Vector2) -> String: return _do(["strike", pos])

	func seats(bureau: int) -> Array:
		return hackers.filter(func(each): return each.seat == bureau)

	func recruit(bureau: int) -> String:
		var b: Dictionary = game.find(bureau)
		if seats(bureau).size() >= b.stats.seats:
			return "No free seats"
		if credits < 300:
			return "Insufficient credits"
		game.hacker(self, bureau)
		return _do(["recruit", bureau])

	func dismiss(id: int) -> String:
		hackers = hackers.filter(func(each): return each.id != id)
		return _do(["dismiss", id])

	func _one(id: int) -> Dictionary:
		for each in hackers:
			if each.id == id:
				return each
		return {}

	func hack(id: int, op: String, target: int) -> String:
		var error := hackable(id, op, target)
		if error != "":
			return error
		_one(id).merge({"op": op, "target": target, "state": "connected" if op == "defend" else "breaking", "work": 0.0}, true)
		return _do(["hack", id, op, target])

	func unhack(id: int) -> String:
		_one(id).merge({"op": "", "target": 0, "state": "idle", "work": 0.0}, true)
		return _do(["unhack", id])

	func hackable(id: int, op: String, target: int) -> String:
		var each := _one(id)
		var rules: Dictionary = Operations.spec(op)
		if each.state == "cut":
			return "Cut off for %d more seconds" % ceili(each.rest / 60.0)
		if game.phase == "prep" and not rules.peace:
			return "Only after war is declared"
		if each.seat and not game.find(each.seat).working:
			return "The Bureau has no power"
		if each.unit and game.find(each.unit).moving:
			return "Stand still to connect"
		if each.op != "":
			return "Already connected there" if each.op == op and each.target == target else "Leave the current operation first"
		if op == "defend":
			return "Already defending the base" if hackers.any(func(other): return other.op == "defend") else ""
		if target == 0:
			return ""
		if not game.scouted.has(target):
			return "Scout this building first"
		var b: Dictionary = game.scouted[target]
		if not rules.on.is_empty() and not rules.on.any(func(job): return b.jobs.has(job)):
			return rules.text
		if not game.reachable:
			return "Out of reach"
		if hackers.any(func(other): return other.op == op and other.target == target):
			return "Already connected there"
		return ""

	func due(id: int) -> int:
		var each := _one(id)
		var rules: Dictionary = Operations.spec(each.get("op", ""))
		match each.get("state", ""):
			"breaking": return ceili(rules.break_in * (1.0 - each.work))
			"connected": return ceili(rules.trace * (1.0 - each.trace)) if rules.trace else -1
		return -1

	func reading(id: int) -> Dictionary:
		var each := _one(id)
		if each.get("op") != "investigate" or each.state != "connected":
			return {}
		var b: Dictionary = game.find(each.target)
		var foe = game.rival if self == game.player else game.player
		return {"kind": b.kind, "level": b.level, "hp": b.hp, "max_hp": b.max_hp, "working": b.working, "why": b.why, "queue": b.queue, "progress": b.progress,
			"credits": foe.credits, "alloy": foe.alloy, "supply": foe.supply, "demand": foe.demand, "attack": intercept}

	func boost(project: String) -> float:
		return Projects.spec(project).factor if project in researched else 1.0

	func researchable(lab: int, project: String) -> String:
		var b: Dictionary = game.find(lab)
		var rules: Dictionary = Projects.spec(project)
		if project in researched:
			return "Already researched"
		for other in game.structures:
			if other.id != lab and other.owner == id and other.project == project:
				return "Another Lab is working on it"
		if b.level < rules.level:
			return "Requires level %d" % rules.level
		if b.finished.any(func(done): return Projects.spec(done).level == rules.level):
			return "Takes a second Lab"
		if b.project != "":
			return "This Lab is busy"
		if not b.working:
			return b.why
		return "Insufficient credits" if credits < rules.price else ""

	func research(lab: int, project: String) -> String:
		var error := researchable(lab, project)
		if error == "":
			game.find(lab).merge({"project": project, "research": 0.0}, true)
		return error if error != "" else _do(["research", lab, project])

	func abandon(lab: int) -> String:
		game.find(lab).merge({"project": "", "research": 0.0}, true)
		return _do(["abandon", lab])

	func trade(terminal: int, mode: String) -> String:
		game.find(terminal).trade = mode
		return _do(["trade", terminal, mode])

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
## Whether the Union's buildings lie within reach of every hacker.
var reachable := true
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
## What is in the air, what is looked at and what is protected right now.
var missiles := []
var scans := []
var domes := []
var _ids := 0


## The same map with a sea or without one. Ships and harbors belong to the first kind.
static func coast(on: bool) -> void:
	var now: Dictionary = Terrain.current
	if on == Terrain.coastal:
		return
	if not on:
		Terrain.use_map(_inland)
		return
	_inland = now
	var data: Dictionary = now.duplicate()
	data.digest = str(now.digest) + " with a sea"
	data.sea = [Terrain._points(SEA)]
	data.deposits = Terrain._points(DEPOSITS)
	Terrain.use_map(data)


static var _inland := {}


func _init(scene := "base", complete := false, sea := complete or scene == "sea") -> void:
	coast(sea)
	book = Roster.structures()
	roster = Roster.units()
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
		"signals":
			_signals()
		"air":
			_air()
		"sea":
			_harbor()
		"arsenal":
			_arsenal()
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


## Whether the player may know of a record as it is now.
func shows(record: Dictionary) -> bool:
	return record.owner == player.id or sees(record.pos) and not record.get("hidden", false)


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
		"breaches": [], "spell": {}, "project": "", "research": 0.0, "finished": [], "trade": "hold", "freight": [], "wait": "",
	}
	if stats.has("pads"):
		b.merge({"pads": range(stats.pads).map(func(_i): return 0), "booked": []})
	if stats.has("rounds"):
		b.rounds = stats.rounds
	if b.jobs.has("dock"):
		b.dock = []
	if b.jobs.has("silo"):
		b.merge({"clock": int(stats.build * 60), "paid": true})
	if b.jobs.has("scan") or b.jobs.has("bastion"):
		b.ready_in = 0
	if b.jobs.has("intercept"):
		b.ration = true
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
	player.active.append(b)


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
	if s.layer == "air":
		u.merge({"home": 0, "pad": -1, "flight": "flying", "arms": 1.0, "height": 1.0, "left": 0, "run": {}, "cooldown": 0.0, "why": ""})
	elif s.layer == "sea":
		u.merge({"why": "", "cooldown": 0.0})
		if s.weapon == "torpedo":
			u.merge({"hidden": true, "shown": 0, "heard": false})
		if s.has("hold"):
			u.aboard = []
	units.append(u)
	return u


## An aircraft on its pad, or away from it with `flight` and an order in `more`.
func base(u: Dictionary, field: Dictionary, pad: int, more := {}) -> Dictionary:
	field.pads[pad] = u.id
	u.merge({"home": field.id, "pad": pad, "flight": "parked", "height": 0.0}, true)
	u.merge(more, true)
	u.armor = "light" if u.flight in ["parked", "rolling"] else "air"
	return u


## Someone at a desk of `bureau`, or the one a Field Operator brings along.
func hacker(side: Party, bureau: int, unit := 0, more := {}) -> Dictionary:
	_ids += 1
	var each := {"id": _ids, "owner": side.id, "seat": bureau, "unit": unit, "op": "", "target": 0, "state": "idle", "work": 0.0, "trace": 0.0, "rest": 0, "held": 0}
	each.merge(more, true)
	side.hackers.append(each)
	return each


## Break into one of the player's buildings.
func breach(b: Dictionary, op: String, how_far: float) -> void:
	_ids += 1
	var inside := op != ""
	b.breaches.append({"hacker": _ids, "state": "connected" if inside else "breaking", "op": op, "work": 1.0 if inside else how_far,
		"trace": how_far if inside else 0.0, "left": ceili(Operations.spec(op).trace * (1.0 - how_far) if inside else 12.0 * (1.0 - how_far))})
	if inside:
		b.spell[op] = _ids
		if op in ["blackout", "lock"]:
			b.working = false
			b.why = "Blacked out by hackers" if op == "blackout" else "Locked by hackers"
	alert("breach", b)


func _signals() -> void:
	var home: Vector2 = Terrain.START[0]
	_place(player, SIGNALS, home)
	for kind in ["power", "refinery", "barracks"]:
		var b := of(kind, "rival")
		scouted[b.id] = b.duplicate(true)
	var bureau := of("bureau")
	var works := of("factory", "rival")
	works.queue = ["tank", "tank", "siege"]
	works.progress = [0.44]
	rival.credits = 3420
	rival.alloy = 45
	hacker(player, bureau.id, 0, {"op": "investigate", "target": works.id, "state": "connected", "work": 1.0, "trace": 0.35, "held": 1900})
	hacker(player, bureau.id, 0, {"op": "blackout", "target": of("power", "rival").id, "state": "breaking", "work": 0.42})
	hacker(player, bureau.id, 0, {"state": "cut", "rest": 2520, "trace": 1.0})
	player.intercept = {"size": 12, "target": of("radar").id, "pos": of("radar").pos, "in": 84.0}
	var scout := spawn(player, "operator", home + Vector2(1500, 300))
	hacker(player, 0, scout.id)
	var lab := of("lab")
	lab.merge({"project": "loaders", "research": 0.62, "finished": ["armor"]}, true)
	player.researched = ["armor"]
	var depot := of("freight")
	depot.trade = "sell"
	for i in 2:
		_ids += 1
		trucks.append({"id": _ids, "owner": "player", "kind": "freight", "home": depot.id, "pos": depot.pos + Vector2(-400 * i, 300), "angle": 0.4, "level": 2,
			"hp": 200, "max_hp": 200, "state": ["outbound", "unloading"][i], "progress": [0.0, 0.4][i], "cargo": [1.0, 0.0][i]})
	player.flows = {"siphoned": 1260, "stolen": 420, "sold": 960, "bought": 320}
	refresh()
	breach(of("power"), "blackout", 0.45)
	breach(of("tesla"), "", 0.3)


func _air() -> void:
	var home: Vector2 = Terrain.START[0]
	_place(player, WING, home)
	var big := of("airfield")
	var small: Dictionary = structures.filter(func(b): return b.kind == "airfield")[1]
	var away := home + Vector2(2600, 300)
	var order := func(type: String, target := 0, to := NOWHERE) -> Dictionary:
		return {"type": type, "target": target, "pos": away, "to": to}
	base(spawn(player, "jet", big.pos), big, 0)
	base(spawn(player, "jet", big.pos), big, 1, {"arms": 0.0, "cooldown": 7.4})
	base(spawn(player, "gunship", away), big, 2, {"flight": "flying", "height": 1.0, "arms": 0.6, "order": order.call("attack", of("cannon", "rival").id)}).hp = 250
	base(spawn(player, "drone", away), big, 3, {"flight": "flying", "height": 1.0, "order": order.call("patrol", 0, home)})
	big.queue = ["jet", "drone"]
	big.progress = [0.35]
	big.booked = [4, 5]
	base(spawn(player, "jet", small.pos), small, 0, {"arms": 0.0, "cooldown": 11.2}).hp = 90
	base(spawn(player, "jet", away), small, 1, {"flight": "flying", "height": 1.0, "arms": 0.0, "retreating": true, "order": order.call("attack", of("hq", "rival").id)})
	var lost := spawn(player, "jet", home + Vector2(-1600, 900))
	lost.merge({"flight": "circling", "left": 2520, "arms": 0.0, "retreating": true}, true)
	spawn(player, "flaktrack", home + Vector2(1300, 200))
	structures.filter(func(b): return b.kind == "skyguard")[0].rounds = 2
	var empty: Dictionary = structures.filter(func(b): return b.kind == "skyguard")[1]
	empty.merge({"rounds": 0, "cooldown": 5.6}, true)
	for kind in ["power", "refinery"]:
		var b := of(kind, "rival")
		scouted[b.id] = b.duplicate(true)
	player.orders.state.marks = [of("factory", "rival").id, of("power", "rival").id, of("cannon", "rival").id]
	refresh()
	alert("air", of("refinery"))
	events.append({"type": "alert", "side": "player", "kind": "fuel", "id": lost.id, "pos": lost.pos})


## A harbor with a hull on the slip and two ships in the dock. One submarine hides,
## one has just fired, a craft is half full, and a Frigate has something in reach.
func _harbor() -> void:
	var home: Vector2 = Terrain.START[0]
	_place(player, HARBOR, home)
	var yard := of("shipyard")
	yard.queue = ["frigate", "boat"]
	yard.progress = [0.35]
	var out := home + Vector2(300, 1900)
	var at := func(kind: String, x: float, y: float, more := {}) -> Dictionary:
		var u := spawn(player, kind, out + Vector2(x, y))
		u.merge(more, true)
		return u
	at.call("boat", 0, 0, {"order": {"type": "patrol", "target": 0, "pos": out, "to": out + Vector2(900, 0)}})
	at.call("submarine", 300, 200)
	at.call("submarine", 500, 100, {"hidden": false, "shown": 252, "order": {"type": "attack", "target": of("hq", "rival").id, "pos": out}})
	at.call("frigate", -300, 100)
	var craft: Dictionary = at.call("lander", -500, 0)
	for kind in ["rifle", "rocket", "tank"]:
		var u := spawn(player, kind, craft.pos)
		u.inside = craft.id
		craft.aboard.append(u.id)
	at.call("lander", -700, 60)
	for hull in [[0.35, "Too damaged to sail"], [0.6, "Repairs wait for credits"]]:
		var u: Dictionary = at.call("boat", -500, -400, {"order": {"type": "repair", "target": yard.id, "pos": yard.pos}})
		u.merge({"hp": roundi(u.max_hp * hull[0]), "why": hull[1], "mending": hull[0] < 0.5}, true)
		yard.dock.append(u.id)
	var foe := spawn(rival, "submarine", home + Vector2(200, 1700))
	foe.hidden = true
	spawn(rival, "boat", home + Vector2(900, 1750))
	for kind in ["shipyard", "offshore"]:
		scouted[build(rival, kind, 1, rival_home() + Vector2(0, 1300)).id] = structures.back().duplicate(true)
	refresh()
	alert("sea", of("offshore"))


## Everything at once: a station that can scan, a Silo half way, a Projector that
## recharges, rounds that come back, and an enemy clock that nobody has located.
func _arsenal() -> void:
	var home: Vector2 = Terrain.START[0]
	_place(player, ARSENAL, home)
	refresh()
	of("silo").clock = 96 * 60
	of("bastion").ready_in = 140 * 60
	of("interceptor").merge({"rounds": 2, "cooldown": 12.4}, true)
	var foe := build(rival, "silo", 3, rival_home() + Vector2(0, 500))
	foe.clock = 161 * 60
	build(rival, "lab", 3, rival_home() + Vector2(300, 500))
	player.researched = ["armor"]
	refresh()
	events.append({"type": "alert", "side": "player", "kind": "silo", "id": foe.id, "left": 161})


## A missile on its way to `to`, with `left` ticks of its 720 to go.
func missile(by: Party, to: Vector2, left: int) -> Dictionary:
	_ids += 1
	var row := {"id": _ids, "side": by.id, "to": to, "left": left, "reach": book.stats("silo", 1).reach}
	if by == player:
		row.from = of("silo").pos
	missiles.append(row)
	events.append({"type": "alert", "side": "player", "kind": "fired", "id": row.id, "pos": to})
	return row


func rival_home() -> Vector2:
	return of("hq", "rival").pos


func collapse(b: Dictionary) -> void:
	structures.erase(b)
	ruins.append({"id": b.id, "kind": b.kind, "owner": b.owner, "pos": b.pos, "radius": b.radius, "angle": 0.0, "level": b.level, "at": time,
		"burn": 2400 if book.spec(b.kind).get("site") == "deposit" else 0})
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
	player.active.erase(waiting)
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
		army.append_array(["flaktrack", "drone", "jet", "gunship", "boat", "operator"])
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
