extends SceneTree
## The console draws each of its parts only when it has to. This counts how often
## that is, in frames rather than in time, and checks that what stays on the
## screen in between never shows or offers something that is no longer true.
const Camera = preload("res://client/input/camera.gd")
const Commands = preload("res://client/skirmish/commands.gd")
const Hud = preload("res://client/ui/hud.gd")
const Maps = preload("res://kernel/maps.gd")
const Mission = preload("res://game/mission.gd")
const Orders = preload("res://client/input/orders.gd")
const Rulebook = preload("res://client/skirmish/console/rulebook.gd")
const Skirmish = preload("res://game/skirmish/skirmish.gd")
const Stage = preload("res://tests/support/stage.gd")
const StandIn = preload("res://tests/support/skirmish_stand_in.gd")
const Terrain = preload("res://game/terrain.gd")
const AWAY := Vector2(-1, -1)
const TICK := 1.0 / 60.0
## Parts that show a building follow one a frame when it comes or goes.
const AFTER := 8
var _passed := 0
var _failed := 0
var hud: Hud
var orders: Commands


class Packs extends RefCounted:
	var packs := []
	var errors := []
	func structures() -> Dictionary: return {}
	func tips() -> Array: return []


## A canvas that remembers what it says at the moment, with its bars and pictures.
class Canvas extends "res://client/skirmish/console/sheet.gd":
	var texts := []

	func _draw() -> void:
		texts.clear()
		super()

	func label(text: String, x: float, y: float, px := 20, color := WHITE, w := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT, font: Font = DISPLAY) -> void:
		super(text, x, y, px, color, w, align, font)
		texts.append([text, x, y, color])

	func paragraph(text: String, x: float, y: float, w: float, lines := 2, col := MUTED, px := 18, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
		super(text, x, y, w, lines, col, px, align)
		texts.append([text, x, y, col])

	func meter(r: Rect2, ratio: float, color: Color) -> void:
		super(r, ratio, color)
		texts.append(["bar", r, ratio, color])

	func artwork(texture: Texture2D, r: Rect2, tint := Color.WHITE) -> void:
		super(texture, r, tint)
		texts.append(["picture", r, texture, tint])


const Ears = preload("res://tests/support/ears.gd")
var _ears


func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error(message)


func _initialize() -> void:
	_ears = Ears.listen(self)
	_run.call_deferred()


func _run() -> void:
	var maps := Maps.new()
	maps.discover()
	Terrain.use_map(maps.find("highland-reach"))
	hud = Hud.new()
	hud.canvas = Canvas
	hud.sound_available = true
	root.add_child(hud)
	await _quiet()
	await _pictures()
	await _building()
	await _camera()
	await _hover()
	await _hold()
	await _percentages()
	await _clicks()
	await _groups()
	await _gone()
	await _alerts()
	await _menus()
	await _next_game()
	await _arrows()
	await _aside()
	await _truth()
	await _numbers()
	await _wires()
	await _flights()
	await _tides()
	await _dive()
	await _pads()
	await _desks()
	await _intruder_left()
	await _lost_reading()
	await _signals_on_radar()
	await _mark_orders()
	await _sold_field()
	await _bomb_load()
	await _fuel()
	await _hidden_pursuit()
	await _flight_keys()
	await _lost_strike()
	await _grounded()
	await _researched_units()
	await _remaining_trace()
	await _many_connections()
	await _callsigns()
	await _refinery()
	await _several_traces()
	await _freight_history()
	await _lab_clock()
	await _dark_hire()
	await _more_readings()
	await _countdowns()
	await _strategic_truth()
	await _battle()
	hud.free()
	Rulebook.structures = Rulebook.Buildings
	Rulebook.units = Rulebook.Soldiers
	var odd := Ears.differences(Canvas, preload("res://client/skirmish/console/sheet.gd"))
	_check(odd.is_empty(), "The tests draw on something else than the game: %s" % [odd])
	_check(_ears.heard.is_empty(), _ears.report())
	print("Console pace: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed else 0)


func _open(g) -> void:
	Rulebook.structures = g.book if g is StandIn else Rulebook.Buildings
	Rulebook.units = g.roster if g is StandIn else Rulebook.Soldiers
	var camera := Camera.new()
	camera.size = Vector2(1600, 900)
	camera.center = Terrain.START[0]
	hud.size = camera.size
	hud.pointer = AWAY
	orders = Commands.new(g, camera)
	hud.setup(g, orders, camera, Packs.new())
	# The first frames draw everything, and again as the portraits arrive.
	await _frames(60)


## Exactly one drawn frame. The alerts' clock stands still unless a test moves it.
func _frame() -> void:
	if hud.console:
		hud.console.alerts._last = 0
	hud.queue_redraw()
	await process_frame


func _frames(count: int) -> void:
	for i in count:
		await _frame()


func _counts() -> Dictionary:
	var counts := {}
	for part in hud.console.stack._parts:
		counts[String(part.name)] = part.drawn
	return counts


func _since(before: Dictionary) -> Dictionary:
	var now := _counts()
	for part in before:
		now[part] -= before[part]
	return now


func _keys() -> Array:
	return hud.regions.map(func(region): return region[1])


func _region(key: String) -> Rect2:
	for region in hud.regions:
		if region[1] == key:
			return region[0]
	return Rect2()


func _says(part: String, text: String) -> bool:
	return hud.console.stack.get_node(part).texts.any(func(item): return text in item[0])


# --- How often -------------------------------------------------------------------

func _quiet() -> void:
	await _open(StandIn.new("base"))
	var before := _counts()
	var most := 0
	for i in 60:
		var last := _counts()
		await _frame()
		var drawn := 0
		for times in _since(last).values():
			drawn += times
		most = maxi(most, drawn)
	var drawn := _since(before)
	var wanted := {"markers": 10, "forces": 10, "bases": 5, "hint": 5}
	for part in drawn:
		_check(drawn[part] == wanted.get(part, 0), "A quiet second draws %s %d times" % [part, drawn[part]])
	_check(most <= 4, "One quiet frame draws %d parts" % most)
	# A selection that doesn't change is left alone as well.
	for sites in [[1], [1, 2, 3]]:
		hud.view.sites = sites
		await _frames(30)
		before = _counts()
		await _frames(60)
		_check(_since(before).panel == 0, "%d quiet buildings are drawn %d times" % [sites.size(), _since(before).panel])


# --- Pictures --------------------------------------------------------------------

## How often each part was painted into the picture that keeps it.
func _paintings() -> Dictionary:
	var counts := {}
	for part in hud.console.stack._parts:
		if part.picture:
			counts[String(part.name)] = part.picture.made
	return counts


func _painted(before: Dictionary) -> Dictionary:
	var now := _paintings()
	for part in before:
		now[part] -= before[part]
	return now


func _pictures() -> void:
	await _open(StandIn.new("base"))
	var before := _paintings()
	await _frames(60)
	var painted := _painted(before)
	for part in painted:
		_check(painted[part] == {"forces": 10, "bases": 5}.get(part, 0), "A quiet second paints %s %d times" % [part, painted[part]])
	_check(painted.size() == 18, "%d parts are kept as pictures" % painted.size())
	# In a battle a picture is painted with every drawing of its part, in the same
	# frame, and never for any other reason.
	var stage := Stage.new("highland-reach", Vector2(2140, 1450))
	stage.battlefield()
	stage.open(true)
	await _open(stage.game)
	hud.view.sites = [stage.game.player.buildings[3].id]
	await _frames(3)
	var most := 0
	var late := 0
	for i in 120:
		var drawn := _counts()
		before = _paintings()
		if i == 40:
			hud.console.open("military")
		await _play(stage.game, 1)
		drawn = _since(drawn)
		painted = _painted(before)
		# A new portrait paints all of them, and once more in the next frame.
		if painted.values().min() > 0:
			continue
		late += int(painted.keys().any(func(part): return painted[part] != drawn[part]))
		most = maxi(most, painted.values().reduce(func(sum, n): return sum + n, 0)) if i != 40 else most
	_check(late == 0, "In %d frames a picture was not painted with its part" % late)
	_check(most <= 7, "One frame of a battle paints %d pictures" % most)
	# A new window paints everything at once in its own pixels, and once more for
	# the portraits that are painted in that same frame.
	before = _paintings()
	hud.size = Vector2(1900, 1200)
	hud.camera.size = hud.size
	var corner := Vector2i((hud.size * hud.get_viewport().get_final_transform().get_scale()).ceil())
	await _frame()
	_check(_painted(before).values().min() == 1 and _painted(before).values().max() == 1, "A new size should paint every picture once")
	for part in hud.console.stack._parts:
		if part.picture:
			_check(Rect2i(Vector2i.ZERO, corner).encloses(part.picture._pixels), "The picture of %s leaves the window" % part.name)
	_check(hud.console.stack.get_node("frame").picture._pixels.end == corner, "The frame should reach the corner of the window")
	before = _paintings()
	await _frame()
	_check(_painted(before).values().min() == 1, "The pictures should be painted again once the portraits are there")
	await _frame()
	before = _paintings()
	await _frame()
	_check(_painted(before).values().reduce(func(sum, n): return sum + n, 0) <= 4, "And then they should be left alone")


func _building() -> void:
	var g := Skirmish.new({"commander": false, "seed": 5})
	g.player.credits = 9000
	await _open(g)
	var at := Vector2.INF
	for i in 300:
		at = Terrain.START[0] + Vector2.from_angle(i * 2.4) * (240 + i * 3)
		if g.player.problem("power", at) == "":
			break
	_check(g.player.place("power", at) == "", "No room for a plant")
	var drawn := await _play(g, 60)
	_check(drawn.clocks >= 20 and drawn.clocks <= 21, "A clock on a card moves %d times a second" % drawn.clocks)
	_check(drawn.cards <= 2, "The clock drags %d whole drawings of the cards along" % drawn.cards)
	_check(drawn.frame == 0 and drawn.land == 0 and drawn.sight == 0, "Building draws the plates again")
	var shown: float = g.player.buildings.back().work
	_check(_says("clocks", "%d%%" % floori(shown * 100)) or _says("clocks", "%d%%" % (floori(shown * 100) - 1)), "The clock does not show the work")
	g.player.credits -= 400
	drawn = await _play(g, 6)
	_check(drawn.stock == 1, "Money is out of date after six frames")


## Runs the match and hears it out, as the app does. Returns what was drawn.
func _play(g, frames: int) -> Dictionary:
	var before := _counts()
	for i in frames:
		g.update(TICK)
		var events: Array = g.events.duplicate()
		g.events.clear()
		orders.track(AWAY)
		hud.console.hear(events)
		await _frame()
	return _since(before)


func _camera() -> void:
	await _open(StandIn.new("opening"))
	hud.camera.center = Terrain.START[1]
	await _frame()
	var before := _counts()
	for i in 10:
		hud.camera.center += Vector2(40, 0)
		await _frame()
	_check(_since(before).sight == 10, "The view on the radar should follow the camera in every frame")
	hud.camera.zoom *= 1.1
	before = _counts()
	await _frame()
	_check(_since(before).sight == 1, "Zooming should change the view on the radar at once")


# --- Between two drawings --------------------------------------------------------

func _hover() -> void:
	await _open(StandIn.new("base"))
	var before := _counts()
	hud.pointer = _region("build/depot").get_center()
	await _frame()
	var drawn := _since(before)
	_check(drawn.cards == 1 and drawn.hint == 1, "A card should light up in the frame the pointer reaches it")
	_check(drawn.frame == 0 and drawn.stock == 0 and drawn.dock == 0, "Hovering one card draws other parts")
	_check(_says("hint", "REPAIR DEPOT"), "The hint should be there in the same frame")
	hud.pointer += Vector2(3, 2)
	before = _counts()
	await _frame()
	_check(_since(before).cards == 0 and _since(before).hint == 1, "Moving within a card only moves the hint")
	hud.pointer = _region("speed").get_center()
	before = _counts()
	await _frame()
	drawn = _since(before)
	_check(drawn.cards == 1 and drawn.dock == 1, "The old button goes out and the new one lights up together")
	hud.pointer = Vector2(300, 500)
	before = _counts()
	await _frame()
	_check(_since(before).dock == 1 and hud.console.stack.get_node("hint").texts.is_empty(), "Leaving the console leaves nothing behind")
	# A disabled button doesn't light up, so there is nothing to draw.
	before = _counts()
	hud.pointer = Vector2(hud.size.x - 4, 300)
	await _frame()
	_check(_since(before).frame == 0, "The bare plate is not a button")


## Holding a button down looks different from resting on it, and only there.
func _hold() -> void:
	await _open(StandIn.new("base"))
	var card := _region("build/depot")
	var cards = hud.console.stack.get_node("cards")
	hud.pointer = card.get_center()
	await _frame()
	_check(cards.held == Rect2(), "Resting on a card is not holding it")
	var down := [true]
	hud.down = func() -> bool: return down[0]
	var before := _counts()
	await _frame()
	_check(cards.held == card and _since(before).cards == 1, "A held card should sink in the same frame")
	_check(_since(before).dock == 0 and _since(before).stock == 0, "Holding one card draws other parts")
	hud.pointer = _region("build/district").get_center()
	await _frame()
	_check(cards.held == Rect2(), "The card next to it was never pressed")
	hud.pointer = card.get_center()
	await _frame()
	_check(cards.held == card, "Coming back holds it again")
	down[0] = false
	before = _counts()
	await _frame()
	_check(cards.held == Rect2() and _since(before).cards == 1, "Letting go should show at once")
	# Pressed on the field and dragged onto a card, it holds nothing.
	hud.pointer = Vector2(300, 400)
	await _frame()
	down[0] = true
	await _frame()
	hud.pointer = card.get_center()
	await _frame()
	_check(cards.held == Rect2(), "A drag from the field presses a card")
	hud.down = func() -> bool: return false


## A card, a panel and a row show one number, at any speed of the game.
func _percentages() -> void:
	var g := Skirmish.new({"commander": false, "seed": 5})
	g.player.credits = 9000
	await _open(g)
	var site := g.structure(g.player, "cannon", Terrain.START[0] + Vector2(-700, 900), 0.0, false)
	g.player.projects.append([site.id])
	g.refresh(g.player, true)
	hud.console.open("defense")
	var said := func(part: String) -> Array:
		return hud.console.stack.get_node(part).texts.map(func(item): return item[0]).filter(func(text): return text is String and text.ends_with("%"))
	for picked in [false, true]:
		hud.view.sites = [site.id] if picked else []
		await _play(g, 6)
		var apart := 0
		for i in 60:
			# Ten frames a second at double speed, with the pointer on the move.
			g.update(0.1)
			hud.pointer = _region(["speed", "city", "halt", "build/mortar"][i % 4]).get_center()
			hud.console.hear([])
			await _frame()
			apart += int(said.call("clocks").is_empty() or said.call("clocks")[0] not in said.call("panel"))
			if site.work > 0.9:
				site.work = 0.1
		_check(apart == 0, "%d of 60 frames show two different percentages" % apart)


## Another group is another page: its button and its cards, and nothing around them.
func _groups() -> void:
	await _open(StandIn.new("sea"))
	for group in ["ground", "air", "sea", "protect", "train", "support", "city"]:
		var before := _counts()
		_check(hud.console.act("group/" + group), "Nobody opens " + group)
		await _frame()
		var drawn := _since(before)
		_check(drawn.tabs == 1 and drawn.cards == 1, "%s should open in the next frame" % group)
		for part in ["frame", "land", "sight", "stock", "muster", "panel", "strip", "dock"]:
			_check(drawn[part] == 0, "Opening %s draws %s as well" % [group, part])
		await _agree("the group " + group)
		before = _counts()
		await _frames(60)
		_check(_since(before).tabs == 0 and _since(before).cards == 0, "%s is drawn again although nothing changed" % group)


func _clicks() -> void:
	await _open(StandIn.new("base"))
	var c := hud.console
	# The key goes through before the next frame is drawn.
	orders.action(hud.hit(_region("military").get_center()), c)
	_check("build/refinery" in _keys() and hud.hit(_region("build/refinery").get_center()) == "build/refinery", "Areas should last until the next frame")
	await _frame()
	_check("build/barracks" in _keys() and "build/refinery" not in _keys(), "A tab should open in the next frame")
	orders.action(hud.hit(_region("build/barracks").get_center()), c)
	await _frame()
	_check(_says("panel", "PLACING") and _says("cards", "BARRACKS"), "A card in hand should show in the next frame")
	orders.cancel()
	orders.action(hud.hit(_region("producer/factory").get_center()), c)
	await _frame()
	_check("train/tank" in _keys() and _says("panel", "VEHICLE WORKS"), "A producer should open in the next frame")
	orders.action(hud.hit(_region("switch").get_center()), c)
	await _frame()
	_check(_says("panel", "SWITCH ON"), "A switch should answer in the next frame")
	hud.speed = 2
	c.act("speed")
	await _frame()
	_check(_says("dock", "2×"), "The speed should answer in the next frame")
	hud.pointer = _region("speed").get_center()
	await _frame()
	hud.muted = true
	c.act("mute")
	var plates: int = c.stack.get_node("frame").drawn
	await _frame()
	_check(c.stack.get_node("frame").drawn == plates + 1, "The speaker should answer in the next frame")


func _gone() -> void:
	var g := Skirmish.new({"commander": false, "seed": 5})
	g.player.credits = 9000
	await _open(g)
	var site := g.structure(g.player, "shield", Terrain.START[0] + Vector2(-700, 900), 0.0, false)
	g.player.projects.append([site.id])
	g.refresh(g.player, true)
	hud.console.hear([{"type": "build", "side": "player", "id": site.id}])
	await _frames(AFTER)
	var row := _region("site/%d" % site.id)
	_check(row.has_area() and hud.hit(row.get_center()) == "site/%d" % site.id, "A new site should have its row after a few frames")
	await _frames(AFTER)
	var before := _counts()
	hud.console.stack.stir()
	g.player.credits += 1
	await _frame()
	_check(_since(before).values().reduce(func(sum, n): return sum + n, 0) <= 5, "A new building draws %s in one frame" % _since(before))
	await _frames(AFTER)
	# It falls, and nothing has been drawn since.
	g.remove(site)
	g.refresh(g.player, true)
	_check(hud.hit(row.get_center()) == "block", "A site that is gone can still be clicked")
	hud.console.hear([{"type": "collapse", "side": "player", "id": site.id, "kind": "shield", "pos": site.pos}])
	await _frame()
	_check(hud.hit(row.get_center()) != "site/%d" % site.id, "The row of a fallen site still leads somewhere")
	await _frames(AFTER)
	_check("site/%d" % site.id not in _keys(), "A site that is gone still has a row")

	var tank: Dictionary = g.spawn(g.player, "tank", Terrain.START[0] + Vector2(-500, 600))
	hud.view.army = [tank.id]
	await _frame()
	var hold := _region("hold")
	_check(hud.hit(hold.get_center()) == "hold" and _says("panel", "TANK"), "A selected tank should be in hand in the next frame")
	await _frames(12)
	var dots: int = hud.console.stack.get_node("forces").drawn
	g.remove(tank)
	_check(hud.hit(hold.get_center()) == "block", "A unit that is gone still takes orders")
	orders.track(AWAY)
	await _frame()
	_check("hold" not in _keys() and not _says("panel", "TANK"), "A unit that is gone is still in hand")
	await _frames(6)
	_check(hud.console.stack.get_node("forces").drawn > dots, "A unit that is gone stays on the radar")

	var b := g.structure(g.player, "barracks", Terrain.START[0] + Vector2(-500, 500))
	g.refresh(g.player, true)
	hud.view.sites = [b.id]
	await _frame()
	var train := _region("train/rifle")
	_check(hud.hit(train.get_center()) == "train/rifle", "The Barracks should offer its squads")
	g.remove(b)
	_check(hud.hit(train.get_center()) == "block" and hud.hit(_region("sell").get_center()) == "block", "A building that is gone still takes orders")


func _alerts() -> void:
	var g := StandIn.new("base")
	await _open(g)
	var alerts = hud.console.alerts
	g.events.clear()
	g.alert("attack", g.of("refinery"))
	hud.console.hear(g.events)
	var before := _counts()
	for i in 12:
		alerts.advance(TICK)
		await _frame()
	_check(_since(before).alerts == 12, "An alert slides in %d steps of 12" % _since(before).alerts)
	# However long a frame takes, the row has to arrive.
	g.alert("ready", g.of("radar"))
	hud.console.hear(g.events.slice(-1))
	await _frame()
	before = _counts()
	alerts.advance(1.0)
	await _frame()
	_check(_since(before).alerts == 1, "After a long frame an alert is still on its way")
	alerts.notes.remove_at(0)
	await _frame()
	_check(hud.hit(Vector2(100, 80)) == alerts.notes[0].key and hud.marker_positions.has(alerts.notes[0].key), "An alert should lead somewhere from its first frame")
	alerts.advance(0.1)
	await _frame()
	before = _counts()
	for i in 60:
		alerts.advance(TICK)
		await _frame()
	_check(_since(before).alerts == 0, "An alert that only waits is drawn %d times" % _since(before).alerts)
	_check(_since(before).rings == 30, "The alarm on the radar moves %d times a second" % _since(before).rings)
	alerts.advance(alerts.LIFE - alerts.FADE - alerts.age(alerts.notes[0]))
	before = _counts()
	for i in 60:
		alerts.advance(TICK)
		await _frame()
	_check(_since(before).alerts >= 19 and _since(before).alerts <= 21, "An alert fades in %d steps a second" % _since(before).alerts)
	_check(_since(before).rings <= 1, "An old alarm still moves on the radar")
	alerts.advance(2)
	await _frame()
	_check(not hud.hit(Vector2(100, 80)).begins_with("alert"), "An alert that faded can still be clicked")


## The module that names them is optional, so stand in for it.
class Scout extends Node:
	func _ready() -> void:
		add_to_group("ironvale_markers")

	func map_markers(state: Dictionary) -> Array:
		return Array(state.hostiles).map(func(pos): return {"pos": pos, "label": "!"})


func _arrows() -> void:
	var scout := Scout.new()
	root.add_child(scout)
	var g := Skirmish.new({"commander": false, "seed": 5})
	await _open(g)
	# In sight of the base, and out of the picture.
	var tank: Dictionary = g.spawn(g.rival, "tank", Terrain.START[0] + Vector2(500, 0))
	hud.camera.center = Terrain.START[0] - Vector2(900, 0)
	await _frames(12)
	var jump := func() -> Rect2: return _region("jump/0")
	_check(g.sees(tank.pos) and jump.call().has_area(), "An enemy outside the picture should get an arrow")
	var was: Rect2 = jump.call()
	tank.pos += Vector2(0, 90)
	await _frame()
	_check(jump.call() != was, "An arrow should follow its unit in every frame")
	was = jump.call()
	hud.camera.center += Vector2(0, 120)
	await _frame()
	_check(jump.call() != was, "An arrow should follow the camera in every frame")
	tank.pos = Terrain.current.starts[2]
	await _frame()
	_check(not g.sees(tank.pos) and not jump.call().has_area(), "An arrow gives away an enemy in the fog")
	scout.free()


## An arrow that would lie on the alerts or on the hackers at work steps aside.
func _aside() -> void:
	var scout := Scout.new()
	root.add_child(scout)
	var g := Skirmish.new({"commander": false, "seed": 5})
	g.player.credits = 9000
	await _open(g)
	var yard := g.structure(g.player, "bureau", Terrain.START[0] + Vector2(-700, 900))
	g.refresh(g.player, true)
	for i in 3:
		g.alert("ready", yard)
		hud.console.hear([{"type": "alert", "side": "player", "kind": ["ready", "attack", "blocked"][i], "id": yard.id, "pos": yard.pos}])
	for i in 4:
		g.Hack.create(g, g.player, yard.id, 0)
		g.player.hackers[i].merge({"op": "investigate", "target": g.rival.hq, "state": "breaking", "work": 0.1}, true)
	var tank: Dictionary = g.spawn(g.rival, "tank", Terrain.START[0])
	var near := 0
	for i in 24:
		# Around the field, so that every edge has its turn.
		hud.camera.center = Terrain.START[0] + Vector2.from_angle(TAU * i / 24) * 1500
		tank.pos = Terrain.START[0] + Vector2(200, 0)
		await _frames(7)
		for region in hud.regions:
			if region[1].begins_with("jump/"):
				near += 1
				for place: Rect2 in [hud.console.alerts.place(), hud.console.Tray.place(hud.console)]:
					_check(not place.intersects(region[0]), "An arrow lies on %s with the field at %d degrees" % [place, i * 15])
	_check(near >= 12, "Only %d arrows were there to look at" % near)
	scout.free()


# --- All at once -----------------------------------------------------------------

func _menus() -> void:
	await _open(StandIn.new("base"))
	hud.pointer = _region("build/depot").get_center()
	await _frame()
	var before := _counts()
	hud.menu = "directives"
	await _frame()
	_check(_since(before).values().min() == 1, "A page should darken every button behind it at once")
	_check("back" in _keys() and "build/depot" not in _keys(), "Only the page can be clicked")
	hud.menu = ""
	before = _counts()
	await _frame()
	_check(_since(before).values().min() == 1 and "build/depot" in _keys() and "back" not in _keys(), "Closing a page should bring the console back at once")
	hud.size = Vector2(1900, 1200)
	hud.camera.size = hud.size
	await _frame()
	_check(_region("speed").end.y > 1100 and _region("speed").end.x > 1800, "A resized window should be filled in the next frame")
	_check(hud.regions.all(func(region): return region[0].end.y <= 1200.5), "Areas of the old window are left")
	hud.menu = "survey"
	hud.survey.reset(hud.size)
	await _frame()
	_check(not hud.console.stack.visible and "outpost" in _keys() and "military" not in _keys(), "New Game should cover the console")
	hud.menu = ""
	await _frame()
	_check(hud.console.stack.visible and "military" in _keys(), "Going back should show the console in the next frame")


func _next_game() -> void:
	var g := StandIn.new("base")
	await _open(g)
	g.events.clear()
	g.alert("attack", g.of("refinery"))
	hud.console.hear(g.events)
	hud.view.sites = [g.of("factory").id]
	await _frame()
	_check("train/tank" in _keys(), "Something of the first game should be on the screen")
	var camera := Camera.new()
	camera.size = Vector2(1600, 900)
	hud.size = camera.size
	var next := StandIn.new("opening")
	orders = Commands.new(next, camera)
	hud.setup(next, orders, camera, Packs.new())
	_check(hud.get_children().filter(func(node): return node is Control).size() == 1, "The canvases of the first game are still there")
	await _frame()
	_check("build/refinery" in _keys() and "train/tank" not in _keys() and hud.marker_positions.is_empty(), "A loaded game should show itself and nothing else")
	_check(_says("stock", "850"), "A loaded game should show its own money")
	# The wave modes and the title draw on the hud itself.
	var mission := Mission.new({}, Mission.IDLE, true)
	hud.setup(mission, Orders.new(mission, camera), camera, Packs.new())
	hud.queue_redraw()
	await process_frame
	_check(hud.console == null and hud.get_children().all(func(node): return not node is Control), "A wave mode still carries the console")
	_check("works" in _keys() and "military" not in _keys(), "A wave mode should draw its own sidebar")
	_check(hud.hit(_region("works").get_center()) == "works", "A wave mode should answer as before")


# --- What is shown is true -------------------------------------------------------

## Everything on the screen, part by part, next to a complete new drawing.
func _agree(what: String) -> void:
	# The slowest part has its turn once in thirty frames.
	await _frames(31)
	var seen := {}
	for part in hud.console.stack._parts:
		seen[part.name] = [part.texts.duplicate(true), part.regions.duplicate(true)]
	var areas: Array = hud.regions.duplicate(true)
	hud.console.refresh()
	await _frame()
	for part in hud.console.stack._parts:
		_check(seen[part.name][0] == part.texts, "%s: %s shows something old" % [what, part.name])
		_check(seen[part.name][1] == part.regions, "%s: %s offers something old" % [what, part.name])
	_check(areas == hud.regions, what + ": the areas differ from a full drawing")


## Change one thing at a time without telling the console.
func _truth() -> void:
	for pair in [["city", ""], ["city", "refinery"], ["military", ""], ["military", "barracks"], ["defense", ""], ["defense", "bunker"], ["defense", "tesla"]]:
		var g := StandIn.new("base")
		await _open(g)
		hud.console.open(pair[0])
		if pair[1] != "":
			hud.view.sites = [g.of(pair[1]).id]
		for change in _changes(g):
			change[1].call()
			await _agree("%s with %s after %s" % [pair[0], pair[1] if pair[1] else "nothing", change[0]])
	var g := StandIn.new("base")
	await _open(g)
	hud.view.army = g.player_units()
	for change in _changes(g):
		change[1].call()
		await _agree("the army after " + change[0])
	g = StandIn.new("base")
	await _open(g)
	hud.view.army = [g.of("tank").id]
	for change in _changes(g):
		change[1].call()
		await _agree("a tank after " + change[0])
	g = StandIn.new("base")
	await _open(g)
	hud.console.open("defense")
	hud.view.placing = "missile"
	for change in _changes(g):
		change[1].call()
		await _agree("a card in hand after " + change[0])
	g = StandIn.new("base")
	await _open(g)
	hud.view.sites = [g.structures.filter(func(b): return b.raising == 1)[0].id]
	for change in _changes(g):
		change[1].call()
		await _agree("a site after " + change[0])


## Every number the console reads, alone. One that nobody watches would stay old.
func _numbers() -> void:
	var g := StandIn.new("base")
	await _open(g)
	for key in ["credits", "alloy", "supply", "demand", "crew_used", "crew_total", "builders_used", "builders_total", "per_minute"]:
		g.player.set(key, g.player.get(key) + (135 if key in ["credits", "per_minute"] else 1))
		await _agree("One more of " + key)
	for kind in ["hq", "vanguard"]:
		g.of(kind).hp *= 0.6
		await _agree("Damage to " + kind)
	g.phase = "won"
	await _agree("Victory")
	g.outposts.append(1)
	await _agree("A lookout")
	g.scouted.clear()
	await _agree("A lost trace")
	hud.speed = 3
	await _agree("Speed")
	hud.muted = true
	await _agree("Mute")
	hud.view.targeting = true
	await _agree("Aiming a strike")


## Everything that hackers, Labs and freight change, one at a time.
func _wires() -> void:
	for pair in [["bureau", "military"], ["lab", "military"], ["freight", "city"], ["power", "defense"], ["operator", "city"], ["", "city"], ["", "military"], ["armed", "city"]]:
		var g := StandIn.new("signals")
		await _open(g)
		hud.console.open(pair[1])
		if pair[0] == "operator":
			hud.view.army = [g.of("operator").id]
		elif pair[0] == "armed":
			hud.view.sites = [g.of("bureau").id]
			hud.view.aim = "hack"
			hud.view.hack = {"hacker": g.player.hackers[0].id, "op": "lock"}
		elif pair[0] != "":
			hud.view.sites = [g.of(pair[0]).id]
		# Let the alerts arrive, or their clocks come along with them.
		await _frame()
		hud.console.alerts.advance(1.0)
		for change in _signals(g):
			change[1].call()
			await _agree("%s on the %s tab after %s" % [pair[0] if pair[0] else "nothing", pair[1], change[0]])


	# What an investigator reads is asked for anew, and not only drawn anew.
	var g := StandIn.new("signals")
	await _open(g)
	_check(_says("reading", "12 units to Radar Station"), "The next attack should be on the screen")
	g.player.intercept = {"size": 31, "target": g.player.hq, "pos": Vector2.ZERO, "in": 9.0}
	await _frames(12)
	_check(_says("reading", "31 units to Command Center") and _says("reading", "9 s"), "A change of plan should show within twelve frames")


## Everything that aircraft and anti-air change, one at a time.
func _flights() -> void:
	for pair in [["airfield", "military"], ["jet", "city"], ["gunship", "city"], ["wing", "city"], ["skyguard", "defense"], ["factory", "city"], ["", "defense"], ["marking", "military"], ["patrol", "city"]]:
		var g := StandIn.new("air")
		await _open(g)
		hud.console.open(pair[1])
		var wing: Array = g.player_units().map(func(id): return id if id is Dictionary else g.find(id)).filter(func(u): return u.has("flight"))
		match pair[0]:
			"airfield", "marking": hud.view.sites = [g.of("airfield").id]
			"skyguard": hud.view.sites = [g.of("skyguard").id]
			"factory": hud.view.sites = [g.of("factory", "rival").id]
			"jet", "patrol": hud.view.army = [wing.filter(func(u): return u.kind == "jet")[1].id]
			"gunship": hud.view.army = [g.of("gunship").id]
			"wing": hud.view.army = wing.map(func(u): return u.id)
		if pair[0] == "marking":
			hud.view.aim = "mark"
		elif pair[0] == "patrol":
			hud.view.aim = "patrol"
		hud.console.hear(g.events)
		g.events.clear()
		await _frame()
		hud.console.alerts.advance(1.0)
		for change in _sorties(g):
			change[1].call()
			await _agree("%s on the %s tab after %s" % [pair[0] if pair[0] else "nothing", pair[1], change[0]])


## Everything that ships and harbors change, one at a time.
func _tides() -> void:
	for pair in [["shipyard", "military"], ["submarine", "city"], ["lander", "city"], ["frigate", "city"], ["fleet", "city"], ["all", "city"], ["offshore", "city"], ["", "city"], ["placing", "city"]]:
		var g := StandIn.new("sea")
		await _open(g)
		hud.console.open(pair[1])
		var ships: Array = g.units.filter(func(u): return u.owner == "player" and u.layer == "sea")
		match pair[0]:
			"shipyard", "offshore": hud.view.sites = [g.of(pair[0]).id]
			"submarine": hud.view.army = [ships.filter(func(u): return u.kind == "submarine")[1].id]
			"lander", "frigate": hud.view.army = [g.of(pair[0]).id]
			"fleet": hud.view.army = ships.map(func(u): return u.id)
			"all": hud.view.army = g.player_units()
			"placing": hud.view.merge({"placing": "offshore", "valid": false}, true)
		hud.console.hear(g.events)
		g.events.clear()
		await _frame()
		hud.console.alerts.advance(1.0)
		for change in _currents(g):
			change[1].call()
			await _agree("%s on the %s tab after %s" % [pair[0] if pair[0] else "nothing", pair[1], change[0]])
	StandIn.new("base")


func _currents(g) -> Array:
	var side = g.player
	var yard: Dictionary = g.of("shipyard")
	var of := func(kind: String) -> Array: return g.units.filter(func(u): return u.owner == "player" and u.kind == kind)
	var subs: Array = of.call("submarine")
	var craft: Dictionary = of.call("lander")[0]
	var frigate: Dictionary = of.call("frigate")[0]
	var berth: Dictionary = g.find(yard.dock[0])
	return [
		["work on the slip", func(): yard.progress[0] = 0.8],
		["a launch", func():
			yard.queue.pop_front()
			yard.progress[0] = 0.0
			g.spawn(side, "frigate", yard.pos)],
		["an empty slip", func(): yard.queue.clear()],
		["a repair", func(): berth.hp = 220],
		["the next one's turn", func():
			berth.mending = false
			g.find(yard.dock[1]).merge({"mending": true, "why": ""}, true)],
		["a ship that leaves the quay", func():
			yard.dock.pop_front()
			berth.merge({"why": "", "order": {"type": "move", "target": 0, "pos": Vector2(6000, 5600)}}, true)],
		["a clock that runs", func(): subs[1].shown = 130],
		["somebody who listens", func(): subs[1].heard = true],
		["a dive", func(): subs[1].merge({"heard": false, "shown": 0, "hidden": true}, true)],
		["a landing", func():
			for id in craft.aboard: g.find(id).inside = 0
			craft.aboard.clear()],
		["another boarding", func():
			craft.aboard.append(g.of("rifle").id)
			g.of("rifle").inside = craft.id],
		["a wounded passenger", func(): g.of("rifle").hp = 40],
		["a beach that is closed", func(): craft.why = "No beach here"],
		["a target in reach", func():
			var b: Dictionary = g.build(g.rival, "coastal", 2, frigate.pos + Vector2(200, 0))
			g.scouted[b.id] = b.duplicate(true)],
		["a target that is gone", func(): g.structures.erase(g.of("coastal", "rival"))],
		["a new deposit", func(): g.structures.erase(g.of("offshore"))],
		["a raise", func(): g.build(side, "offshore", 3, Vector2(8100, 5600))],
		["a power cut", func(): yard.merge({"working": false, "powered": false, "why": "Low power"}, true)],
		["an empty bank", func(): side.credits = 3],
		["a lost ship", func(): g.units.erase(frigate)],
	]


func _sorties(g) -> Array:
	var side = g.player
	var big: Dictionary = g.of("airfield")
	var jets: Array = g.units.filter(func(u): return u.owner == "player" and u.kind == "jet")
	var ship: Dictionary = g.of("gunship")
	var battery: Dictionary = g.of("skyguard")
	return [
		["a second of arming", func(): jets[1].cooldown = 6.3],
		["a jet that is armed", func(): jets[1].merge({"arms": 1.0, "cooldown": 0.0}, true)],
		["a take-off", func(): jets[0].merge({"flight": "flying", "armor": "air", "height": 1.0, "order": {"type": "attack", "target": g.of("factory", "rival").id, "pos": Vector2(7000, 2000)}}, true)],
		["an empty bomb bay", func(): jets[0].merge({"arms": 0.0, "retreating": true}, true)],
		["a landing", func(): jets[0].flight = "landing"],
		["a jet that can't fly", func(): jets[0].merge({"flight": "parked", "armor": "light", "arms": 1.0, "hp": 60, "retreating": false, "why": "Repairs wait for credits"}, true)],
		["another reason", func(): jets[0].why = "Too damaged to fly"],
		["a second one that can't fly", func(): jets[1].merge({"why": "Low power", "order": {"type": "guard", "target": 0, "pos": Vector2(5000, 2000)}}, true)],
		["both free to fly", func():
			jets[0].merge({"why": "", "hp": jets[0].max_hp}, true)
			jets[1].why = ""],
		["a jet on its pad", func(): jets[0].merge({"flight": "parked", "armor": "light", "height": 0.0, "retreating": false, "cooldown": 11.0, "order": {"type": "hold", "target": 0, "pos": Vector2(-1, -1)}}, true)],
		["rockets fired", func(): ship.arms = 0.31],
		["a hit on a Gunship", func(): ship.hp = 90],
		["a new order", func(): ship.order = {"type": "patrol", "target": 0, "pos": Vector2(5000, 2000), "to": Vector2(6000, 2000)}],
		["repairs", func(): jets[1].merge({"hp": 100, "mending": true}, true)],
		["production", func(): big.progress[0] = 0.8],
		["a finished jet", func():
			big.queue.pop_front()
			big.booked.pop_front()
			g.base(g.spawn(side, "jet", big.pos), big, 4, {"flight": "rolling"})],
		["an order taken back", func():
			big.queue.clear()
			big.progress.clear()
			big.booked.clear()],
		["the first point of a patrol", func(): hud.view.patrol = Vector2(4000, 4000) if hud.view.aim == "patrol" else Vector2(-1, -1)],
		["a missile fired", func(): battery.rounds = 1],
		["an empty battery", func(): battery.merge({"rounds": 0, "cooldown": 9.4}, true)],
		["a second of reloading", func(): battery.cooldown = 3.2],
		["a fresh pod", func(): battery.merge({"rounds": 6, "cooldown": 0.0}, true)],
		["a mark", func(): side.mark(g.of("hq", "rival").id)],
		["a mark taken off", func(): side.unmark(g.of("factory", "rival").id)],
		["less fuel", func(): for u in jets: u.left = maxi(0, u.left - 700)],
		["a second one without a pad", func(): ship.merge({"flight": "circling", "left": 1900, "home": 0, "pad": -1}, true)],
		["a pad for both", func():
			for u in jets + [ship]:
				if u.left > 0:
					u.merge({"left": 0, "flight": "flying", "home": big.id, "pad": 5}, true)],
		["a locked Airfield", func(): big.spell = {"lock": 1}],
		["a dark Airfield", func(): big.merge({"spell": {}, "working": false, "powered": false, "why": "Low power"}, true)],
		["less alloy", func(): side.alloy = 3],
		["no Airfield", func(): for b in g.structures.filter(func(b): return b.kind == "airfield"): g.structures.erase(b)],
		["no jets", func(): g.units = g.units.filter(func(u): return u.kind != "jet")],
	]


## A real Airfield at work. Every place that counts down for a jet says the same in
## the same frame, and nothing around them is drawn again because of it.
func _pads() -> void:
	var stage := Stage.new("highland-reach")
	stage.put("player", "hq", -900, 0)
	for y in [-300, 0, 300]:
		stage.put("player", "power", -600, y, 3)
	stage.put("player", "district", -900, 400, 3)
	var field := stage.put("player", "airfield", 0, 0, 2)
	var target := stage.put("rival", "power", 1500, 0)
	stage.put("rival", "hq", 4200, 0)
	stage.open(true)
	var g := stage.game
	_check(g.player.train(field.id, "jet") == "" and g.player.train(field.id, "jet") == "", "Order two jets")
	g.update(75.0)
	g.events.clear()
	await _open(g)
	hud.view.sites = [field.id]
	await _play(g, 31)
	var drawn := await _play(g, 60)
	_check(drawn.above == 0, "With two jets ready nothing runs, but it is drawn %d times" % drawn.above)
	_check(drawn.bench == 0 and drawn.panel == 0 and drawn.dock == 0, "A quiet Airfield is drawn %d, %d and %d times" % [drawn.bench, drawn.panel, drawn.dock])
	# Both are empty, as after a pass, and one of them started earlier.
	var jets: Array = field.pads.filter(func(id): return id > 0).map(func(id): return g.find(id))
	_check(jets.size() == 2, "Two jets on their pads")
	jets[0].merge({"arms": 0.0, "cooldown": 8.0}, true)
	jets[1].merge({"arms": 0.0, "cooldown": 8.0}, true)
	await _play(g, 31)
	drawn = await _play(g, 60)
	_check(drawn.above >= 15 and drawn.above <= 17, "What runs over the text moves %d times a second" % drawn.above)
	for part in ["bench", "panel", "dock", "cards", "stock", "tabs", "muster"]:
		_check(drawn[part] <= 2, "Arming drags %d drawings of %s along" % [drawn[part], part])
	var apart := 0
	var places := 0
	for i in 240:
		await _play(g, 1)
		var said: Array = hud.console.stack.get_node("above").texts.map(func(item): return item[0]).filter(func(text): return text.ends_with(" s"))
		places = maxi(places, said.size())
		apart += int(said.any(func(text): return text != said[0]))
	_check(places == 3 and apart == 0, "%d places count down, and %d times they differ" % [places, apart])
	hud.view.sites = []
	hud.view.army = [jets[0].id]
	jets[0].merge({"arms": 0.0, "cooldown": 9.0}, true)
	await _play(g, 31)
	drawn = await _play(g, 60)
	_check(drawn.panel <= 2, "A jet on its pad is drawn %d times a second" % drawn.panel)
	_check(target.hp > 0, "Nobody attacks yet")
	await _agree("A real jet on its pad")


func _signals(g) -> Array:
	var team: Array = g.player.hackers
	var lab: Dictionary = g.of("lab")
	var yard: Dictionary = g.of("freight")
	var plant: Dictionary = g.of("power")
	return [
		["a trace", func(): team[0].trace = 0.71],
		["a break-in", func(): team[1].work = 0.9],
		["a connection", func(): team[1].merge({"state": "connected", "work": 1.0, "trace": 0.1}, true)],
		["a rest", func(): team[2].rest = 300],
		["a return", func(): team[2].merge({"state": "idle", "rest": 0, "trace": 0.4}, true)],
		["an intruder's trace", func(): plant.breaches[0].merge({"trace": 0.8, "left": 4}, true)],
		["an intruder inside", func(): g.of("tesla").breaches[0].merge({"op": "takeover", "state": "connected", "left": 12}, true)],
		["a second intruder", func(): g.breach(plant, "investigate", 0.2)],
		["a defender", func(): team[2].merge({"op": "defend", "state": "connected", "trace": 0.0}, true)],
		["a new plan of attack", func(): g.player.intercept = {"size": 31, "target": plant.id, "pos": plant.pos, "in": 9.0}],
		["their bank", func(): g.rival.credits = 12],
		["their production", func(): g.of("factory", "rival").progress[0] = 0.8],
		["a project", func(): lab.research = 0.9],
		["a finished project", func():
			lab.merge({"project": "", "research": 0.0, "finished": ["armor", "loaders"]}, true)
			g.player.researched = ["armor", "loaders"]],
		["a bigger Lab", func(): lab.merge({"level": 3, "stats": g.book.stats("lab", 3)}, true)],
		["a rival Lab of our own", func(): g.build(g.player, "lab", 3, Terrain.START[0]).merge({"project": "grid", "research": 0.5}, true)],
		["a tight budget", func(): g.player.credits = 1400],
		["Ghost Protocols", func(): g.player.researched = ["armor", "loaders", "ghost"]],
		["a turn of the trucks", func(): for t in g.trucks: if t.get("kind") == "freight": t.merge({"state": "trading", "progress": 0.5, "cargo": 0.0}, true)],
		["a new trade", func(): yard.trade = "auto"],
		["a reason to wait", func():
			yard.wait = "Need more alloy"
			g.trucks.back().state = "idle"],
		["other limits", func(): g.player.orders.state.stock = [70, 90]],
		["an empty store", func(): g.player.alloy = 2],
		["a hire", func(): g.hacker(g.player, g.of("bureau").id)],
		["a raise", func(): g.of("bureau").merge({"level": 2, "stats": g.book.stats("bureau", 2)}, true)],
		["a march", func(): g.of("operator").moving = true],
		["a farewell", func(): team.remove_at(3)],
		["new scouting", func(): g.scouted.erase(g.of("cannon", "rival").id)],
		["a wall of distance", func(): g.reachable = false],
		["peace", func(): g.phase = "prep"],
		["an empty bank", func(): g.player.credits = 3],
		["a full house", func(): g.player.crew_used = g.player.crew_total],
		["a power cut", func():
			g.of("bureau").merge({"working": false, "why": "Low power"}, true)
			lab.merge({"working": false, "why": "Low power"}, true)
			yard.working = false],
		["an end to it all", func():
			plant.breaches.clear()
			g.of("tesla").breaches.clear()
			team.clear()],
	]


## A trace moves fifteen times a second. Nothing else has to because of it.
func _desks() -> void:
	var home := Terrain.START[0]
	var g := Skirmish.new({"commander": false, "seed": 5}, home)
	g.player.credits = 90000
	g.rival.credits = 90000
	var put := func(owner, kind: String) -> Dictionary:
		for i in 400:
			var at: Vector2 = home + Vector2.from_angle(i * 2.4) * (240 + i * 4)
			if g.player.problem(kind, at) in ["", "Requires Radar Station", "Requires Vehicle Works"]:
				var b: Dictionary = g.structure(owner, kind, at)
				g.refresh(owner, true)
				return b
		return {}
	for kind in ["power", "power", "power", "district", "factory", "radar"]:
		put.call(g.player, kind)
	var bureau: Dictionary = put.call(g.player, "bureau")
	var victim: Dictionary = {}
	for kind in ["power", "power"]:
		victim = put.call(g.rival, kind)
	var theirs: Dictionary = put.call(g.rival, "bureau")
	g.update(0.5)
	g.player.declare_war()
	var mine: Dictionary = g.player.buildings.filter(func(b): return b.kind == "power")[0]
	g.rival.scouted[mine.id] = mine.duplicate(true)
	g.player.recruit(bureau.id)
	g.rival.recruit(theirs.id)
	_check(g.player.hack(g.player.hackers[0].id, "investigate", victim.id) == "" and g.rival.hack(g.rival.hackers[0].id, "investigate", mine.id) == "", "Nobody breaks in")
	await _open(g)
	hud.view.sites = [bureau.id]
	# Once while they break in, and once while they are connected.
	for state in ["breaking", "connected"]:
		await _play(g, 30)
		_check(g.player.hackers[0].state == state, "The hacker is " + g.player.hackers[0].state)
		var drawn := await _play(g, 60)
		for part in ["below", "above"]:
			_check(drawn[part] >= 15 and drawn[part] <= 17, "While %s, what runs %s the text moves %d times a second" % [state, part, drawn[part]])
		for part in ["tray", "bench", "alerts"]:
			_check(drawn[part] <= 1, "While %s, a bar drags %d drawings of %s along" % [state, drawn[part], part])
		for part in ["cards", "tabs", "frame", "stock", "dock", "land", "sight", "clocks"]:
			_check(drawn[part] <= 2, "While %s, a trace drags %d drawings of %s along" % [state, drawn[part], part])
		_check(drawn.reading <= 5, "While %s, the reading is drawn %d times a second" % [state, drawn.reading])
		await _play(g, 420)
	# Every place that counts down for a hacker says the same in the same frame.
	var apart := 0
	var places := 0
	for i in 130:
		await _play(g, 1)
		var said: Array = hud.console.stack.get_node("above").texts.map(func(item): return item[0]).filter(func(text): return text is String and text.length() < 6 and text.left(1).is_valid_int())
		places = maxi(places, said.size())
		apart += int(said.any(func(text): return text != said[0]))
	_check(places == 3 and apart == 0, "%d places count down, and %d times they differ" % [places, apart])
	# The same seen from the plant they are in.
	hud.view.sites = [mine.id]
	await _play(g, 30)
	var drawn := await _play(g, 60)
	_check(drawn.panel <= 15, "A hacked building is drawn %d times a second" % drawn.panel)
	_check(drawn.bench == 0 or drawn.bench <= 15, "The deck moves %d times a second" % drawn.bench)
	# What a click leads to, between two drawings.
	var out := _region("unhack/%d" % g.player.hackers[0].id)
	_check(hud.hit(out.get_center()) == "unhack/%d" % g.player.hackers[0].id, "A hacker at work should have a way out")
	g.player.dismiss(g.player.hackers[0].id)
	_check(hud.hit(out.get_center()) == "block", "A hacker who is gone can still be told to leave")
	await _play(g, 8)
	_check(hud.console.stack.get_node("tray").texts.is_empty(), "A hacker who is gone still has a line")


func _changes(g) -> Array:
	var works: Dictionary = g.of("factory")
	return [
		["spending", func(): g.player.credits = 260],
		["a power cut", func():
			g.player.supply = 100
			g.player.dark = [works.id]
			works.working = false
			works.why = "Low power"],
		["a hit", func(): for b in g.structures: b.hp = ceili(b.hp * 0.5)],
		["progress", func():
			for b in g.structures:
				b.work = minf(1.0, b.work + 0.07) if b.raising else b.work
				if not b.queue.is_empty():
					b.progress[0] = 0.9],
		["a loss", func(): g.structures.erase(g.of("radar"))],
		["a truck", func():
			g.trucks[0].state = "loading"
			g.trucks[0].cargo = 0.8],
		["wounds", func(): for u in g.units: u.hp = ceili(u.hp * 0.6)],
		["promotion", func(): for u in g.units: u.level = 3],
		["a full Bunker", func(): g.of("bunker").garrison.append(g.of("rocket").id)],
		["a new order", func(): g.of("tank").order = {"type": "attack", "target": g.of("hq", "rival").id, "pos": Vector2.ZERO}],
		["recruits", func(): g.spawn(g.player, "tank", Terrain.START[0])],
		["war and peace", func(): g.phase = "prep"],
		["new orders", func(): g.player.orders.state.enabled = false],
	]


# --- Strategic weapons -------------------------------------------------------------

## Clocks run in every frame, and only their numbers may be drawn for that.
func _countdowns() -> void:
	for kind in ["", "silo", "bastion", "interceptor"]:
		for last in [false, true]:
			var g := StandIn.new("arsenal")
			if last:
				g.of("silo").clock = 28 * 60
			await _open(g)
			if kind != "":
				hud.view.sites = [g.of(kind).id]
			await _frames(40)
			var before := _counts()
			for i in 60:
				g.of("silo").clock -= 1
				g.of("silo", "rival").clock -= 1
				g.of("bastion").ready_in -= 1
				g.of("interceptor").cooldown -= 1.0 / 60.0
				await _frame()
			var drawn := _since(before)
			for part in drawn:
				# The hint looks around now and then, and the radar sweeps.
				_check(drawn[part] <= {"markers": 10, "forces": 10, "bases": 5, "hint": 5, "above": 15}.get(part, 0), "With clocks%s and %s, a second draws %s %d times" % [" in their last seconds" if last else "", kind if kind else "nothing", part, drawn[part]])
			_check(drawn.above == 15, "The numbers move %d times a second" % drawn.above)
	# A missile in the air moves on the radar as well.
	var g := StandIn.new("arsenal")
	await _open(g)
	var shot := g.missile(g.rival, g.of("hq").pos, 700)
	hud.console.hear(g.events)
	await _frames(60)
	var before := _counts()
	for i in 60:
		shot.left -= 1
		await _frame()
	var drawn := _since(before)
	_check(drawn.flights == 0 and drawn.silos == 0 and drawn.alerts == 0, "A missile on its way drags its banner along: %s" % drawn)
	_check(drawn.rings <= 30 and drawn.above == 15, "Its mark on the radar is drawn %d times" % drawn.rings)
	# Until it is gone. Then nothing of it runs on.
	g.missiles.clear()
	await _frames(20)
	before = _counts()
	await _frames(60)
	_check(_since(before).rings <= 30, "The radar should come to rest")
	_check(hud.console.stack.get_node("flights").texts.is_empty(), "A missile that has landed still has its banner")


## Everything about the five that can change while one looks at them.
func _strategic_truth() -> void:
	for kind in ["", "reactor", "satellite", "silo", "bastion", "interceptor", "army"]:
		var g := StandIn.new("arsenal")
		await _open(g)
		var c = hud.console
		if kind == "army":
			hud.view.army = g.player_units()
		elif kind != "":
			hud.view.sites = [g.of(kind).id]
		for change in [
			["less than a minute", func(): g.of("silo").clock = 55 * 60],
			["the last half minute", func(): g.of("silo").clock = 30 * 60],
			["the last half minute of theirs", func(): g.of("silo", "rival").clock = 29 * 60],
			["a missile that is ready", func(): g.of("silo").clock = 0],
			["an enemy Silo that was found", func(): g.scouted[g.of("silo", "rival").id] = g.of("silo", "rival").duplicate(true)],
			["a clock that stops", func(): g.of("silo", "rival").working = false],
			["a bill", func(): g.of("silo").merge({"clock": 240 * 60, "paid": false}, true)],
			["too little alloy", func(): g.player.alloy = 2],
			["too little money", func(): g.player.credits = 90],
			["a paid bill", func(): g.of("silo").paid = true],
			["a scan", func():
				g.of("satellite").ready_in = 60 * 60
				g.scans.append({"id": g.of("satellite").id, "pos": Vector2(9000, 1900), "radius": 450.0, "left": 600})],
			["the end of a scan", func(): g.scans.clear()],
			["a projector that is ready", func(): g.of("bastion").ready_in = 0],
			["a shield", func():
				g.of("bastion").ready_in = 240 * 60
				g.domes.append({"id": g.of("bastion").id, "side": "player", "pos": g.of("hq").pos, "radius": 350.0, "left": 400})],
			["the end of a shield", func(): g.domes.clear()],
			["a round", func(): g.of("interceptor").rounds = 3],
			["a full battery", func(): g.of("interceptor").merge({"rounds": 4, "cooldown": 0.0}, true)],
			["rations", func(): g.of("interceptor").ration = not g.of("interceptor").ration],
			["a hacked battery", func(): g.of("interceptor").spell = {"takeover": 4}],
			["a Housing beside the Reactor", func(): g.build(g.player, "district", 1, g.of("reactor").pos + Vector2(200, 0))],
			["a lock", func(): g.of("silo").merge({"spell": {"lock": 2}, "why": "Locked by hackers"}, true)],
			["a missile", func(): g.missile(g.rival, g.of("hq").pos, 600)],
			["a second missile", func(): g.missile(g.player, Vector2(9000, 1900), 700)],
			["an impact", func(): g.missiles.pop_front()],
			["peace", func(): g.phase = "prep"],
			["a lost Silo", func(): g.structures.erase(g.of("silo", "rival"))],
		]:
			change[1].call()
			await _agree("%s after %s" % [kind if kind else "nothing", change[0]])
	# The place of a pinned missile and what it would hit.
	var g := StandIn.new("arsenal")
	await _open(g)
	g.of("silo").clock = 0
	hud.view.sites = [g.of("silo").id]
	for step in [{"aim": "fire_silo"}, {"zero": Vector2(9030, 1700)}, {"zero": g.of("hq").pos}, {"zero": Vector2(-1, -1)}, {"aim": ""}, {"placing": "reactor", "pointer": g.of("hq").pos + Vector2(200, 0)}, {"pointer": Vector2(5200, 6900)}]:
		hud.view.merge(step, true)
		await _agree("aiming %s" % step)


## A real battle, looked at in the middle. Nothing may lag behind it.
func _battle() -> void:
	var stage := Stage.new("highland-reach", Vector2(2140, 1450))
	stage.battlefield()
	stage.open(true)
	var g := stage.game
	await _open(g)
	hud.view.army = g.player.units.map(func(u): return u.id)
	var most := 0
	for round in 4:
		hud.console.open(Rulebook.TABS[round % 3])
		var drawn := await _play(g, 60)
		for part in ["cards", "stock", "tabs", "dock", "panel", "muster", "forces", "bases"]:
			_check(drawn[part] <= 24, "A second of battle draws %s %d times" % [part, drawn[part]])
		await _agree("Battle %d" % round)


func _intruder_left() -> void:
	var stage := Stage.new("highland-reach")
	stage.put("player", "hq", 0, 0)
	var plant := stage.put("player", "power", -250, 0)
	var desk := stage.put("player", "bureau", 250, 0)
	stage.put("rival", "hq", 1200, 0)
	stage.put("rival", "power", 1100, 220)
	var enemy := stage.put("rival", "bureau", 900, 0)
	stage.hacker(desk)
	var guest := stage.hacker(enemy, "investigate", plant, "breaking", 0.2)
	stage.open()
	var g := stage.game
	await _open(g)
	var warning := hud.console.alerts
	var off := _region("shut/%d" % plant.id).get_center()
	var guard := _region("defend").get_center()
	_check(hud.hit(guard) == "defend" and hud.hit(off) != "block", "The player can answer a live break-in")
	hud.pointer = warning._rows[0].get_center()
	g.rival.unhack(guest.id)
	_check(hud.hit(guard) == "block" and hud.hit(off) == "block", "A departed intruder should not accept an answer")
	await _frame()
	_check(warning.notes.is_empty() and not _region("defend").has_area(), "The break-in should disappear on the first frame after leaving")
	await _frames(4)


func _lost_reading() -> void:
	var stage := Stage.new("highland-reach")
	stage.put("player", "hq", 0, 0)
	stage.put("player", "power", -250, 0)
	var desk := stage.put("player", "bureau", 250, 0)
	stage.put("rival", "hq", 1200, 0)
	var plant := stage.put("rival", "power", 700, 0)
	var agent := stage.hacker(desk, "investigate", plant, "connected")
	stage.open()
	var g := stage.game
	await _open(g)
	var key := "unhack/%d" % agent.id
	var button := _region(key)
	_check(button.has_area() and _says("reading", "READING THE ENEMY"), "An investigator has a reading and a leave button")
	g.Weapon.hit(g, plant, plant.hp, g.player.hq)
	g.Weapon.resolve(g)
	_check(agent.op == "" and hud.hit(button.get_center()) == "block", "A broken connection cannot be told to leave")
	hud.console.hear(g.events)
	await _frame()
	_check(hud.console.readings().is_empty() and not _says("reading", "READING THE ENEMY"), "Stop displaying a reading when its target falls")
	_check(not _region(key).has_area() and _says("tray", "destroyed"), "Show the reason for disconnecting in place of the leave button")


func _signals_on_radar() -> void:
	var stage := Stage.new("highland-reach", Vector2(2140, 1450))
	stage.put("player", "hq", -1450, 0)
	var plant := stage.put("player", "power", 0, 0)
	stage.put("rival", "hq", 1500, 0)
	var operator := stage.unit("rival", "operator", 670, 0)
	stage.hacker(operator, "investigate", plant, "connected", 1.0, 0.99999)
	stage.open()
	var g := stage.game
	g.update(TICK)
	await _open(g)
	_check(g.player.traced.has(operator.id) and not g.detected(operator.pos), "The trace alone reveals the operator")
	_check(hud.console.sighted.get(operator.id) == false, "A traced operator should give a contact on the minimap")
	g.update(10.0)
	await _frames(6)
	_check(not hud.console.sighted.has(operator.id), "The operator should disappear when the trace expires")
	stage.put("player", "radar", -200, 230)
	var veil := stage.put("rival", "veil", 820, 0)
	stage.open()
	g.rival.switch(veil.id)
	await _frames(8)
	_check(hud.console.sighted.has(operator.id), "Radar picks the operator up again")
	g.rival.switch(veil.id)
	var forces: int = _counts().forces
	for frame in 6:
		await _frame()
		if _counts().forces > forces:
			break
	_check(_counts().forces == forces + 1 and not g.detected(operator.pos) and not hud.console.sighted.has(operator.id),
			"A new minimap drawing must not use a contact from before the veil went up")


func _more_readings() -> void:
	var stage := Stage.new("highland-reach")
	stage.put("player", "hq", -500, 0)
	stage.put("player", "power", -500, 250, 3)
	var desk := stage.put("player", "bureau", -200, 0, 3)
	stage.put("rival", "hq", 900, 0)
	var agent := {}
	for i in 4:
		var target := stage.put("rival", "power" if i < 3 else "lab", 400, i * 230 - 400)
		agent = stage.hacker(desk, "investigate", target, "connected")
	stage.open()
	await _open(stage.game)
	_check(hud.console.readings().size() == 4, "All four investigators have a report")
	orders.action("hacker/%d" % agent.id, hud.console)
	await _frame()
	_check(hud.console.hacker().id == agent.id and _says("reading", Rulebook.name("lab").to_upper()), "Choosing the fourth investigator should bring their reading into view")


func _dark_hire() -> void:
	var stage := Stage.new("highland-reach")
	stage.put("player", "hq", -500, 0)
	stage.put("player", "power", -500, 250)
	var desk := stage.put("player", "bureau", -200, 0)
	stage.put("rival", "hq", 900, 0)
	stage.open()
	await _open(stage.game)
	orders.action("site/%d" % desk.id, hud.console)
	await _frame()
	_check(_says("bench", "Free seat"), "A working Bureau should offer its first seat")
	hud.pointer = _region("recruit/%d" % desk.id).get_center()
	orders.action("switch", hud.console)
	await _frames(12)
	var reason: String = stage.game.player.recruit(desk.id)
	_check(reason != "" and _says("bench", reason) and not _says("bench", "Free seat"), "An empty Bureau should say why it cannot hire")
	_check(_says("hint", reason), "The hiring hint should explain what needs to change")


func _lab_clock() -> void:
	var stage := Stage.new("highland-reach")
	stage.put("player", "hq", -500, 0)
	stage.put("player", "power", -500, 250)
	var lab := stage.put("player", "lab", -200, 0)
	stage.put("rival", "hq", 900, 0)
	stage.open()
	var g := stage.game
	await _open(g)
	orders.action("site/%d" % lab.id, hud.console)
	await _frame()
	orders.action("switch", hud.console)
	await _frame()
	_check(not lab.working and not _says("panel", "NOTHING LEFT") and _says("panel", lab.why.to_upper()), "An idle Lab that is off still has projects")
	orders.action("switch", hud.console)
	_check(g.player.research(lab.id, "mining") == "", "The Lab starts a project")
	await _frames(4)
	hud.pointer = _region("abandon").get_center() + Vector2(-48, 0)
	orders.action("switch", hud.console)
	await _frames(12)
	_check(not lab.working and _says("panel", "Stopped") and not _says("panel", " s left"), "The Lab clock should say when work stops")
	_check(_says("hint", "STOPPED") and not _says("hint", "RUNNING"), "The project hint should say when work stops")
	orders.action("switch", hud.console)
	lab.research = 0.99999
	g.Research.step(g, lab)
	await _frames(4)
	_check(_says("panel", "UPGRADE FOR MORE PROJECTS"), "A level one Lab can still unlock higher projects")
	var other := stage.put("player", "lab", 0, 270)
	stage.open()
	_check(g.player.research(other.id, "armor") == "", "A second Lab can take the other choice")
	lab.raising = 2
	g.finish_site(lab)
	await _frames(6)
	_check(_says("panel", "PICK A PROJECT") and _says("bench", "IN ANOTHER LAB"), "The upgraded Lab should offer this level and show the other Lab’s work")


func _freight_history() -> void:
	const Trade = preload("res://game/skirmish/jobs/trade.gd")
	var stage := Stage.new("highland-reach")
	stage.put("player", "hq", -500, 0)
	stage.put("player", "power", -500, 250)
	var yard := stage.put("player", "freight", -200, 0)
	stage.put("rival", "hq", 900, 0)
	stage.open()
	stage.explore("player")
	var g := stage.game
	await _open(g)
	var truck := stage.freight(yard, 0, -225, 0, "returning", "sell")
	Trade.deliver(g, truck, truck.rig.bill)
	hud.console.hear(g.events)
	g.events.clear()
	_check(hud.console.trips.has(yard.id), "The sale goes on the Terminal's ledger")
	_check(g.player.sell(yard.id) == "", "Sell the Terminal")
	hud.console.hear(g.events)
	await _frames(12)
	_check(hud.console.trips.is_empty(), "A sold Terminal should leave no trip history behind")


func _several_traces() -> void:
	const Hacks = preload("res://client/skirmish/console/hacks.gd")
	var stage := Stage.new("highland-reach")
	stage.put("player", "hq", -500, 0)
	stage.put("player", "power", -500, 250, 3)
	var a := stage.put("player", "bureau", -200, -250)
	var b := stage.put("player", "bureau", -200, 250)
	var target := stage.put("rival", "hq", 900, 0)
	var plant := stage.put("rival", "power", 750, 240)
	var first := stage.hacker(a, "investigate", target, "connected", 1.0, 0.99999)
	var second := stage.hacker(b, "investigate", plant, "connected", 1.0, 0.99999)
	stage.open()
	var g := stage.game
	await _open(g)
	g.update(TICK)
	hud.console.hear(g.events)
	for agent in [first, second]:
		var name := Hacks.callsign(hud.console, agent.id)
		_check(hud.console.alerts.notes.any(func(note): return note.id == agent.seat and name in note.text), "A trace should name the hacker in that Bureau: " + name)


func _refinery() -> void:
	var stage := Stage.new("highland-reach")
	stage.put("player", "hq", -500, 0)
	stage.put("player", "power", -500, 250)
	var lab := stage.put("player", "lab", -200, 0)
	var mine := stage.put("player", "refinery", 50, 240)
	stage.put("rival", "hq", 900, 0)
	stage.open()
	var g := stage.game
	await _open(g)
	hud.view.sites = [mine.id]
	await _frames(12)
	_check(_says("panel", str(mine.stats.load)) and _says("bench", "1 AT WORK"), "Show the original load of its truck")
	_check(g.player.research(lab.id, "mining") == "", "Start Deep Mining")
	lab.research = 0.99999
	g.Research.step(g, lab)
	hud.console.hear(g.events)
	await _frames(12)
	_check(_says("panel", str(mine.stats.load)), "Deep Mining should change the load even when the truck stands still")
	var current: Dictionary = mine.stats
	var facts := Rulebook.facts(mine.kind, mine.level, mine)
	mine.raising = 2
	g.finish_site(mine)
	for key in ["load", "alloy"]:
		var gain := Rulebook.gain(key, current[key], mine.stats[key])
		_check(facts.any(func(f): return f.key == key and f.gain == gain), "The level preview should include Deep Mining for " + key)


func _callsigns() -> void:
	const Hacks = preload("res://client/skirmish/console/hacks.gd")
	var stage := Stage.new("highland-reach")
	stage.put("player", "hq", -500, 0)
	stage.put("player", "power", -500, 250)
	var desk := stage.put("player", "bureau", -200, 0)
	stage.put("rival", "hq", 900, 0)
	stage.open()
	var first := stage.hacker(desk)
	stage.game._next_id = first.id + Hacks.SIGNS.size()
	var second := stage.hacker(desk)
	await _open(stage.game)
	var sign := Hacks.callsign(hud.console, second.id)
	_check(sign != Hacks.callsign(hud.console, first.id), "The two hackers need different names")
	stage.game.player.dismiss(first.id)
	_check(sign == Hacks.callsign(hud.console, second.id), "Dismissing one hacker must not rename the other")


func _many_connections() -> void:
	var stage := Stage.new("highland-reach", Vector2(2140, 1450))
	stage.put("player", "hq", -500, 0)
	stage.put("player", "power", -500, 250, 3)
	var a := stage.put("player", "bureau", -200, -250, 3)
	var b := stage.put("player", "bureau", -200, 250, 3)
	stage.put("rival", "hq", 900, 0)
	for i in 6:
		var plant := stage.put("rival", "power", 500, i * 230 - 600)
		stage.hacker(a if i < 3 else b, "investigate", plant, "connected")
	stage.open()
	await _open(stage.game)
	hud.size = Vector2(1280, 720)
	await _frames(2)
	for each in stage.game.player.hackers:
		var key := "unhack/%d" % each.id
		_check(_region(key).has_area() and hud.hit(_region(key).get_center()) == key, "Each of six connections should have a way out: " + key)
	var next := {}
	for i in 7:
		var operator := stage.unit("player", "operator", -50, i * 60)
		var plant := stage.put("rival", "power", 1050, i * 230 - 700)
		var each := stage.hacker(operator, "investigate", plant, "connected", 1.0, 0.98 if i == 5 else 0.0)
		if i == 5:
			next = each
	stage.open()
	await _frames(12)
	_check(_says("tray", "AND ") and _region("hacker/%d" % next.id).has_area(), "The overflow countdown should lead to the next trace")


func _remaining_trace() -> void:
	var stage := Stage.new("highland-reach", Vector2(2140, 1450))
	stage.put("player", "hq", -750, 0)
	stage.put("player", "power", -500, 250)
	var desk := stage.put("player", "bureau", -200, 0)
	var target := stage.put("rival", "hq", 900, 0)
	var agent := stage.hacker(desk, "investigate", target, "connected", 1.0, 0.8)
	stage.open()
	var g := stage.game
	g.Hack.Fog.remember(g.player, target)
	g.player.unhack(agent.id)
	await _open(g)
	orders.action("site/%d" % desk.id, hud.console)
	await _frame()
	orders.action("op/investigate", hud.console)
	orders.track(target.pos)
	await _frame()
	_check(orders.view.valid and orders.view.aim == "hack", "The same investigator can reconnect")
	_check(_says("panel", "up to 18 s") and _says("bench", "18 s"), "The old trace leaves at most eighteen seconds inside")
	g.update(4.5)
	await _frames(4)
	_check(_says("panel", "up to 27 s"), "The preview should follow the fading trace")
	orders.click(target.pos, false)
	g.update(8.0)
	_check(agent.state == "connected" and g.player.due(agent.id) == 27, "The preview should match an undefended connection")


func _researched_units() -> void:
	var stage := Stage.new("highland-reach")
	stage.put("player", "hq", -500, 0)
	stage.put("player", "power", -500, 250, 3)
	var lab := stage.put("player", "lab", -200, 0, 3)
	var works := stage.put("player", "factory", 50, 240, 3)
	stage.put("rival", "hq", 900, 0)
	stage.open()
	var g := stage.game
	await _open(g)
	hud.size = Vector2(2560, 1440)
	orders.action("site/%d" % works.id, hud.console)
	await _frames(3)
	_check(_says("bench", "450"), "The Siege Vehicle starts at 450 range")
	for id in ["armor", "barrels"]:
		_check(g.player.research(lab.id, id) == "", "Start " + id)
		lab.research = 0.99999
		g.Research.step(g, lab)
	var siege := stage.unit("player", "siege", 0, 0)
	hud.console.hear(g.events)
	hud.pointer = _region("train/siege").get_center()
	await _frames(12)
	var reach := str(roundi(siege.range))
	_check(_says("bench", reach), "The production card should have the range of a new Siege Vehicle")
	_check(_says("hint", reach) and _says("hint", str(siege.max_hp)), "Training should quote the upgraded range and armor")
	orders.action("site/%d" % siege.id, hud.console)
	await _frames(2)
	hud.pointer = _region("refit").get_center()
	await _frames(2)
	_check(_says("panel", reach) and _says("hint", reach + " →"), "The vehicle and its refit should agree on its range")


func _grounded() -> void:
	var stage := Stage.new("highland-reach")
	stage.put("player", "hq", -900, 0)
	stage.put("player", "power", -600, 0, 3)
	var field := stage.put("player", "airfield", 0, 0, 2)
	var jet := stage.based(field, "jet", 0)
	stage.based(field, "jet", 1)
	stage.put("rival", "hq", 4200, 0)
	stage.open(true)
	var side := stage.game.player
	await _open(stage.game)
	orders.action("site/%d" % jet.id, hud.console)
	await _frames(AFTER)
	_check(side.strike_ready() == "" and _says("panel", "Ready on its pad"), "Two jets ready")
	_check(side.switch(field.id) == "", "Cut power to the Airfield")
	await _frames(15)
	_check(side.strike_ready() != "" and _says("panel", "Its Airfield is dark"), "An armed jet at a dark field can't take off")
	_check(_says("dock", "Airfield offline"), "Explain why two armed jets cannot strike")


func _lost_strike() -> void:
	var stage := Stage.new("highland-reach")
	stage.put("player", "hq", -900, 0)
	stage.put("player", "power", -600, 0, 3)
	var field := stage.put("player", "airfield", 0, 0, 2)
	stage.based(field, "jet", 0)
	var jet := stage.based(field, "jet", 1)
	stage.put("rival", "hq", 4200, 0)
	stage.open(true)
	var g := stage.game
	await _open(g)
	orders.action("site/%d" % jet.id, hud.console)
	orders.action("primary", hud.console)
	_check(hud.view.targeting, "Pick a strike target")
	g.player.switch(field.id)
	orders.click(field.pos, false)
	_check(not orders.aiming() and hud.view.army == [jet.id], "Losing the strike on release neither aims nor picks the Airfield")
	g.player.switch(field.id)
	orders.action("primary", hud.console)
	_check(hud.view.targeting, "Pick a strike target again")
	g.remove(jet)
	orders.track(field.pos)
	_check(not orders.aiming(), "Stop offering the strike after losing a jet")


func _flight_keys() -> void:
	var stage := Stage.new("highland-reach")
	stage.put("player", "hq", -900, 0)
	stage.put("rival", "hq", 4200, 0)
	var tank := stage.unit("player", "tank", -300, 0)
	var jet := stage.craft("player", "jet", 0, 0)
	stage.open(true)
	await _open(stage.game)
	orders._selection(true, [tank.id, jet.id])
	await _frames(AFTER)
	var buttons := []
	for key in ["patrol", "land", "mark"]:
		var at := _region(key).get_center()
		_check(hud.hit(at) == key, "Offer " + key + " to a mixed selection")
		buttons.append(at)
	stage.game.remove(jet)
	orders.track(AWAY)
	for at in buttons:
		_check(hud.hit(at) == "block", "An order for a lost jet survived: " + hud.hit(at))


func _hidden_pursuit() -> void:
	var stage := Stage.new("highland-reach")
	stage.put("player", "hq", -900, 0)
	stage.put("rival", "hq", 4200, 0)
	var field := stage.put("player", "airfield", 0, 0)
	var drone := stage.based(field, "drone", 0, Vector2.ZERO)
	var scout := stage.unit("player", "scout", 1800, 0)
	var tank := stage.unit("rival", "tank", 1800, 100)
	stage.open(true)
	var g := stage.game
	_check(g.player.attack([drone.id], tank.id) == "", "Follow a visible tank")
	await _open(g)
	orders.action("site/%d" % drone.id, hud.console)
	await _frames(AFTER)
	_check(_says("panel", "Following " + Rulebook.name("tank")), "Identify the visible target")
	scout.pos = stage.middle
	g.player.intel.reset(g.player)
	g.refresh(g.player, true)
	await _frames(15)
	_check(not g.sees(tank.pos) and _says("panel", "Following") and not _says("panel", Rulebook.name("tank")), "The panel still identifies a hidden target")
	var before: Array = hud.console.stack.get_node("panel").texts.duplicate()
	g.remove(tank)
	await _frames(15)
	_check(hud.console.stack.get_node("panel").texts == before, "A hidden loss changed the pursuit panel")


func _fuel() -> void:
	var stage := Stage.new("highland-reach")
	stage.put("player", "hq", -900, 0)
	stage.put("rival", "hq", 4200, 0)
	var jet := stage.craft("player", "jet", 0, 0, {"flight": "circling", "left": 600})
	var drone := stage.craft("player", "drone", 500, 0, {"flight": "circling", "left": 1200})
	stage.open(true)
	await _open(stage.game)
	var c = hud.console
	var alarms = c.alerts
	_check(c.place_of("alert") == jet.pos, "The first aircraft runs out in ten seconds")
	alarms._beat = 0
	jet.hp = 0
	stage.game.remove(jet)
	await _frame()
	_check(c.place_of("alert") == drone.pos and alarms.notes[0].id == drone.id, "The fuel alarm still goes to a lost jet")
	drone.left = 0
	await _frame()
	_check(alarms.notes.is_empty(), "Stop the clock when a pad becomes free")


func _bomb_load() -> void:
	var stage := Stage.new("highland-reach")
	stage.put("player", "hq", -900, 0)
	stage.put("rival", "hq", 4200, 0)
	var field := stage.put("player", "airfield", 0, 0, 2)
	var goal := stage.middle + Vector2(700, 0)
	var jet := stage.based(field, "jet", 0, Vector2(150, 0), {"run": {"from": goal - Vector2(500, 0), "to": goal, "dropped": 0}, "angle": 0.0})
	jet.order = {"type": "strike", "target": 0, "pos": goal}
	stage.open(true)
	var g := stage.game
	await _open(g)
	orders.action("site/%d" % jet.id, hud.console)
	for i in 90:
		g.update(TICK)
		if jet.run.get("dropped", 0) == 3:
			break
	await _frames(AFTER)
	_check(jet.run.get("dropped") == 3 and _says("panel", "On an airstrike") and _says("panel", "50%"), "With three bombs left a jet is still on its pass")
	g.update(0.25)
	await _frames(AFTER)
	_check(_says("panel", "Coming home") and _says("panel", "EMPTY"), "After six bombs it returns empty")


func _sold_field() -> void:
	var stage := Stage.new("highland-reach")
	stage.put("player", "hq", -900, 0)
	stage.put("rival", "hq", 4200, 0)
	var field := stage.put("player", "airfield", 0, 0)
	var drone := stage.based(field, "drone", 0, Vector2(500, 0))
	stage.open(true)
	await _open(stage.game)
	orders.action("site/%d" % field.id, hud.console)
	await _frames(AFTER)
	var key := "pad/%d" % drone.id
	var point := _region(key).get_center()
	_check(hud.hit(point) == key, "A pad can select a drone away from home")
	_check(stage.game.player.sell(field.id) == "" and drone.home == 0, "Sell while the drone is away")
	orders.track(AWAY)
	_check(hud.hit(point) == "block", "An Airfield that was sold still offers its pad")


func _mark_orders() -> void:
	var stage := Stage.new("highland-reach")
	stage.put("player", "hq", -900, 0)
	stage.put("player", "power", -600, 0, 3)
	var field := stage.put("player", "airfield", 0, 0, 2)
	var jet := stage.based(field, "jet", 0)
	stage.based(field, "jet", 1)
	var target := stage.put("rival", "hq", 2400, 0)
	stage.unit("player", "scout", 2600, 0)
	stage.open(true)
	var g := stage.game
	await _open(g)
	orders.action("site/%d" % field.id, hud.console)
	orders.action("mark", hud.console)
	await _frames(AFTER)
	_check(_says("panel", "automation"), "Marking needs to say how to send the jets")
	orders.click(target.pos, false)
	g.update(2.0)
	_check(g.player.orders.marks == [target.id] and jet.flight == "parked", "A mark waits with automation off")
	g.player.orders.enabled = true
	g.update(1.0)
	_check(jet.flight == "flying" and jet.order.target == target.id, "Automation sends the pair to the mark")


## Lose contact one frame after the radar paints a submarine. Neither the
## symbol nor the count should wait for another sweep.
func _dive() -> void:
	var g := StandIn.new("sea")
	g.phase = "combat"
	g.intel.coverage.fill(0)
	var sub: Dictionary = g.of("submarine", "rival")
	await _open(g)
	var c = hud.console
	var quiet: int = c.sighted.size()
	sub.hidden = false
	c.refresh()
	await _frame()
	while c.stack._frame % c.stack.LOOK != 2:
		await _frame()
	_check(c.sighted.has(sub.id) and _says("dock", "%d CONTACT" % (quiet + 1)), "Show the surfaced contact")
	var before := _counts()
	sub.hidden = true
	await _frame()
	_check(not c.sighted.has(sub.id) and _since(before).forces == 1, "Clear the radar on the frame a submarine dives")
	_check(_says("dock", "%d CONTACT" % quiet if quiet else "NO CONTACTS"), "Remove the diver from the count in the same frame")
	StandIn.new("base")
