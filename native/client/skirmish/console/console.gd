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
##   console.group_key(slot)  the same with Shift, which opens a group of cards
##   console.producer(kind)   id of the next producer to select, 0 if there is none
##   console.place_of(key)    where an alert, a site or the rival HQ lies, or (-1, -1)
##   console.shelter(missile) the Projector that can still hold it off, or 0
##   console.hacker()         the hacker that gets the next operation, or {}. Once it has
##                            one, this is the next free one in the same Bureau
##   console.spare()          the next hacker with nothing to do, or {}
##   console.refusal(op)      why an operation can't start now, or ""
##
## What the console reads from `orders.view`:
##   sites      ids of selected structures, of either side
##   army       ids of selected units, Vanguard included
##   placing    the kind being placed, or ""
##   targeting, planning, rallying    as in the wave modes
##   aim        "" or the order waiting for a click: guard, enter, mend, capture, hack,
##              patrol, mark, scan, fire_silo, protect
##   hack       {"hacker", "op"} while aim is hack
##   patrol     the first point while aim is patrol, or (-1, -1) before it is clicked
##   zero       where the missile would hit while aim is fire_silo, or (-1, -1)
##   site_issue why the site or the target under the pointer is refused, or ""
##
## Region key          Letter     What it should do
## ------------------  ---------  ----------------------------------------------------
## city                           * Open the City tab
## military                       * Open the Military tab
## defense                        * Open the Defense tab
## group/<group>       Shift 1-7  * Open a group of cards: city, train, support, ground,
##                                air, sea or protect. A tab opens the one it had last
## page/<group>/<n>               * Open page n of a group, counted from 1
## prev, next          [ ]        * Previous or next page, then on to the next group and
##                                the next tab. Whatever is in hand may take these two
##                                first. Only act() turns them into turn()
## build/<kind>        1 to 9     Arm the card for placing. Pressing it again disarms it.
##                                Locked cards keep this key, so say what is missing.
##                                `wall` is placed by dragging.
## train/<unit>        1 to 9     player.train(selected producer, unit). In a Bureau
##                                only 9, because the operations have the others
## pad/<aircraft>      to 9       Select the aircraft that has this pad and move the
##                                camera to it, on the pad or away. A free pad has no key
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
## scan                Enter      Set view.aim, then player.scan(selected station, point)
## fire_silo           Enter      Set view.aim. The first click pins view.zero, and after
##                                that the same place, key or button fires the missile:
##                                player.fire_silo(selected Silo, view.zero)
## protect             Enter      With a Projector selected set view.aim, then
##                                player.protect(projector, point). With units selected
##                                protect them at once: player.protect(a ready
##                                Projector, their middle, their ids)
## ration                         player.ration(selected battery, not its ration)
## hold                X          player.hold(selected units)
## guard               V          Set view.aim, then player.guard(units, clicked point)
## enter               J          Set view.aim, then player.enter(squads, clicked Bunker), or
##                                player.load(clicked Landing Craft, ground units)
## unload              J          player.unload(craft, where it is) for each selected
##                                Landing Craft. In a mixed selection J boards, and only
##                                the button unloads
## mend                K          Set view.aim, then player.mend(engineers, clicked target)
## capture             Y          Set view.aim, then player.capture(engineers, clicked target)
## patrol              Z          Set view.aim, then player.patrol(aircraft or ships, first
##                                point, second point). view.patrol keeps the first one
## land                ,          player.home(selected aircraft)
## mark                .          Set view.aim, then player.mark or unmark(clicked enemy
##                                building). With Shift it stays armed
## recruit/<bureau>               player.recruit(bureau)
## hacker/<id>                    * Take this hacker in hand. act() returns false if its
##                                Bureau or operator isn't selected. Then select that,
##                                without moving the camera
## op/<operation>      1 to 7     Arm the operation for console.hacker(): view.aim is
##                                "hack" and view.hack says who and what. Pressing it
##                                again disarms it. defend needs no target and starts at
##                                once. Dark ones keep this key, and refusal(op) is why
## unhack/<hacker>     8          player.unhack(hacker)
## dismiss/<hacker>               * The first press only asks, and act() returns true.
##                                On the second it returns false: player.dismiss(hacker)
## research/<project>  1 to 6     player.research(selected Lab, project)
## abandon                        player.abandon(selected Lab)
## trade/<mode>        1 to 4     player.trade(selected Terminal, mode)
## shut/<building>                player.switch(building) from an alert, only to turn it off
## wake/<building>                The same to turn it back on once the intruders are out
## defend                         player.hack(console.spare().id, "defend", 0). Without one
##                                say why, as console.defenseless() has it
## silo/<id>                      Move the camera to console.place_of(key), a Silo whose
##                                place is known, from its clock
## missile/<id>                   The same for where a missile in the air will land
## shelter/<id>                   player.protect(console.shelter(id), console.place_of(
##                                "missile/<id>")), unless shelter() is 0. Whatever is
##                                in hand stays there: selection, card and aim
## incoming                       Move the camera to console.place_of("incoming"), where
##                                the announced attack is going
## site/<id>                      Select that site, or a ship at the quay, and move the
##                                camera there. In a Shipyard also the keys after its units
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
## auto/watch_at                  Close the page and ask for a place, then
##                                player.watch_over(point)
## auto/scan/<off|hq|attack>      When the Satellite Station scans by itself
## auto/dome/<off|hq|army|both>   When the Bastion Projector protects by itself
## orders/<n>                     * Open page n of standing orders, 1 or 2
## manual/<n>                     * Open chapter n of the field manual, 1 to 7
## rival_size/<size>              New Game: hud.survey.change_size(size). The new game
##                                takes hud.survey.rival_size
## survey, help, pause            As in the wave modes, and so are the keys of the
## extensions, mute, audio,       pages they open
## back
## save, load, restart
## frame_rate                     Toggle Cool (60 fps) or Smooth (display rate)
## camera_shake                   Toggle camera shake from missile and reactor blasts
## title, quit, new, leave_ok
const Terrain = preload("res://game/terrain.gd")
const Sidebar = preload("res://client/ui/sidebar.gd")
const Layout = preload("res://client/skirmish/console/layout.gd")
const Rulebook = preload("res://client/skirmish/console/rulebook.gd")
const Scope = preload("res://client/skirmish/console/scope.gd")
const Stock = preload("res://client/skirmish/console/stock.gd")
const Cards = preload("res://client/skirmish/console/cards.gd")
const Stack = preload("res://client/skirmish/console/stack.gd")
const Doom = preload("res://client/skirmish/console/doom.gd")
const Board = preload("res://client/skirmish/console/board.gd")
const Lines = preload("res://client/skirmish/console/lines.gd")
const Alerts = preload("res://client/skirmish/console/alerts.gd")
const Hacks = preload("res://client/skirmish/console/hacks.gd")
const Lab = preload("res://client/skirmish/console/lab.gd")
const Freight = preload("res://client/skirmish/console/freight.gd")
const Wing = preload("res://client/skirmish/console/wing.gd")
const Fleet = preload("res://client/skirmish/console/fleet.gd")
const Arsenal = preload("res://client/skirmish/console/arsenal.gd")
const Tray = preload("res://client/skirmish/console/tray.gd")
const Tips = preload("res://client/skirmish/console/tips.gd")
const Pages = preload("res://client/skirmish/console/pages.gd")
const Manual = preload("res://client/skirmish/console/manual.gd")
const NOWHERE := Vector2(-1, -1)
const KEYS := 9
## Events that change what the base is, rather than how it is doing.
const TURNS := ["build", "built", "upgrade", "sell", "collapse", "taken", "power", "war", "victory", "defeat"]
## A report may leave out what hasn't been set. Nothing is then off or empty.
const QUIET := {
	"enabled": false, "reserve": 0, "alloy": 0, "priority": "city", "reason": "", "last": "", "plans": 0, "rally": NOWHERE,
	"targets": {}, "active": {}, "queued": {}, "levels": {}, "rebuild": false, "repair": false, "replace": false,
	"fill": false, "retreat": 0, "cuts": [], "notes": {}, "hackers": 0, "watch": false, "guard": false, "strike": false, "siphon": 0, "stock": [0, 0], "projects": [],
	"watch_at": NOWHERE, "marks": [], "cover": 0, "rigs": 0, "scan": "off", "dome": "off",
}

var h
var game:
	get: return h.game
var side:
	get: return h.game.player
var tab := "city"
## The group that each tab had open last, and the page of each group, counted from 0.
var pane := {}
var leaf := {}
## The page of standing orders that was open last, counted from 0.
var policy := 0
## The chapter of the manual that is open, counted from 0.
var chapter := 0
## Input asks for the drone's place the same way as for a rally point. This says which.
var watching := false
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
# Contacts that can disappear even in clear water, including radar echoes.
var divers := []
## The few of them with an arrow at the edge of the field.
var outlying := []
var _missing := {}
var _brief := {}
# What had its own controls put away to browse the build cards.
var _aside := 0
# The hacker in hand, with what it was doing when it was picked.
var _picked := []
# The hacker whose dismissal waits for a second press.
var _parting := 0
## The last trips of each Terminal, and lines about connections that just ended.
var trips := {}
var farewells := []
# How far sites and projects were in this round, by id.
var _progress := {}
var _refusals := {}
var _nearest := []
var _reports := {}
# Only witnessed enemy losses belong in the ledger while the match is live.
var _tolls := {}


func _init(hud) -> void:
	Rulebook.reset()
	for each in Rulebook.GROUPS:
		pane[each] = Rulebook.GROUPS[each][0]
		for which in Rulebook.GROUPS[each]:
			leaf[which] = 0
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
	if _in_hand() != _aside:
		_aside = 0
	_missing.clear()
	_refusals.clear()
	_nearest.clear()


## Whether a crew is at work there. `why` is written for the player and says nothing
## to a program.
func crewed(b: Dictionary) -> bool:
	return side.active.any(func(site): return site.id == b.id)


## How far a site or a project is. The number stands still until the next round of
## drawing, so that a card, a panel and a row never say different things.
func now(b: Dictionary, what := "work") -> float:
	var key := [b.id, what]
	if not _progress.has(key):
		_progress[key] = b[what]
	return _progress[key]


func next_round() -> void:
	_progress.clear()


## Which of the enemy's units can be made out, and which are only an echo.
func scan() -> void:
	var us: String = side.id
	var traced: Variant = side.get("traced")
	sighted = {}
	hostiles = []
	divers = []
	for u: Dictionary in game.units:
		if u.owner == us or u.inside:
			continue
		# A traced operator may be known without being in sight, and stays an echo.
		if game.sees(u.pos) and shows(u):
			sighted[u.id] = true
			hostiles.append(u)
		elif not u.get("hidden", false) and (game.detected(u.pos) or traced and traced.has(u.id)):
			sighted[u.id] = false
		if u.has("hidden") and sighted.has(u.id):
			divers.append(u)


# --- Selection -------------------------------------------------------------------

func aside() -> int:
	return _aside


## The hacker whose dismissal has been asked for once.
func parting() -> int:
	return _parting


## The one building in hand, or {}.
func building() -> Dictionary:
	return picked[0] if picked.size() == 1 else {}


func squad() -> Array:
	return army.filter(func(u: Dictionary) -> bool: return chosen.has(u.id)) if not chosen.is_empty() else []


## The building whose own controls fill the deck, or {} while the cards are on show.
func line() -> Dictionary:
	var b := building()
	if b.is_empty() or b.owner != side.id or not b.ready or b.id == _aside or h.view.placing != "":
		return {}
	return b if Rulebook.desk(b.kind) != "" else {}


## Whether the player may know of a record as it is now: their own, or in sight and
## not a submarine that nobody has found. Nothing else on the screen asks about a
## place instead.
func shows(record: Dictionary) -> bool:
	return game.shows(record)


## What fills the deck: "hack", "research", "trade", "pads", "harbor", "produce",
## or "" for the cards.
## Field Operators have the same controls as a Bureau.
func desk() -> String:
	var b := line()
	if not b.is_empty():
		return Rulebook.desk(b.kind)
	if h.view.placing != "" or _aside != 0:
		return ""
	return "hack" if not operators().is_empty() else ""


func _in_hand() -> int:
	var b := building()
	if not b.is_empty():
		return b.id
	return operators().front().id if not operators().is_empty() else 0


# --- Hackers ---------------------------------------------------------------------

func hackers() -> Array:
	var list: Variant = side.get("hackers")
	return list if list else []


## The selected units, if every one of them can hack.
func operators() -> Array:
	if h.view.army.is_empty() or h.view.army.size() > Hacks.MOST:
		return []
	var units := squad()
	return units if units.all(func(u): return "hack" in Rulebook.units.spec(u.kind).get("can", [])) else []


## The hackers of whatever is in hand.
func seated() -> Array:
	var b := building()
	if not b.is_empty():
		return hackers().filter(func(each): return each.seat == b.id)
	var ids := operators().map(func(u): return u.id)
	return hackers().filter(func(each): return each.unit in ids) if not ids.is_empty() else []


## Whoever gets the next operation. The one that was picked stays in hand until it
## has something new to do. After that, and before, it is the first free one.
func hacker() -> Dictionary:
	var here := seated()
	for each: Dictionary in here:
		if _picked == [each.id, each.op, each.target]:
			return each
	for each: Dictionary in here:
		if each.op == "" and each.state == "idle":
			return each
	return here.front() if not here.is_empty() else {}


func spare() -> Dictionary:
	for each: Dictionary in hackers():
		if each.op == "" and each.state == "idle" and manned(each):
			return each
	return {}


## Whether a hacker has power at its desk, or stands still on the field.
func manned(each: Dictionary) -> bool:
	var place: Dictionary = game.find(each.seat if each.seat else each.unit)
	return place.get("working", false) if each.seat else not place.is_empty() and not place.moving and not place.inside


## Why nobody can be put on defense, or "".
func defenseless() -> String:
	if not spare().is_empty():
		return ""
	var bureaus := mine.filter(func(b): return b.ready and b.jobs.has("hack"))
	if hackers().is_empty():
		return "Build a Signals Bureau and hire a hacker" if bureaus.is_empty() else "Hire a hacker at the Signals Bureau"
	if not bureaus.is_empty() and bureaus.all(func(b): return not b.working):
		return "The Signals Bureau has no power"
	if bureaus.any(func(b): return b.working and hackers().filter(func(each): return each.seat == b.id).size() < b.stats.seats):
		return "Every hacker is busy. The Signals Bureau has a free seat"
	return "Every hacker is busy"


## Why the hacker in hand can't start an operation, or "". Without a target the
## question is whether any building it knows would do.
func refusal(op: String) -> String:
	if not _refusals.has(op):
		_refusals[op] = Hacks.refusal(self, hacker(), op)
	return _refusals[op]


## The enemy buildings the player knows, from the hacker in hand outwards, as
## distance, id and kind.
func nearest() -> Array:
	if _nearest.is_empty():
		var each := hacker()
		var from: Vector2 = game.find(each.seat if each.seat else each.unit).pos
		for b: Dictionary in game.scouted.values():
			_nearest.append([Terrain.distance(from, b.pos), b.id, b.kind])
		_nearest.sort()
	return _nearest


## What investigators are reading, by hacker.
func readings() -> Dictionary:
	return _reports


## Ask the investigators again.
func read() -> void:
	_reports = {}
	for each: Dictionary in hackers():
		if each.op == "investigate" and each.state == "connected":
			var found: Dictionary = side.reading(each.id)
			if not found.is_empty():
				_reports[each.id] = found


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
			# The newest one that has a place. Nobody is told where a hidden Silo is.
			for note in alerts.notes:
				if key == "alert" and note.pos != NOWHERE or note.key == key:
					return note.pos
		"silo":
			for row: Dictionary in side.countdowns():
				if row.id == key.get_slice("/", 1).to_int():
					return row.get("pos", NOWHERE)
		"missile":
			for row: Dictionary in side.missiles():
				if row.id == key.get_slice("/", 1).to_int():
					return row.to
		"site":
			return game.find(key.get_slice("/", 1).to_int()).get("pos", NOWHERE)
		"rival":
			return game.find(game.rival.hq).get("pos", NOWHERE)
		"incoming":
			for found: Dictionary in _reports.values():
				if not found.attack.is_empty():
					return found.attack.pos
	return NOWHERE


## The Projector that can cover the place where this missile will land, or 0: none is
## ready, or something holds it already. Asked at the click, so that a second click
## doesn't spend a second one.
func shelter(missile: int) -> int:
	for row: Dictionary in side.missiles():
		if row.id == missile and row.side != side.id:
			return Doom.answer(self, row).projector
	return 0


# --- Tabs and pages ----------------------------------------------------------------

func places() -> Dictionary:
	return Layout.solve(h.size)


func per_page() -> int:
	return places().rows * Layout.COLUMNS


## The open group of a tab.
func group(of := tab) -> String:
	var all := Rulebook.groups(of)
	return pane[of] if pane[of] in all else all[0]


## The pages of a group, or of the open group of a tab.
func pages(of: String) -> int:
	return maxi(1, ceili(float(Rulebook.cards(group(of) if of in Rulebook.TABS else of).size()) / per_page()))


## The kinds on the page that is open.
func cards() -> Array:
	var which := group()
	leaf[which] = mini(leaf[which], pages(which) - 1)
	return Rulebook.cards(which).slice(leaf[which] * per_page(), (leaf[which] + 1) * per_page())


## What a number key presses: a control of whatever is in hand, else a card.
func card(slot: int) -> String:
	# Selection and a number key may arrive between two draws.
	look()
	var keys := []
	match desk():
		"hack": keys = Hacks.keys(self)
		"research": keys = Lab.keys(line())
		"trade": keys = Freight.keys()
		"pads": keys = Wing.keys(line())
		"harbor": keys = Fleet.keys(line())
		"produce": keys = Rulebook.trained(line().kind).map(func(unit): return "train/" + unit)
	if desk() != "":
		return keys[slot] if slot < keys.size() else ""
	return "build/" + cards()[slot] if slot < mini(KEYS, cards().size()) else ""


## The group that a number key opens with Shift. The numbers stay the same on a map
## without a sea, so that nobody has to learn them twice.
func group_key(slot: int) -> String:
	var all: Array = Rulebook.TABS.reduce(func(list, each): return list + Rulebook.GROUPS[each], [])
	return "group/" + all[slot] if slot < all.size() and all[slot] in Rulebook.groups(Rulebook.home(all[slot])) else ""


## Open a tab at the group it had last, or a group.
func open(which: String, page := 0) -> void:
	tab = Rulebook.home(which) if which not in Rulebook.TABS else which
	if which not in Rulebook.TABS:
		pane[tab] = which
	leaf[group()] = clampi(page, 0, pages(tab) - 1)
	_aside = _in_hand()


## Turn to the group and page that hold a card. The open group comes first, because a
## gun may be in two. A word that is no building leads to the first one that trains units.
func show_card(kind: String) -> void:
	if Rulebook.spec(kind).is_empty() and not Rulebook.producers().is_empty():
		kind = Rulebook.producers()[0]
	var of := Rulebook.tab_of(kind)
	if of == "":
		return
	for which in [group(of)] + Rulebook.groups(of):
		var at := Rulebook.cards(which).find(kind)
		if at >= 0:
			open(which, at / per_page())
			return


## One page on or back, through every group of every tab and around.
func turn(step: int) -> void:
	var page: int = leaf[group()] + step
	if page >= 0 and page < pages(tab):
		open(group(), page)
		return
	var all: Array = Rulebook.TABS.reduce(func(list, each): return list + Rulebook.groups(each), [])
	var which: String = all[posmod(all.find(group()) + step, all.size())]
	open(which, 0 if step > 0 else pages(which) - 1)


## Keys that only change what the console shows. True when the key was one.
func act(key: String) -> bool:
	# Whatever the key does, the answer should be on the screen in the next frame.
	stack.answer()
	var what := key.get_slice("/", 0)
	var id := key.get_slice("/", 1).to_int()
	var parting := _parting
	_parting = 0
	if key in ["rally", "auto/rally", "auto/watch_at"]:
		watching = key == "auto/watch_at"
	# Asking for a producer again brings its units back from behind the cards.
	if what in ["works", "producer", "site", "hacker"]:
		_aside = 0
	if what == "hacker":
		_refusals.clear()
		_nearest.clear()
		for each: Dictionary in hackers():
			if each.id == id:
				_picked = [id, each.op, each.target]
		return seated().any(func(each): return each.id == id)
	if what == "dismiss":
		_parting = id if parting != id else 0
		return parting != id
	if key in Rulebook.TABS:
		open(key, leaf[group(key)])
	elif what == "group" and Rulebook.home(key.get_slice("/", 1)) != "":
		open(key.get_slice("/", 1), leaf[key.get_slice("/", 1)])
	elif what == "page" and Rulebook.home(key.get_slice("/", 1)) != "":
		open(key.get_slice("/", 1), key.get_slice("/", 2).to_int() - 1)
	elif what == "orders":
		policy = clampi(id - 1, 0, 1)
	elif what == "manual":
		chapter = clampi(id - 1, 0, Manual.CHAPTERS.size() - 1)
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
		if event.type == "hack" and event.get("side", side.id) == side.id:
			Tray.hear(self, event)
			# A connection can end between turns of the tray and the reading.
			stack.answer()
		elif event.type == "trade" and event.get("side", side.id) == side.id:
			Freight.hear(self, event)
		elif event.type in ["sell", "collapse", "taken"]:
			trips.erase(event.get("id", 0))
		if event.type in ["destroy", "sunk", "collapse", "truck_lost"] and event.has("side"):
			if event.side != side.id and (not event.has("pos") or not game.sees(event.pos)):
				continue
			if not _tolls.has(event.side):
				_tolls[event.side] = {}
			var kind: String = event.get("kind", "truck")
			_tolls[event.side][kind] = _tolls[event.side].get(kind, 0) + 1
	alerts.hear(self, events)


## What a side has lost, by kind.
func tolls(whose: String) -> Dictionary:
	if whose != side.id and game.phase not in ["won", "lost"]:
		return _tolls.get(whose, {})
	var kept: Variant = (side if whose == side.id else game.rival).get("lost")
	return kept if kept is Dictionary else _tolls.get(whose, {})


## A save from before 0.14 can't say which losses the player saw. Its ledger has shown
## all of them, so it still does.
func restore_tolls(panel: Dictionary) -> void:
	if not panel.has("witnessed"):
		_tolls[game.rival.id] = game.rival.lost.duplicate()
	elif panel.witnessed is Dictionary:
		var known := {}
		for kind in panel.witnessed:
			var count: Variant = panel.witnessed[kind]
			if kind is String and count is int and count > 0 and count <= game.rival.lost.get(kind, 0):
				known[kind] = count
		_tolls[game.rival.id] = known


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
		"site":
			there = _ours(id)
			if there and Fleet.sails(game.find(id)):
				there = h.view.sites.any(func(site): return _ours(site) and id in game.find(site).get("dock", []))
		"rebuild": there = game.ruins.any(func(ruin): return ruin.id == id)
		"alert": there = alerts.notes.any(func(note): return note.key == key)
		"train", "cancel_job", "upgrade", "sell", "switch", "repair", "halt", "rally", "leave", "research", "abandon", "trade": there = h.view.sites.any(_ours)
		"op": there = not seated().is_empty()
		"hacker", "dismiss": there = hackers().any(func(each): return each.id == id)
		"unhack": there = hackers().any(func(each): return each.id == id and each.op != "")
		"recruit": there = _ours(id)
		"wake": there = _ours(id) and not game.find(id).on
		"shut": there = _ours(id) and not game.find(id).breaches.is_empty()
		"defend": there = alerts.notes.any(func(note):
			return note.kind == "breach" and _ours(note.id) and not game.find(note.id).breaches.is_empty())
		"incoming": there = hackers().any(func(each):
			return _reports.has(each.id) and each.op == "investigate" and each.state == "connected")
		"refit", "hold", "guard", "enter", "mend", "capture": there = h.view.army.any(_ours)
		"scan", "fire_silo", "ration": there = h.view.sites.any(_ours)
		"protect": there = h.view.sites.any(_ours) or h.view.army.any(_ours)
		"silo", "missile": there = place_of(key) != NOWHERE
		"shelter": there = shelter(id) != 0
		"land": there = h.view.army.any(func(unit): return _ours(unit) and Wing.flies(game.find(unit)))
		"patrol": there = h.view.army.any(func(unit): return _ours(unit) and game.find(unit).layer != "ground")
		"unload": there = h.view.army.any(func(unit): return _ours(unit) and game.find(unit).get("aboard"))
		"pad": there = _ours(id) and game.find(id).home in h.view.sites
		"mark":
			there = h.view.sites.any(func(site): return _ours(site) and game.find(site).get("jobs", {}).has("pads")) \
				or h.view.army.any(func(unit): return _ours(unit) and game.find(unit).kind == "jet")
	return key if there else "block"


## An order can outlive sight of its target. Keep only what the player knows.
func target(id: int) -> Dictionary:
	var record: Dictionary = game.find(id)
	if record and (record.owner == side.id or not record.get("inside", 0) and shows(record)):
		return record
	return game.scouted.get(id, {})


func _ours(id: int) -> bool:
	return game.find(id).get("owner") == side.id


# --- Drawing -----------------------------------------------------------------------

## Once a frame, from the hud's own draw. The stack draws the parts that are due.
## Only a page is drawn on the hud itself, over all of them.
func draw() -> void:
	Tray.tick(self)
	alerts.tick(self)
	stack.present()
	if h.menu != "":
		Pages.draw(self)
		Doom.paused(self)


## Draw everything again in the next frame.
func refresh() -> void:
	stack.refresh()


## How the open page fills the deck. What its cards don't need goes to the board.
func deal(at: Dictionary) -> Dictionary:
	return Layout.deal(at.deck, cards().size(), Board.wants(self))


func deck(at: Dictionary) -> void:
	if desk() == "":
		Cards.draw(self, at.deck, deal(at))


func deck_face(at: Dictionary) -> Array:
	return [desk(), deal(at), Cards.face(self)]


func clocks(at: Dictionary) -> void:
	if desk() == "":
		Cards.clocks(self, at.deck, deal(at))


## The controls of what is in hand, or the production lines below the cards that train.
## The trucks run beside the tabs, whatever fills the deck.
func bench(at: Dictionary) -> void:
	if tab == "city":
		Board.trucks(self, at.groups)
	match desk():
		"hack": Hacks.draw(self, at.deck)
		"research": Lab.draw(self, at.deck, line())
		"trade": Freight.draw(self, at.deck, line())
		"pads": Wing.draw(self, at.deck, line())
		"harbor": Fleet.draw(self, at.deck, line())
		"produce": Lines.draw(self, at.deck, line())
		_:
			if deal(at).below.has_area():
				Board.lines(self, deal(at).below)


func bench_face(at: Dictionary) -> Array:
	var list := [desk(), tab, Board.haul(self) if tab == "city" else []]
	match desk():
		"hack": list.append(Hacks.face(self))
		"research": list.append(Lab.face(self, line()))
		"trade": list.append(Freight.face(self, line()))
		"pads": list.append(Wing.face(self, line()))
		"harbor": list.append(Fleet.face(self, line()))
		"produce": list.append([line().id, Lines.face(self, line())])
		_: list.append([group(), deal(at).below, Board.face(self)])
	return list


func hint() -> void:
	if h.menu == "":
		Tips.draw(self)


## Everything that only changes with the window or a switch.
func chassis(at: Dictionary) -> void:
	_body(at)
	_masthead(at)
	Scope.ground(self, at.map)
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
	var plans: int = d.get("plans", 0)
	if r.size.x < 150:
		_tile(r, on, plans)
	else:
		var y := r.position.y + 10.0
		var x := r.position.x
		Sidebar.lamp(h, Vector2(x+14, y+0.5), h.GREEN, on)
		h.label("STANDING ORDERS", x+27, y, 15, h.WHITE)
		h.keycap(Rect2(r.end.x-22, y-7, 15, 15), "O", on)
		h.label("ON" if on else "OFF", r.end.x-60, y, 15, h.GREEN if on else h.MUTED, 32, Sidebar.RIGHT)
		if plans > 0:
			h.label("%d PLANNED" % plans, r.end.x-136, y, 13, h.CYAN, 70, Sidebar.RIGHT)
		var note := "Automate building, training and repairs"
		if on:
			note = str(d.get("reason", "")) if str(d.get("reason", "")) != "" else "Watching your targets"
		Sidebar.sentence(h, note, x+27, r.position.y+24, r.size.x-34, Color("d5ded8") if on else h.MUTED)
	h.area(r, "directives")


## The same beside a small radar. What it does next is in its hint.
func _tile(r: Rect2, on: bool, plans: int) -> void:
	var x := r.position.x
	var step := r.size.y / 3.0
	h.label("STANDING", x + 9, r.position.y + step * 0.5 + 1, 14, h.WHITE)
	h.label("ORDERS", x + 9, r.position.y + step * 1.5 - 1, 14, h.WHITE)
	h.keycap(Rect2(r.end.x - 20, r.position.y + step * 1.5 - 8.5, 15, 15), "O", on)
	var y := r.position.y + step * 2.5 - 1
	Sidebar.lamp(h, Vector2(x + 14, y + 0.5), h.GREEN, on)
	h.label("ON" if on else "OFF", x + 24, y, 14, h.GREEN if on else h.MUTED)
	if plans > 0:
		h.label("+%d" % plans, x, y, 14, h.CYAN, r.size.x - 7, Sidebar.RIGHT)
