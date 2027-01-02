extends Control
## Decides which parts of the console are drawn in a frame. Each part is a canvas
## that keeps its picture. It is drawn again when what it shows has changed, when
## the pointer enters or leaves one of its buttons, or when its turn comes.
##
## Most parts are kept as pictures, so that the graphics card has one rectangle to
## show instead of hundreds. What follows the camera or the pointer, and the fog,
## goes straight to the screen. See picture.gd.
##
## Turns are counted in frames, not in seconds, so a slow machine is not asked
## for more, and they are spread out so that no frame has to do everything.
##
##   frame    plates, title, zoom buttons     when a switch changes
##   land     terrain and fog                 never, the fog updates its own picture
##   sight    what the camera sees            with the camera
##   bases    ore, flags and buildings        every 12th frame
##   forces   units and trucks                every 6th
##   rings    alarms on the radar, its rim    every 2nd while an alert is fresh
##   stock    money, crew, power              looked at every 6th, drawn if changed
##   tabs, cards, dock, strip, panel          the same way, each at its own pace
##   clocks   sweeps over the cards           every 3rd while something is built
##   bench    trucks, lines, units to train   every 4th while something moves, and with
##                                            the panel for a building in hand
##   muster   quick buttons                   looked at every 6th, drawn if changed
##   panel    the selection                   every 3rd if changed, a group every 6th
##   goal     the rival HQ on the ground      with the camera
##   below    what runs under the text        every 4th while a trace or a break-in
##   above    what runs over it               moves, and with the part it belongs to
##   tray     own hackers at work             every 4th while a trace moves
##   reading  what investigators read         every 12th while one is connected
##   alerts   the stack at the left edge      while one moves, or when one changes
##   silos    clocks of every Silo            looked at every 6th, drawn if changed
##   flights  missiles in the air             the same
##   markers  arrows to what is out of view   while one moves, chosen every 6th
##   hint     beside the pointer              with the pointer, and every 12th
##   notes    messages at the top             when they change
const Scope = preload("res://client/skirmish/console/scope.gd")
const Stock = preload("res://client/skirmish/console/stock.gd")
const Cards = preload("res://client/skirmish/console/cards.gd")
const Muster = preload("res://client/skirmish/console/muster.gd")
const Selection = preload("res://client/skirmish/console/selection.gd")
const Dock = preload("res://client/skirmish/console/dock.gd")
const Hacks = preload("res://client/skirmish/console/hacks.gd")
const Tray = preload("res://client/skirmish/console/tray.gd")
const Doom = preload("res://client/skirmish/console/doom.gd")
const Radar = preload("res://client/ui/radar.gd")
const Picture = preload("res://client/skirmish/console/picture.gd")
## The enemy is counted once in this many frames. The base is looked over half as
## often, because the events tell when a building comes or goes.
const LOOK := 6
## Clocks and percentages move once in this many frames, all of them in the same one.
const ROUND := 3
## What can't wait for a turn. The commander took something else in hand, or only
## its details changed: a selected army lost a unit, or the site under the
## pointer is refused for another reason. When a building comes or goes, the
## parts that show it follow one in each frame, and nobody can click on it
## meanwhile.
const BASE := 1
const HAND := 2
const DETAIL := 4
const DIVE := 8

var _console
var _hud
var _canvas: GDScript
var _at := {}
var _frame := 0
var _whole := true
var _again := false
var _asked := false
var _stirred := false
# Arrows are given out anew whenever this changes.
var _round := 0
var _choose := true
var _jumps := {}
var _shape := 0
var _hand := 0
var _detail := 0
var _parts := []
var _panel
var _bench
var _arrows
var _runners := []
var _pointer := Vector2(-1, -1)
var _down := false
var _grip := Vector2(-1, -1)


func _init(console, hud, canvas: GDScript) -> void:
	_console = console
	_hud = hud
	_canvas = canvas
	name = "Console"
	# Nothing is drawn before the first present(), and a page of the hud lies over
	# all of it.
	visible = false
	show_behind_parent = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var c = console
	_part("frame", 12, 7, HAND, func(): c.chassis(_at), func(): return [hud.muted, c.game.outposts.size()], func(): return Rect2(hud.size.x - hud.WIDTH - 8, 0, hud.WIDTH + 8, hud.size.y))
	_part("land", 1, 0, 0, func(): Scope.land(c, _at.map), func(): return hud.fog_texture)
	_part("sight", 1, 0, 0, func(): Scope.sight(c, _at.map), _lens)
	_part("bases", 12, 5, 0, func(): Scope.bases(c, _at.map), Callable(), _around("map"))
	_part("forces", LOOK, LOOK - 2, DIVE, func(): Scope.forces(c, _at.map), Callable(), _around("map"))
	_part("rings", 2, 0, 0, func(): Scope.rings(c, _at.map), func(): return Scope.pulse(c), _around("map"))
	_part("stock", LOOK, 0, BASE, func(): Stock.draw(c, _at.stock), func(): return Stock.face(c), _around("stock"))
	_part("tabs", LOOK, 1, BASE | HAND, func(): Cards.tabs(c, _at.tabs, _at.groups), func(): return Cards.tabs_face(c), _around("tabs", "groups"))
	_part("cards", 12, 11, BASE | HAND, func(): c.deck(_at), func(): return c.deck_face(_at), _around("deck"))
	_part("goal", 1, 0, 0, func(): Scope.objective(c), func(): return _lens() if Scope.hidden(c) else 0)
	_part("below", 4, 1, 0, func(): _run(&"below"), func(): return _runs(&"below"))
	_part("clocks", ROUND, 1, BASE | HAND, func(): c.clocks(_at), func(): return Cards.clocks_face(c), _around("deck"), true)
	_part("bench", 4, 3, BASE | HAND, func(): c.bench(_at), func(): return c.bench_face(_at), _around("groups", "deck"), true)
	_part("muster", LOOK, 3, HAND | DETAIL, func(): Muster.draw(c, _at.jump), func(): return Muster.face(c), _around("jump"))
	_part("panel", ROUND, 1, BASE | HAND | DETAIL, func(): Selection.draw(c, _at.panel), func(): return Selection.face(c), _around("panel"))
	_part("strip", 30, 1, 0, func(): c.strip(_at.orders), func(): return hash(c.brief(true)), _around("orders"))
	_part("dock", LOOK, 5, BASE | HAND | DIVE, func(): Dock.draw(c, _at.dock), func(): return Dock.face(c), _around("dock"))
	_part("tray", 4, 1, BASE | HAND, func(): Tray.draw(c), func(): return Tray.face(c), func(): return Tray.place(c), true)
	_part("reading", 12, 8, BASE | HAND, func(): Tray.reading(c), _intercepts, func(): return Tray.place(c), true)
	_part("alerts", 1, 0, 0, func(): c.alerts.draw(c), func(): return c.alerts.face(c), func(): return c.alerts.place(), true)
	_part("silos", LOOK, 4, 0, func(): Doom.draw(c), func(): return Doom.face(c), func(): return Doom.place(c), true)
	_part("flights", LOOK, 1, 0, func(): Doom.flights(c), func(): return Doom.sky_face(c), func(): return Doom.sky(c), true)
	_part("above", 4, 1, 0, func(): _run(&"above"), func(): return _runs(&"above"))
	_part("markers", 1, 0, 0, _draw_arrows, _arrows_face)
	_part("hint", 12, 6, BASE | HAND, func(): c.hint())
	_part("notes", 1, 0, 0, _notes, func(): return hud.notices())
	_panel = get_node("panel")
	_bench = get_node("bench")
	_arrows = get_node("markers")
	# These paint what the others hand them, so they come last in the frame.
	_runners = [get_node("below"), get_node("above")]
	for sheet in _runners:
		_parts.erase(sheet)
		_parts.append(sheet)


## Shadows and glows reach a little way out of the place a module has.
func _around(key: String, and_this := "") -> Callable:
	return func(): return _at[key].merge(_at[and_this] if and_this != "" else _at[key]).grow(20)


## A part with a `place` is kept as a picture of it. The others go straight to the
## screen: they follow the camera or the pointer, or the fog under them changes.
func _part(title: String, every: int, turn: int, heeds: int, paint: Callable, face := Callable(), place := Callable(), sparse := false) -> void:
	var sheet = _canvas.new()
	sheet.name = title
	sheet.hud = _hud
	sheet.console = _console
	sheet.every = every
	sheet.turn = turn
	sheet.heeds = heeds
	sheet.paint = paint
	sheet.face = face
	add_child(sheet)
	_parts.append(sheet)
	if place.is_valid():
		sheet.picture = Picture.new(sheet, place, sparse)
		add_child(sheet.picture)


## Draw everything in the next frame, whether it changed or not.
func refresh() -> void:
	_whole = true


## The commander did something and expects to see it.
func answer() -> void:
	_asked = true


## A building came or went.
func stir() -> void:
	_stirred = true


## What explains the place under the pointer, or "".
func zone_at(at: Vector2) -> String:
	for sheet in _parts:
		for hint in sheet.hints:
			if hint[0].has_point(at):
				return hint[1]
	return ""


## Call once a frame. A part that is asked for here is drawn before this frame
## is shown, and the parts are drawn in the order they lie on each other.
func present() -> void:
	var c = _console
	_frame += 1
	var menu: String = _hud.menu
	var scale: Vector2 = _hud.get_viewport().get_final_transform().get_scale()
	var shape := hash([_hud.size, scale, menu, _hud.sound_available, _hud._portraits.count()])
	var whole := _whole or not visible or shape != _shape
	_whole = false
	_shape = shape
	visible = true
	var view: Dictionary = _hud.view
	var news := BASE | HAND if _asked else 0
	_asked = false
	if _stirred:
		for sheet in _parts:
			sheet.owed = sheet.owed or sheet.heeds & BASE
	if _held() != _hand:
		news |= HAND
	# These can change in every frame of a battle, and few parts mind.
	var detail := hash([view.army, view.get("site_issue", ""), view.valid])
	if detail != _detail:
		news |= DETAIL
	_detail = detail
	if whole or news or _stirred or _frame % 12 == 0:
		c.look()
	_hand = _held()
	_stirred = false
	# The radar and the count keep their pictures between sweeps.
	if c.divers.any(func(u): return u.hidden):
		news |= DIVE
	if whole or news & DIVE or _frame % LOOK == 2:
		c.scan()
	if whole or _frame % LOOK == 3:
		_choose = true
		_round += 1
	if whole:
		_at = c.places()
	# One thing in hand can have a clock. A group only has numbers.
	_panel.every = ROUND if view.sites.size() + view.army.size() < 2 else LOOK
	# What fills the deck says the same as the panel below it, so they go together.
	_bench.every = ROUND if c.desk() != "" else 4
	_bench.turn = 1 if c.desk() != "" else 3
	if whole or (_frame + 1) % ROUND == 0:
		c.next_round()
	var pointer: Vector2 = _hud.pointer if menu == "" else Vector2(-1, -1)
	var moved := pointer != _pointer
	_pointer = pointer
	# A button is held while the pointer is still on what it went down on.
	var down: bool = menu == "" and _hud.down.call()
	if down and not _down:
		_grip = pointer
	var touched := down or _down
	_down = down
	var room := true
	# A portrait is painted in the frame it is asked for, perhaps after the picture
	# that shows it. Once more in the next one is enough.
	if _again and not whole:
		for sheet in _parts:
			if sheet.picture:
				sheet.picture.make(scale, _hud.size)
	_again = whole
	var handed := false
	for sheet in _parts:
		var must: bool = whole or handed and sheet in _runners
		if moved:
			var now: Rect2 = sheet.under(pointer)
			if now != sheet.over or sheet.name == &"hint":
				sheet.over = now
				must = true
		if touched:
			var held: Rect2 = sheet.under(pointer) if down and sheet.under(_grip) == sheet.under(pointer) else Rect2()
			if held != sheet.held:
				sheet.held = held
				must = true
		if not must and not (news & sheet.heeds) and (_frame + sheet.turn) % sheet.every != 0 and not (sheet.owed and room):
			continue
		if sheet.face.is_valid():
			var face: Variant = sheet.face.call()
			if not must and face == sheet.shown:
				sheet.owed = false
				# In their place among the drawings, so that the hint finds them.
				if sheet == _arrows:
					_gather.call_deferred()
				continue
			sheet.shown = face
		if sheet.owed:
			sheet.owed = false
			room = false
		if sheet.size != _hud.size:
			sheet.size = _hud.size
		sheet.queue_redraw()
		if sheet.picture:
			sheet.picture.make(scale, _hud.size)
			handed = handed or sheet.picture.sparse or sheet == _panel


## Paint what the parts have handed over, in the order of the parts.
func _run(layer: StringName) -> void:
	for sheet in _parts:
		for paint: Callable in sheet.get(layer):
			paint.call()


## Nothing running is the same as before. Anything running has moved.
func _runs(layer: StringName) -> int:
	return _frame if _parts.any(func(sheet): return not sheet.get(layer).is_empty()) else 0


## What the commander has in hand, whether the base knows it yet or not.
func _held() -> int:
	var c = _console
	var view: Dictionary = _hud.view
	return hash([c.group(), c.leaf, c.aside(), view.sites, view.army if view.army.size() <= Hacks.MOST else [], view.placing, view.planning, view.rallying,
		view.targeting, view.get("aim", ""), view.get("hack", {}), view.get("patrol"), view.get("zero"), c.hacker().get("id", 0), c.parting(), _hud.camera.inspecting])


## Asked for five times a second, because the rules put it together anew each time.
func _intercepts() -> int:
	_console.read()
	return hash([_hud.menu, _console.readings(), Tray.lines(_console), _console.hacker().get("id", 0)])


func _lens() -> int:
	var camera = _hud.camera
	return hash([camera.center, camera.zoom, camera.yaw])


## The click areas of all parts, what lies on top last, and where the keys lead.
func _gather() -> void:
	if _hud.menu != "":
		return
	var areas := []
	for sheet in _parts:
		if sheet != _arrows:
			areas.append_array(sheet.regions)
	areas.append_array(_arrows.regions)
	_hud.regions = areas
	_hud.marker_positions.clear()
	_hud.marker_positions.merge(_jumps)
	_console.alerts.point(_hud.marker_positions)


## Arrows at the edge of the field. They follow their units in every frame, and
## who gets one is decided in turns.
func _draw_arrows() -> void:
	if _hud.menu != "":
		return
	_jumps = {}
	_gather()
	_hud.marker_positions.clear()
	if _choose:
		_choose = false
		var given := Radar.markers(_arrows, _console.hostiles.filter(_console.shows), _taken())
		_console.outlying = _console.hostiles.filter(func(u): return u.pos in given)
	else:
		Radar.markers(_arrows, _console.outlying.filter(_console.shows), _taken())
	_jumps = _hud.marker_positions.duplicate()
	_gather()


## The left edge belongs to the alerts above and the hackers at work below.
func _taken() -> Array:
	return [_console.alerts.place(), Tray.place(_console), Doom.place(_console), Doom.sky(_console)].filter(func(place): return place.size.y > 16)


func _arrows_face() -> Array:
	var list := [_hud.menu, _lens(), _round, _taken()]
	for u: Dictionary in _console.outlying:
		# A submarine may go under between two counts, and its arrow goes with it.
		list.append([u.pos, u.hp > 0 and _console.shows(u)])
	return list


func _notes() -> void:
	if _hud.menu == "":
		_hud._receipt(_console.h)
		_hud._toast(_console.h)
