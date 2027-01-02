extends SceneTree
## Draws the Skirmish console for every state and window height and reads back
## what it put on the screen: each text with its ink, and each click area.
const Hud = preload("res://client/ui/hud.gd")
const Camera = preload("res://client/input/camera.gd")
const Commands = preload("res://client/skirmish/commands.gd")
const Console = preload("res://client/skirmish/console/console.gd")
const Layout = preload("res://client/skirmish/console/layout.gd")
const Squad = preload("res://client/skirmish/console/squad.gd")
const Rulebook = preload("res://client/skirmish/console/rulebook.gd")
const Cards = preload("res://client/skirmish/console/cards.gd")
const Lines = preload("res://client/skirmish/console/lines.gd")
const Signs = preload("res://client/skirmish/console/signs.gd")
const Roster = preload("res://tests/support/roster.gd")
const StandIn = preload("res://tests/support/skirmish_stand_in.gd")
const Skirmish = preload("res://game/skirmish/skirmish.gd")
const Mission = preload("res://game/mission.gd")
const Orders = preload("res://client/input/orders.gd")
const Maps = preload("res://kernel/maps.gd")
const Terrain = preload("res://game/terrain.gd")
const HEIGHTS := [720, 800, 900, 1080, 1200, 1440]
const PAGES := ["directives", "economy", "help", "pause", "won", "lost"]
const Ears = preload("res://tests/support/ears.gd")
var _ears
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
	## The part that is writing, or "" for a page.
	var by := ""
	var ink := Color.WHITE
	## Each sign with its place, whether it is lit, and the part that shows it.
	var signs := []

	func _init() -> void:
		canvas = Canvas

	func label(text: String, x: float, y: float, px := 20, color := WHITE, w := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT, font: Font = DISPLAY) -> void:
		super(text, x, y, px, color, w, align, font)
		ink = color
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
		texts.append([text, Rect2(left, y - px * 0.36, wide, px * 0.7), by, ink])

	func paragraph(text: String, x: float, y: float, w: float, lines := 2, col := MUTED, px := 18, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
		super(text, x, y, w, lines, col, px, align)
		note_paragraph(text, x, y, w, lines, px)

	func note_paragraph(text: String, x: float, y: float, w: float, lines: int, px: int) -> void:
		var all := BODY.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, w, px)
		var shown := BODY.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, w, px, lines)
		if all.y > shown.y + 1:
			clipped.append("%s runs past %d lines" % [text, lines])
		texts.append([text, Rect2(x, y + 3, w, shown.y - 6), by])

	func artwork(texture: Texture2D, r: Rect2, tint := Color.WHITE) -> void:
		super(texture, r, tint)
		note_artwork(texture, r, tint)

	func note_artwork(texture: Texture2D, r: Rect2, tint: Color) -> void:
		for sign_: String in Signs.TINTS:
			if texture == Signs.picture(sign_):
				signs.append([sign_, r, tint.get_luminance() > Signs.DARK.get_luminance() + 0.1, by])

	func area(r: Rect2, key: String) -> void:
		super(r, key)
		# A page covers everything drawn before it.
		if key == "block" and r.position == Vector2.ZERO and r.size == size:
			texts.clear()
			clipped.clear()
			signs.clear()


class Canvas extends "res://client/skirmish/console/sheet.gd":
	func label(text: String, x: float, y: float, px := 20, color := WHITE, w := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT, font: Font = DISPLAY) -> void:
		super(text, x, y, px, color, w, align, font)
		if hud.menu == "":
			hud.by = name
			hud.ink = color
			hud.note_label(text, x, y, px, w, align, font)
			hud.by = ""

	func paragraph(text: String, x: float, y: float, w: float, lines := 2, col := MUTED, px := 18, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
		super(text, x, y, w, lines, col, px, align)
		if hud.menu == "":
			hud.by = name
			hud.note_paragraph(text, x, y, w, lines, px)
			hud.by = ""

	func artwork(texture: Texture2D, r: Rect2, tint := Color.WHITE) -> void:
		super(texture, r, tint)
		if hud.menu == "":
			hud.by = name
			hud.note_artwork(texture, r, tint)
			hud.by = ""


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
	hud = Probe.new()
	hud.sound_available = true
	root.add_child(hud)
	await _inland()
	for height in HEIGHTS:
		_modules(height)
		for complete in [false, true]:
			await _states(height, complete)
			await _reach(height, complete)
		await _signals(height)
		await _air(height)
		await _sea(height)
	await _hints()
	await _air_hints()
	await _wing()
	await _strike_button()
	await _air_alerts()
	await _air_orders()
	await _sea_hints()
	await _harbor()
	await _empty_berth()
	await _coastal_orders()
	await _ships()
	await _unseen()
	await _sea_alerts()
	await _sites()
	await _rigs()
	await _survey()
	await _hackers()
	await _workplaces()
	await _break_ins()
	await _newcomer()
	await _sorting()
	_shapes()
	await _best()
	await _nine()
	await _card_states()
	await _wall_job()
	await _stopped_truck()
	await _fleet_of_trucks()
	await _income()
	await _blueprint()
	await _appetites()
	await _alerts()
	await _old_alerts()
	await _producers()
	await _crew_lines()
	await _endings()
	_table()
	await _new_game()
	await _real_match()
	await _real_signals()
	await _real_air()
	await _real_sea()
	await _promises()
	await _wave_modes()
	hud.free()
	Rulebook.structures = Rulebook.Buildings
	Rulebook.units = Rulebook.Soldiers
	_doubles()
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
	hud.signs.clear()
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


## The signs in a place, in the order of the screen, each with whether it is lit.
func _signs(r: Rect2) -> Array:
	return hud.signs.filter(func(item): return r.has_point(item[1].get_center())).map(func(item): return [item[0], item[2]])


## The same in the heading of whatever is selected.
func _sights() -> Array:
	var panel: Rect2 = hud.console.places().panel
	return hud.signs.filter(func(item): return item[3] == "panel" and panel.encloses(item[1])).map(func(item): return item[0] if item[2] else "")


func _says(text: String) -> bool:
	# No-break spaces look like any other.
	return hud.texts.any(func(item): return text in str(item[0]).replace("\u00a0", " "))


## Press a region the way the pointer would, and let the console act on it.
func _press(key: String) -> bool:
	var r := _region(key)
	if not r.has_area() or hud.hit(r.get_center()) != key:
		return false
	return hud.console.act(key)


## What stands in for the real screen has to be called like it, and nothing that
## broke on the way may stay unnoticed.
func _doubles() -> void:
	var odd := Ears.differences(Canvas, preload("res://client/skirmish/console/sheet.gd")) + Ears.differences(Probe, Hud, ["_init", "note_label", "note_paragraph", "note_artwork"])
	_check(odd.is_empty(), "The tests draw on something else than the game: %s" % [odd])
	_check(_ears.heard.is_empty(), _ears.report())


# --- A map without a sea -----------------------------------------------------------

## Words that only make sense where there is water to sail on.
const WET := ["ship", "sea", "shore", "coast", "boat", "submarine", "frigate", "craft", "deposit", "harbor", "slip", "sail", "torpedo", "offshore", "beach"]


## The rules files know ships on every map. On one without a sea the screen must not
## have a card, a unit, an order, a hint or a line of help about them.
func _inland() -> void:
	for height in [720, 900, 1200]:
		for scene in ["opening", "base", "signals", "air"]:
			var g := StandIn.new(scene, false, false)
			_check(not g.book.spec("shipyard").is_empty() and not g.roster.spec("boat").is_empty(), "The books should have ships, or this proves nothing")
			var c := _open(g, height)
			c.look()
			for group in _groups():
				for page in c.pages(group):
					c.open(group, page)
					await _drawn()
					_dry("%s %s %d at %d" % [scene, group, page + 1, height])
			if scene in ["base", "air"]:
				await _dry_selections(g, height)
			for page in ["orders/1", "orders/2", "economy", "help"] + range(1, 8).map(func(i): return "manual/%d" % i):
				hud.menu = "directives" if page.begins_with("orders") else ("help" if page.begins_with("manual") else page)
				c.act(page)
				await _drawn()
				_dry("%s, page %s at %d" % [scene, page, height])
			hud.menu = ""
	# Every button explains itself, and no hint may mention them either.
	var g := StandIn.new("air", false, false)
	var c := _open(g)
	for kind in ["", "barracks", "factory", "airfield", "cannon", "bunker"]:
		hud.view.sites = [g.of(kind).id] if kind else []
		for group in _groups() if kind == "" else ["city"]:
			c.open(group)
			hud.pointer = Vector2(-1, -1)
			await _drawn()
			var places: Array = hud.regions.duplicate()
			for part in c.stack._parts:
				places.append_array(part.hints)
			for place in places:
				if place[1] in ["block", "minimap"]:
					continue
				hud.pointer = place[0].get_center()
				await _drawn()
				_dry("The hint of %s" % place[1])
	hud.pointer = Vector2(-1, -1)
	_check(Rulebook.producers().size() == 4 and Rulebook.cards("military").size() == 8, "Without a sea there are four producers")
	StandIn.new("sea")
	_check(Rulebook.producers().size() == 5 and Rulebook.cards("military").size() == 9 and "frigate" in Rulebook.soldiers(), "At a coast the lists grow at once")
	StandIn.new("base")


func _dry_selections(g, height: int) -> void:
	for kind in ["barracks", "factory", "bunker", "radar", "power", "refinery"]:
		hud.view.sites = [g.of(kind).id]
		await _drawn()
		_dry("%s at %d" % [kind, height])
	hud.view.sites = []
	for army in [[g.of("rifle").id], [g.of("engineer").id], [g.of("vanguard").id], g.player_units()]:
		hud.view.army = army
		await _drawn()
		_dry("%d units at %d" % [army.size(), height])
	for aim in ["guard", "enter", "capture"]:
		hud.view.aim = aim
		await _drawn()
		_dry("%s at %d" % [aim, height])
	hud.view.aim = ""
	hud.view.army = []
	hud.view.placing = "cannon"
	await _drawn()
	_dry("Placing at %d" % height)
	hud.view.placing = ""


func _dry(what: String) -> void:
	var said := []
	for item in hud.texts:
		for word in str(item[0]).to_lower().replace(".", " ").replace(",", " ").split(" ", false):
			if word in WET or word.trim_suffix("s") in WET or word.trim_suffix("es") in WET:
				said.append(item[0])
	var marine: Array = Roster.Buildings.ids().filter(func(id): return Roster.Buildings.spec(id).has("site")) + Roster.Soldiers.ids("shipyard")
	for region in hud.regions:
		for id in marine + ["unload", "rigs"]:
			if id in region[1].split("/"):
				said.append(region[1])
	said.append_array(hud.signs.filter(func(item): return item[0] == "ship").map(func(_item): return "the sign of a ship"))
	_check(said.is_empty(), "%s talks about the sea: %s" % [what, ", ".join(said.slice(0, 5))])


# --- Nothing overlaps --------------------------------------------------------------

func _modules(height: int) -> void:
	# Also the heights between the six, where the radar and the orders change places.
	for tall in range(height, height + 80, 7):
		var places := Layout.solve(Vector2(1600, tall))
		var last := 51.0
		# The standing orders stand beside a small radar and below a large one.
		var beside: bool = places.orders.position.y < places.stock.position.y
		for part in ["map", "stock", "tabs", "groups", "deck", "jump", "panel"] + ([] if beside else ["orders"]) + ["dock"]:
			var r: Rect2 = places[part]
			_check(r.position.y >= last and r.size.y > 0, "%s starts inside the module above it at %d" % [part, tall])
			last = r.end.y
		_check(last <= tall, "The dock leaves a %d pixel window" % tall)
		if beside:
			_check(places.nav.position.x > places.map.end.x and places.orders.position.y >= places.nav.end.y and places.orders.end.y <= places.map.end.y + 5 and places.orders.size.y >= 48, "The orders don't fit beside the radar at %d" % tall)
		var cell: Vector2 = places.cell
		_check(cell.x * 3 + 10 <= places.deck.size.x and places.rows * (cell.y + 5) - 5 <= places.deck.size.y + 0.5, "Cards leave the deck at %d" % tall)
		_check(cell.y >= Layout.LOW and cell.y <= Layout.TALL and (places.rows == 3 or tall < 800), "A card is %d high at %d" % [cell.y, tall])
		for count in range(1, 10):
			for wanted in [0, 62, 300]:
				var deal := Layout.deal(places.deck, count, wanted)
				var end: Rect2 = Layout.place(places.deck, deal.cell, count - 1)
				_check(places.deck.encloses(end) and (not deal.below.has_area() or deal.below.position.y >= end.end.y and places.deck.grow(0.5).encloses(deal.below)), "%d cards leave the deck at %d" % [count, tall])
	var standard := Layout.solve(Vector2(1600, 900))
	_check(standard.rows == 3 and standard.cell == Vector2(92, 88), "A 900 pixel window shows nine cards")
	_check(Layout.solve(Vector2(1600, 1000)).map.size.y == 168, "A taller window should have the radar over its whole width")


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
		for group in _groups():
			for page in c.pages(group):
				c.open(group, page)
				await _drawn()
				_clean("%s %s %s %d" % [name, scene, group, page + 1])
				_whole("%s %s %s %d" % [name, scene, group, page + 1])
				_marked(c, "%s %s %s %d" % [name, scene, group, page + 1])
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
	for pair in [["rifle", "Recovering", "Pulling back to recover"], ["tank", "Being repaired", "Pulling back for repairs"]]:
		var unit: Dictionary = g.of(pair[0]).duplicate()
		unit.merge({"inside": 0, "refitting": false, "retreating": false, "mending": true}, true)
		_check(Squad.doing(hud.console, unit)[0] == pair[1], "A %s that is looked after says %s" % [pair[0], Squad.doing(hud.console, unit)[0]])
		unit.retreating = true
		_check(Squad.doing(hud.console, unit)[0] == pair[2], "A %s that goes home says %s" % [pair[0], Squad.doing(hud.console, unit)[0]])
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


# --- Hackers, research and freight -------------------------------------------------

## Words may be left out for want of room, but never cut in the middle.
func _whole(what: String) -> void:
	var cut: Array = hud.texts.filter(func(item): return "…" in item[0]).map(func(item): return item[0])
	_check(cut.is_empty(), "%s shortens %s" % [what, ", ".join(cut)])


## Every state a Bureau, an operator, a Lab, a Terminal or a break-in can be in.
func _scenes() -> Dictionary:
	var desk := func(g, view): view.sites = [g.of("bureau").id]
	var lab := func(g, view): view.sites = [g.of("lab").id]
	var yard := func(g, view): view.sites = [g.of("freight").id]
	var team := func(g, view): view.army = [g.of("operator").id]
	var all := func(g, change: Dictionary): for each in g.player.hackers: each.merge(change, true)
	return {
		"a busy Bureau": desk,
		"a new Bureau": func(g, view):
			desk.call(g, view)
			g.of("bureau").merge({"level": 1, "stats": g.book.stats("bureau", 1)}, true)
			g.player.hackers.clear(),
		"a Bureau without a hacker or the money for one": func(g, view):
			desk.call(g, view)
			g.player.hackers.clear()
			g.player.credits = 40
			g.player.crew_used = g.player.crew_total,
		"a Bureau in a ceasefire": func(g, view):
			desk.call(g, view)
			g.phase = "prep"
			all.call(g, {"op": "", "target": 0, "state": "idle", "trace": 0.4}),
		"a dark Bureau": func(g, view):
			desk.call(g, view)
			all.call(g, {"op": "", "target": 0, "state": "idle"})
			g.of("bureau").merge({"working": false, "powered": false, "why": "Low power"}, true),
		"a Bureau in training": func(g, view):
			desk.call(g, view)
			g.of("bureau").merge({"queue": ["operator", "operator"], "progress": [0.4]}, true),
		"a Bureau far from everything": func(g, view):
			desk.call(g, view)
			g.reachable = false
			all.call(g, {"op": "", "target": 0, "state": "idle", "trace": 0.0}),
		"a Bureau that knows nothing": func(g, view):
			desk.call(g, view)
			g.scouted.clear()
			all.call(g, {"op": "", "target": 0, "state": "idle", "trace": 0.0}),
		"a Bureau at the last second": func(g, view):
			desk.call(g, view)
			all.call(g, {"op": "investigate", "target": g.of("factory", "rival").id, "state": "connected", "work": 1.0, "trace": 0.99}),
		"a hacker on defense": func(g, view):
			desk.call(g, view)
			g.player.hackers[0].merge({"op": "defend", "target": 0, "state": "connected", "trace": 0.0}, true),
		"a second thought": func(g, view):
			desk.call(g, view)
			g.player.hackers[0].merge({"op": "", "target": 0, "state": "idle"}, true)
			hud.console.act("dismiss/%d" % g.player.hackers[0].id),
		"a free operator": team,
		"a moving operator": func(g, view):
			team.call(g, view)
			g.of("operator").moving = true,
		"a connected operator": func(g, view):
			team.call(g, view)
			g.player.hackers.back().merge({"op": "siphon", "target": g.of("refinery", "rival").id, "state": "connected", "trace": 0.6}, true),
		"four operators": func(g, view):
			for i in 3:
				g.hacker(g.player, 0, g.spawn(g.player, "operator", Terrain.START[0]).id)
			view.army = g.units.filter(func(u): return u.kind == "operator").map(func(u): return u.id),
		"a busy Lab": lab,
		"a new Lab": func(g, view):
			lab.call(g, view)
			g.player.researched = []
			g.of("lab").merge({"level": 1, "project": "", "research": 0.0, "finished": []}, true),
		"a Lab without money": func(g, view):
			lab.call(g, view)
			g.player.credits = 99
			g.of("lab").merge({"level": 3, "project": "", "research": 0.0}, true),
		"a dark Lab": func(g, view):
			lab.call(g, view)
			g.of("lab").merge({"working": false, "why": "Low power"}, true),
		"a second Lab": func(g, view): view.sites = [g.build(g.player, "lab", 3, Terrain.START[0]).id],
		"a Lab that is done": func(g, view):
			lab.call(g, view)
			g.player.researched = Rulebook.Projects.ids()
			g.of("lab").merge({"level": 3, "project": "", "finished": ["mining", "loaders", "grid"]}, true),
		"a selling Terminal": yard,
		"a Terminal with a history": func(g, view):
			yard.call(g, view)
			for i in 8:
				hud.console.hear([{"type": "trade", "side": "player", "id": g.of("freight").id, "way": ["sell", "buy"][i % 2], "amount": 140, "alloy": 10, "pos": Vector2.ZERO}])
				g.time += 700,
		"a Terminal on AUTO with one truck": func(g, view):
			yard.call(g, view)
			g.of("freight").trade = "auto"
			g.player.orders.state.stock = [490, 500]
			g.trucks.pop_back(),
		"a Terminal with its trucks blocked": func(g, view):
			yard.call(g, view)
			g.player.credits = 5
			g.player.alloy = 3
			g.of("freight").wait = "Road back to Terminal blocked"
			for t in g.trucks:
				t.state = "blocked",
		"a Terminal that can't pay for a truck": func(g, view):
			yard.call(g, view)
			g.of("freight").merge({"trade": "buy", "wait": "Need 250 credits for a truck"}, true)
			g.trucks.pop_back()
			g.trucks.back().merge({"state": "idle", "progress": 0.0, "cargo": 0.0}, true),
		"an armed operation": func(g, view):
			desk.call(g, view)
			view.aim = "hack"
			view.hack = {"hacker": g.hacker(g.player, g.of("bureau").id).id, "op": "takeover"},
		"a refused target": func(g, view):
			desk.call(g, view)
			view.aim = "hack"
			view.hack = {"hacker": g.hacker(g.player, g.of("bureau").id).id, "op": "investigate"}
			view.site_issue = "Leave the current operation first",
		"a hacked plant": func(g, view): view.sites = [g.of("power").id],
		"a hacked gun": func(g, view):
			g.breach(g.of("cannon"), "takeover", 0.5)
			g.breach(g.of("cannon"), "investigate", 0.1)
			view.sites = [g.of("cannon").id],
		"twelve hackers and five break-ins": func(g, _view):
			for i in 9:
				g.hacker(g.player, g.of("bureau").id, 0, {"op": "investigate", "target": g.of(["hq", "barracks", "refinery"][i % 3], "rival").id, "state": "connected", "work": 1.0, "trace": i * 0.11})
			for kind in ["factory", "radar", "hq", "yard", "depot"]:
				g.breach(g.of(kind), "siphon", 0.5),
		"no attack in sight": func(g, _view): g.player.intercept = {},
		"an attack without a time": func(g, _view): g.player.intercept = {"size": 1, "target": 0, "pos": Vector2.ZERO, "in": -1},
		"an attack on its way": func(g, _view): g.player.intercept = {"size": 14, "target": g.of("bureau").id, "pos": g.of("bureau").pos, "in": 0},
		"a trace in both directions": func(g, _view):
			g.player.hackers[0].merge({"op": "", "target": 0, "state": "cut", "rest": 3600}, true)
			g.events.append_array([
				{"type": "hack", "side": "player", "id": g.player.hackers[0].id, "op": "investigate", "target": 0, "pos": Vector2.ZERO, "state": "cut", "why": "Connection traced"},
				{"type": "hack", "side": "player", "id": g.player.hackers[1].id, "op": "investigate", "target": 0, "pos": Vector2.ZERO, "state": "left", "why": "Nothing answers there"},
				{"type": "alert", "side": "player", "kind": "traced", "id": g.of("bureau").id, "pos": g.of("bureau").pos},
				{"type": "alert", "side": "player", "kind": "traced", "id": g.of("operator").id, "pos": g.of("operator").pos},
				{"type": "alert", "side": "player", "kind": "traced", "id": g.of("hq", "rival").id, "pos": Vector2(9000, 1700)}]),
	}


func _signals(height: int) -> void:
	for state: String in _scenes():
		var g := StandIn.new("signals")
		var c := _open(g, height)
		c.look()
		_scenes()[state].call(g, hud.view)
		c.hear(g.events)
		g.events.clear()
		c.alerts.advance(1.0)
		await _drawn()
		_clean("%s at %d" % [state, height])
		_whole("%s at %d" % [state, height])
	var g := StandIn.new("signals")
	var c := _open(g, height)
	for group in _groups():
		c.open(group)
		await _drawn()
		_clean("The %s cards of a base with a Bureau at %d" % [group, height])
	g.player.flows = {"siphoned": 128450, "stolen": 128450, "sold": 128450, "bought": 128450}
	for orders in [{}, {"hackers": 12, "siphon": 5000, "stock": [490, 500], "projects": Rulebook.Projects.ids()}, {"hackers": 0, "siphon": 0, "stock": [0, 10], "watch": false, "guard": false, "projects": []}]:
		g.player.orders.state.merge(orders, true)
		for page in ["directives", "economy", "help"]:
			hud.menu = page
			# Hackers, research and freight have the second page.
			c.policy = 1
			await _drawn()
			_clean("Page %s with a Bureau at %d" % [page, height])
			if page != "economy":
				_whole("Page %s with a Bureau at %d" % [page, height])
	hud.menu = ""


# --- Aircraft and anti-air -------------------------------------------------------

func _fields(g) -> Array:
	return g.structures.filter(func(b): return b.owner == g.player.id and b.kind == "airfield")


func _flock(g, kind := "") -> Array:
	return g.units.filter(func(u): return u.owner == g.player.id and u.has("flight") and kind in ["", u.kind])


func _ids(list: Array) -> Array:
	return list.map(func(each): return each.id)


## The reasons of the rules, the longest of an Airfield included.
const GROUNDED := ["Too damaged to fly", "Repairs wait for credits", "Repairs wait for alloy", "Low power", "Locked by hackers", "Waiting for a construction crew"]


func _ground(u: Dictionary, why: String) -> void:
	u.merge({"flight": "parked", "armor": "light", "height": 0.0, "arms": 1.0, "cooldown": 0.0, "left": 0, "retreating": false, "hp": ceili(u.max_hp * 0.3), "why": why,
		"order": {"type": "guard", "target": 0, "pos": Vector2(5000, 2000)}}, true)


## Every state an Airfield, an aircraft, a battery or the strike can be in.
func _flights() -> Dictionary:
	var big := func(g, view): view.sites = [_fields(g)[0].id]
	var jet := func(g, view, n: int): view.army = [_flock(g, "jet")[n].id]
	var scenes := {
		"an Airfield with every pad taken": big,
		"a small Airfield": func(g, view): view.sites = [_fields(g)[1].id],
		"a new Airfield": func(g, view): view.sites = [g.build(g.player, "airfield", 1, Terrain.START[0]).id],
		"a dark Airfield": func(g, view):
			big.call(g, view)
			_fields(g)[0].merge({"working": false, "powered": false, "why": "Low power"}, true),
		"a locked Airfield": func(g, view):
			big.call(g, view)
			g.breach(_fields(g)[0], "lock", 0.4)
			_fields(g)[0].spell = {"lock": 1},
		"an Airfield without money": func(g, view):
			view.sites = [g.build(g.player, "airfield", 3, Terrain.START[0]).id]
			g.player.credits = 20
			g.player.alloy = 0
			g.player.crew_used = g.player.crew_total,
		"an Airfield while marking": func(g, view):
			big.call(g, view)
			view.aim = "mark",
		"a mixed group": func(g, view): view.army = g.player_units(),
		"all aircraft": func(g, view): view.army = _ids(_flock(g)),
		"two without a pad": func(g, view):
			_flock(g, "gunship")[0].merge({"flight": "circling", "left": 3500, "home": 0, "pad": -1}, true)
			view.army = _ids(_flock(g)),
		"a drone": func(g, view): view.army = [_flock(g, "drone")[0].id],
		"a Gunship": func(g, view): view.army = [_flock(g, "gunship")[0].id],
		"the first click of a patrol": func(g, view):
			view.army = [_flock(g, "drone")[0].id]
			view.aim = "patrol",
		"the second click of a patrol": func(g, view):
			view.army = [_flock(g, "drone")[0].id]
			view.aim = "patrol"
			view.patrol = Vector2(4000, 4000),
		"a Skyguard": func(g, view): view.sites = [g.of("skyguard").id],
		"an empty Skyguard": func(g, view): view.sites = [_ids(g.structures.filter(func(b): return b.kind == "skyguard"))[1]],
		"the largest Skyguard": func(g, view):
			var b: Dictionary = g.build(g.player, "skyguard", 3, Terrain.START[0])
			view.sites = [b.id],
		"a Flak Battery": func(g, view): view.sites = [g.of("flak").id],
		"a Flak Track": func(g, view): view.army = [g.of("flaktrack").id],
		"an enemy building": func(g, view): view.sites = [g.of("hq", "rival").id],
		"a marked enemy building": func(g, view): view.sites = [g.player.orders.marks[1]],
		"no jets at all": func(g, _view): g.units = g.units.filter(func(u): return u.kind != "jet"),
		"armed jets": func(g, _view): for u in _flock(g, "jet"): u.merge({"flight": "parked", "arms": 1.0, "cooldown": 0.0}, true),
		"an air raid in a reading": func(g, _view):
			g.hacker(g.player, g.build(g.player, "bureau", 2, Terrain.START[0]).id, 0, {"op": "investigate", "target": g.of("power", "rival").id, "state": "connected", "trace": 0.3})
			g.player.intercept = {"size": 4, "by": "air", "target": g.of("refinery").id, "pos": g.of("refinery").pos, "in": 14},
	}
	for n in 5:
		scenes["jet %d" % n] = jet.bind(n)
	# What keeps an aircraft on its pad, alone, in both sizes of Airfield and in a group.
	for why in GROUNDED:
		scenes["a jet on the ground: " + why] = func(g, view):
			jet.call(g, view, 0)
			_ground(_flock(g, "jet")[0], why)
		scenes["a large Airfield: " + why] = func(g, view):
			big.call(g, view)
			_ground(_flock(g, "jet")[0], why)
		scenes["a small Airfield: " + why] = func(g, view):
			view.sites = [_fields(g)[1].id]
			_ground(_flock(g, "jet")[2], why)
	scenes["a mixed group that can't fly"] = func(g, view):
		view.army = g.player_units()
		for u in _flock(g): _ground(u, GROUNDED[0])
	scenes["ten of thirty-one that can't fly"] = func(g, view):
		for i in 24: _ground(g.spawn(g.player, "jet", Terrain.START[0]), GROUNDED[1])
		view.army = _ids(_flock(g))
	for flight in ["rolling", "landing"]:
		scenes["a jet that is " + flight] = func(g, view):
			jet.call(g, view, 0)
			_flock(g, "jet")[0].flight = flight
	return scenes


## Words belong inside a button or outside of it. Half covered they can't be read.
func _uncovered(what: String) -> void:
	var covered := []
	for item in hud.texts:
		var at: Rect2 = item[1]
		var line := Rect2(at.position + Vector2(0, at.size.y * 0.25), Vector2(at.size.x, at.size.y * 0.5))
		for region in hud.regions:
			if region[1].get_slice("/", 0) in ["auto", "pad", "train", "mark", "guard", "hold", "enter", "upgrade", "site"]:
				var shared: Rect2 = line.intersection(region[0])
				if shared.size.y > 0.5 and shared.size.x > 2 and not region[0].grow(1).encloses(line):
					covered.append("'%s' by %s" % [item[0], region[1]])
	_check(covered.is_empty(), "%s covers %s" % [what, ", ".join(covered.slice(0, 5))])


func _air(height: int) -> void:
	var scenes := _flights()
	for state: String in scenes:
		var g := StandIn.new("air")
		var c := _open(g, height)
		c.look()
		scenes[state].call(g, hud.view)
		c.hear(g.events)
		g.events.clear()
		c.alerts.advance(1.0)
		c.read()
		await _drawn()
		_clean("%s at %d" % [state, height])
		_whole("%s at %d" % [state, height])
		_uncovered("%s at %d" % [state, height])
	var g := StandIn.new("air")
	var c := _open(g, height)
	for group in _groups():
		c.open(group)
		await _drawn()
		_clean("The %s cards of a base with an Airfield at %d" % [group, height])
	var all: Array = g.structures.filter(func(b): return b.owner == "rival").map(func(b): return b.id)
	for id in all:
		g.scouted[id] = g.find(id).duplicate(true)
	for orders in [{}, {"marks": all + [987654], "cover": 6}, {"marks": [], "cover": 0, "watch_at": Vector2(-1, -1)}]:
		g.player.orders.state.merge(orders, true)
		for page in ["orders/1", "orders/2"]:
			hud.menu = "directives"
			_check(c.act(page), page + " should turn the page")
			await _drawn()
			_clean("Page %s at %d" % [page, height])
			_whole("Page %s at %d" % [page, height])
		for page in ["economy", "help"]:
			hud.menu = page
			await _drawn()
			_clean("Page %s with an Airfield at %d" % [page, height])
	hud.menu = ""


func _air_hints() -> void:
	for pair in [["airfield", ["pad/", "train/", "mark"], ["pads"]], ["skyguard", [], ["rounds", "aims/"]], ["jet", ["patrol", "land", "mark"], ["aims/"]], ["hq", ["auto/mark"], []], ["", ["primary"], []]]:
		for height in [720, 900, 1200]:
			var g := StandIn.new("air")
			var c := _open(g, height)
			c.look()
			if pair[0] == "jet":
				hud.view.army = [_flock(g, "jet")[1].id]
			elif pair[0] != "":
				hud.view.sites = [g.of(pair[0], "rival" if pair[0] == "hq" else "player").id]
			await _drawn()
			var places: Array = hud.regions.filter(func(region): return pair[1].any(func(key): return region[1].begins_with(key)))
			_check(places.size() >= pair[1].size(), "%s lacks buttons at %d: %s" % [pair[0], height, _keys()])
			for part in c.stack._parts:
				places.append_array(part.hints.filter(func(hint): return pair[2].any(func(key): return hint[1].begins_with(key))))
			_check(places.size() >= pair[1].size() + pair[2].size(), "%s lacks something to explain at %d" % [pair[0], height])
			for place in places:
				hud.pointer = place[0].get_center()
				await _drawn()
				var said: Array = c.stack.get_node("hint").texts if "texts" in c.stack.get_node("hint") else []
				var words: Array = hud.texts.slice(maxi(0, hud.texts.size() - 10))
				_check(c.stack.get_node("hint").drawn > 0 and (said.size() > 0 or words.size() > 0), "Nothing explains " + place[1])
				hud.texts = words
				_check(hud.clipped.is_empty(), "The hint of %s at %d cuts off %s" % [place[1], height, hud.clipped])
				_check(words.all(func(item): return item[1].end.y < height and item[1].position.x > 0), "The hint of %s leaves a %d pixel window" % [place[1], height])
			hud.pointer = Vector2(-1, -1)


## Pads, number keys and what an aircraft offers.
func _wing() -> void:
	var g := StandIn.new("air")
	var c := _open(g)
	c.look()
	var field: Dictionary = _fields(g)[0]
	hud.view.sites = [field.id]
	c.look()
	_check(c.desk() == "pads", "An Airfield has controls of its own")
	_check(c.card(0) == "train/drone" and c.card(2) == "train/gunship", "The first keys order aircraft")
	for i in 4:
		_check(c.card(3 + i) == "pad/%d" % field.pads[i], "Key %d belongs to pad %d" % [i + 4, i + 1])
	_check(c.card(7) == "" and c.card(8) == "", "A pad that is only booked has nobody to select")
	await _drawn()
	_check(_says("EVERY PAD IS TAKEN") and _says("READY") and _says("8 s") and _says("ATTACKS") and _says("PATROLS") and _says("IN WORK") and _says("NEXT"), "Every pad says who has it and what they do")
	_check(_says("NO PAD"), "An order says what it waits for")
	hud.orders.action("pad/%d" % field.pads[1], c)
	_check(hud.view.army == [field.pads[1]], "A pad leads to its aircraft")
	await _drawn()
	_check(_says("Being armed") and _says("AIRFIELD, PAD 2") and _says("8 s"), "An aircraft says where it lives and how long it is armed")
	for key in ["guard", "patrol", "land", "mark"]:
		_check(key in _keys(), "A jet can " + key)
	_check("hold" not in _keys() and "refit" not in _keys(), "An aircraft lands instead of holding, and has no refit")
	_check(hud.regions.any(func(region): return region[1] == "site/%d" % field.id), "The way home is one click")
	hud.view.army = [_flock(g, "drone")[0].id]
	await _drawn()
	_check("mark" not in _keys() and _says("SIGHT") and not _says("ARMS"), "A drone bombs nothing")
	hud.view.army = [_flock(g, "jet").back().id]
	await _drawn()
	_check(_says("LOST IN") and _says("42 s") and _says("A free pad or a new Airfield saves it"), "Without a pad the clock comes first")
	hud.view.army = _ids(_flock(g))
	await _drawn()
	_check(_says("7 AIRCRAFT") and _says("1 OF 6 ARMED") and _says("ONE HAS NO PAD"), "A group says how many can fight")
	hud.view.army = [g.of("tank").id, field.pads[0]]
	await _drawn()
	for key in ["hold", "guard", "patrol", "land", "mark"]:
		_check(key in _keys(), "A mixed group can " + key)
	# One that can't follow its order says so in its own panel, on its pad and in a group.
	var late: Dictionary = g.find(field.pads[0])
	_ground(late, "Repairs wait for credits")
	hud.view.army = [late.id]
	await _drawn()
	_check(_says("Repairs wait for credits") and not _says("Ready on its pad") and not _says("Guarding"), "The reason stands in place of what it is doing")
	hud.view.army = [g.of("tank").id, late.id, field.pads[1], field.pads[2]]
	await _drawn()
	_check(_says("1 CAN’T FLY") and _says("1 OF 3 ARMED"), "A mixed group counts those that can't fly")
	hud.view.army = []
	hud.view.sites = [field.id]
	await _drawn()
	_check(_says("GROUNDED") and not _says("READY"), "Its pad is marked")
	late.merge({"why": "", "hp": late.max_hp}, true)
	await _drawn()
	_check(_says("READY") and not _says("GROUNDED"), "Once it can fly the mark is gone")
	# A pad that becomes free, and a field that goes dark.
	hud.view.army = []
	hud.view.sites = [_fields(g)[1].id]
	_fields(g)[1].pads[1] = 0
	await _drawn()
	_check(_says("1 OF 2 PADS FREE") and _says("FREE") and _says("LEVEL 2"), "A free pad should be counted")
	_fields(g)[1].merge({"working": false, "why": "Low power"}, true)
	await _drawn()
	_check(_says("NOTHING TAKES OFF") and not _says("PADS FREE"), "A dark Airfield says so first")
	# What each can hit, in the same signs as on its card.
	for pair in [["skyguard", ["", "plane"]], ["cannon", ["tank", ""]], ["gatling", ["tank", "plane"]], ["bunker", []]]:
		hud.view.sites = [g.of(pair[0]).id]
		await _drawn()
		_check(_sights() == pair[1], "%s should say that it hits %s, not %s" % [pair[0], pair[1], _sights()])
	_check(["plane", true] in Rulebook.strikes("rocket") and ["plane", false] in Rulebook.strikes("tank") and Rulebook.strikes("drone").is_empty(), "The books say who aims up")
	hud.view.sites = [g.of("skyguard").id]
	await _drawn()
	_check(_says("2 OF 6"), "A battery counts its missiles")
	g.of("skyguard").merge({"rounds": 0, "cooldown": 5.6}, true)
	await _drawn()
	_check(_says("RELOADS") and _says("6 s"), "An empty battery counts down")


func _strike_button() -> void:
	var g := StandIn.new("air")
	var c := _open(g)
	await _drawn()
	_check(_says("1 of 2 jets armed") and _says("8 s") and "primary" in _keys(), "The strike waits for the second jet")
	for u in _flock(g, "jet"):
		if u.flight == "parked":
			u.merge({"arms": 1.0, "cooldown": 0.0}, true)
	await _drawn()
	_check(_says("2 jets ready") and "primary" in _keys() and g.player.strike_ready() == "", "Armed jets are counted, without the one below the retreat line")
	for u in _flock(g, "jet"):
		u.hp = 20
	await _drawn()
	_check(_says("Jets need repairs") and not _says("jets ready") and g.player.strike_ready() != "", "Damaged jets are no strike")
	g.player.orders.state.enabled = false
	await _drawn()
	_check(_says("3 jets ready") and g.player.strike_ready() == "", "Without standing orders there is no line")
	g.player.orders.state.enabled = true
	g.units = g.units.filter(func(u): return u.kind != "jet")
	await _drawn()
	_check(_says("Needs two jets") and "primary" in _keys(), "Without jets the key still leads somewhere")
	for b in _fields(g):
		g.structures.erase(b)
	await _drawn()
	_check(_says("Needs an Airfield and two jets"), "Without an Airfield it says so")
	c.show_card("airfield")
	await _drawn()
	_check(c.tab == "military" and "build/airfield" in _keys(), "The card of the Airfield is one key away")
	g.phase = "won"
	await _drawn()
	_check("primary" not in _keys(), "After the war there is nothing to strike")


func _air_alerts() -> void:
	var g := StandIn.new("air")
	var c := _open(g)
	c.look()
	c.hear(g.events)
	g.events.clear()
	c.alerts.advance(1.0)
	await _drawn()
	_check(_says("Aircraft near Refinery") and _says("Strike Jet has no pad") and _says("42 s"), "Both alarms should be on the screen")
	_check(c.place_of("alert") == _flock(g, "jet").back().pos, "The newest alarm leads to the jet that is running out")
	_check(c.alerts.notes.map(func(note): return note.tint).all(func(tint): return c.alerts.TINTS.values().count(tint) == 1), "Each alarm has a color of its own")
	c.alerts.advance(20.0)
	await _frames(5)
	await _drawn()
	_check(_says("Strike Jet has no pad") and not _says("Aircraft near"), "Only the running clock stays")
	var more: Dictionary = _flock(g, "gunship")[0]
	more.merge({"flight": "circling", "left": 600, "home": 0, "pad": -1}, true)
	g.alert("fuel", more)
	c.hear(g.events)
	g.events.clear()
	await _frames(5)
	await _drawn()
	_check(_says("2 aircraft have no pad") and _says("10 s") and c.alerts.notes.size() == 1, "They share one row with the shortest clock")
	# One of them falls, the other one finds a pad.
	g.units.erase(more)
	c.hear([{"type": "destroy", "side": "player", "id": more.id, "kind": "gunship", "layer": "air", "why": "fuel", "pos": more.pos, "angle": 0.0}, {"type": "alert", "side": "player", "kind": "lost", "id": more.id, "pos": more.pos}])
	_flock(g, "jet").back().merge({"flight": "flying", "left": 0}, true)
	c.look()
	await _frames(5)
	c.alerts.advance(1.0)
	await _drawn()
	_check(not _says("no pad") and _says("Gunship lost") and _says("Ran out of fuel"), "A loss says why, and a saved jet is no alarm")


func _air_orders() -> void:
	var g := StandIn.new("air")
	var c := _open(g)
	hud.menu = "directives"
	await _drawn()
	_check(c.policy == 0 and _says("ARMY TARGETS") and not _says("MARKED FOR JETS") and "orders/2" in _keys(), "The first page has the army and the base")
	_check(_press("orders/2"), "The tab turns the page")
	await _drawn()
	_check(_says("MARKED FOR JETS") and _says("HACKERS") and _says("FREIGHT ON AUTO") and not _says("ARMY TARGETS"), "The second page has the rest")
	_check("auto/watch_at" in _keys() and "auto/watch_at/clear" in _keys() and "auto/cover/3" in _keys() and "auto/cover/1" in _keys(), "A drone and the jets at home have controls")
	var first: int = g.player.orders.marks[0]
	_check("auto/mark/%d" % first in _keys(), "Each mark can be taken off")
	hud.orders.action("auto/mark/%d" % first, c)
	hud.orders.action("auto/cover/3", c)
	hud.orders.action("auto/watch_at/clear", c)
	await _drawn()
	_check(first not in g.player.orders.marks and "auto/mark/%d" % first not in _keys() and "auto/cover/4" in _keys() and _says("SET") and "auto/watch_at/clear" not in _keys(), "The page follows at once")
	hud.menu = ""
	await _drawn()
	hud.menu = "directives"
	await _drawn()
	_check(_says("MARKED FOR JETS"), "The page that was open last opens again")
	hud.menu = ""
	# The same mark from the building's own panel.
	hud.view.sites = [first]
	await _drawn()
	_check(_says("MARK FOR JETS") and _press("auto/mark/%d" % first) == false, "The rules keep the list, not the console")
	hud.orders.action("auto/mark/%d" % first, c)
	# Input lets go of an enemy building that is out of sight.
	hud.view.sites = [first]
	await _drawn()
	_check(first in g.player.orders.marks and _says("MARKED FOR JETS") and _says("2 BEFORE IT"), "A mark says whose turn comes first")


## An Airfield of the real game, from the order to the last second without a pad.
func _real_air() -> void:
	var home := Terrain.START[0]
	var g := Skirmish.new({"commander": false, "seed": 5}, home)
	var side := g.player
	var c := _open(g)
	side.credits = 60000
	side.alloy = 400
	var put := func(owner, kind: String) -> Dictionary:
		for i in 400:
			var at: Vector2 = home + Vector2.from_angle(i * 2.4) * (300 + i * 4)
			var issue: String = side.problem(kind, at)
			if issue == "" or issue.begins_with("Requires"):
				return g.structure(owner, kind, at)
		return {}
	for kind in ["power", "power", "power", "district", "factory", "radar", "skyguard", "airfield"]:
		put.call(side, kind)
		g.refresh(side, true)
	var field: Dictionary = side.buildings.filter(func(b): return b.kind == "airfield")[0]
	hud.view.sites = [field.id]
	hud.view.selected = hud.view.sites
	var step := func(seconds: float) -> void:
		g.update(seconds)
		c.hear(g.events)
		g.events.clear()
		await _frames(4)
		await _drawn()
	await step.call(0.5)
	_check(_says("2 OF 2 PADS FREE") and c.card(1) == "train/jet", "A real Airfield starts empty")
	hud.orders.action("train/jet", c)
	hud.orders.action("train/jet", c)
	await step.call(0.5)
	_check(field.booked == [0, 1] and _says("IN WORK") and _says("NEXT") and _says("EVERY PAD IS TAKEN"), "Two orders book two pads")
	_clean("A real Airfield at work")
	await step.call(75.0)
	_check(field.pads.all(func(id): return id > 0), "Two jets on two pads")
	await step.call(3.0)
	_check(side.declare_war() == "", "No war")
	await step.call(0.1)
	_check(side.strike_ready() == "" and _says("2 jets ready") and _says("READY"), "Two real jets are ready: " + side.strike_ready())
	_clean("Two real jets")
	# A strike, and the way back to the pads.
	_check(side.strike(field.pos + Vector2(900, 0)) == "", "Strike")
	await step.call(2.0)
	_check(_says("STRIKES"), "Jets on a strike are away")
	var seen := false
	for i in 60:
		await step.call(1.0)
		var left: int = side.armed_in(field.pads[0])
		if left > 0:
			seen = true
			_check(_says("%d s" % left), "The pad counts %d seconds down" % left)
			_clean("A real jet being armed")
			_whole("A real jet being armed")
			break
	_check(seen, "No jet came home to be armed")
	hud.view.sites = []
	hud.view.army = [field.pads[0]]
	await step.call(0.1)
	_check(_says("Being armed") and _says("AIRFIELD, PAD 1"), "A real jet has a home")
	hud.orders.action("land", c)
	# Damaged, under orders, and nobody pays: it stays and says why. Money alone
	# isn't enough, and above the line it goes.
	await step.call(14.0)
	var late: Dictionary = g.find(field.pads[0])
	_check(late.flight == "parked" and late.arms >= 1.0, "The jet is armed again")
	side.orders.enabled = true
	side.orders.retreat = 40
	late.hp = 20
	var bank: int = side.credits
	side.credits = 0
	_check(side.guard([late.id], field.pos + Vector2(900, 0)) == "", "Guard")
	await step.call(0.1)
	_check(late.why == "Repairs wait for credits" and _says(late.why), "A real jet should say why it stays: " + late.why)
	_clean("A real jet that waits for money")
	hud.view.army = []
	hud.view.sites = [field.id]
	await _drawn()
	_check(_says("GROUNDED"), "A real pad should be marked")
	side.credits = bank
	await step.call(0.1)
	_check(late.why == "Too damaged to fly" and _says("GROUNDED"), "Money alone doesn't make it fly: " + late.why)
	late.hp = late.max_hp
	await step.call(2.0)
	_check(late.flight == "flying" and late.why == "" and not _says("GROUNDED"), "Above the line it takes off")
	side.orders.enabled = false
	side.home([late.id])
	await step.call(25.0)
	hud.view.army = [late.id]
	hud.view.sites = []
	# The Airfield falls.
	var jets: Array = field.pads.duplicate()
	g.Weapon.hit(g, field, 999999, 0, "rival")
	g.update(0.1)
	c.hear(g.events)
	g.events.clear()
	await _frames(5)
	c.alerts.advance(1.0)
	await _drawn()
	var circling: Array = side.aircraft.filter(func(u): return u.left > 0)
	_check(circling.size() == 2 and _says("2 aircraft have no pad") and _says("LOST IN"), "Both real jets circle: %d of %s" % [circling.size(), jets])
	_clean("Two real jets without a pad")
	# The place for a drone and a rally point are asked for in the same way, but the
	# panel says which of them it is.
	hud.orders.action("auto/watch_at", c)
	await _drawn()
	_check(_says("WATCH A PLACE") and not _says("RALLY POINT"), "The panel should ask for the drone's place")
	hud.orders.click(home + Vector2(500, 0), false)
	_check(side.orders.watch_at == home + Vector2(500, 0) and not hud.view.rallying, "A click sets the place")
	hud.orders.action("auto/rally", c)
	await _drawn()
	_check(_says("RALLY POINT") and not _says("WATCH A PLACE"), "Then a rally point is a rally point again")
	hud.orders.action("cancel", c)
	# What the stand-in makes up has to exist.
	var twin := StandIn.new("air")
	var theirs: Dictionary = twin.find(_fields(twin)[0].pads[0])
	for key in ["home", "pad", "flight", "arms", "height", "left", "run", "layer", "armor", "cooldown", "arm", "retreating", "why"]:
		_check(circling[0].has(key) and theirs.has(key), "Aircraft look different: " + key)
	for key in ["pads", "booked"]:
		_check(field.has(key) and _fields(twin)[0].has(key), "Airfields look different: " + key)
	var battery: Dictionary = side.buildings.filter(func(b): return b.kind == "skyguard")[0]
	_check(battery.get("rounds") is int and battery.has("cooldown"), "A real Skyguard counts its rounds")
	var report: Dictionary = side.orders.report()
	for key in ["watch_at", "marks", "cover"]:
		_check(report.has(key) and twin.player.orders.report().has(key), "Both reports need " + key)
	for key in ["air_watch", "marks", "cover"]:
		_check(report.notes.has(key), "The notes need " + key)
	hud.menu = "directives"
	for page in 2:
		c.policy = page
		await _drawn()
		_clean("Page %d of real standing orders" % (page + 1))
	hud.menu = ""
	hud.view.army = []


# --- The sea -----------------------------------------------------------------------

func _own(g, kind := "") -> Array:
	return g.units.filter(func(u): return u.owner == g.player.id and u.layer == "sea" and kind in ["", u.kind])


## Why a ship stays where it is. The sentences come from the rules files, so that a new
## one is tried at every height as soon as somebody writes it.
var _moored := _reasons()


static func _reasons() -> Array:
	var found := ["No beach here"]
	var quoted := RegEx.create_from_string("\"([A-Z][^\"]+)\"")
	for file in ["movement", "jobs/dock", "jobs/sea"]:
		for line in FileAccess.get_file_as_string("res://game/skirmish/%s.gd" % file).split("\n"):
			if "why = " in line or "\"why\": " in line or line.begins_with("const "):
				for sentence in quoted.search_all(line):
					if sentence.get_string(1) not in found:
						found.append(sentence.get_string(1))
	return found


## Every state a harbor, a ship, a landing or a place at the water can be in.
func _waters() -> Dictionary:
	var yard := func(g, view): view.sites = [g.of("shipyard").id]
	var one := func(g, view, kind: String, n: int): view.army = [_own(g, kind)[n].id]
	var scenes := {
		"a busy Shipyard": yard,
		"a new Shipyard": func(g, view): view.sites = [g.build(g.player, "shipyard", 1, Terrain.START[0]).id],
		"a Shipyard without money": func(g, view):
			view.sites = [g.build(g.player, "shipyard", 3, Terrain.START[0]).id]
			g.player.credits = 20
			g.player.alloy = 0
			g.player.crew_used = g.player.crew_total,
		"a dark Shipyard": func(g, view):
			yard.call(g, view)
			g.of("shipyard").merge({"working": false, "powered": false, "why": "Low power"}, true),
		"a crowded quay": func(g, view):
			yard.call(g, view)
			for kind in ["submarine", "lander", "frigate", "boat"]:
				g.of("shipyard").dock.append(g.spawn(g.player, kind, Terrain.START[0]).id),
		"a hidden submarine": one.bind("submarine", 0),
		"a submarine that has fired": one.bind("submarine", 1),
		"a submarine that is heard": func(g, view):
			one.call(g, view, "submarine", 1)
			_own(g, "submarine")[1].heard = true,
		"a Frigate with nothing in reach": one.bind("frigate", 0),
		"a Frigate with a target": func(g, view):
			one.call(g, view, "frigate", 0)
			var b: Dictionary = g.build(g.rival, "coastal", 2, _own(g, "frigate")[0].pos + Vector2(200, 0))
			g.scouted[b.id] = b.duplicate(true),
		"a half full craft": one.bind("lander", 0),
		"an empty craft": one.bind("lander", 1),
		"all ships": func(g, view): view.army = _ids(_own(g)),
		"ships and tanks": func(g, view): view.army = g.player_units(),
		"everything, and a jet without a pad": func(g, view):
			for kind in ["drone", "jet", "gunship"]:
				g.spawn(g.player, kind, Terrain.START[0])
			_flock(g, "jet")[0].merge({"flight": "circling", "left": 3590}, true)
			view.army = g.player_units(),
		"a crowd of two hundred with everything wrong": func(g, view):
			for i in 190: g.spawn(g.player, ["jet", "boat", "tank"][i % 3], Terrain.START[0])
			for u in _flock(g, "jet").slice(0, 12): u.merge({"flight": "circling", "left": 3590}, true)
			for u in _own(g): u.why = _moored[0]
			view.army = g.player_units(),
		"an Offshore Rig": func(g, view): view.sites = [g.of("offshore").id],
		"a Coastal Battery": func(g, view): view.sites = [g.of("coastal").id],
		"their Offshore Rig": func(g, view): view.sites = [g.of("offshore", "rival").id],
		"a raid by sea": func(g, _view):
			g.hacker(g.player, g.build(g.player, "bureau", 2, Terrain.START[0]).id, 0, {"op": "investigate", "target": g.of("power", "rival").id, "state": "connected", "trace": 0.3})
			g.player.intercept = {"size": 4, "by": "sea", "target": g.of("offshore").id, "pos": g.of("offshore").pos, "in": 14.0},
		"a craft lost with all hands": func(g, _view):
			_sink(g, _own(g, "lander")[0], ["rocket", "engineer", "operator", "flaktrack"])
			g.collapse(g.of("offshore")),
	}
	# An exported game has no sources to read.
	if FileAccess.file_exists("res://game/skirmish/movement.gd"):
		_check("Needs a spotter" in _moored and "Waiting for the repair slip" in _moored, "The sentences of the rules: %s" % [_moored])
	for why in _moored:
		scenes["a boat that stays: " + why] = func(g, view):
			one.call(g, view, "boat", 0)
			_own(g, "boat")[0].why = why
	for kind in ["shipyard", "coastal", "offshore"]:
		for issue in ["", "Build it on the shore", "Too far from the shore", "Build it on an offshore deposit", "No way out to sea", "Insufficient credits"]:
			scenes["placing %s, %s" % [kind, issue if issue else "nowhere yet"]] = func(_g, view): view.merge({"placing": kind, "valid": false, "site_issue": issue}, true)
		scenes["placing %s well" % kind] = func(_g, view): view.merge({"placing": kind, "valid": true}, true)
	return scenes


func _sink(g, u: Dictionary, aboard := []) -> void:
	g.units.erase(u)
	g.events.append({"type": "destroy", "side": u.owner, "id": u.id, "kind": u.kind, "layer": "sea", "pos": u.pos, "angle": 0.0, "aboard": aboard})
	g.events.append({"type": "alert", "side": u.owner, "kind": "lost", "id": u.id, "pos": u.pos, "aboard": aboard})


func _sea(height: int) -> void:
	var scenes := _waters()
	for state: String in scenes:
		var g := StandIn.new("sea")
		var c := _open(g, height)
		c.look()
		scenes[state].call(g, hud.view)
		c.hear(g.events)
		g.events.clear()
		c.alerts.advance(1.0)
		c.read()
		await _drawn()
		_clean("%s at %d" % [state, height])
		_whole("%s at %d" % [state, height])
		_uncovered("%s at %d" % [state, height])
	var g := StandIn.new("sea")
	var c := _open(g, height)
	for group in _groups():
		for page in c.pages(group):
			c.open(group, page)
			await _drawn()
			_clean("The %s cards %d at a coast at %d" % [group, page + 1, height])
			_marked(c, "The %s cards %d at a coast at %d" % [group, page + 1, height])
	for rigs in [0, 2, 5]:
		g.player.orders.state.rigs = rigs
		for page in ["orders/1", "orders/2", "economy", "help"]:
			hud.menu = "directives" if page.begins_with("orders") else page
			c.act(page)
			await _drawn()
			_clean("Page %s at a coast at %d" % [page, height])
			if page != "economy":
				_whole("Page %s at a coast at %d" % [page, height])
	hud.menu = ""


func _sea_hints() -> void:
	for pair in [["shipyard", ["train/", "site/"], ["berth"]], ["lander", ["unload", "hold"], []], ["coastal", [], ["aims/"]], ["offshore", ["upgrade"], []], ["", ["build/"], []]]:
		for height in [720, 900, 1200]:
			var g := StandIn.new("sea")
			var c := _open(g, height)
			c.look()
			var u: Array = _own(g, pair[0])
			if not u.is_empty():
				hud.view.army = [u[0].id]
			elif pair[0] != "":
				hud.view.sites = [g.of(pair[0]).id]
			for group in _groups() if pair[0] == "" else ["train"]:
				c.open(group, c.pages(group) - 1)
				await _drawn()
				var places: Array = hud.regions.filter(func(region): return pair[1].any(func(key): return region[1].begins_with(key)))
				for part in c.stack._parts:
					places.append_array(part.hints.filter(func(hint): return pair[2].any(func(key): return hint[1].begins_with(key))))
				_check(places.size() >= pair[1].size() + pair[2].size(), "%s lacks something to explain at %d" % [pair[0], height])
				for place in places:
					hud.pointer = place[0].get_center()
					await _drawn()
					var words: Array = hud.texts.slice(maxi(0, hud.texts.size() - 10))
					_check(c.stack.get_node("hint").drawn > 0 and words.size() > 0, "Nothing explains " + place[1])
					hud.texts = words
					_check(hud.clipped.is_empty(), "The hint of %s at %d cuts off %s" % [place[1], height, hud.clipped])
					_check(words.all(func(item): return item[1].end.y < height and item[1].position.x > 0), "The hint of %s leaves a %d pixel window" % [place[1], height])
				hud.pointer = Vector2(-1, -1)


func _harbor() -> void:
	var g := StandIn.new("sea")
	var c := _open(g)
	c.look()
	var yard: Dictionary = g.of("shipyard")
	hud.view.sites = [yard.id]
	_check(c.desk() == "", "Without a look the base is still unknown")
	c.look()
	_check(c.desk() == "harbor", "A Shipyard has controls of its own")
	_check(range(4).map(func(i): return c.card(i)) == ["train/boat", "train/lander", "train/submarine", "train/frigate"], "The first keys order ships")
	_check(c.card(4) == "site/%d" % yard.dock[0] and c.card(5) == "site/%d" % yard.dock[1] and c.card(6) == "", "The next ones lead to the ships at the quay")
	await _drawn()
	_check(_says("SLIP") and _says("MISSILE FRIGATE") and _says("35%") and _says("QUAY") and _says("Building Missile Frigate"), "The hull in work and the quay should be on the screen")
	hud.orders.action("site/%d" % yard.dock[1], c)
	_check(hud.view.army == [yard.dock[1]], "A ship at the quay can be selected from there")
	await _drawn()
	_check(_says("Repairs wait for credits") and _says("PATROL BOAT"), "A ship that can't leave says why")
	hud.view.army = []
	hud.view.sites = [yard.id]
	yard.queue.clear()
	yard.progress = [0.0]
	yard.dock.clear()
	await _drawn()
	_check(hud.texts.filter(func(item): return item[0] == "FREE").size() == 2 and _says("Ready for orders"), "An empty harbor says so")
	yard.level = 1
	await _drawn()
	_check(_says("LEVEL 2") and _says("LEVEL 3"), "Larger ships wait for a larger yard")


func _ships() -> void:
	var g := StandIn.new("sea")
	var c := _open(g)
	c.look()
	var show := func(u: Dictionary) -> void:
		hud.view.army = [u.id]
		await _drawn()
	var subs := _own(g, "submarine")
	await show.call(subs[0])
	_check(_says("HIDDEN") and not _says("SEEN FOR") and "patrol" in _keys() and "land" not in _keys(), "A hidden submarine says so")
	await show.call(subs[1])
	_check(_says("SEEN FOR") and _says("5 s") and not _says("HIDDEN"), "After a shot the clock runs")
	subs[1].heard = true
	await show.call(subs[1])
	_check(_says("FOUND") and not _says("SEEN FOR"), "While they hear it no clock helps")
	var frigate: Dictionary = _own(g, "frigate")[0]
	await show.call(frigate)
	_check(_says("TARGET") and _says("NONE IN REACH"), "A Frigate without a target says so")
	var target: Dictionary = g.build(g.rival, "coastal", 2, frigate.pos + Vector2(200, 0))
	g.scouted[target.id] = target.duplicate(true)
	await show.call(frigate)
	_check(_says("TARGET") and _says("COASTAL BATTERY"), "A Frigate names what it can hit")
	var craft := _own(g, "lander")
	await show.call(craft[0])
	_check("unload" in _keys() and _says("UNLOAD"), "A craft with units on board can unload")
	await show.call(craft[1])
	_check("unload" not in _keys() and _says("UNLOAD"), "An empty one can't")
	var button := Rect2()
	await show.call(craft[0])
	button = _region("unload")
	craft[0].aboard.clear()
	_check(hud.hit(button.get_center()) == "block", "Once they are ashore the button leads nowhere")
	# In a mixed selection J boards, so the button for the way out has no letter.
	craft[0].aboard.append(g.of("rifle").id)
	hud.view.army = [g.of("tank").id, craft[0].id]
	await _drawn()
	_check("unload" in _keys() and "hold" in _keys() and "guard" in _keys() and "patrol" not in _keys(), "Tanks and craft together keep the orders that make sense")
	_check(hud.texts.filter(func(item): return item[0] == "J").is_empty(), "With tanks in hand J means boarding")
	hud.pointer = _region("unload").get_center()
	await _drawn()
	_check(_says("Put everyone ashore") and not _says("UNLOAD    /    J"), "The mixed selection hint must not promise J will unload")
	hud.pointer = Vector2(-1, -1)
	# Every ship under every order, without a word that only fits what flies or drives.
	for kind in Rulebook.Soldiers.ids("shipyard"):
		for aim in ["", "guard", "patrol", "patrol to", "hold", "move", "repair", "unload"]:
			var u: Dictionary = _own(g, kind)[0]
			hud.view.army = [u.id]
			hud.view.aim = aim.get_slice(" ", 0) if aim in ["guard", "patrol", "patrol to"] else ""
			hud.view.patrol = Vector2(5000, 5600) if aim == "patrol to" else Vector2(-1, -1)
			u.order = {"type": aim if aim in ["hold", "move", "repair", "unload"] else "hold", "target": 0, "pos": Vector2(5000, 5600)}
			await _drawn()
			var panel: Rect2 = c.places().panel
			for item in hud.texts:
				if panel.encloses(item[1]):
					for word in str(item[0]).to_lower().replace(".", "").replace(",", "").split(" ", false):
						_check(word not in ["fly", "flies", "drive", "drives", "walk", "walks", "vehicle", "vehicles", "train", "training", "ground", "mk", "refit"], "%s, %s: %s" % [kind, aim, item[0]])
			_check("refit" not in _keys() and "upgrade" not in _keys(), "A ship can't be refitted")
	hud.view.merge({"aim": "", "patrol": Vector2(-1, -1)}, true)
	await show.call(_own(g, "boat")[0])
	_check(_says("Finds submarines within 350") and _sights() == ["tank", "", "ship"] and _says("PATROL BOAT"), "A Patrol Boat says what it is for")
	await show.call(subs[0])
	_check(_sights() == ["", "", "ship"] and _says("Attacks ships and rigs unseen"), "So does a submarine")
	hud.view.army = []
	hud.view.sites = [g.of("coastal").id]
	await _drawn()
	_check(_sights() == ["", "", "ship"] and _says("HEARS") and _says("600") and _says("Watching the sea"), "So does a Coastal Battery")
	hud.view.sites = []
	# How many don't go, in the right word, with a clock where there is no room for more.
	hud.view.army = _ids(_own(g))
	await _drawn()
	_check(_says("SHIPS") and _says("2 CAN’T SAIL"), "A fleet counts who stays")
	for u in _own(g):
		if u.get("why", ""):
			u.order.type = "attack"
	await _drawn()
	_check(_says("2 CAN’T FIRE") and not _says("SAIL"), "And who is there but has nothing to shoot at")
	for height in [720, 900]:
		g = StandIn.new("sea")
		c = _open(g, height)
		var jet: Dictionary = g.spawn(g.player, "jet", Terrain.START[0])
		jet.merge({"flight": "circling", "left": 2520}, true)
		var late: Dictionary = g.spawn(g.player, "jet", Terrain.START[0])
		late.merge({"flight": "parked", "why": "Low power"}, true)
		hud.view.army = g.player_units()
		await _drawn()
		_check(_says("3 CAN’T GO") and _says("42 s") and _says("LOST IN"), "A mixed group of %d names both at %d" % [g.player_units().size(), height])


## A submarine that nobody has found is in the lists of the game. Nothing on the
## screen may know: no dot, no echo, no arrow, no count, no name.
func _unseen() -> void:
	var g := StandIn.new("sea")
	var c := _open(g)
	g.events.clear()
	# Everything lies in plain view of the base, so only `hidden` keeps the secret.
	var clear: PackedByteArray = g.intel.coverage
	clear.fill(0)
	g.intel.coverage = clear
	c.look()
	c.scan()
	var foe: Dictionary = g.of("submarine", "rival")
	_check(foe.hidden and g.sees(foe.pos), "The test needs a hidden submarine in plain view")
	_check(not c.sighted.has(foe.id) and foe not in c.hostiles and not c.shows(foe), "A hidden submarine is counted")
	_check(c.target(foe.id).is_empty(), "A hidden submarine has a name")
	await _drawn()
	var quiet := _picture()
	var pos: Vector2 = foe.pos
	for place in [pos + Vector2(700, -300), Terrain.START[0], Vector2(100, 100)]:
		foe.pos = place
		await _drawn()
		_check(_picture() == quiet, "The screen follows a hidden submarine to %s" % place)
	foe.hp = 5
	_sink(g, foe)
	c.hear(g.events)
	g.events.clear()
	await _drawn()
	_check(_picture() == quiet, "The screen knows that a hidden submarine has sunk")
	g.units.append(foe)
	foe.merge({"hidden": false, "pos": pos}, true)
	c.scan()
	await _drawn()
	_check(c.sighted.has(foe.id) and _picture() != quiet, "Once it is found it is on the screen")
	# It goes under between two counts.
	var marks: int = hud.marker_positions.size()
	foe.hidden = true
	_check(c.hostiles.filter(c.shows).size() == c.hostiles.size() - 1 and marks >= 0, "Its arrow goes with it")


func _picture() -> int:
	return hash([hud.texts.map(func(item): return item[0]), hud.regions, hud.marker_positions])


func _sea_alerts() -> void:
	var g := StandIn.new("sea")
	var c := _open(g)
	c.look()
	c.hear(g.events)
	g.events.clear()
	c.alerts.advance(1.0)
	await _drawn()
	_check(_says("Ship near Offshore Rig"), "The first enemy ship should raise the alarm")
	_check(c.place_of("alert") == g.of("offshore").pos, "It leads to our own building and not to the ship")
	_sink(g, _own(g, "lander")[0], ["rifle", "rifle", "tank"])
	_sink(g, _own(g, "boat")[0])
	c.hear(g.events)
	g.events.clear()
	c.alerts.advance(1.0)
	await _drawn()
	_check(_says("Landing Craft lost") and hud.texts.any(func(item): return "2 Rifle Squads" in str(item[0]).replace("\u00a0", " ") and "Tank" in item[0]), "A lost craft names everyone on board")
	_check(_says("Patrol Boat lost") and _says("Sunk"), "A lost ship has sunk")
	var rig: Dictionary = g.of("offshore")
	g.collapse(rig)
	c.hear(g.events)
	g.events.clear()
	c.look()
	c.alerts.advance(1.0)
	await _drawn()
	_check(_says("Still burning") and _says("in 40 s") and "rebuild/%d" % rig.id not in _keys(), "Nobody can build in a fire")
	g.ruins.back().burn = 0
	await _drawn()
	_check(_says("Can be rebuilt") and "rebuild/%d" % rig.id in _keys(), "When it is out the button works")
	# By sea, in the words of a raid.
	g.hacker(g.player, g.build(g.player, "bureau", 2, Terrain.START[0]).id, 0, {"op": "investigate", "target": g.of("hq", "rival").id, "state": "connected", "trace": 0.3})
	g.player.intercept = {"size": 1, "by": "sea", "target": g.of("refinery").id, "pos": g.of("refinery").pos, "in": 14.0}
	c.read()
	await _drawn()
	_check(_says("NEXT RAID BY SEA") and _says("1 ship to Refinery"), "A raid by sea is named")


func _sites() -> void:
	var g := StandIn.new("sea")
	var c := _open(g)
	for pair in [["shipyard", "Build it on the shore"], ["coastal", "Build it near the shore"], ["offshore", "Build it on an offshore deposit"]]:
		hud.view.merge({"placing": pair[0], "valid": false, "site_issue": ""}, true)
		g.player.builders_used = 0
		g.player.credits = 90000
		await _drawn()
		_check(_says(pair[1]), "%s should say where it belongs before anything is refused" % pair[0])
		hud.view.site_issue = "No way out to sea"
		await _drawn()
		_check(_says("No way out to sea") and _says(pair[1]), "A refusal comes first, and the place stays")
		hud.view.merge({"valid": true, "site_issue": ""}, true)
		await _drawn()
		_check(not _says(pair[1]) and _says("Click to place"), "A good place needs no lesson")
	hud.view.merge({"placing": "offshore", "valid": false}, true)
	await _drawn()
	_check(_says("free deposits in sight so far"), "A rig counts the deposits we know")
	hud.view.placing = ""


func _rigs() -> void:
	var g := StandIn.new("sea")
	var c := _open(g)
	hud.menu = "directives"
	c.policy = 0
	await _drawn()
	_check(_says("PATROL BOAT") and _says("MISSILE FRIGATE"), "The army targets have ships")
	c.policy = 1
	await _drawn()
	_check(_says("KEEP RIGS") and _says("2 OF 5 DEPOSITS HELD") and "auto/rigs/3" in _keys() and "auto/rigs/1" in _keys(), "Standing orders keep rigs")
	hud.orders.action("auto/rigs/5", c)
	await _drawn()
	_check("auto/rigs/4" in _keys() and "auto/rigs/5" not in _keys(), "Never more rigs than deposits")
	hud.menu = "economy"
	await _drawn()
	_check(_says("OFFSHORE RIG") and _says("2 sites") and _says("920"), "The ledger has what the rigs earn")
	hud.menu = ""


## A harbor of the real game on River Bay: placed, launched, loaded, landed and sunk.
func _real_sea() -> void:
	var land: Dictionary = Terrain.current
	Terrain.use_map(Terrain.decode(load("res://tests/fixtures/bay.json").data))
	var west := Vector2(1740, 1820)
	var g := Skirmish.new({"commander": false, "seed": 5})
	var side := g.player
	side.credits = 60000
	side.alloy = 900
	for i in 4:
		g.structure(side, "power", west + Vector2(-900, -950 + i * 160))
	for row in [["factory", -440, 600], ["radar", -300, 0], ["district", -420, -480], ["district", -620, -480]]:
		g.structure(side, row[0], west + Vector2(row[1], row[2]))
	g.refresh(side, true)
	var c := _open(g)
	var step := func(seconds: float) -> void:
		g.update(seconds)
		c.hear(g.events)
		g.events.clear()
		await _frames(4)
		await _drawn()
	hud.orders.choose("shipyard")
	hud.orders.track(west - Vector2(400, 0))
	await _drawn()
	_check(_says("Build it on the shore") and not hud.view.valid, "Inland a Shipyard is refused")
	_clean("A refused Shipyard")
	hud.orders.track(west)
	await _drawn()
	_check(hud.view.valid and _says("Click to place"), "On the shore it is not: " + hud.view.site_issue)
	hud.orders.click(west, false)
	await step.call(48.0)
	var yard: Dictionary = side.buildings.back()
	_check(yard.kind == "shipyard" and yard.ready, "The yard stands")
	hud.view.sites = [yard.id]
	await _drawn()
	_check(c.desk() == "harbor" and _says("SLIP") and _says("QUAY"), "A real Shipyard has its controls")
	for kind in ["boat", "lander"]:
		hud.orders.action("train/" + kind, c)
	await step.call(4.0)
	_check(_says("PATROL BOAT") and _says("Building Patrol Boat") and _says("+1"), "A real hull is on the slip")
	_clean("A real Shipyard at work")
	await step.call(40.0)
	var ships: Array = side.units.filter(func(u): return u.layer == "sea")
	_check(ships.size() == 2, "Two real ships: %d" % ships.size())
	var craft: Dictionary = ships.filter(func(u): return u.has("aboard"))[0]
	hud.view.sites = []
	hud.view.army = [craft.id]
	await _drawn()
	_check(_says("LANDING CRAFT") and "unload" not in _keys() and "hold" in _keys() and "patrol" not in _keys(), "A real craft starts empty, and without a gun it patrols nowhere")
	var squads := []
	for i in 2:
		squads.append(g.spawn(side, "rifle", west + Vector2(-260, 260 + i * 60)).id)
	_check(side.load(craft.id, squads) == "", "Board: " + side.load(craft.id, squads))
	hud.view.army = [squads[0]]
	await step.call(0.1)
	_check(_says("Going on board"), "A squad says that it is on its way")
	for i in 40:
		if craft.aboard.size() == 2:
			break
		await step.call(1.0)
	hud.view.army = [craft.id]
	await _drawn()
	_check(craft.aboard.size() == 2 and "unload" in _keys(), "Both are on board")
	_clean("A real craft with two squads")
	hud.orders.action("unload", c)
	await step.call(0.1)
	_check(craft.aboard.is_empty() and "unload" not in _keys(), "One press puts them ashore")
	# A submarine: hidden, then seen for six seconds that run down.
	var deep: Vector2 = west + Vector2(330, 60)
	var sub: Dictionary = g.spawn(side, "submarine", deep)
	hud.view.army = [sub.id]
	await step.call(0.1)
	_check(_says("HIDDEN"), "A real submarine starts hidden")
	g.Sea.reveal(g, sub)
	await step.call(1.5)
	_check(_says("SEEN FOR") and _says("5 s"), "A real shot starts the clock: %d" % sub.shown)
	# A rig earns, falls and burns.
	side.place("offshore", Terrain.DEPOSITS[0])
	await step.call(41.0)
	var rig: Dictionary = side.buildings.back()
	hud.view.army = []
	hud.view.sites = [rig.id]
	await _drawn()
	_check(rig.kind == "offshore" and _says("Earning 400 a minute"), "A real rig earns: " + rig.kind)
	g.structure(side, "yard", west + Vector2(-700, 300))
	g.refresh(side, true)
	g.Weapon.hit(g, rig, 99999, 0, "rival")
	await step.call(0.2)
	c.alerts.advance(1.0)
	await _drawn()
	_check(_says("Offshore Rig lost") and _says("Still burning"), "A real rig burns")
	# The first enemy ship, and a craft that goes down with two squads.
	for id in squads:
		craft.aboard.append(id)
		g.find(id).inside = craft.id
	g.Weapon.hit(g, craft, 99999, 0, "rival")
	g.spawn(g.rival, "boat", deep + Vector2(200, 0))
	await step.call(0.2)
	c.alerts.advance(1.0)
	await _drawn()
	_check(_says("Landing Craft lost") and hud.texts.any(func(item): return "2 Rifle" in str(item[0]).replace("\u00a0", " ")), "A real loss names both squads")
	_check(hud.texts.any(func(item): return str(item[0]).begins_with("Ship near ")), "A real enemy ship raises the alarm")
	_clean("Real trouble at sea")
	for page in 2:
		hud.menu = "directives"
		c.policy = page
		await _drawn()
		_clean("Page %d of real standing orders at a coast" % (page + 1))
	_check(_says("KEEP RIGS") and "auto/rigs/1" in _keys(), "Real standing orders keep rigs")
	hud.orders.action("auto/rigs/1", c)
	await _drawn()
	_check(side.orders.rigs == 1 and "auto/rigs/2" in _keys(), "A press orders one")
	hud.menu = ""
	# What the stand-in makes up has to exist.
	Terrain.use_map(land)
	var twin := StandIn.new("sea")
	for pair in [[sub, _own(twin, "submarine")[0], ["hidden", "shown", "heard", "why"]], [craft, _own(twin, "lander")[0], ["aboard", "hold", "why"]], [yard, twin.of("shipyard"), ["dock"]]]:
		for key in pair[2]:
			_check(pair[0].has(key) and pair[1].has(key), "The stand-in invents " + key)
	StandIn.new("base")


## Every kind of unit and building of the real game, selected one after another. A
## button that looks as if it could be pressed has to be one that the rules accept,
## and what the rules offer has to have a button.
func _promises() -> void:
	var land: Dictionary = Terrain.current
	Terrain.use_map(Terrain.decode(load("res://tests/fixtures/bay.json").data))
	var kinds := Rulebook.Soldiers.ids().duplicate()
	if "vanguard" not in kinds:
		kinds.append("vanguard")
	for kind in kinds:
		for state in ["new", "hurt", "trained"]:
			await _promise(kind, state)
	for kind in Rulebook.Buildings.ids():
		for state in ["new", "hurt", "level 3", "busy", "full", "raising", "site"]:
			await _promise(kind, state)
	Terrain.use_map(land)
	StandIn.new("base")


const WEST := Vector2(1740, 1820)
const DEEP := Vector2(330, 60)


## A base with everything a command could need, and money for it.
func _arena() -> Skirmish:
	var g := Skirmish.new({"commander": false, "seed": 5})
	var side := g.player
	for i in 6:
		g.structure(side, "power", WEST + Vector2(-1050, -950 + i * 160))
	for row in [["factory", -440, 600], ["radar", -300, 0], ["barracks", -760, 420], ["district", -420, -480], ["district", -620, -480], ["district", -620, -660], ["yard", -760, 200], ["bunker", -260, 330]]:
		g.structure(side, row[0], WEST + Vector2(row[1], row[2]))
	side.credits = 90000
	side.alloy = 900
	g.refresh(side, true)
	_check(side.declare_war() == "", "No war in the arena")
	return g


## To lay out a whole match takes a quarter of a second, and there are more than a
## thousand questions. So the ground is swept after each of them and used again. Only the
## headquarters and Vanguard, which can't be taken away, get a new one every time.
var _arenas := {}


func _swept(which: String) -> Skirmish:
	if not _arenas.has(which):
		var g := _arena()
		var side = g.player
		_arenas[which] = [g, {}, side.credits, side.alloy]
		for each: Dictionary in g.structures + g.units + g.trucks:
			_arenas[which][1][each.id] = true
	var kept: Array = _arenas[which]
	var g: Skirmish = kept[0]
	for each: Dictionary in g.structures + g.units + g.trucks:
		if not kept[1].has(each.id):
			# Passengers and trucks go along with what they belong to.
			if not g.find(each.id).is_empty():
				g.remove(each)
		else:
			each.hp = each.max_hp
			if each.has("garrison"):
				each.garrison.clear()
	for side in g.sides:
		side.projects.clear()
		side.hackers.clear()
		side.scouted.clear()
	g.player.orders.marks.clear()
	g.player.credits = kept[2]
	g.player.alloy = kept[3]
	g.ruins.clear()
	g.shots.clear()
	g.events.clear()
	g.refresh(g.rival, true)
	g.refresh(g.player, true)
	return g


func _arrange(g, kind: String, state: String) -> Dictionary:
	var side = g.player
	if Rulebook.Buildings.spec(kind).is_empty():
		var u: Dictionary = side.units.filter(func(each): return each.kind == "vanguard")[0] if kind == "vanguard" else g.spawn(side, kind, WEST + (DEEP if Rulebook.Soldiers.spec(kind).layer == "sea" else Vector2(-420, 250)))
		if u.has("aboard") and state != "new":
			var guest: Dictionary = g.spawn(side, "rifle", u.pos)
			guest.inside = u.id
			u.aboard.append(guest.id)
			u.pos = WEST + Vector2(60, 0)
		if u.has("flight"):
			var field: Dictionary = g.structure(side, "airfield", WEST + Vector2(-500, 1000))
			g.Pads.bind(u, field, 0)
			g.Flight._park(g, u, field)
		if state == "hurt":
			u.hp = ceili(u.max_hp * 0.5)
		if state == "trained" and not side.refit_cost(u.id).is_empty():
			u.level = 3
		g.refresh(side, true)
		return u
	if kind == "hq":
		return g.find(side.hq)
	var at := WEST + Vector2(-500, 1000)
	var angle := 0.0
	match Rulebook.Buildings.spec(kind).get("site", ""):
		"shore": at = WEST
		"coast": at = WEST + Vector2(-90, 420)
		"deposit": at = Terrain.DEPOSITS[0]
	var b: Dictionary = g.structure(side, kind, at, angle, state != "site")
	if state == "site":
		b.work = 0.4
		side.projects.append([b.id])
	if state in ["level 3", "busy", "full"]:
		for next in [2, 3]:
			b.raising = next
			g.finish_site(b)
	g.refresh(side, true)
	match state:
		"hurt": b.hp = ceili(b.max_hp * 0.5)
		"raising": side.upgrade(b.id)
		"busy":
			if not Rulebook.trained(kind).is_empty():
				side.train(b.id, Rulebook.trained(kind)[0])
			elif b.jobs.has("research"):
				side.research(b.id, "mining")
		"full":
			if b.jobs.has("garrison"):
				var guest: Dictionary = g.spawn(side, "rifle", b.pos)
				guest.inside = b.id
				b.garrison.append(guest.id)
			elif b.jobs.has("pads"):
				var u: Dictionary = g.spawn(side, "jet", b.pos)
				g.Pads.bind(u, b, 0)
				g.Flight._park(g, u, b)
			elif b.jobs.has("hack"):
				side.recruit(b.id)
	g.refresh(side, true)
	return b


## What the rules say to a button, in place of the click that would follow it.
func _answer(g, it: Dictionary, key: String) -> String:
	var side = g.player
	var on_land := WEST + Vector2(-380, 300)
	var goal: Vector2 = it.pos + Vector2(60, 90) if it.get("layer", "") == "sea" else on_land
	var what := key.get_slice("/", 0)
	match what:
		"hold": return side.hold([it.id])
		"guard": return side.guard([it.id], goal)
		"patrol": return side.patrol([it.id], it.pos, goal)
		"land": return side.home([it.id])
		"unload": return side.unload(it.id, it.pos)
		"enter": return side.enter([it.id], side.buildings.filter(func(b): return b.kind == "bunker")[0].id)
		"mend":
			var hurt: Dictionary = side.buildings.filter(func(b): return b.kind == "radar")[0]
			hurt.hp = 300
			return side.mend([it.id], hurt.id)
		"capture":
			var weak: Dictionary = g.structure(g.rival, "district", on_land + Vector2(0, 260))
			weak.hp = 20
			g.refresh(side, true)
			side.scouted[weak.id] = weak.duplicate(true)
			return side.capture([it.id], weak.id)
		"mark":
			side.scouted[g.rival.hq] = g.find(g.rival.hq).duplicate(true)
			return side.mark(g.rival.hq)
		"refit": return side.refit(it.id)
		"upgrade": return side.upgrade(it.id)
		"sell": return side.sell(it.id)
		"switch": return side.switch(it.id)
		"repair": return side.repair(it.id)
		"leave": return side.leave(it.id)
		"halt": return side.cancel(it.id)
		"cancel_job": return side.untrain(it.id)
		"rally": return side.rally(it.id, goal if it.get("kind") != "shipyard" else WEST + DEEP)
		"recruit": return side.recruit(it.id)
		"abandon": return side.abandon(it.id)
		"trade": return side.trade(it.id, key.get_slice("/", 1))
		"scan": return side.scan(it.id, goal)
		"fire_silo": return side.fire_silo(it.id, goal)
		"protect": return side.protect(it.id, it.pos) if it.has("jobs") else "Only with a Projector"
		"ration": return side.ration(it.id, not it.get("ration", false))
	return "?"


## Keys that only move the view or pick something, or that keep working while they are
## dark, so that they can say what is missing.
const HARMLESS := ["inspect", "cancel", "site", "pad", "hacker", "train", "op", "research", "block", "city", "military", "defense", "build", "dismiss"]
const OFFERS := ["refit", "upgrade", "sell", "switch", "repair", "leave", "unload", "land", "recruit", "cancel_job", "halt", "rally", "scan", "fire_silo", "protect", "ration"]
## Each of these belongs to one job. To ask about it anywhere else takes as long and
## proves nothing.
const DEEDS := {"scan": "scan", "fire_silo": "silo", "protect": "bastion", "ration": "intercept"}


func _promise(kind: String, state: String) -> void:
	# The rules don't know how high a window is, so each of them is asked once.
	var alone: bool = kind in ["hq", "vanguard"]
	var g := _arena() if alone else _swept("stage")
	var it := _arrange(g, kind, state)
	var answers := {}
	var ask := func(key: String) -> String:
		if not answers.has(key):
			var ground := _arena() if alone else _swept("rules")
			answers[key] = _answer(ground, _arrange(ground, kind, state), key)
		return answers[key]
	for height in [720, 900, 1200]:
		var c := _open(g, height)
		hud.view[("army" if it.has("order") else "sites")] = [it.id]
		await _drawn()
		if it.has("order") and g.player.refit_cost(it.id).is_empty():
			# Nothing to come means no better number either.
			var panel: Rect2 = c.places().panel
			var gains: Array = hud.texts.filter(func(item): return panel.encloses(item[1]) and str(item[0]).begins_with("+")).map(func(item): return item[0])
			_check(gains.is_empty(), "%s, %s at %d promises %s from a refit it can't have" % [kind, state, height, gains])
		var at: Dictionary = c.places()
		var keys := []
		for region in hud.regions:
			var middle: Vector2 = region[0].get_center()
			if (at.panel.has_point(middle) or c.desk() != "" and at.deck.has_point(middle)) and region[1] not in keys:
				keys.append(region[1])
		for key: String in keys:
			if key.get_slice("/", 0) not in HARMLESS:
				_check(ask.call(key) == "", "%s, %s at %d offers %s, and the rules say: %s" % [kind, state, height, key, ask.call(key)])
		for key in OFFERS:
			if DEEDS.has(key) and not it.get("jobs", {}).has(DEEDS[key]):
				continue
			# A rally point can wait until the building stands.
			if (key in ["refit", "land", "unload"]) == it.has("order") and not (key == "rally" and state == "site") and not keys.any(func(each): return each.get_slice("/", 0) == key):
				_check(ask.call(key) != "", "%s, %s at %d could %s, and there is no button" % [kind, state, height, key])
		_clean("%s, %s at %d" % [kind, state, height])
		if it.has("order"):
			_whole("%s, %s at %d" % [kind, state, height])


## New Game for every kind of map, mode, text and height. An imported map brings its
## own name, size, number of starts and reasons for a refusal.
func _survey() -> void:
	var land: Dictionary = Terrain.current
	var maps := [["a map without a sea", land]]
	for path in ["res://maps/twin-lakes.json", "res://maps/kestrel-sound.json", "res://tests/fixtures/bay.json"]:
		maps.append([path.get_file(), Terrain.decode(load(path).data)])
	var wild: Dictionary = maps.back()[1].duplicate()
	wild.merge({"name": "THE WIDE AND WINDSWEPT WATERS OF WESTERN WYOMING WMWMWMWM", "digest": "wild", "id": "wild"}, true)
	maps.append(["an imported map", wild])
	var words := ["", "HQ needs more room. Choose open ground at least 400 from every lake, cliff and deposit.", "No reachable Union base. Choose another site.",
		"Starting outpost meets the sea at index 12, and two starts must be within 900 units of the same sea"]
	for map in maps:
		Terrain.use_map(map[1])
		for height in HEIGHTS:
			_open(Skirmish.new({"commander": false, "seed": 5}, Vector2(-1, -1), true), height)
			hud.survey.reset(hud.size)
			hud.menu = "survey"
			for mode in ["skirmish", "no_rush", "classic"]:
				hud.survey.skirmish = mode == "skirmish"
				hud.survey.no_rush = mode != "classic"
				for message in words:
					hud.survey.message = message
					await _drawn()
					_beside("New Game with %s, %s, %d letters of refusal at %d" % [map[0], mode, message.length(), height], mode, height)
				_paragraphs(map[0], mode, height)
			hud.survey.message = ""
			hud.survey.skirmish = true
			await _drawn()
			if height >= 900:
				_check(hud.texts.any(func(item): return "has a sea" in str(item[0])) == map[1].has("sea"), "New Game should say whether there is a sea")
			hud.menu = ""
	hud.survey.skirmish = false
	Terrain.use_map(land)
	StandIn.new("base")


## The column leaves a paragraph out when it has no room for it. From 900 on it has room
## for all of them, whatever the map and the mode have to say. Below that it may leave out
## what the two buttons offer, and at 720 what Skirmish is about.
func _paragraphs(map: String, mode: String, height: int) -> void:
	var left := []
	for text: String in [{"skirmish": "Cinder Union", "no_rush": "Build a city", "classic": "Build towers"}[mode], "The outpost includes a base"]:
		if not hud.texts.any(func(item): return text in str(item[0])):
			left.append(text)
	var may := []
	if height < 900 and mode == "skirmish" or height < 800:
		may.append("The outpost includes a base")
	if height < 800 and mode == "skirmish":
		may.append("Cinder Union")
	_check(left.all(func(text): return text in may), "New Game with %s, %s at %d says nothing about: %s" % [map, mode, height, ", ".join(left)])


## Nothing in the column runs into anything else, leaves it, or is cut off, and
## whatever can be pressed is there at every height.
func _beside(what: String, mode: String, height: int) -> void:
	var left: float = hud.survey.camera.field_rect().end.x
	var column := Rect2(left + 15, 0, 287, height)
	var texts: Array = hud.texts.filter(func(item): return item[1].get_center().x > left)
	var faults := hud.clipped.duplicate()
	for i in texts.size():
		if not column.encloses(texts[i][1].grow_individual(-1, 0, -1, 0)):
			faults.append("'%s' leaves the column" % texts[i][0])
		for j in range(i + 1, texts.size()):
			var shared: Rect2 = texts[i][1].grow(1).intersection(texts[j][1].grow(1))
			if shared.size.x > 0.5 and shared.size.y > 0.5:
				faults.append("'%s' runs into '%s'" % [texts[i][0], texts[j][0]])
		for region in hud.regions:
			var r: Rect2 = region[0]
			if r.position.x > left and r.intersects(texts[i][1]) and not r.grow(1).encloses(texts[i][1]):
				faults.append("'%s' runs into %s" % [texts[i][0], region[1]])
	_check(faults.is_empty(), "%s: %s" % [what, "; ".join(faults.slice(0, 4))])
	for key in ["outpost", "back", "map_import", "map_next"] + (["rival_size/small", "rival_size/large"] if mode == "skirmish" else []):
		_check(hud.regions.any(func(region): return region[1] in [key, "block"]) and (key in _keys() or key == "map_next"), "%s lacks %s" % [what, key])


## Everything new explains itself, in the sidebar and on the field.
func _hints() -> void:
	for pair in [["bureau", ["op/", "hacker/", "recruit/", "unhack/", "dismiss/", "train/operator", "incoming", "shut/", "defend"]], ["lab", ["research/", "project/", "abandon"]], ["freight", ["trade/"]], ["operator", ["op/"]]]:
		for height in [720, 900, 1200]:
			var g := StandIn.new("signals")
			var c := _open(g, height)
			c.look()
			if pair[0] == "operator":
				hud.view.army = [g.of("operator").id]
			else:
				hud.view.sites = [g.of(pair[0]).id]
				g.player.hackers[2].merge({"state": "idle", "rest": 0}, true)
			c.alerts.advance(1.0)
			await _drawn()
			var places: Array = hud.regions.filter(func(region): return pair[1].any(func(key): return region[1].begins_with(key)))
			for part in c.stack._parts:
				places.append_array(part.hints.filter(func(hint): return hint[1].begins_with("project/")))
			for place in places:
				hud.pointer = place[0].get_center()
				await _drawn()
				_check(not c.stack.get_node("hint").drawn == 0 and hud.texts.size() > 0, "Nothing explains " + place[1])
				var said: int = hud.texts.size()
				# The hint lies over the rest, so only look at its own words.
				hud.texts = hud.texts.slice(maxi(0, said - 12))
				_check(hud.clipped.is_empty(), "The hint of %s at %d cuts off %s" % [place[1], height, hud.clipped])
				_check(hud.texts.all(func(item): return item[1].end.y < height and item[1].position.x > 0), "The hint of %s leaves a %d pixel window" % [place[1], height])
			hud.pointer = Vector2(-1, -1)


func _hackers() -> void:
	var g := StandIn.new("signals")
	var c := _open(g)
	var bureau := g.of("bureau")
	var team: Array = g.player.hackers
	hud.view.sites = [bureau.id]
	await _drawn()
	_check(c.desk() == "hack" and _says("SIGNALS BUREAU") and _says("HIRE A HACKER"), "A Bureau should show its desks")
	_check(range(7).all(func(i): return c.card(i) == "op/" + Rulebook.Operations.ids()[i]), "Number keys should choose operations")
	_check(c.card(7) == "unhack/%d" % team[0].id and c.card(8) == "train/operator", "Eight leaves and nine trains")
	_check(c.hacker().id == team[0].id and c.refusal("siphon") == "Leave the current operation first", "Without a free hacker the first one is in hand")
	# The next free hacker takes over until somebody is picked.
	g.player.recruit(bureau.id)
	c.look()
	var fresh: int = g.player.hackers.back().id
	_check(c.hacker().id == fresh and c.refusal("siphon") == "" and c.card(7) == "", "A free hacker should be next")
	_check(c.act("hacker/%d" % team[1].id) and c.hacker().id == team[1].id, "A picked hacker should stay in hand")
	g.player.unhack(team[1].id)
	c.look()
	_check(c.hacker().id == team[1].id or c.hacker().op == "", "Whoever is in hand can work")
	c.act("hacker/%d" % fresh)
	_check(g.player.hack(fresh, "takeover", g.of("cannon", "rival").id) == "", "Take a gun")
	c.look()
	_check(c.hacker().id == team[1].id, "With something to do, the next free hacker comes in hand")
	await _drawn()
	_check(_says("TAKE OVER") and _says("Cannon") and _says("15 s"), "A row should say what, where and how long")
	_check(c.refusal("blackout") == "" and c.refusal("open") == "Scout a Gate first", "Name what has to be scouted: " + c.refusal("open"))
	g.reachable = false
	c.look()
	_check(c.refusal("lock") == "Out of reach", "Say what is too far away")
	g.phase = "prep"
	c.look()
	_check(c.refusal("lock") == "Only after war is declared" and c.refusal("investigate") == "Out of reach" and c.refusal("defend") == "", "A ceasefire limits hackers")
	await _drawn()
	_check(_says("WAR ONLY") and _says("TOO FAR"), "A dark button should say why")
	# Sending somebody away takes two presses in a row.
	g.phase = "combat"
	var gone: int = team[1].id
	_check(c.act("dismiss/%d" % gone) and c.parting() == gone, "The first press should only ask")
	await _drawn()
	_check(_says("NO REFUND. SURE?"), "The button should ask")
	c.act("city")
	_check(c.act("dismiss/%d" % gone) and not c.act("dismiss/%d" % gone), "Another key in between forgets the question")
	var desk := _region("hacker/%d" % gone)
	hud.view.sites = [bureau.id]
	c.act("hacker/%d" % gone)
	await _drawn()
	desk = _region("hacker/%d" % gone)
	g.player.dismiss(gone)
	_check(hud.hit(desk.get_center()) == "block", "A hacker who is gone can still be clicked")
	# Browsing puts the desks away, and asking for a hacker brings them back.
	c.open("city")
	_check(c.desk() == "" and c.card(0) == "build/power", "Cards should push the desks aside")
	_check(c.act("hacker/%d" % fresh) and c.desk() == "hack", "A hacker should bring the desks back")
	hud.view.sites = []
	c.look()
	_check(not c.act("hacker/%d" % fresh) and c.desk() == "", "Without its Bureau in hand, somebody has to select it")
	# An operator has the same controls.
	var squad := g.of("operator")
	hud.view.army = [squad.id]
	c.look()
	_check(c.desk() == "hack" and c.card(1) == "op/siphon" and c.card(8) == "" and c.hacker().unit == squad.id, "An operator should hack like a desk")
	squad.moving = true
	c.look()
	_check(c.refusal("investigate") == "Stand still to connect", "An operator has to stand still")
	await _drawn()
	_check(_says("HAS TO STAND STILL"), "The panel should say so")
	hud.view.army = [squad.id, g.of("tank").id]
	c.look()
	_check(c.desk() == "" and c.card(0).begins_with("build/"), "A mixed group keeps the build cards")
	# The same hacker has the same name everywhere, and nobody shares it.
	var names := {}
	for i in 60:
		names[Console.Hacks.callsign(c, g.hacker(g.player, bureau.id).id)] = true
	_check(names.size() == 60, "Two hackers answer to one name")


func _workplaces() -> void:
	var g := StandIn.new("signals")
	var c := _open(g)
	var lab := g.of("lab")
	hud.view.sites = [lab.id]
	await _drawn()
	_check(c.card(0) == "research/mining" and c.card(5) == "research/barrels" and c.card(6) == "", "Number keys should choose projects")
	_check("abandon" in _keys() and "research/loaders" not in _keys(), "A running project can only be stopped")
	_check("research/ghost" in _keys() and _says("ONE AT A TIME") and _says("LEVEL 3") and _says("NEEDS A SECOND LAB"), "The others should say what they wait for")
	_check(_says("1,500") == false and _says("19 s left"), "A busy Lab should count down")
	g.player.abandon(lab.id)
	await _drawn()
	_check(_says("1,500") and _says("50 s") and _says("OR"), "A free Lab should offer a choice with price and time")
	g.player.credits = 200
	_check(c.card(3) == "research/ghost", "A project keeps its key without the money")
	var yard := g.of("freight")
	hud.view.sites = [yard.id]
	await _drawn()
	_check(c.card(0) == "trade/hold" and c.card(3) == "trade/auto" and _says("SELLING") and _says("OUTBOUND"), "A Terminal should show its trade and its trucks")
	_check(_says("+120") and _says("−160") and _says("Buy < 40") and _says("Sell > 200"), "A Terminal should show its prices and limits")
	c.hear([{"type": "trade", "side": "player", "id": yard.id, "way": "sell", "amount": 140, "alloy": 10, "pos": yard.pos}])
	await _drawn()
	_check(_says("SOLD") and _says("+140") and _says("Just now"), "A Terminal should show what a trip brought")
	# The ledger tells what hackers and freight moved.
	hud.view.sites = []
	hud.menu = "economy"
	await _drawn()
	for text in ["SIPHONED", "+1,260", "STOLEN", "−420", "ALLOY SOLD", "ALLOY BOUGHT", "HACKERS", "Somebody is inside your Power Plant"]:
		_check(_says(text), "The ledger leaves out " + text)
	hud.menu = ""


func _break_ins() -> void:
	var g := StandIn.new("signals")
	# A loaded game brings no events, and the intruders are in there all the same.
	g.events.clear()
	var c := _open(g)
	c.look()
	await _drawn()
	var plant := g.of("power")
	var coil := g.of("tesla")
	_check(c.alerts.notes.size() == 2 and _says("Break-in at Power Plant") and _says("The plant gives no power.") and _says("Found in 11 s"), "A break-in should say where, what and how long")
	_check(_says("Break-in at Tesla Coil") and _says("Inside in 9 s"), "So should one that is still going on")
	for key in ["shut/%d" % plant.id, "shut/%d" % coil.id, "defend"]:
		_check(hud.hit(_region(key).get_center()) == key, "No button for " + key)
	c.alerts.advance(60)
	for i in 9:
		g.alert("ready", {"id": 5000 + i, "pos": Vector2(i, i)})
	c.hear(g.events)
	_check(c.alerts.notes.size() == c.alerts.MOST + 2 and c.alerts.notes[0].kind == "breach" and c.alerts.notes[1].kind == "breach", "A break-in should stay on top until it is over")
	coil.breaches.clear()
	await _frames(8)
	_check(c.alerts.notes.filter(func(note): return note.kind == "breach").size() == 1, "When they leave, the alert should go")
	# Pulling the plug throws them out. Don't forget to put it back.
	plant.merge({"on": false, "breaches": [], "spell": {}}, true)
	await _frames(8)
	c.alerts.advance(1.0)
	await _drawn()
	_check(_says("Power Plant is off") and _says("SWITCH ON") and "wake/%d" % plant.id in _keys(), "What was switched off should be offered back")
	# The headquarters can't be switched off, and Defend knows who is free.
	g.breach(g.of("hq"), "investigate", 0.5)
	c.hear([{"type": "alert", "side": "player", "kind": "breach", "id": g.player.hq, "pos": Vector2.ZERO}])
	c.alerts.advance(1.0)
	await _drawn()
	_check("shut/%d" % g.player.hq not in _keys() and "defend" in _keys(), "The headquarters has no switch")
	_check(c.defenseless() == "" and c.spare().unit == g.of("operator").id, "The operator is free")
	g.of("operator").moving = true
	_check(c.spare().is_empty() and c.defenseless() == "Every hacker is busy. The Signals Bureau has a free seat", "Nobody is free: " + c.defenseless())
	g.player.hackers[0].merge({"op": "defend", "target": 0, "state": "connected"}, true)
	await _frames(8)
	await _drawn()
	_check(_says("DEFENDING") and "defend" not in _keys(), "One defender is enough")
	g.player.hackers.clear()
	_check(c.defenseless() == "Hire a hacker at the Signals Bureau", "Say where to get one")
	g.structures.erase(g.of("bureau"))
	c.look()
	_check(c.defenseless() == "Build a Signals Bureau and hire a hacker", "Say what to build")
	# Everybody at work has a line, whatever is selected.
	g = StandIn.new("signals")
	c = _open(g)
	hud.view.sites = [g.of("refinery").id]
	await _drawn()
	for each in g.player.hackers.slice(0, 2):
		_check(hud.hit(_region("unhack/%d" % each.id).get_center()) == "unhack/%d" % each.id, "No way out for a hacker at work")
	_check(_says("READING THE ENEMY") and _says("12 units to Radar Station") and _says("1:24") and _says("3,420"), "An investigator should say what it reads")
	_check(c.place_of("incoming") == g.of("radar").pos, "The attack should lead to its target")
	g.player.unhack(g.player.hackers[0].id)
	await _drawn()
	_check(not _says("READING THE ENEMY") and c.place_of("incoming") == Console.NOWHERE, "The reading should end with the connection")
	c.hear([{"type": "hack", "side": "player", "id": g.player.hackers[1].id, "op": "blackout", "target": 0, "pos": Vector2.ZERO, "state": "left", "why": "Nothing answers there"}])
	await _drawn()
	_check(_says("Nothing answers there"), "A connection that ends by itself should say why")


func _frames(count: int) -> void:
	for i in count:
		hud.queue_redraw()
		await process_frame


# --- Every card in two clicks ------------------------------------------------------

func _reach(height: int, complete: bool) -> void:
	var g := StandIn.new("base", complete)
	var c := _open(g, height)
	await _drawn()
	var found := {}
	for tab in Rulebook.TABS:
		c = _open(g, height)
		await _drawn()
		_check(_press(tab), "%s does not respond at %d" % [tab, height])
		await _drawn()
		_collect(found)
		for key in _keys().filter(func(each): return each.begins_with("group/") or each.begins_with("page/")):
			c.open(tab)
			await _drawn()
			_check(_press(key), "%s does not respond at %d" % [key, height])
			await _drawn()
			_collect(found)
	for kind in Rulebook.priced():
		_check(found.has(kind), "%s takes more than three clicks at %d" % [kind, height])
	_check(not found.has("hq"), "The headquarters is for sale")
	_check(found.size() == (33 if complete else 30), "%d cards at %d" % [found.size(), height])
	# With Shift and a number, and then a number, every card is two keys away.
	if height >= 800:
		var keyed := {}
		for slot in 9:
			if c.group_key(slot) != "":
				_check(c.act(c.group_key(slot)), c.group_key(slot) + " should open its group")
				_check(c.pages(c.group()) == 1, "%s takes more than one page at %d" % [c.group(), height])
				for i in 9:
					keyed[c.card(i).trim_prefix("build/")] = true
		keyed.erase("")
		_check(keyed.keys().all(func(kind): return found.has(kind)) and keyed.size() == found.size(), "%d of %d cards are two keys away at %d" % [keyed.size(), found.size(), height])
	# Brackets walk through every page of every group and come back.
	c.open("city")
	var seen := {}
	var steps := 0
	while steps < 30:
		c.turn(1)
		steps += 1
		seen[c.group()] = true
		if c.tab == "city" and c.leaf.city == 0:
			break
	_check(steps == _groups().reduce(func(sum, group): return sum + c.pages(group), 0) and seen.size() == _groups().size(), "Turning pages skips one at %d" % height)
	c.turn(-1)
	_check(c.group() == "protect" and c.leaf.protect == c.pages("protect") - 1, "The other way around begins at the end at %d" % height)


func _collect(found: Dictionary) -> void:
	for card in _keys().filter(func(each): return each.begins_with("build/")):
		if hud.hit(_region(card).get_center()) == card:
			found[card.trim_prefix("build/")] = true


## Every group of this map, in the order of the buttons.
func _groups() -> Array:
	return Rulebook.TABS.reduce(func(list, tab): return list + Rulebook.groups(tab), [])


## Every card on the page has its number, and every gun the signs of what it can hit.
func _marked(c, what: String) -> void:
	var shown: Array = c.cards()
	_check(shown.size() <= 9, "%s has %d cards" % [what, shown.size()])
	for i in shown.size():
		var r := _region("build/" + shown[i])
		var caps: Array = hud.texts.filter(func(item): return item[0] == str(i + 1) and item[2] in ["cards", "clocks"] and r.has_point(item[1].get_center()) and item[1].end.x < r.position.x + 22)
		_check(not caps.is_empty() and c.card(i) == "build/" + shown[i], "%s: %s has no key" % [what, shown[i]])
		_check(_signs(r) == Rulebook.strikes(shown[i]), "%s: the signs of %s are %s" % [what, shown[i], _signs(r)])


# --- Groups and signs --------------------------------------------------------------

## Who stands where, and that the rules decide it: also for guns nobody has heard of.
func _sorting() -> void:
	var g := StandIn.new("sea")
	var c := _open(g)
	c.look()
	_check(Rulebook.cards("train") == ["barracks", "factory", "airfield", "shipyard"] and Rulebook.cards("support") == ["radar", "bureau", "lab", "satellite", "silo"], "Military: %s, %s" % [Rulebook.cards("train"), Rulebook.cards("support")])
	_check(Rulebook.cards("ground") == ["cannon", "gatling", "missile", "tesla", "barrage", "mortar"], "Against the ground: %s" % [Rulebook.cards("ground")])
	_check(Rulebook.cards("air") == ["flak", "skyguard", "gatling"], "Against aircraft: %s" % [Rulebook.cards("air")])
	_check(Rulebook.cards("sea") == ["coastal", "cannon", "gatling", "missile", "tesla", "barrage", "mortar"], "Against ships: %s" % [Rulebook.cards("sea")])
	_check(Rulebook.cards("protect") == ["shield", "bunker", "wall", "gate", "veil", "interceptor", "bastion"], "To protect: %s" % [Rulebook.cards("protect")])
	_check(Rulebook.priced().size() == 33 and Rulebook.priced().all(func(kind): return Rulebook.priced().count(kind) == 1), "Every building is for sale once")
	for kind in Rulebook.cards("defense"):
		for pair in [["ground", "tank"], ["air", "plane"], ["sea", "ship"]]:
			_check((kind in Rulebook.cards(pair[0])) == ([pair[1], true] in Rulebook.strikes(kind)), "%s is in the wrong group" % kind)
	# The sign on the card is the one that stands in front of the gun.
	for pair in [["missile", "tank"], ["flak", "plane"], ["skyguard", "plane"], ["coastal", "ship"]]:
		_check([pair[1], true] in Rulebook.strikes(pair[0]), "%s carries the sign of a %s in the field" % pair)
	# What was never heard of sorts itself by what it does, whatever its tab.
	var book := Roster.structures()
	for row in [["lance", "defense", {"weapon": book.specs.skyguard.jobs.weapon}], ["storm", "military", {"weapon": book.specs.gatling.jobs.weapon}], ["ward", "military", {"shield": book.specs.shield.jobs.shield}],
			["keep", "defense", {"weapon": book.specs.cannon.jobs.weapon, "shield": book.specs.shield.jobs.shield}], ["camp", "military", {"produce": {"units": ["rifle"], "lines": 1}, "garrison": {"slots": 2}}], ["mill", "city", {"shield": book.specs.shield.jobs.shield}],
			["dud", "defense", {"weapon": book.specs.cannon.jobs.weapon.merged({"aims": ["air", "ground"]}, true)}]]:
		book.specs[row[0]] = book.specs.depot.duplicate(true)
		book.specs[row[0]].merge({"name": row[0].capitalize(), "tab": row[1], "order": 200, "facts": [], "jobs": row[2]}, true)
	g.book = book
	c = _open(g)
	c.look()
	for row in [["lance", ["air"]], ["storm", ["ground", "air", "sea"]], ["ward", ["protect"]], ["keep", ["ground", "sea", "protect"]], ["camp", ["train"]], ["mill", ["city"]], ["dud", ["ground", "sea"]]]:
		var found := _groups().filter(func(group): return row[0] in Rulebook.cards(group))
		_check(found == row[1], "%s should stand in %s, not in %s" % [row[0], row[1], found])
		c.show_card(row[0])
		_check(row[0] in c.cards() and c.group() in row[1], "The card of %s can't be opened" % row[0])
	# Ten of a kind take a second page, with a button of its own on the group.
	for i in 5:
		book.specs["extra%d" % i] = book.specs.lance.duplicate(true)
		book.specs["extra%d" % i].name = "Extra %d" % i
	for i in 3:
		book.specs["more%d" % i] = book.specs.storm.duplicate(true)
		book.specs["more%d" % i].name = "More %d" % i
	for height in HEIGHTS:
		c = _open(g, height)
		c.open("air")
		await _drawn()
		_clean("Two pages of guns at %d" % height)
		_check(c.pages("air") >= 2 and "page/air/2" in _keys() and "group/air" in _keys(), "A second page has no button at %d" % height)
		_check(_press("page/air/2"), "The button turns the page")
		await _drawn()
		_clean("The second page of guns at %d" % height)
		_marked(c, "The second page of guns at %d" % height)
	# Each tab opens the group it had last, and a gun in two groups stays where one is.
	g = StandIn.new("sea")
	c = _open(g)
	c.act("group/air")
	c.act("group/support")
	_check(c.tab == "military" and c.group() == "support", "A group opens its tab")
	c.act("defense")
	_check(c.group() == "air", "A tab should remember its group")
	c.show_card("gatling")
	_check(c.group() == "air", "The Rotary Gun is on the page that is open")
	c.show_card("cannon")
	_check(c.group() == "ground", "The Cannon is not")
	_check(c.act("group/nonsense") == false and c.act("page/nonsense/2") == false and c.group() == "ground", "Other words open nothing")
	_check(range(9).map(func(slot): return c.group_key(slot)) == ["group/city", "group/train", "group/support", "group/ground", "group/air", "group/sea", "group/protect", "", ""], "Shift and a number opens a group")
	# Without a sea the numbers stay, and the group is gone, also if it was open.
	c.open("sea")
	g = StandIn.new("base")
	_check(c.group() == "ground" and c.group_key(5) == "" and c.group_key(6) == "group/protect" and "sea" not in Rulebook.groups("defense"), "Without a sea there is no group for it")
	c = _open(g)
	c.open("ground")
	await _drawn()
	hud.pointer = _region("group/air").get_center()
	await _drawn()
	_check(_says("Guns that hit aircraft") and _says("Shift 5"), "A group says what it is and which key opens it")
	hud.pointer = Vector2(-1, -1)


## Shapes come before colors: in gray the three signs still differ, and lit from dark.
func _shapes() -> void:
	var names := ["tank", "plane", "ship"]
	var outlines := names.map(func(name): return Signs.picture(name).get_image())
	for i in 3:
		outlines[i].resize(16, 16)
		for j in i:
			var apart := 0
			for at in 256:
				apart += int(absf(outlines[i].get_pixel(at % 16, at / 16).a - outlines[j].get_pixel(at % 16, at / 16).a) > 0.5)
			_check(apart > 40, "%s and %s look alike" % [names[i], names[j]])
		var tint: Color = Signs.TINTS[names[i]]
		var light := [tint.darkened(0.22), Signs.DARK].map(func(color): return color.srgb_to_linear().get_luminance() + 0.05)
		_check(light[0] > light[1] * 3, "A dark %s looks like a lit one" % names[i])
	_check(names.all(func(name): return Signs.picture(name).atlas == Signs.picture("shield").atlas), "All signs should share one texture, or each is a call of its own")


## What a gun is best against comes from the damage table, and its hint says it in words.
func _best() -> void:
	var g := StandIn.new("base")
	var c := _open(g)
	for pair in [["gatling", "soldiers"], ["cannon", "vehicles"], ["missile", "heavy vehicles"], ["mortar", "buildings"], ["jet", "vehicles and buildings"], ["flak", ""], ["rocket", "heavy vehicles"], ["depot", ""], ["engineer", ""]]:
		_check(Rulebook.best(pair[0]) == pair[1], "%s is best against %s, not %s" % [pair[0], pair[1], Rulebook.best(pair[0])])
	c.open("defense")
	await _drawn()
	hud.pointer = _region("build/gatling").get_center()
	await _drawn()
	_check(_says("HITS") and _says("GROUND + AIR") and _says("BEST AGAINST") and _says("SOLDIERS") and hud.signs.filter(func(item): return item[3] == "hint" and item[2]).size() == 2, "The hint of a gun says the same in words")
	hud.pointer = Vector2(-1, -1)


## Every unit of a full factory on the same cards, one for each number key.
func _nine() -> void:
	for count in [1, 3, 4, 7, 9]:
		for height in HEIGHTS:
			var g := StandIn.new("base")
			var roster := Roster.units()
			var names := range(count).map(func(i): return "unit%d" % i)
			for i in count:
				roster.specs[names[i]] = roster.specs[["tank", "siege", "flaktrack"][i % 3]].duplicate(true)
				roster.specs[names[i]].merge({"name": ["Heavy Tank", "Shield Bearer", "Minelayer"][i % 3], "price": [450, 1250, 2400][i % 3], "alloy": [6, 12, 24][i % 3], "order": i, "level": 1 + i % 3}, true)
			g.book.specs.factory.jobs.produce.units = names
			g.roster = roster
			var works: Dictionary = g.of("factory")
			works.merge({"queue": [names[0], names[0], names[-1]], "progress": [0.35]}, true)
			var c := _open(g, height)
			hud.view.sites = [works.id]
			c.look()
			await _drawn()
			var what := "%d units at %d" % [count, height]
			_clean(what)
			_whole(what)
			for i in count:
				var r := _region("train/" + names[i])
				_check(c.card(i) == "train/" + names[i] and r.size.x == Layout.CELL.x, "%s: number %d has no card" % [what, i + 1])
				_check(c.places().deck.encloses(r), "%s: number %d leaves the deck" % [what, i + 1])
				if r.size.y >= Lines.FLAT:
					_check(_signs(r) == Rulebook.strikes(names[i]), "%s: the signs of number %d are %s" % [what, i + 1, _signs(r)])
			_check(c.card(count) == "" and _says("35%") and _says("×2" if count > 1 else "×3"), "%s: the line should run on its card" % what)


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


## From none to more than there is room for, each truck beside the tabs leads to its home.
func _fleet_of_trucks() -> void:
	for count in [0, 1, 2, 3, 6, 9, 14]:
		var g := StandIn.new("base")
		var home: int = g.of("refinery").id
		var one: Dictionary = g.trucks[0]
		g.trucks.clear()
		for i in count:
			g.trucks.append(one.merged({"id": 90000 + i, "owner": "player", "home": home, "state": ["unloading", "returning", "blocked"][i % 3], "cargo": 0.5}, true))
		_open(g)
		await _drawn()
		_clean("%d trucks" % count)
		_whole("%d trucks" % count)
		var places: Rect2 = hud.console.places().groups
		var ways: Array = hud.regions.filter(func(region): return region[1] == "site/%d" % home and places.encloses(region[0]))
		_check(ways.size() == (count if count < 6 else ways.size()) and _says("NO TRUCKS" if count == 0 else ("%d AT WORK" % count if count < 3 else "%d WAITING" % (count / 3))), "%d trucks: %d of them lead home" % [count, ways.size()])
		_check(count < 9 or _says("+%d" % (count - ways.size())), "%d trucks: the rest is not counted" % count)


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


## The hint of every building names its power in the same place, also of those that
## need none, whether they are the game's own or come with a pack.
func _appetites() -> void:
	for height in [720, 1440]:
		var g := StandIn.new("base", true)
		var hut: Dictionary = g.book.specs.depot.duplicate(true)
		hut.merge({"name": "Night Watch", "short": "Watch", "pack": "Northern Works", "power": 0, "order": hut.order + 1}, true)
		g.book.specs["hut"] = hut
		var c := _open(g, height)
		var none := []
		for kind in Rulebook.priced():
			c.show_card(kind)
			hud.pointer = Vector2(-1, -1)
			await _drawn()
			hud.pointer = _region("build/" + kind).get_center()
			await _drawn()
			var said: Array = hud.texts.filter(func(item): return item[2] == "hint")
			var words: Array = said.map(func(item): return item[0])
			var at := words.find("POWER")
			var power: int = Rulebook.spec(kind).power
			_check(at > 0 and words.slice(0, at).has("COST") and words.slice(0, at).has("BUILDS IN"), "The hint of %s at %d says nothing about power" % [kind, height])
			if at < 0:
				continue
			_check(words[at + 1] == ("NONE" if power == 0 else Rulebook.reading("power", power)), "The hint of %s at %d gives its power as %s" % [kind, height, words[at + 1]])
			_check(absf(said[words.find("COST")][1].get_center().y - said[at + 1][1].get_center().y) < 2, "The power of %s stands on a line of its own at %d" % [kind, height])
			_check((said[at + 1][3] == hud.GREEN) == (power <= 0), "The power of %s has the wrong color at %d" % [kind, height])
			if power == 0:
				none.append(kind)
		none.sort()
		_check(none == ["bunker", "gate", "hut", "wall"], "These need no power: %s" % [none])
	hud.pointer = Vector2(-1, -1)


## Each line says something of its own, whoever is missing.
func _crew_lines() -> void:
	for total in [1, 2, 3]:
		var g := StandIn.new("opening")
		g.player.builders_total = total
		g.player.builders_used = 0
		_open(g)
		await _drawn()
		var lines: Array = hud.texts.map(func(item): return str(item[0])).filter(func(text): return "crew needs" in text)
		_check(lines == [["Another crew needs an Engineering Yard", "A third crew needs two Yards"], ["A third crew needs a second Yard"], []][total - 1], "With %d crews the panel says %s" % [total, lines])


## After the last shot nobody quotes the health from before it.
func _endings() -> void:
	for phase in ["won", "lost"]:
		for height in [720, 900]:
			var g := StandIn.new("base")
			var c := _open(g, height)
			var fallen: Dictionary = g.of("hq", "rival" if phase == "won" else "player")
			g.scouted[g.rival.hq] = g.of("hq", "rival").merged({"hp": 9900}, true)
			g.structures.erase(fallen)
			g.phase = phase
			await _drawn()
			if phase == "won":
				_check(_says("VICTORY") and _says("RIVAL HQ FALLEN") and not hud.texts.any(func(item): return "RIVAL HQ" in str(item[0]) and "%" in str(item[0])), "A victory at %d still quotes their headquarters" % height)
				_check("rival" not in _keys(), "There is no place left to go to")
			else:
				_check(_says("DEFEAT") and _says("FALLEN") and not _says("100%"), "A defeat at %d still quotes our headquarters" % height)
			_clean("The end at %d: %s" % [height, phase])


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
	c.open("protect")
	_check(c.card(2) == "build/wall" and c.card(3) == "build/gate", "Walls and gates each have a key of their own")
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
func _table(least := 90) -> void:
	var source := FileAccess.get_file_as_string("res://client/skirmish/console/console.gd")
	var listed := {}
	for line in source.split("\n"):
		if line.begins_with("## ") and line.length() > 4 and line[3] != " ":
			for word in line.substr(3, 29).split("  ")[0].split(","):
				listed[word.strip_edges().get_slice("/", 0)] = true
	for key in _seen:
		_check(listed.has(key.get_slice("/", 0)), "%s is missing from the key table" % key)
	_check(_seen.size() > least, "Only %d keys were drawn" % _seen.size())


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
	_check("refit" not in _keys() and g.player.refit_cost(squad.id).is_empty(), "The rules have no refit for a squad, so there is no button")
	var hull: Dictionary = g.spawn(g.player, "tank", squad.pos + Vector2(160, 0))
	hud.view.army = [hull.id]
	await _drawn()
	_check(_says(str(g.player.refit_cost(hull.id).credits)) and _says("REFIT TO MK 2") and "refit" in _keys(), "A refit should show its price")
	g.remove(hull)
	hud.view.army = [squad.id]
	await _drawn()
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
	for key in ["id", "name", "hq", "credits", "alloy", "supply", "demand", "dark", "crew_used", "crew_total", "builders_used", "builders_total", "earned", "per_minute", "size", "orders"]:
		_check(key in g.player and key in twin.player, "Both sides of the stand-in need " + key)


## Hackers on both sides under the rules the game ships with.
func _real_signals() -> void:
	var home := Terrain.START[0]
	var g := Skirmish.new({"commander": false, "seed": 5}, home)
	var side := g.player
	var c := _open(g)
	side.credits = 60000
	g.rival.credits = 60000
	var put := func(owner, kind: String) -> Dictionary:
		for i in 400:
			var at: Vector2 = home + Vector2.from_angle(i * 2.4) * (240 + i * 4)
			if side.problem(kind, at) in ["", "Requires Radar Station", "Requires Vehicle Works"]:
				return g.structure(owner, kind, at)
		return {}
	for kind in ["power", "power", "power", "power", "district", "factory", "radar", "bureau", "lab", "freight"]:
		put.call(side, kind)
		g.refresh(side, true)
	var bureau: Dictionary = side.buildings.filter(func(b): return b.kind == "bureau")[0]
	# The Union gets its own Bureau and a plant within reach.
	for kind in ["power", "power", "bureau"]:
		put.call(g.rival, kind)
		g.refresh(g.rival, true)
	g.update(1.0)
	_check(side.declare_war() == "", "No war")
	var plant: Dictionary = g.rival.buildings.filter(func(b): return b.kind == "power").back()
	var theirs: Dictionary = g.rival.buildings.filter(func(b): return b.kind == "bureau")[0]
	hud.view.sites = [bureau.id]
	hud.view.selected = hud.view.sites
	await _drawn()
	_check("recruit/%d" % bureau.id in _keys(), "An empty seat should be for hire")
	hud.orders.action("recruit/%d" % bureau.id, c)
	await _drawn()
	var me: int = c.hacker().get("id", 0)
	_check(me > 0 and c.refusal("blackout") == "" and c.refusal("open") == "Scout a Gate first", "The real rules should answer the same questions: %s, %s" % [c.refusal("blackout"), c.refusal("open")])
	# Aim on the wrong thing, then on the right one, through the player's own clicks.
	hud.orders.action("op/blackout", c)
	hud.orders.track(theirs.pos)
	await _drawn()
	_check(_says("Click a Power Plant") and _says("12 s to break in") == false and hud.view.site_issue != "", "The panel should say what is wrong with a target")
	hud.orders.track(plant.pos)
	await _drawn()
	_check(_says("Cut a plant’s power. At least 12 s to break in, then up to 20 s inside.") and hud.view.site_issue == "", "The panel should say what a click will do")
	_clean("A real target")
	hud.orders.click(plant.pos, false)
	_check(side.hackers[0].state == "breaking" and side.hackers[0].target == plant.id, "A click should break in")
	for step in 4:
		g.update(4.0)
		c.hear(g.events)
		g.events.clear()
		await _drawn()
		_clean("Seconds %d of a real break-in" % (step * 4 + 4))
		_whole("Seconds %d of a real break-in" % (step * 4 + 4))
	_check(_says("BLACKOUT") and "unhack/%d" % me in _keys(), "A connection should be on the screen")
	# A second one reads what the rules tell about the same building.
	hud.orders.action("recruit/%d" % bureau.id, c)
	var spy: int = side.hackers.back().id
	_check(c.hacker().id == spy and side.hack(spy, "investigate", theirs.id) == "", "The new one should be in hand")
	g.update(9.0)
	await _drawn()
	var told: Dictionary = side.reading(spy)
	_check(not told.is_empty() and _says("READING THE ENEMY") and _says(Rulebook.Sidebar.grouped(told.credits)) and _says("%d/%d" % [told.demand, told.supply]), "The card should show what the rules tell")
	_check(_says("NO ATTACK PLANNED") == told.attack.is_empty(), "Without a plan there is no attack to show")
	_clean("A real reading")
	hud.orders.action("unhack/%d" % spy, c)
	# Now they do the same.
	var mine: Dictionary = side.buildings.filter(func(b): return b.kind == "power").back()
	g.rival.scouted[mine.id] = mine.duplicate(true)
	_check(g.rival.recruit(theirs.id) == "" and g.rival.hack(g.rival.hackers[0].id, "blackout", mine.id) == "", "The Union breaks in")
	c.hear(g.events)
	g.events.clear()
	c.alerts.advance(1.0)
	await _drawn()
	_check(_says("Break-in at Power Plant") and _says("Inside in"), "A real break-in should raise the alarm")
	g.update(13.0)
	c.hear(g.events)
	g.events.clear()
	# The alert looks at its intruder every fourth frame.
	await _frames(4)
	await _drawn()
	_check(_says("The plant gives no power.") and _says("Found in") and mine.why == "Blacked out by hackers", "The alarm should say what it does")
	_clean("A real blackout")
	_check(side.switch(mine.id) == "", "Pull the plug")
	g.update(0.1)
	c.hear(g.events)
	g.events.clear()
	await _frames(8)
	c.alerts.advance(1.0)
	await _drawn()
	_check(mine.breaches.is_empty() and _says("Power Plant is off"), "Switching it off should throw them out")
	hud.orders.action("shut/%d" % mine.id, c)
	_check(not mine.on, "A second press on a button that is gone must not switch it on")
	hud.orders.action("wake/%d" % mine.id, c)
	await _drawn()
	_check(mine.on and not _says("Power Plant is off"), "The alert should switch it back on")
	# A Lab and a Terminal.
	var lab: Dictionary = side.buildings.filter(func(b): return b.kind == "lab")[0]
	hud.view.sites = [lab.id]
	await _drawn()
	_check("research/armor" in _keys() and side.research(lab.id, "armor") == "", "Start a project")
	g.update(3.0)
	await _drawn()
	_check(_says("COMPOSITE ARMOR") and "abandon" in _keys(), "A project should be on the screen")
	_clean("A real project")
	var yard: Dictionary = side.buildings.filter(func(b): return b.kind == "freight")[0]
	hud.view.sites = [yard.id]
	hud.orders.action("trade/sell", c)
	side.alloy = 0
	g.update(1.0)
	await _drawn()
	_check(_says("SELLING") and "trade/hold" in _keys(), "A Terminal should be on the screen")
	_check(yard.wait != "" and _says(yard.wait), "A truck should say what it waits for: " + yard.wait)
	_clean("A real Terminal")
	hud.menu = "economy"
	await _drawn()
	_clean("A real ledger with hackers")
	hud.menu = ""
	# What the stand-in makes up has to exist.
	var twin := StandIn.new("signals")
	_check(side.hackers[0].keys() == twin.player.hackers[0].keys(), "Hackers look different: %s" % [side.hackers[0].keys()])
	g.rival.hack(g.rival.hackers[0].id, "investigate", mine.id)
	g.update(0.1)
	var real: Array = mine.breaches[0].keys() if not mine.breaches.is_empty() else []
	var made: Array = twin.of("power").breaches[0].keys()
	real.sort()
	made.sort()
	_check(real == made, "Break-ins look different: %s" % [real])
	for key in ["hackers", "researched", "flows"]:
		_check(key in side and key in twin.player, "Both sides of the stand-in need " + key)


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


func _empty_berth() -> void:
	var g := StandIn.new("sea")
	_open(g, 720)
	var yard: Dictionary = g.of("shipyard")
	hud.view.sites = [yard.id]
	await _drawn()
	var berth := _region("site/%d" % yard.dock[0]).get_center()
	var ship: int = yard.dock[0]
	_check(hud.hit(berth) == "site/%d" % ship, "A ship can be picked at the quay")
	yard.dock.erase(ship)
	_check(hud.hit(berth) == "block", "An empty berth must stop taking clicks before the next drawing")


func _coastal_orders() -> void:
	var g := StandIn.new("sea")
	_open(g, 720)
	var yard: Dictionary = g.of("shipyard")
	hud.view.sites = [yard.id]
	hud.view.rallying = true
	await _drawn()
	_check(_says("open water") and not _says("explored ground"), "A Shipyard rally point belongs in open water")
	hud.view.rallying = false
	hud.view.sites = []
	hud.view.army = [g.spawn(g.player, "tank", Terrain.START[0]).id]
	hud.view.aim = "enter"
	await _drawn()
	_check(_says("Landing Craft") and not _says("Click a Bunker"), "A tank can board a craft but cannot enter a Bunker")
	hud.menu = "help"
	hud.console.act("manual/4")
	await _drawn()
	_check(_says("sonar") and _says("select the craft"), "The manual explains detection and who must be selected to unload")
	_clean("Coastal manual")
