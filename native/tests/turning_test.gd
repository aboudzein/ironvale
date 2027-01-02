extends SceneTree
## Buildings that were turned before they were placed, and lines of them, in the rules.
## The pictures are in field_test.gd and the keys and drags in turning_input_test.gd.
const Builders = preload("res://game/skirmish/jobs/builders.gd")
const Buildings = preload("res://game/catalogs/structures.gd")
const Commander = preload("res://game/skirmish/commander/commander.gd")
const Base = preload("res://game/skirmish/commander/base.gd")
const Game = preload("res://game/skirmish/skirmish.gd")
const Pads = preload("res://game/skirmish/jobs/pads.gd")
const Produce = preload("res://game/skirmish/jobs/produce.gd")
const Routes = preload("res://game/navigation.gd")
const Save = preload("res://game/skirmish/save.gd")
const Stage = preload("res://tests/support/stage.gd")
const Terrain = preload("res://game/terrain.gd")
const Weapon = preload("res://game/skirmish/jobs/weapon.gd")
const OPEN := Vector2(2140, 1450)
const EIGHTH := PI / 4.0
var _passed := 0
var _failed := 0


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error(label)


func _initialize() -> void:
	for test: Callable in [_exits, _nudged, _airfield, _headquarters, _line, _spacing, _obstructed, _coast, _marks, _saved_line, _damaged, _rebuilt, _captured]:
		test.call()
	print("Turning: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed else 0)


func _base() -> Stage:
	var stage := Stage.new("highland-reach", OPEN)
	stage.put("player", "hq", 2600, 0)
	stage.put("player", "yard", 2600, 300)
	stage.put("player", "barracks", 2600, 600)
	stage.put("player", "district", 2600, 900, 3)
	for i in 4:
		stage.put("player", "power", 2900, i * 160, 3)
	stage.put("rival", "hq", 7080, 4450)
	stage.unit("player", "vanguard", 2600, -300)
	stage.unit("rival", "vanguard", 6780, 4450)
	# Somebody has to see the ground that is built on.
	for i in 6:
		stage.unit("player", "scout", -620 + (i % 3) * 620, -480 + (i / 3) * 1000)
	return stage


func _open(stage: Stage, war := false) -> void:
	stage.open(war)
	stage.game.update(Game.TICK)


func _reload(g: Game) -> Game:
	var data := Save.capture(g)
	var again := Save.restore(data, func(_g, _s): return Commander.new())
	_check(again != null and Save.capture(again) == data, "A turned base doesn't come back from a save")
	return again


static func _bearing(from: Vector2, to: Vector2) -> float:
	return ((to - from) * Terrain.GROUND).angle()


## What is made leaves through the front, whichever of the eight ways it looks. The
## Union's planner has to expect the same door.
func _exits() -> void:
	for kind: String in ["factory", "barracks", "bureau"]:
		for i in 8:
			var stage := _base()
			var unit: String = {"factory": "tank", "barracks": "rifle", "bureau": "operator"}[kind]
			var b := stage.put("player", kind, 0, 0, 2, {"angle": (i - 3) * EIGHTH})
			b.queue = [unit]
			b.progress[0] = 0.999
			_open(stage)
			var g := stage.game
			var wide: float = Game.Units.spec(unit).radius
			var planned := Base.rollout(Routes.new(g.structures, wide), b, wide)
			g.update(0.5)
			var made: Dictionary = g.units.back() if g.units else {}
			_check(made.get("kind") == unit, "A %s turned by %d has made nothing" % [kind, i - 3])
			if made.is_empty():
				continue
			var way := _bearing(b.pos, made.pos)
			_check(absf(angle_difference(way, Produce.FRONT + b.angle)) < 0.001, "A %s turned by %d sends its %s out at %.2f" % [kind, i - 3, unit, way])
			_check(absf(angle_difference(made.angle, way)) < 0.001, "The %s should look away from the door" % unit)
			_check(planned.is_equal_approx(made.pos), "The planner expects another door")
			if b.angle == 0.0:
				# Where it has been since 0.11.
				_check(made.pos == b.pos + Vector2.from_angle(PI * 0.5 + 0.47) * (b.radius + wide + 27) / Terrain.GROUND, "An unturned door has moved")


## With something in front of the door, the next best place is beside it and not on the
## far side.
func _nudged() -> void:
	var stage := _base()
	var b := stage.put("player", "factory", 0, 0, 2, {"angle": PI})
	var front: Vector2 = Vector2.from_angle(Produce.front(b)) * (b.radius + 67) / Terrain.GROUND
	var guard := stage.unit("player", "tank", front.x, front.y)
	guard.order = {"type": "guard", "target": 0, "pos": guard.pos}
	b.queue = ["tank"]
	b.progress[0] = 0.999
	_open(stage)
	stage.game.update(0.5)
	var made: Dictionary = stage.game.units.back()
	_check(made.id != guard.id and absf(angle_difference(_bearing(b.pos, made.pos), Produce.front(b))) < 1.2, "A blocked door leads to the far side")
	# The headquarters sends Vanguard out the same way.
	var hq := stage.game.find(stage.game.player.hq)
	hq.angle = -EIGHTH
	stage.game.remove(stage.game.find(stage.game.player.vanguard))
	stage.game.player.recovery = 1
	stage.game.update(0.1)
	var vanguard := stage.game.find(stage.game.player.vanguard)
	_check(vanguard and absf(angle_difference(_bearing(hq.pos, vanguard.pos), Produce.FRONT - EIGHTH)) < 0.01, "Vanguard comes back at another door of a turned HQ")


## Pads, hangar and runway go round with the building, and aircraft find them.
func _airfield() -> void:
	var plain := []
	for i in 8:
		var stage := _base()
		var b := stage.put("player", "airfield", 0, 0, 2, {"angle": (i - 3) * EIGHTH, "queue": ["jet"]})
		b.booked = [0]
		b.progress[0] = 0.999
		var drone := stage.based(b, "drone", 2)
		_open(stage)
		var g := stage.game
		for k in b.pads.size():
			var spot: Vector2 = (Pads.spot(b, k) - b.pos) * Terrain.GROUND
			if i == 0:
				plain.append(spot.rotated(-b.angle))
			_check(spot.rotated(-b.angle).distance_to(plain[k]) < 0.01, "Pad %d doesn't follow a turn by %d" % [k, i - 3])
		for tick in 60:
			if g.player.aircraft.size() == 1:
				g.update(Game.TICK)
		var jet: Dictionary = g.player.aircraft.back()
		_check(jet.kind == "jet" and jet.flight == "rolling" and absf(angle_difference(jet.angle, Pads.heading(b))) < 0.01, "A jet leaves the hangar of a field turned by %d the wrong way" % (i - 3))
		g.update(12)
		_check(jet.flight == "parked" and jet.pos.is_equal_approx(Pads.spot(b, 0)), "A jet misses its pad on a field turned by %d" % (i - 3))
		_check(g.player.move([drone.id], b.pos + Vector2(500, 200)) == "", "Send the drone")
		g.update(4)
		_check(drone.flight == "flying", "The drone stays on the ground")
		_check(g.player.home([drone.id]) == "", "Call it back")
		g.update(20)
		_check(drone.flight == "parked" and drone.pos.is_equal_approx(Pads.spot(b, 2)), "The drone comes down beside its pad on a field turned by %d" % (i - 3))


## The HQ stands in the match as on the site map. The Union never turns anything.
func _headquarters() -> void:
	var map := Terrain.decode(load("res://maps/highland-reach.json").data)
	Terrain.use_map(map)
	var site: Vector2 = Terrain.current.starts[1]
	var plain := Game.new({"seed": 3}, site)
	var g := Game.new({"seed": 3, "turn": -3 * EIGHTH}, site)
	_check(g.find(g.player.hq).angle == -3 * EIGHTH and g.find(g.player.hq).pos == site, "The HQ forgets its turn")
	_check(g.rival.buildings.all(func(b): return b.angle == 0.0), "The Union has turned a building")
	_check(g.rival.buildings.map(func(b): return [b.kind, b.pos]) == plain.rival.buildings.map(func(b): return [b.kind, b.pos])
			and g.find(g.player.vanguard).pos == plain.find(plain.player.vanguard).pos, "A turned HQ moves the Union or the escort")
	_check(not plain.config.has("turn") and plain.find(plain.player.hq).angle == 0.0, "An HQ that nobody turned")
	var outpost := Game.new({"seed": 3, "turn": PI})
	_check(outpost.player.buildings.all(func(b): return b.angle == 0.0), "The outpost stands as its map was drawn")
	g.update(2)
	var again := _reload(g)
	_check(again.find(again.player.hq).angle == -3 * EIGHTH and again.config.turn == -3 * EIGHTH, "A saved HQ has turned back")
	var odd := Save.capture(g)
	odd.config.turn = "north"
	_check(Save.restore(odd, func(_g, _s): return Commander.new()) == null, "A damaged turn is refused")


func _line() -> void:
	var stage := _base()
	_open(stage)
	var g := stage.game
	var s := g.player
	var spots := Builders.line("power", stage.middle + Vector2(-400, 0), stage.middle + Vector2(260, 0))
	_check(spots.size() == 5 and spots[0] == stage.middle + Vector2(-400, 0), "Five Power Plants fit there: %d" % spots.size())
	var bank := s.credits
	var price := Buildings.price("power")
	_check(s.place_line("power", spots, EIGHTH) == "", "Lay a line")
	var line := s.buildings.slice(-5)
	_check(s.credits == bank - 5 * price, "All of it is paid up front")
	_check(s.projects == [line.map(func(b): return b.id)] and s.builders_used == 1, "One crew takes the whole line")
	_check(line.all(func(b): return b.angle == EIGHTH and not b.ready), "Every building of a line stands the same way")
	_check(line[1].why == "Next in the line" and line[0].why == "Under construction", "The second one waits for the first")
	g.update(Buildings.seconds("power") + 0.1)
	_check(line.map(func(b): return b.ready) == [true, false, false, false, false], "They rise one after the other, from where the drag began")
	# The other crew is still free.
	_check(s.place("district", stage.middle + Vector2(0, 400)) == "" and s.builders_used == 2, "A line keeps a second crew")
	_check(s.place_line("power", [stage.middle + Vector2(0, -400)]) == "All construction crews are busy", "A third job has to wait")
	# Cancelling one cancels what is left, and pays for what isn't built.
	g.update(Buildings.seconds("power") * 0.5)
	bank = s.credits
	var spent: float = line[1].work
	_check(s.cancel(line[3].id) == "" and s.credits == bank + 3 * price + floori(price * (1.0 - spent) + 1e-8), "Cancel the rest of a line")
	_check(s.buildings.filter(func(b): return b.kind == "power" and b.angle != 0.0).size() == 1, "What is finished stays")
	# A loss in the middle doesn't stop the crew.
	s.cancel(s.buildings.back().id)
	_check(s.place_line("district", Builders.line("district", stage.middle + Vector2(-400, 300), stage.middle + Vector2(200, 300))) == "", "Another line")
	line = s.buildings.slice(-4)
	line[1].hp = 0
	g.dead.append(line[1])
	Weapon.resolve(g)
	_check(s.projects == [[line[0].id, line[2].id, line[3].id]], "A lost site leaves its line")
	g.update(Buildings.seconds("district") * 3 + 0.5)
	_check(line[0].ready and line[2].ready and line[3].ready and not s.projects, "The rest is finished")


func _spacing() -> void:
	var stage := _base()
	_open(stage)
	var from := stage.middle + Vector2(-600, -300)
	for kind: String in ["power", "cannon", "factory"]:
		var radius: float = Buildings.spec(kind).radius
		for gap: float in [0.0, 60.0]:
			for way in 7:
				var spots := Builders.line(kind, from, from + Vector2.from_angle(way * 0.7) * 800 / Terrain.GROUND, gap)
				for i in range(1, spots.size()):
					var d := Terrain.distance(spots[i - 1], spots[i])
					if absf(d - (radius * 2 + Builders.CLEARANCE + gap)) > 0.02:
						_check(false, "%s %d apart" % [kind, d])
				_check(spots.size() == floori(800 / (radius * 2 + Builders.CLEARANCE + gap) + 1e-4) + 1, "%s: %d in a line with a gap of %d" % [kind, spots.size(), gap])
	_check(Builders.line("power", from, from).size() == 1, "A line without length is one building")
	_check(Builders.line("cannon", Vector2.ZERO, Terrain.WORLD).size() == Builders.LONGEST, "A line has an end")
	_check(Builders.line("power", from, Vector2(-5, 100)).is_empty(), "No line leaves the map")
	for kind in ["hq", "wall", "gate", "shipyard", "offshore", ""]:
		_check(Builders.line(kind, from, from + Vector2(500, 0)).is_empty() and stage.game.player.place_line(kind, [from]) != "", "No line of " + kind)
	_check(stage.game.player.place_line("power", [from, from + Vector2(60, 0)]) == "", "Two in one place")
	_check(stage.game.player.buildings.back().pos == from, "The rules keep only the first of two in one place")


## Where something stands the line has a gap, and the price is for the rest.
func _obstructed() -> void:
	var stage := _base()
	var rock := stage.put("player", "cannon", -60, 0)
	_open(stage)
	var g := stage.game
	var s := g.player
	var spots := Builders.line("power", stage.middle + Vector2(-400, 0), stage.middle + Vector2(260, 0))
	var bank := s.credits
	_check(s.place_line("power", spots) == "", "Lay a line across a gun")
	var line := s.buildings.filter(func(b): return not b.ready)
	_check(line.size() in [3, 4] and s.credits == bank - line.size() * 300 and line.all(func(b): return Terrain.distance(b.pos, rock.pos) >= b.radius + rock.radius + 8), "Leave out what doesn't fit")
	s.cancel(line[0].id)
	s.credits = 4 * 300 - 1
	g.remove(rock)
	g.refresh(s, true)
	_check(s.place_line("power", spots) == "Insufficient credits" and s.credits == 1199 and not s.projects, "A line that is too dear isn't begun")
	s.credits = 9000
	_check(s.place_line("power", [Vector2(9030, 1700)]) == "Scout this area first" and s.credits == 9000, "A line in the dark is refused")
	# An enemy building in the fog is in the way, and nobody says so beforehand.
	var hidden := stage.put("rival", "power", 3800, 1400)
	stage.explore("player")
	g.refresh(s, true)
	_check(not s.sees(hidden.pos) and s.intel.known(hidden.pos), "It stands in explored fog")
	spots = Builders.line("power", hidden.pos - Vector2(300, 0), hidden.pos + Vector2(300, 0))
	_check(spots.all(func(p): return s.problem("power", p, 0.0, true) == ""), "The preview keeps the secret")
	bank = s.credits
	_check(s.place_line("power", spots) == "" and s.credits > bank - spots.size() * 300 and s.credits < bank, "Only the free places are built on and paid")


## A Coastal Battery turns and stands in lines, a rig only turns, and a Shipyard does as
## the shore tells it.
func _coast() -> void:
	Terrain.use_map(Terrain.decode(load("res://maps/kestrel-sound.json").data))
	var g := Game.new({"seed": 1, "commander": false})
	var s := g.player
	s.credits = 50000
	var home: Vector2 = g.find(s.hq).pos
	for kind in ["radar", "yard", "factory", "shipyard"]:
		g.structure(s, kind, home + Vector2(-700, -900 + s.buildings.size() * 200))
	for i in s.intel.coverage.size():
		s.intel._remembered[i] = s.intel.MEMORY
		s.intel.coverage[i] = s.intel.MEMORY
	for i in 9:
		g.structure(s, "power", home + Vector2(-1100, -900 + i * 180))
	g.refresh(s, true)
	g.update(Game.TICK)
	var rig: Vector2 = Terrain.DEPOSITS[s.offshore_deposits()[0]]
	_check(s.place("offshore", rig + Vector2(30, 10), 2 * EIGHTH) == "" and s.buildings.back().pos == rig and s.buildings.back().angle == 2 * EIGHTH, "A rig snaps to its deposit and turns")
	var beach := Vector2.INF
	for y in range(200, int(Terrain.WORLD.y), 90):
		for x in range(200, int(Terrain.WORLD.x), 120):
			var p := Vector2(x, y)
			if beach == Vector2.INF and s.problem("shipyard", p, EIGHTH, true) == "":
				beach = p
	_check(beach.is_finite(), "No shore for a Shipyard")
	g.update(Game.TICK)
	_check(s.place("shipyard", beach, EIGHTH) == "", "Build on the shore")
	var yard: Dictionary = s.buildings.back()
	_check(Vector2.from_angle(yard.angle).dot(Terrain.shore(yard.pos).normal) > 0.9999, "A Shipyard looks out to sea whatever one asks for")
	s.cancel(yard.id)
	for y in range(200, int(Terrain.WORLD.y), 90):
		for x in range(200, int(Terrain.WORLD.x), 90):
			var spots := Builders.line("coastal", Vector2(x, y), Vector2(x, y) + Vector2(0, 220))
			if spots.size() == 3 and spots.all(func(q): return s.problem("coastal", q, EIGHTH, true) == ""):
				_check(s.place_line("coastal", spots, EIGHTH) == "" and s.buildings.slice(-3).map(func(b): return b.pos) == spots
						and s.buildings.back().angle == EIGHTH, "Three Coastal Batteries along the shore")
				return
	_check(false, "No room for a line of Coastal Batteries")


## A marked site is built the way it was marked.
func _marks() -> void:
	var stage := _base()
	_open(stage)
	var g := stage.game
	var s := g.player
	for p in Builders.line("power", stage.middle + Vector2(-300, 0), stage.middle + Vector2(0, 0)):
		_check(s.orders.plan("power", p, -EIGHTH) == "", "Mark a line")
	_check(s.orders.plans.size() == 3, "Each place is a site of its own")
	s.orders.change("auto/toggle")
	var again := _reload(g)
	_check(again.player.orders.plans.all(func(p): return p.angle == -EIGHTH), "A mark forgets its turn")
	g.update(60)
	var built := s.buildings.filter(func(b): return b.angle == -EIGHTH)
	_check(built.size() == 3 and built.all(func(b): return b.ready) and not s.orders.plans, "Standing orders build what was marked, as it was marked")


## Save while a line is half done, and play on from there.
func _saved_line() -> void:
	var stage := _base()
	_open(stage)
	var g := stage.game
	var s := g.player
	s.place_line("cannon", Builders.line("cannon", stage.middle + Vector2(-300, 0), stage.middle + Vector2(200, 0)), 3 * EIGHTH)
	g.update(Buildings.seconds("cannon") * 1.5)
	var line: Array = s.projects[0].duplicate()
	_check(line.size() > 1, "Part of the line is done")
	var again := _reload(g)
	_check(again.player.projects == [line] and again.find(line[0]).angle == 3 * EIGHTH and again.find(line[1]).why == "Next in the line", "The crew goes on with the line")
	g.update(60)
	again.update(60)
	_check(Save.capture(g) == Save.capture(again) and not g.player.projects, "Both matches finish it alike")
	# A file that puts strangers in one line isn't one of ours.
	s.place_line("cannon", Builders.line("cannon", stage.middle + Vector2(-300, 400), stage.middle + Vector2(200, 400)))
	s.place("power", stage.middle + Vector2(0, -400))
	var data := Save.capture(g)
	data.player.projects = [data.player.projects[0] + data.player.projects[1]]
	_check(Save.restore(data, func(_g, _s): return Commander.new()) == null, "Two kinds in one line are refused")
	data = Save.capture(g)
	_check(Save.restore(data, func(_g, _s): return Commander.new()) != null, "One kind is not")


## An angle can be a number and still point nowhere.
func _damaged() -> void:
	var stage := _base()
	var hall := stage.put("player", "factory", 0, 0, 2, {"angle": EIGHTH})
	_open(stage)
	var g := stage.game
	g.player.orders.plans = [{"kind": "power", "pos": stage.middle + Vector2(-300, 200), "angle": EIGHTH}]
	var ruin := stage.put("player", "cannon", 300, 0, 1, {"angle": EIGHTH, "hp": 0})
	g.dead.append(ruin)
	Weapon.resolve(g)
	# A drone that has circled for an hour has gone around a few hundred times.
	g.find(g.player.vanguard).angle = 1251.3
	_reload(g)
	for bad: float in [1e300, -1e300, 20.0]:
		for place: Callable in [
				func(d: Dictionary) -> void: d.structures.filter(func(row): return row.id == hall.id)[0].angle = bad,
				func(d: Dictionary) -> void: d.ruins[0].angle = bad,
				func(d: Dictionary) -> void: d.player.orders.plans[0].angle = bad,
				func(d: Dictionary) -> void: d.config.turn = bad,
				func(d: Dictionary) -> void: d.units[0].angle = bad * 1e6]:
			var data := Save.capture(g)
			place.call(data)
			_check(Save.restore(data, func(_g, _s): return Commander.new()) == null, "A save with an angle of %s opens" % String.num_scientific(bad))


## What falls comes back the same way, by hand and by standing orders, also in a line
## without a gap.
func _rebuilt() -> void:
	for automatic in [false, true]:
		var stage := _base()
		_open(stage)
		var g := stage.game
		var s := g.player
		s.place_line("power", Builders.line("power", stage.middle + Vector2(-400, 0), stage.middle + Vector2(0, 0)), -2 * EIGHTH)
		g.update(40)
		var middle: Dictionary = s.buildings[-2]
		_check(middle.ready and middle.angle == -2 * EIGHTH, "The line stands")
		if automatic:
			s.orders.change("auto/toggle")
			s.orders.change("auto/rebuild")
		middle.hp = 0
		g.dead.append(middle)
		Weapon.resolve(g)
		_check(g.ruins.back().angle == -2 * EIGHTH, "A ruin lies the way its building stood")
		g = _reload(g)
		s = g.player
		if automatic:
			g.update(25)
		else:
			_check(s.rebuild(middle.id) == "", "There is room between its neighbours")
			g.update(12)
		var fresh: Dictionary = s.buildings.back()
		_check(fresh.kind == "power" and fresh.pos == middle.pos and fresh.angle == -2 * EIGHTH and fresh.ready, "It is built again as it was")


## Somebody else's turned factory keeps its doors when it changes hands.
func _captured() -> void:
	var stage := _base()
	var b := stage.put("rival", "factory", 0, 0, 2, {"angle": 2 * EIGHTH})
	var engineer := stage.unit("player", "engineer", 120, 0)
	_open(stage, true)
	b.hp = 20
	_check(stage.game.player.capture([engineer.id], b.id) == "", "Capture it")
	stage.game.update(4)
	_check(b.owner == "player" and b.angle == 2 * EIGHTH, "It has turned with its flag")
	_check(stage.game.player.train(b.id, "scout") == "", "Use it")
	stage.game.update(20)
	var made: Dictionary = stage.game.player.units.back()
	_check(made.kind == "scout" and absf(angle_difference(_bearing(b.pos, made.pos), Produce.FRONT + 2 * EIGHTH)) < 0.01, "It sends ours out at its front")
