extends RefCounted
## The command console of a Skirmish. hud.gd creates one when `game.mode` is
## "skirmish" and hands it every draw. It reads the game, never changes it, and
## turns clicks into the keys below. Whoever owns input carries them out.
##
## For input:
##   hud.hit(point)           the key under the pointer, "" over the battlefield
##   console.act(key)         carries out the keys marked * and returns true
##   console.hear(events)     once a frame, with the events of that frame
##   console.refresh()        draws everything in the next frame, whether it changed or not
##   console.card(slot)       key for a number key, slot 0 to 8
##   console.producer(kind)   id of the next producer to select, 0 if there is none
##   console.place_of(key)    where an alert, a site or the rival HQ lies, or (-1, -1)
##
## What the console reads from `orders.view`:
##   sites      ids of selected structures, of either side
##   army       ids of selected units, Vanguard included
##   placing    the kind being placed, or ""
##   targeting, planning, rallying    as in the wave modes
##   aim        "" or the special order waiting for a click: guard, enter, mend, capture
##   site_issue why the site under the pointer is refused, or ""
##
## Region key          Letter     What it should do
## ------------------  ---------  ----------------------------------------------------
## city                           * Open the City tab
## military                       * Open the Military tab
## defense                        * Open the Defense tab
## page/<tab>/<n>                 * Open page n of a tab, counted from 1
## prev, next          [ ]        * Previous or next page, then on to the next tab
## build/<kind>        1 to 9     Arm the card for placing. Pressing it again disarms it.
##                                Locked cards keep this key, so say what is missing.
##                                `wall` is placed by dragging.
## train/<unit>        1 to 9     player.train(selected producer, unit)
## cancel_job                     player.untrain(selected producer)
## works               B          Select console.producer() and move the camera there
## producer/<kind>                The same with console.producer(kind). When that
##                                is 0, console.show_card(kind) opens its card instead
## tank                T          Select Vanguard and move the camera there
## army                G          Select every unit of the player
## upgrade             U          player.upgrade for each selected building
## refit               U          player.refit(selected unit)
## sell                           player.sell(selected building)
## switch                         player.switch for each selected building
## repair                         player.repair for each selected building
## halt                           player.cancel(selected site or upgrade)
## rally                          Ask for a point, then player.rally(producer, point)
## leave                          player.leave(selected Bunker)
## hold                X          player.hold(selected units)
## guard               V          Set view.aim, then player.guard(units, clicked point)
## enter               J          Set view.aim, then player.enter(squads, clicked Bunker)
## mend                K          Set view.aim, then player.mend(engineers, clicked target)
## capture             Y          Set view.aim, then player.capture(engineers, clicked target)
## site/<id>                      Select that site and move the camera there
## alert/<n>                      Move the camera to hud.marker_positions[key]
## alert               Backspace  The same for the newest alert. No region carries this key
## rebuild/<ruin>                 player.rebuild(ruin)
## cancel              Esc        Clear the selection or the armed card
## inspect             I          Zoom in on the selection and back out
## minimap                        Left: move the camera. Right: order the selected units
## in, out, home       + - Home   Zoom, or center on the HQ
## rival                          Move the camera to console.place_of("rival")
## primary             Space      Declare war, arm the airstrike, or disarm it
## speed               F          Next game speed
## economy             C          Open or close the ledger
## directives          O          Open or close standing orders
## auto/...                       player.orders.change(key)
## auto/plan           L          Close the page and mark sites on the map, as today
## auto/rally                     Close the page and ask for the army's rally point
## rival_size/<size>              New Game: hud.survey.change_size(size). The new game
##                                takes hud.survey.rival_size
## survey, help, pause            As in the wave modes, and so are the keys of the
## extensions, mute, back         pages they open
## save, load, restart
## title, quit, new, leave_ok
const Sidebar = preload("res://client/ui/sidebar.gd")
const Layout = preload("res://client/skirmish/console/layout.gd")
const Rulebook = preload("res://client/skirmish/console/rulebook.gd")
const Scope = preload("res://client/skirmish/console/scope.gd")
const Stock = preload("res://client/skirmish/console/stock.gd")
const Cards = preload("res://client/skirmish/console/cards.gd")
const Stack = preload("res://client/skirmish/console/stack.gd")
const Board = preload("res://client/skirmish/console/board.gd")
const Lines = preload("res://client/skirmish/console/lines.gd")
const Alerts = preload("res://client/skirmish/console/alerts.gd")
const Tips = preload("res://client/skirmish/console/tips.gd")
const Pages = preload("res://client/skirmish/console/pages.gd")
const NOWHERE := Vector2(-1, -1)
const KEYS := 9
## Events that change what the base is, rather than how it is doing.
const TURNS := ["build", "built", "upgrade", "sell", "collapse", "taken", "power", "war", "victory", "defeat"]
## A report may leave out what hasn't been set. Nothing is then off or empty.
const QUIET := {
	"enabled": false, "reserve": 0, "alloy": 0, "priority": "city", "reason": "", "last": "", "plans": 0, "rally": NOWHERE,
	"targets": {}, "active": {}, "queued": {}, "levels": {}, "rebuild": false, "repair": false, "replace": false,
	"fill": false, "retreat": 0, "cuts": [],
}

var h
var game:
	get: return h.game
var side:
	get: return h.game.player
var tab := "city"
var leaf := {"city": 0, "military": 0, "defense": 0}
var alerts := Alerts.new()

## The canvases, and when each of them is drawn.
var stack: Stack

# One look at the base, taken by the stack. Every module draws from the same copy.
var mine := []
var army := []
var owned := {}
var sites := {}
var raising := []
var picked := []
var chosen := {}
var vanguard := {}
## Enemy units by id: true in sight, false for an echo on the radar.
var sighted := {}
var hostiles := []
## The few of them with an arrow at the edge of the field.
var outlying := []
var _missing := {}
var _brief := {}
# The producer whose units were put away to browse the build cards.
var _aside := 0
# Counted from events until the simulation keeps its own tally.
var _tolls := {}


func _init(hud) -> void:
	Rulebook.reset()
	h = hud
	stack = Stack.new(self, hud, hud.canvas)
	hud.add_child(stack)


## Take the canvases off the screen for good, or until the next draw.
func close() -> void:
	stack.free()


func hide() -> void:
	stack.visible = false


func look() -> void:
	var us: String = side.id
	mine = []
	army = []
	owned = {}
	sites = {}
	raising = []
	vanguard = {}
	# Large armies make a search through the selection expensive, so index it.
	chosen = {}
	for id in h.view.army:
		chosen[id] = true
	for u: Dictionary in game.units:
		if u.owner == us:
			army.append(u)
			if u.kind == "vanguard":
				vanguard = u
	for b: Dictionary in game.structures:
		if b.owner != us:
			continue
		mine.append(b)
		if not owned.has(b.kind):
			owned[b.kind] = []
		owned[b.kind].append(b)
		if b.raising == 1:
			if not sites.has(b.kind):
				sites[b.kind] = []
			sites[b.kind].append(b)
		if b.raising > 0:
			raising.append(b)
	# The next one to finish comes first, and sites still waiting for a crew last.
	raising.sort_custom(func(a, b): return a.work > b.work if a.work != b.work else a.id < b.id)
	picked = []
	for id in h.view.sites:
		var b: Dictionary = game.find(id)
		if b.is_empty():
			b = game.scouted.get(id, {})
		if not b.is_empty():
			picked.append(b)
	if building().get("id", 0) != _aside:
		_aside = 0
	_missing.clear()


## Which of the enemy's units can be made out, and which are only an echo.
func scan() -> void:
	var us: String = side.id
	var intel = game.intel
	sighted = {}
	hostiles = []
	for u: Dictionary in game.units:
		if u.owner == us or u.inside:
			continue
		if intel.visible(u.pos):
			sighted[u.id] = true
			hostiles.append(u)
		elif game.detected(u.pos):
			sighted[u.id] = false


# --- Selection -------------------------------------------------------------------

func aside() -> int:
	return _aside


## The one building in hand, or {}.
func building() -> Dictionary:
	return picked[0] if picked.size() == 1 else {}


func squad() -> Array:
	return army.filter(func(u: Dictionary) -> bool: return chosen.has(u.id)) if not chosen.is_empty() else []


## The producer whose units fill the deck, or {} while the cards are on show.
func line() -> Dictionary:
	var b := building()
	if b.is_empty() or b.owner != side.id or not b.ready or b.id == _aside or h.view.placing != "":
		return {}
	return b if not Rulebook.trained(b.kind).is_empty() else {}


func truck(refinery: int) -> Dictionary:
	for t: Dictionary in game.trucks:
		if t.home == refinery:
			return t
	return {}


func truck_state(t: Dictionary) -> String:
	return t.state if game.find(t.home).get("working", false) else "paused"


func missing(kind: String) -> Array:
	if not _missing.has(kind):
		_missing[kind] = side.missing(kind)
	return _missing[kind]


## The next producer after the one in hand, in the order of the buttons. With a
## kind it stays among those. Any other word, such as the key "works", means all.
func producer(kind := "") -> int:
	look()
	return upcoming(kind)


## The same without a fresh look, for modules that draw.
func upcoming(kind := "") -> int:
	var list := []
	var kinds := Rulebook.producers()
	for each in kinds:
		if each == kind or kind not in kinds:
			list.append_array(owned.get(each, []).filter(func(b): return b.ready).map(func(b): return b.id))
	if list.is_empty():
		return 0
	return list[(list.find(building().get("id", 0)) + 1) % list.size()]


func place_of(key: String) -> Vector2:
	match key.get_slice("/", 0):
		"alert":
			for note in alerts.notes:
				if key == "alert" or note.key == key:
					return note.pos
		"site":
			return game.find(key.get_slice("/", 1).to_int()).get("pos", NOWHERE)
		"rival":
			return game.find(game.rival.hq).get("pos", NOWHERE)
	return NOWHERE


# --- Tabs and pages ----------------------------------------------------------------

func places() -> Dictionary:
	return Layout.solve(h.size, Rulebook.longest())


func per_page() -> int:
	return places().rows * Layout.COLUMNS


func pages(of: String) -> int:
	return maxi(1, ceili(float(Rulebook.cards(of).size()) / per_page()))


func cards() -> Array:
	leaf[tab] = mini(leaf[tab], pages(tab) - 1)
	var from: int = leaf[tab] * per_page()
	return Rulebook.cards(tab).slice(from, from + per_page())


## What a number key presses: a unit while a producer is open, else a card.
func card(slot: int) -> String:
	# Selection and a number key may arrive between two draws.
	look()
	var b := line()
	if not b.is_empty():
		var units := Rulebook.trained(b.kind)
		return "train/" + units[slot] if slot < units.size() else ""
	var shown := cards()
	if slot >= mini(KEYS, shown.size()):
		return ""
	# The second press on a shared card takes its other half.
	var at: int = shown[slot].find(h.view.placing)
	return "build/" + shown[slot][(at + 1) % shown[slot].size()]


func open(which: String, page := 0) -> void:
	tab = which
	leaf[tab] = clampi(page, 0, pages(tab) - 1)
	_aside = building().get("id", 0)


## Turn to the tab and page that hold a card. A word that is no building leads
## to the first one that trains units.
func show_card(kind: String) -> void:
	if Rulebook.spec(kind).is_empty() and not Rulebook.producers().is_empty():
		kind = Rulebook.producers()[0]
	for which in Rulebook.TABS:
		var list := Rulebook.cards(which)
		for i in list.size():
			if kind in list[i]:
				open(which, i / per_page())


func turn(step: int) -> void:
	var page: int = leaf[tab] + step
	if page >= 0 and page < pages(tab):
		open(tab, page)
		return
	var which: String = Rulebook.TABS[posmod(Rulebook.TABS.find(tab) + step, Rulebook.TABS.size())]
	open(which, 0 if step > 0 else pages(which) - 1)


## Keys that only change what the console shows. True when the key was one.
func act(key: String) -> bool:
	# Whatever the key does, the answer should be on the screen in the next frame.
	stack.answer()
	# Asking for a producer again brings its units back from behind the cards.
	if key.get_slice("/", 0) in ["works", "producer", "site"]:
		_aside = 0
	if key in Rulebook.TABS:
		open(key, leaf[key])
	elif key.begins_with("page/"):
		open(key.get_slice("/", 1), key.get_slice("/", 2).to_int() - 1)
	elif key in ["prev", "next"]:
		turn(1 if key == "next" else -1)
	else:
		return false
	return true


func hear(events: Array) -> void:
	if events.is_empty():
		return
	for event: Dictionary in events:
		if event.type in TURNS and event.get("side", side.id) == side.id:
			stack.stir()
		if event.type in ["destroy", "collapse", "truck_lost"] and event.has("side"):
			if not _tolls.has(event.side):
				_tolls[event.side] = {}
			var kind: String = event.get("kind", "truck")
			_tolls[event.side][kind] = _tolls[event.side].get(kind, 0) + 1
	alerts.hear(self, events)


## What a side has lost, by kind.
func tolls(whose: String) -> Dictionary:
	var kept: Variant = (side if whose == side.id else game.rival).get("lost")
	return kept if kept is Dictionary else _tolls.get(whose, {})


# --- Hints -------------------------------------------------------------------------

## A place that explains itself without being a button, or that explains more
## than its key could.
func zone(r: Rect2, key: String) -> void:
	h.hints.append([r, key])


func zone_at(at: Vector2) -> String:
	return stack.zone_at(at)


## The report rehearses every order, so the strip asks for a fresh one twice a
## second and everyone else reads that.
func brief(fresh := false) -> Dictionary:
	if _brief.is_empty() or fresh or h.menu == "directives":
		_brief = side.orders.report().merged(QUIET)
	return _brief


## The key under the pointer, unless what it belongs to is gone. The picture can
## be a few frames old. The answer to a click can't.
func still(key: String) -> String:
	var id := key.get_slice("/", 1).to_int()
	var there := true
	match key.get_slice("/", 0):
		"site": there = _ours(id)
		"rebuild": there = game.ruins.any(func(ruin): return ruin.id == id)
		"alert": there = alerts.notes.any(func(note): return note.key == key)
		"train", "cancel_job", "upgrade", "sell", "switch", "repair", "halt", "rally", "leave": there = h.view.sites.any(_ours)
		"refit", "hold", "guard", "enter", "mend", "capture": there = h.view.army.any(_ours)
	return key if there else "block"


func _ours(id: int) -> bool:
	return game.find(id).get("owner") == side.id


# --- Drawing -----------------------------------------------------------------------

## Once a frame, from the hud's own draw. The stack draws the parts that are due.
## Only a page is drawn on the hud itself, over all of them.
func draw() -> void:
	alerts.tick(self)
	stack.present()
	if h.menu != "":
		Pages.draw(self)


## Draw everything again in the next frame.
func refresh() -> void:
	stack.refresh()


## Whole rows without a card go to the tab's board, if it has one.
func _given(at: Dictionary) -> int:
	var used := maxi(1, ceili(cards().size() / float(Layout.COLUMNS)))
	var wanted := Board.wants(self, tab) if leaf[tab] == 0 else 0.0
	return mini(at.rows - used, ceili((wanted + Layout.GAP) / (at.cell.y + Layout.GAP))) if wanted > 0 else 0


func deck(at: Dictionary) -> void:
	if line().is_empty():
		Cards.draw(self, at.deck, at.cell, at.rows - _given(at))


func deck_face(at: Dictionary) -> Array:
	return [line().get("id", 0), _given(at), Cards.face(self)]


func clocks(at: Dictionary) -> void:
	if line().is_empty():
		Cards.clocks(self, at.deck, at.cell)


## The units of a producer in hand, or the tab at work below its cards.
func bench(at: Dictionary) -> void:
	var b := line()
	if not b.is_empty():
		Lines.draw(self, at.deck, b)
		return
	var given := _given(at)
	if given > 0:
		var height: float = given * (at.cell.y + Layout.GAP) - Layout.GAP
		Board.draw(self, Rect2(at.deck.position.x, at.deck.end.y - height, at.deck.size.x, height), tab)


func bench_face(at: Dictionary) -> Array:
	var b := line()
	if not b.is_empty():
		return [b.id, Lines.face(self, b)]
	return [_given(at), tab, Board.face(self, tab)]


func hint() -> void:
	if h.menu == "":
		Tips.draw(self)


## Everything that only changes with the window or a switch.
func chassis(at: Dictionary) -> void:
	_body(at)
	_masthead(at)
	Scope.controls(self, at.nav)


func _body(at: Dictionary) -> void:
	var x: float = h.size.x - h.WIDTH
	# The wave modes' frame, with its seams where this layout has them.
	Sidebar.frame(h, {"nav": Rect2(at.map.position, at.map.size + Vector2(0, 4)), "stock": at.stock, "tabs": at.tabs, "dock": at.dock})
	h.gradient(Rect2(x+8, at.jump.position.y-5, Sidebar.INSIDE+16, 1), Color(0,0,0,0.4), Color(0,0,0,0.4))


func _masthead(at: Dictionary) -> void:
	var x: float = at.stock.position.x
	h.emblem(Vector2(x+20, 24), 0.62)
	h.label("IRONVALE", x+45, 18, 24, h.WHITE, -1, Sidebar.LEFT, h.BRAND)
	h.label(h.map_title(104, 13), x+46, 36.5, 13, h.GOLD)
	var keys := ["extensions", "mute", "help", "pause"]
	if not h.sound_available:
		keys.erase("mute")
	for i in keys.size():
		var r := Rect2(x + Sidebar.INSIDE - (keys.size()-i)*33 + 3, 10, 30, 30)
		var c := r.get_center()
		h.button(keys[i], r, "?" if keys[i] == "help" else "", false, 20)
		match keys[i]:
			"extensions": Sidebar._crate(h, c, h.WHITE)
			"mute": Sidebar._speaker(h, c, h.muted)
			"pause":
				for dx in [-5.0, 2.0]:
					h.draw_rect(Rect2(c + Vector2(dx,-6), Vector2(3.4,12)), h.WHITE)


## Automation reports what it will do next, not just whether it is on.
func strip(r: Rect2) -> void:
	var d := brief()
	var on: bool = d.get("enabled", false)
	var hover: bool = r.has_point(h.pointer)
	var top := Color("2f4f43") if on else h.STEEL as Color
	var low := Color("1d302b") if on else h.STEEL_LOW as Color
	h.plate(r, top.lightened(0.1) if hover else top, low.lightened(0.07) if hover else low, Color("6fa581") if on else Color("0a0d0e"))
	var thin := r.size.y < 30
	var y := r.position.y + (r.size.y * 0.5 - 0.5 if thin else 10.0)
	var x := r.position.x
	Sidebar.lamp(h, Vector2(x+14, y+0.5), h.GREEN, on)
	h.label("STANDING ORDERS", x+27, y, 15, h.WHITE)
	h.keycap(Rect2(r.end.x-22, y-7, 15, 15), "O", on)
	h.label("ON" if on else "OFF", r.end.x-60, y, 15, h.GREEN if on else h.MUTED, 32, Sidebar.RIGHT)
	var plans: int = d.get("plans", 0)
	if plans > 0:
		h.label("%d PLANNED" % plans, r.end.x-136, y, 13, h.CYAN, 70, Sidebar.RIGHT)
	if not thin:
		var note := "Automate building, training and repairs"
		if on:
			note = str(d.get("reason", "")) if str(d.get("reason", "")) != "" else "Watching your targets"
		Sidebar.sentence(h, note, x+27, r.position.y+24, r.size.x-34, Color("d5ded8") if on else h.MUTED)
	h.area(r, "directives")
