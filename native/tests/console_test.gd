extends SceneTree
## Draws the Skirmish console for every state and window height and reads back
## what it put on the screen: each text with its ink, and each click area.
const Hud = preload("res://client/ui/hud.gd")
const Camera = preload("res://client/input/camera.gd")
const Commands = preload("res://client/skirmish/commands.gd")
const Console = preload("res://client/skirmish/console/console.gd")
const Layout = preload("res://client/skirmish/console/layout.gd")
const Rulebook = preload("res://client/skirmish/console/rulebook.gd")
const Cards = preload("res://client/skirmish/console/cards.gd")
const Roster = preload("res://tests/support/roster.gd")
const StandIn = preload("res://tests/support/skirmish_stand_in.gd")
const Skirmish = preload("res://game/skirmish/skirmish.gd")
const Mission = preload("res://game/mission.gd")
const Orders = preload("res://client/input/orders.gd")
const Maps = preload("res://kernel/maps.gd")
const Terrain = preload("res://game/terrain.gd")
const HEIGHTS := [720, 800, 900, 1080, 1200, 1440]
const PAGES := ["directives", "economy", "help", "pause", "won", "lost"]
var _passed := 0
var _failed := 0
var hud: Probe
var _seen := {}


## The packs a mission would bring. None here.
class Packs extends RefCounted:
	var packs := []
	var errors := []
	func structures() -> Dictionary: return {}
	func tips() -> Array: return []


## A hud that remembers every text it draws and where its ink lies. The console's
## canvases report theirs as well, unless a page covers them.
class Probe extends "res://client/ui/hud.gd":
	var texts := []
	var clipped := []

	func _init() -> void:
		canvas = Canvas

	func label(text: String, x: float, y: float, px := 20, color := WHITE, w := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT, font: Font = DISPLAY) -> void:
		super(text, x, y, px, color, w, align, font)
		note_label(text, x, y, px, w, align, font)

	func note_label(text: String, x: float, y: float, px: int, w: float, align: HorizontalAlignment, font: Font) -> void:
		if text.strip_edges() == "":
			return
		var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		if w > 0 and wide > w + 1:
			clipped.append("%s needs %d of %d" % [text, wide, w])
		var left := x
		if w > 0 and align != HORIZONTAL_ALIGNMENT_LEFT:
			left += (w - wide) * (0.5 if align == HORIZONTAL_ALIGNMENT_CENTER else 1.0)
		texts.append([text, Rect2(left, y - px * 0.36, wide, px * 0.7)])

	func paragraph(text: String, x: float, y: float, w: float, lines := 2, col := MUTED, px := 18, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
		super(text, x, y, w, lines, col, px, align)
		note_paragraph(text, x, y, w, lines, px)

	func note_paragraph(text: String, x: float, y: float, w: float, lines: int, px: int) -> void:
		var all := BODY.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, w, px)
		var shown := BODY.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, w, px, lines)
		if all.y > shown.y + 1:
			clipped.append("%s runs past %d lines" % [text, lines])
		texts.append([text, Rect2(x, y + 3, w, shown.y - 6)])

	func area(r: Rect2, key: String) -> void:
		super(r, key)
		# A page covers everything drawn before it.
		if key == "block" and r.position == Vector2.ZERO and r.size == size:
			texts.clear()
			clipped.clear()


class Canvas extends "res://client/skirmish/console/sheet.gd":
	func label(text: String, x: float, y: float, px := 20, color := WHITE, w := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT, font: Font = DISPLAY) -> void:
		super(text, x, y, px, color, w, align, font)
		if hud.menu == "":
			hud.note_label(text, x, y, px, w, align, font)

	func paragraph(text: String, x: float, y: float, w: float, lines := 2, col := MUTED, px := 18, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
		super(text, x, y, w, lines, col, px, align)
		if hud.menu == "":
			hud.note_paragraph(text, x, y, w, lines, px)


func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error(message)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var maps := Maps.new()
	maps.discover()
	Terrain.use_map(maps.find("highland-reach"))
	hud = Probe.new()
	hud.sound_available = true
	root.add_child(hud)
	for height in HEIGHTS:
		_modules(height)
		for complete in [false, true]:
			await _states(height, complete)
			await _reach(height, complete)
	await _newcomer()
	await _card_states()
	await _wall_job()
	await _stopped_truck()
	await _income()
	await _blueprint()
	await _alerts()
	await _old_alerts()
	await _producers()
	_table()
	await _new_game()
	await _real_match()
	await _wave_modes()
	hud.free()
	Rulebook.structures = Rulebook.Buildings
	Rulebook.units = Rulebook.Soldiers
	print("Console: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed else 0)


func _open(g, height := 900, book = null, roster = null) -> Console:
	Rulebook.structures = book if book else (g.book if g is StandIn else Rulebook.Buildings)
	Rulebook.units = roster if roster else (g.roster if g is StandIn else Rulebook.Soldiers)
	var camera := Camera.new()
	camera.size = Vector2(1600, height)
	hud.size = camera.size
	hud.pointer = Vector2(-1, -1)
	hud.setup(g, Commands.new(g, camera), camera, Packs.new())
	hud.menu = ""
	return hud.console


func _drawn() -> void:
	hud.texts.clear()
	hud.clipped.clear()
	# These checks read a whole picture, so ask for one.
	if hud.console:
		hud.console.refresh()
	hud.queue_redraw()
	await process_frame
	await process_frame


func _keys() -> Array:
	return hud.regions.map(func(region): return region[1])


func _region(key: String) -> Rect2:
	for region in hud.regions:
		if region[1] == key:
			return region[0]
	return Rect2()


func _says(text: String) -> bool:
	return hud.texts.any(func(item): return text in item[0])


## Press a region the way the pointer would, and let the console act on it.
func _press(key: String) -> bool:
	var r := _region(key)
	if not r.has_area() or hud.hit(r.get_center()) != key:
		return false
	return hud.console.act(key)


# --- Nothing overlaps --------------------------------------------------------------

func _modules(height: int) -> void:
	for most in [9, 14, 40]:
		var places := Layout.solve(Vector2(1600, height), most)
		var last := 51.0
		for part in ["map", "stock", "tabs", "deck", "jump", "panel", "orders", "dock"]:
			var r: Rect2 = places[part]
			_check(r.position.y >= last and r.size.y > 0, "%s starts inside the module above it at %d" % [part, height])
			last = r.end.y
		_check(last <= height, "The dock leaves a %d pixel window" % height)
		var cell: Vector2 = places.cell
		_check(cell.x * 4 + 18 <= places.deck.size.x and places.rows * (cell.y + 6) - 6 <= places.deck.size.y + 0.5, "Cards leave the deck at %d" % height)
	var standard := Layout.solve(Vector2(1600, 900), 9)
	_check(standard.rows == 3 and standard.cell == Vector2(67, 66), "A 900 pixel window shows twelve cards")


func _clean(what: String) -> void:
	_check(hud.clipped.is_empty(), "%s cuts off text: %s" % [what, "; ".join(hud.clipped)])
	var texts: Array = hud.texts
	var crowded := []
	for i in texts.size():
		for j in range(i + 1, texts.size()):
			# A shadow repeats its text one pixel over.
			if texts[i][0] == texts[j][0] and texts[i][1].position.distance_to(texts[j][1].position) < 2:
				continue
			# Neighbours on a line need a little air between them.
			var shared: Rect2 = texts[i][1].grow_individual(1, 0, 1, 0).intersection(texts[j][1].grow_individual(1, 0, 1, 0))
			if shared.size.x > 0.5 and shared.size.y > 1.5:
				crowded.append("'%s' on '%s'" % [texts[j][0], texts[i][0]])
	_check(crowded.is_empty(), "%s overlaps text: %s" % [what, ", ".join(crowded.slice(0, 5))])
	var clashes := []
	var live: Array = hud.regions.filter(func(region): return region[1] != "block")
	for i in live.size():
		_seen[live[i][1]] = true
		_check(Rect2(Vector2.ZERO, hud.size).encloses(live[i][0]), "%s puts %s outside the window" % [what, live[i][1]])
		for j in range(i + 1, live.size()):
			var shared: Rect2 = live[i][0].intersection(live[j][0])
			if shared.size.x > 0.01 and shared.size.y > 0.01:
				clashes.append("%s on %s" % [live[j][1], live[i][1]])
	_check(clashes.is_empty(), "%s overlaps click areas: %s" % [what, ", ".join(clashes.slice(0, 5))])
	if hud.menu == "":
		var left: float = hud.size.x - Hud.WIDTH
		var outside: Array = texts.filter(func(item): return item[1].end.x > left + 2 and (item[1].position.x < left + 8 or item[1].end.x > hud.size.x - 5))
		_check(outside.is_empty(), "%s writes over the edge of the console: %s" % [what, outside.map(func(item): return item[0])])


func _states(height: int, complete: bool) -> void:
	var name := "%s at %d" % ["32 buildings" if complete else "0.11", height]
	for scene in ["opening", "base", "blackout", "poor"]:
		var g := StandIn.new(scene, complete)
		var c := _open(g, height)
		for tab in Rulebook.TABS:
			for page in c.pages(tab):
				c.open(tab, page)
				await _drawn()
				_clean("%s %s %s %d" % [name, scene, tab, page + 1])
	var g := StandIn.new("base", complete)
	var c := _open(g, height)
	# Late in a long match every number is wide.
	var late := {"credits": 128450, "alloy": 500, "per_minute": 12840, "earned": 3456789, "supply": 1650, "demand": 1720, "crew_used": 148, "crew_total": 160, "dark": range(1, 28)}
	var usual := {}
	for key in late:
		usual[key] = g.player.get(key)
		g.player.set(key, late[key])
	for i in 130:
		g.spawn(g.player, "tank", Terrain.START[0])
	await _drawn()
	_clean(name + " late in the match")
	for page in ["directives", "economy"]:
		hud.menu = page
		await _drawn()
		_clean("%s late in the match on page %s" % [name, page])
	hud.menu = ""
	for key in usual:
		g.player.set(key, usual[key])
	g.units = g.units.slice(0, -130)
	var view: Dictionary = hud.view
	for kind in ["attack", "power", "ready", "blocked"]:
		g.alert(kind, g.of("refinery" if kind == "attack" else "factory"))
	g.collapse(g.of("gatling"))
	c.hear(g.events)
	# Each kind of building once, on both sides, finished or not.
	var shown := {}
	for b in g.structures:
		var key := [b.kind, b.owner, b.ready, b.raising > 0, b.garrison.is_empty(), b.queue.is_empty()]
		if shown.has(key):
			continue
		shown[key] = true
		if b.owner == "rival":
			g.scouted[b.id] = b
		view.sites = [b.id]
		await _drawn()
		_clean("%s with %s selected" % [name, b.kind])
	view.sites = g.structures.filter(func(b): return b.owner == "player").map(func(b): return b.id)
	await _drawn()
	_clean(name + " with the whole base selected")
	view.sites = []
	for kind in Rulebook.units.ids():
		if not g.of(kind).is_empty():
			view.army = [g.of(kind).id]
			await _drawn()
			_clean("%s with %s selected" % [name, kind])
	g.of("tank").refitting = true
	view.army = [g.of("tank").id]
	await _drawn()
	_clean(name + " during a refit")
	view.army = g.player_units()
	await _drawn()
	_clean(name + " with the army selected")
	for mode in ["targeting", "rallying", "planning"]:
		view[mode] = true
		await _drawn()
		_clean("%s while %s" % [name, mode])
		view[mode] = false
	for aim in ["guard", "enter", "mend", "capture"]:
		view.aim = aim
		await _drawn()
		_clean("%s while aiming %s" % [name, aim])
	view.aim = ""
	view.army = []
	for kind in Rulebook.priced():
		view.placing = kind
		c.show_card(kind)
		await _drawn()
		_clean("%s placing %s" % [name, kind])
		_check("build/" + kind in _keys(), "The card of %s is not on the page it opens" % kind)
	view.placing = ""
	for page in PAGES:
		hud.menu = page
		await _drawn()
		_clean("%s on page %s" % [name, page])
		_check("back" in _keys() or page in ["won", "lost"], "Page %s has no way back" % page)
	hud.menu = ""


# --- Every card in two clicks ------------------------------------------------------

func _reach(height: int, complete: bool) -> void:
	var g := StandIn.new("base", complete)
	var c := _open(g, height)
	await _drawn()
	var first := _keys().filter(func(key): return key in Rulebook.TABS or key.begins_with("page/"))
	var found := {}
	for key in first:
		c = _open(g, height)
		await _drawn()
		_check(_press(key), "%s does not respond at %d" % [key, height])
		await _drawn()
		for card in _keys().filter(func(each): return each.begins_with("build/")):
			if hud.hit(_region(card).get_center()) == card:
				found[card.trim_prefix("build/")] = true
	for kind in Rulebook.priced():
		_check(found.has(kind), "%s takes more than two clicks at %d" % [kind, height])
	_check(not found.has("hq"), "The headquarters is for sale")
	_check(found.size() == (32 if complete else 18) + int(complete), "%d cards at %d" % [found.size(), height])
	if height >= 900:
		_check(c.pages("city") == 1 and c.pages("military") == 1, "City and Military fit one page at %d" % height)
	# Brackets walk through every page of every tab and come back.
	c.open("city")
	var steps := 0
	while steps < 12:
		c.turn(1)
		steps += 1
		if c.tab == "city" and c.leaf.city == 0:
			break
	_check(steps == c.pages("city") + c.pages("military") + c.pages("defense"), "Turning pages skips one at %d" % height)


# --- A building nobody planned -----------------------------------------------------

func _newcomer() -> void:
	var book := Roster.structures()
	var roster := Roster.units()
	book.specs.foundry = {
		"name": "Moon Foundry", "tab": "military", "order": 25, "price": 1234, "power": 17, "radius": 80.0, "sight": 450.0,
		"class": "military", "needs": ["radar"], "text": "Casts parts nobody has asked for yet.",
		"adds": ["One crucible", "Two crucibles", "Three crucibles"], "facts": [["HEAT", "heat"]],
		"jobs": {"produce": {"units": ["golem"], "lines": 1}, "cast": {"heat": [310, 420, 530]}},
	}
	roster.specs.golem = roster.specs.tank.duplicate(true)
	roster.specs.golem.merge({"name": "Iron Golem", "from": "foundry", "level": 1, "price": 777, "text": "Walks slowly."}, true)
	var g := StandIn.new("base")
	g.book = book
	g.roster = roster
	g.player.orders.state.levels.foundry = 2
	g.player.orders.state.targets.golem = 3
	var b := g.build(g.player, "foundry", 1, Terrain.START[0] + Vector2(-900, 700))
	var c := _open(g, 900, book, roster)
	await _drawn()
	_press("military")
	await _drawn()
	_check("build/foundry" in _keys() and _says("MOON FOUNDRY") and _says("1234"), "A new rules file has no card")
	hud.pointer = _region("build/foundry").get_center()
	await _drawn()
	for line in ["Casts parts nobody has asked for yet.", "Two crucibles", "Three crucibles", "HEAT", "310", "Radar Station", "42 s"]:
		_check(_says(line), "The hint of a new building leaves out " + line)
	_clean("The hint of a new building")
	hud.pointer = Vector2(-1, -1)
	hud.view.sites = [b.id]
	b.hp -= 500
	await _drawn()
	_check("train/golem" in _keys() and _says("IRON GOLEM") and _says("777"), "A new producer does not offer its unit")
	_check("producer/foundry" in _keys(), "A new producer is missing from the quick buttons")
	for key in ["upgrade", "sell", "switch", "repair", "rally"]:
		_check(key in _keys(), "A new building cannot " + key)
	hud.menu = "directives"
	await _drawn()
	_check("auto/tier/foundry/3" in _keys() and "auto/more/golem" in _keys(), "Standing orders ignore a new building")
	hud.menu = ""
	# A newcomer without a producing job shows its own facts.
	book.specs.foundry.jobs.erase("produce")
	Rulebook.structures = book
	await _drawn()
	_check(_says("HEAT") and _says("310") and _says("+110"), "The panel leaves out the facts of a new building")
	_check(c.line().is_empty(), "A building without units still opens a production line")


# --- Cards tell the truth ----------------------------------------------------------

func _card_states() -> void:
	var g := StandIn.new("opening")
	var c := _open(g)
	await _drawn()
	_check(Cards.state(c, "missile").locked and Cards.state(c, "missile").missing == ["radar"], "Missiles should wait for a Radar Station")
	c.open("defense")
	await _drawn()
	_check(_says("RADAR STATION"), "A locked card does not name what it needs")
	_check(not Cards.state(c, "cannon").locked and Cards.state(c, "cannon").funded, "A cannon should be for sale at once")
	g.player.credits = 100
	_check(not Cards.state(c, "cannon").funded, "A cannon costs more than 100")
	g.player.demand = g.player.supply
	_check(not Cards.state(c, "cannon").powered and Cards.state(c, "power").powered, "Only consumers run out of power")
	hud.view.placing = "cannon"
	_check(Cards.state(c, "cannon").placing and not Cards.state(c, "gatling").placing, "The card in hand")
	hud.view.placing = ""
	g = StandIn.new("base")
	c = _open(g)
	g.raise(g.build(g.player, "missile", 1, Vector2(5000, 3000)), 1, 0.1)
	c.open("defense")
	await _drawn()
	var now := Cards.state(c, "missile")
	_check(now.sites.size() == 2 and is_equal_approx(now.work, 0.35), "The clock follows the site that is furthest along")
	_check(_says("×2"), "Two sites of a kind show no count")
	_check(_region("build/wall").end.x <= _region("build/gate").position.x + 0.01 and _region("build/wall").position.y == _region("build/gate").position.y, "Walls and gates should share a card")


func _wall_job() -> void:
	var home := Terrain.START[0]
	var g := Skirmish.new({"commander": false}, home)
	var side := g.player
	g.structure(side, "barracks", home - Vector2(0, 410))
	g.refresh(side, true)
	var start := home + Vector2(260, -260) / Terrain.GROUND
	var end := home + Vector2(260, 260) / Terrain.GROUND
	_check(side.place_wall(start, end) == "", "Drag a wall for the cancellation panel")
	g.update(1)
	var c := _open(g)
	hud.orders.click(end, false)
	var other: Vector2 = side.forts[2].pos
	hud.orders.click(other, true)
	await _drawn()
	_check(c.picked.size() == 2 and c.picked.all(func(b): return not b.ready), "Select two unfinished wall sections")
	_check(_says("WORK IN PROGRESS") and not _says("ALL INTACT") and "switch" not in _keys(), "Unfinished sections are neither fully upgraded nor intact")
	hud.orders.click(other, true)
	await _drawn()
	var before := side.credits
	hud.orders.action("halt", c)
	var refund := side.credits - before
	_check(side.forts.size() == 1 and refund > Rulebook.structures.price("wall"), "Only finished sections survive cancellation")
	_check(_says(str(refund)), "The cancel button must quote the refund for the whole unfinished line")


func _stopped_truck() -> void:
	var g := Skirmish.new({"commander": false})
	var c := _open(g, 1440)
	g.update(0.5)
	var truck: Dictionary = g.player.trucks[0]
	var pos: Vector2 = truck.pos
	g.player.switch(truck.home)
	g.update(1.0)
	_check(truck.state == "outbound" and truck.pos == pos, "The refinery switch stops the truck on the road")
	c.open("city")
	await _drawn()
	_check(_says("1 WAITING") and _says("PAUSED"), "A stopped truck is waiting on the City tab")
	hud.orders.click(g.find(truck.home).pos, false)
	c.open("defense")
	await _drawn()
	_check(_says("PAUSED"), "The refinery panel should show its truck has stopped")
	hud.menu = "economy"
	await _drawn()
	_check(_says("0 WORKING") and _says("PAUSED"), "The ledger should not count a stopped truck as working")
	g.player.switch(truck.home)
	g.update(0.1)
	await _drawn()
	_check(_says("1 WORKING") and truck.pos != pos, "The truck should get back to work when power returns")


func _income() -> void:
	var home := Terrain.START[0]
	var g := Skirmish.new({"commander": false}, home)
	g.structure(g.player, "power", home + Vector2(0, 250))
	var housing := g.structure(g.player, "district", home - Vector2(0, 250))
	g.refresh(g.player, true)
	for i in 120:
		g.update(0.5)
	g.player.switch(housing.id)
	_check(g.player.trucks.is_empty() and g.player.per_minute > g.player.tax, "Housing earned money before it shut down")
	_open(g)
	hud.menu = "economy"
	await _drawn()
	_check(not _says("ORE TRUCKS") and _says("LAST MINUTE") and _says("+%d" % g.player.per_minute),
		"The ledger should not credit trucks with last minute's taxes")


func _blueprint() -> void:
	var g := Skirmish.new({"commander": false})
	_open(g, 1440)
	hud.orders.choose("missile")
	hud.orders.track(Vector2(-1, -1))
	await _drawn()
	_check(_says("Requires Radar Station") and not _says("Ready to build"), "A locked card still needs its prerequisite over the sidebar")
	g.player.credits = 0
	hud.orders.choose("power")
	hud.orders.track(Vector2(-1, -1))
	await _drawn()
	_check(_says("Insufficient credits") and not _says("Ready to build"), "An unfunded blueprint should not claim to be ready")


func _producers() -> void:
	var g := StandIn.new("base")
	var c := _open(g)
	await _drawn()
	var halls: Array = g.structures.filter(func(b): return b.owner == "player" and b.kind == "barracks").map(func(b): return b.id)
	var works: int = g.of("factory").id
	var turn := []
	for i in 4:
		var id := c.producer()
		turn.append(id)
		hud.view.sites = [id]
		c.look()
	_check(turn == [halls[0], halls[1], works, halls[0]], "B should visit every producer in turn")
	_check(c.producer("barracks") == halls[1] and c.producer("factory") == works, "A producer button should stay with its kind")
	_check(c.producer("works") == halls[1], "The B key names no kind, so it should visit all of them")
	_check(c.card(0) == "train/rifle" and c.card(2) == "train/engineer" and c.card(5) == "", "Number keys should train while a producer is open")
	_check(_press_after_draw("city") == "city", "Tabs should leave a producer")
	await _drawn()
	_check(c.card(0) == "build/power" and c.building().id == halls[0], "Browsing cards should keep the selection")
	_check(not c.act("producer/barracks") and c.card(0) == "train/rifle", "Asking for the producer again should bring its units back")
	c.open("defense")
	_check(c.card(8) == "build/wall", "The ninth key should take the wall")
	hud.view.placing = "wall"
	_check(c.card(8) == "build/gate", "Pressed again, it should take the gate")
	hud.view.placing = ""
	g = StandIn.new("opening")
	c = _open(g)
	await _drawn()
	_check(c.producer() == 0 and c.producer("barracks") == 0, "There is nothing to jump to yet")
	c.show_card("barracks")
	_check(c.tab == "military", "A missing producer should lead to its card")


func _press_after_draw(key: String) -> String:
	hud.console.act(key)
	return hud.console.tab


# --- Alerts ------------------------------------------------------------------------

func _alerts() -> void:
	var g := StandIn.new("base")
	var c := _open(g)
	await _drawn()
	var place: Vector2 = g.of("refinery").pos
	g.alert("attack", g.of("refinery"))
	g.events.append({"type": "alert", "side": "rival", "kind": "lost", "id": 999, "pos": Vector2.ONE})
	c.hear(g.events)
	_check(c.alerts.notes.size() == 1, "The Union's alerts are not ours to read")
	await _drawn()
	var key: String = c.alerts.notes[0].key
	_check(_region(key).end.x < 400 and hud.hit(_region(key).get_center()) == key, "An alert should be a button at the left edge")
	_check(c.place_of(key) == place and c.place_of("alert") == place and hud.marker_positions[key] == place, "An alert should know where it happened")
	_check(_says("Refinery under attack"), "An alert should name the building")
	g.events.clear()
	g.alert("attack", g.of("refinery"))
	c.hear(g.events)
	_check(c.alerts.notes.size() == 1, "The same building under attack is one alert")
	g.events.clear()
	g.collapse(g.of("gatling"))
	c.hear(g.events)
	await _drawn()
	_check(c.place_of("alert") == g.ruins[0].pos and _says("Rotary Gun lost"), "A ruin should still have a name")
	_check("rebuild/%d" % g.ruins[0].id in _keys(), "A Yard should offer to rebuild it")
	g.ruins.clear()
	await _drawn()
	_check(not _says("Can be rebuilt"), "A cleared ruin must stop offering a rebuild")
	g.events.clear()
	g.events.append({"type": "alert", "side": "player", "kind": "lost", "id": 777, "pos": place})
	g.events.append({"type": "destroy", "side": "player", "kind": "tank", "id": 777, "pos": place})
	c.hear(g.events)
	await _drawn()
	_check(_says("Tank lost"), "A lost unit should have a name")
	var plant := g.of("power")
	g.collapse(plant)
	c.hear([{"type": "collapse", "side": "player", "id": plant.id, "kind": plant.kind, "pos": plant.pos}])
	await _drawn()
	_check("rebuild/%d" % plant.id in _keys(), "A nearby unit loss cannot hide a rebuild action")
	for i in 9:
		g.alert("ready", {"id": 5000 + i, "pos": Vector2(i, i)})
	c.hear(g.events)
	_check(c.alerts.notes.size() == c.alerts.MOST, "The stack should stay short")
	var clock: float = c.alerts._clock
	hud.menu = "pause"
	for i in 10:
		await _drawn()
	_check(is_equal_approx(c.alerts._clock, clock), "Alerts should wait while the game is paused")
	hud.menu = ""
	c.alerts.advance(60)
	_check(c.alerts.notes.is_empty() and c.place_of("alert") == Console.NOWHERE, "Old alerts should fade")


func _old_alerts() -> void:
	var g := Skirmish.new({"commander": false})
	var c := _open(g)
	var b := g.structure(g.player, "cannon", Terrain.START[0] - Vector2(0, 245))
	g.alert("ready", b)
	c.hear(g.events)
	g.events.clear()
	g.Weapon.hit(g, b, b.hp, g.rival.hq)
	g.Weapon.resolve(g)
	c.hear(g.events)
	await _drawn()
	_check(c.alerts.notes.size() == 1 and c.alerts.notes[0].kind == "lost" and c.place_of("alert") == b.pos,
			"Only the loss should remain after a completed building falls")
	var plant: Dictionary = g.player.buildings.filter(func(site): return site.kind == "power")[0]
	g.events.clear()
	g.player.switch(plant.id)
	c.hear(g.events)
	_check(c.alerts.notes[0].kind == "power", "Report the power cut")
	g.player.switch(plant.id)
	await _drawn()
	_check(c.alerts.notes.all(func(note): return note.kind != "power"), "Restoring power clears the warning")


# --- Keys, New Game, the other modes -------------------------------------------------

## Every region key has to appear in the table that the input code is written from.
func _table() -> void:
	var source := FileAccess.get_file_as_string("res://client/skirmish/console/console.gd")
	var listed := {}
	for line in source.split("\n"):
		if line.begins_with("## ") and line.length() > 4 and line[3] != " ":
			for word in line.substr(3, 29).split("  ")[0].split(","):
				listed[word.strip_edges().get_slice("/", 0)] = true
	for key in _seen:
		_check(listed.has(key.get_slice("/", 0)), "%s is missing from the key table" % key)
	_check(_seen.size() > 90, "Only %d keys were drawn" % _seen.size())


func _new_game() -> void:
	_open(StandIn.new("opening"))
	hud.menu = "survey"
	for height in HEIGHTS.filter(func(each): return each >= 900):
		hud.size = Vector2(1600, height)
		for mode in ["skirmish", "no_rush", "classic"]:
			hud.survey.reset(hud.size)
			hud.survey.change_mode(mode)
			hud.survey.update(hud.size, Vector2(-1, -1))
			await _drawn()
			var offered := _keys().filter(func(key): return key.begins_with("rival_size/"))
			_check(offered.size() == (3 if mode == "skirmish" else 0), "%s offers %d rival sizes" % [mode, offered.size()])
			var left: float = hud.size.x - Hud.WIDTH
			hud.texts = hud.texts.filter(func(item): return item[1].position.x > left)
			hud.regions = hud.regions.filter(func(region): return region[1] != "site")
			_clean("New Game for %s at %d" % [mode, height])
	_check(hud.survey.rival_size == "medium", "The middle size should be the default")
	hud.survey.change_size("large")
	hud.survey.change_size("endless")
	_check(hud.survey.rival_size == "large", "Only the three sizes exist")
	hud.survey.change_size("medium")
	hud.menu = ""


## The console against the simulation the game ships with.
func _real_match() -> void:
	var g := Skirmish.new({"seed": 11, "rival_size": hud.survey.rival_size})
	_check(g.deployment_error == "", "No match to draw: " + g.deployment_error)
	g.player.credits = 60000
	g.player.alloy = 200
	var c := _open(g)
	var orders: Commands = hud.orders
	await _drawn()
	_clean("A new match")
	_check(_says("CEASEFIRE") and _says("60,000"), "A new match should open in peace with its bank")
	# Two clicks for a card, then the battlefield, through the real commands.
	for step in [["city", "district"], ["military", "barracks"], ["defense", "cannon"]]:
		orders.cancel()
		await _drawn()
		for key in [step[0], "build/" + step[1]]:
			_check(hud.hit(_region(key).get_center()) == key, "Missing " + key)
			orders.action(key, c)
			await _drawn()
		_check(hud.view.placing == step[1], "%s is not in hand" % step[1])
	orders.cancel()
	for kind in ["power", "power", "barracks", "factory", "radar", "yard", "bunker", "depot"]:
		# The nearest free ground, so that squads can reach every door.
		for i in 200:
			var at: Vector2 = Terrain.START[0] + Vector2.from_angle(i * 2.4) * (260 + i * 5)
			if g.player.problem(kind, at) == "":
				g.structure(g.player, kind, at)
				break
		g.refresh(g.player, true)
	var site := g.structure(g.player, "shield", Terrain.START[0] + Vector2(-700, 900), 0.0, false)
	g.player.projects.append([site.id])
	g.refresh(g.player, true)
	orders.action("works", c)
	await _drawn()
	_check(c.building().get("kind") == "barracks" and "train/rifle" in _keys(), "B should open the Barracks")
	orders.action("train/rifle", c)
	_check(c.building().queue == ["rifle"], "The plate should order a squad")
	for i in 20:
		g.update(0.5)
		c.hear(g.events)
		g.events.clear()
		await _drawn()
	_check(g.units.any(func(u): return u.owner == "player" and u.kind == "rifle"), "The squad never arrived")
	_clean("A match with a production line")
	for b in g.structures.duplicate():
		hud.view.sites = [b.id]
		await _drawn()
		_clean("A match with %s selected" % b.kind)
	hud.view.sites = []
	for u in g.player.units.duplicate():
		hud.view.army = [u.id]
		await _drawn()
		_clean("A match with %s selected" % u.kind)
	hud.view.army = []
	for page in PAGES:
		hud.menu = page
		await _drawn()
		_clean("A match on page " + page)
	hud.menu = ""
	# Every control on the orders page has to mean something to the simulation.
	hud.menu = "directives"
	await _drawn()
	var controls := _keys().filter(func(key): return key.begins_with("auto/") and key not in ["auto/plan", "auto/rally"])
	_check(controls.size() > 80, "Only %d controls for standing orders" % controls.size())
	for key in controls:
		_check(not g.player.orders.change(key).begins_with("Unknown"), "Standing orders don't understand " + key)
	g.player.orders.change("auto/preset/army")
	g.player.orders.change("auto/rebuild/on")
	await _drawn()
	_clean("A match under standing orders")
	hud.menu = ""
	# A squad takes its place in the Bunker and comes out again.
	var post: Dictionary = g.player.buildings.filter(func(b): return b.kind == "bunker")[0]
	var squad: Dictionary = g.player.units.filter(func(u): return u.kind == "rifle")[0]
	hud.view.army = [squad.id]
	await _drawn()
	for key in ["hold", "guard", "enter"]:
		_check(key in _keys(), "A squad cannot " + key)
	_check("mend" not in _keys() and "capture" not in _keys(), "Only engineers repair and capture")
	_check(_says("150") and "refit" in _keys(), "A refit should show its price")
	var refusal: String = g.player.enter([squad.id], post.id)
	_check(refusal == "", "The Bunker is closed: " + refusal)
	for i in 60:
		g.update(0.25)
		if not post.garrison.is_empty():
			break
	hud.view.army = []
	hud.view.sites = [post.id]
	await _drawn()
	_check(_says("1/2 INSIDE") and "leave" in _keys(), "The Bunker hides its squad")
	orders.action("leave", c)
	_check(post.garrison.is_empty(), "Leave should empty the Bunker")
	hud.view.sites = []
	# Take the plant away and the console has to say what went dark.
	for b in g.player.buildings.duplicate():
		if b.kind == "power":
			g.remove(b)
	g.refresh(g.player, true)
	c.hear(g.events)
	await _drawn()
	_check(_says("%d DARK" % g.player.dark.size()) and _says("Low power"), "A power cut goes unnoticed")
	_check(g.player.declare_war() == "", "No war")
	await _drawn()
	_check(_says("AT WAR") and _says("AIRSTRIKE"), "War should change the dock")
	# The stand-in has to speak of the same things as the real match.
	var twin := StandIn.new("base")
	for pair in [[g.structures[0], twin.structures[0]], [g.units[0], twin.units[0]], [g.trucks[0], twin.trucks[0]]]:
		for key in pair[1]:
			_check(pair[0].has(key), "The stand-in invents " + key)
	for key in ["id", "name", "hq", "credits", "alloy", "supply", "demand", "dark", "crew_used", "crew_total", "builders_used", "builders_total", "earned", "per_minute", "size", "orders", "strike_ticks"]:
		_check(key in g.player and key in twin.player, "Both sides of the stand-in need " + key)


func _wave_modes() -> void:
	for waves in [true, false]:
		var mission := Mission.new({}, Mission.IDLE, waves)
		var camera := Camera.new()
		camera.size = Vector2(1600, 900)
		hud.size = camera.size
		hud.setup(mission, Orders.new(mission, camera), camera, Packs.new())
		await _drawn()
		_check(hud.console == null, "A wave mode drew the Skirmish console")
		_check("primary" in _keys() and ("build/cannon" in _keys()) == not waves, "A wave mode lost its own screen")
		_check(not _keys().any(func(key): return key.begins_with("producer/") or key == "military"), "Skirmish controls in a wave mode")
