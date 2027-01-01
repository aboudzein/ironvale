extends Control
## Decides which parts of the console are drawn in a frame. Each part is a canvas
## that keeps its picture. It is drawn again when what it shows has changed, when
## the pointer enters or leaves one of its buttons, or when its turn comes.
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
##   bench    trucks, lines, units to train   every 4th while something moves
##   muster   quick buttons                   every 6th
##   panel    the selection                   every 3rd if changed, a group every 6th
##   goal     the rival HQ on the ground      with the camera
##   tray     own hackers at work             every 4th while a trace moves
##   reading  what investigators read         every 12th while one is connected
##   alerts   the stack at the left edge      while one moves, or when one changes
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
const Radar = preload("res://client/ui/radar.gd")
## The enemy is counted once in this many frames. The base is looked over half as
## often, because the events tell when a building comes or goes.
const LOOK := 6
## What can't wait for a turn. The commander took something else in hand, or only
## its details changed: a selected army lost a unit, or the site under the
## pointer is refused for another reason. When a building comes or goes, the
## parts that show it follow one in each frame, and nobody can click on it
## meanwhile.
const BASE := 1
const HAND := 2
const DETAIL := 4

var _console
var _hud
var _canvas: GDScript
var _at := {}
var _frame := 0
var _whole := true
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
var _arrows
var _pointer := Vector2(-1, -1)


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
	_part("frame", 12, 7, HAND, func(): c.chassis(_at), func(): return [hud.muted, c.game.outposts.size()])
	_part("land", 1, 0, 0, func(): Scope.land(c, _at.map), func(): return hud.fog_texture)
	_part("sight", 1, 0, 0, func(): Scope.sight(c, _at.map), _lens)
	_part("bases", 12, 5, 0, func(): Scope.bases(c, _at.map))
	_part("forces", LOOK, LOOK - 2, 0, func(): Scope.forces(c, _at.map))
	_part("rings", 2, 0, 0, func(): Scope.rings(c, _at.map), func(): return Scope.pulse(c))
	_part("stock", LOOK, 0, BASE, func(): Stock.draw(c, _at.stock), func(): return Stock.face(c))
	_part("tabs", LOOK, 1, BASE | HAND, func(): Cards.tabs(c, _at.tabs), func(): return Cards.tabs_face(c))
	_part("cards", 12, 11, BASE | HAND, func(): c.deck(_at), func(): return c.deck_face(_at))
	_part("clocks", 3, 0, BASE | HAND, func(): c.clocks(_at), func(): return Cards.clocks_face(c))
	_part("bench", 4, 3, BASE | HAND, func(): c.bench(_at), func(): return c.bench_face(_at))
	_part("muster", LOOK, 3, HAND | DETAIL, func(): Muster.draw(c, _at.jump))
	_part("panel", 3, 1, BASE | HAND | DETAIL, func(): Selection.draw(c, _at.panel), func(): return Selection.face(c))
	_part("strip", 30, 1, 0, func(): c.strip(_at.orders), func(): return hash(c.brief(true)))
	_part("dock", LOOK, 5, BASE | HAND, func(): Dock.draw(c, _at.dock), func(): return Dock.face(c))
	_part("goal", 1, 0, 0, func(): Scope.objective(c), func(): return _lens() if Scope.hidden(c) else 0)
	_part("tray", 4, 1, BASE | HAND, func(): Tray.draw(c), func(): return Tray.face(c))
	_part("reading", 12, 8, BASE | HAND, func(): Tray.reading(c), _intercepts)
	_part("alerts", 1, 0, 0, func(): c.alerts.draw(c), func(): return c.alerts.face(c))
	_part("markers", 1, 0, 0, _draw_arrows, _arrows_face)
	_part("hint", 12, 6, BASE | HAND, func(): c.hint())
	_part("notes", 1, 0, 0, _notes, func(): return hud.notices())
	_panel = get_node("panel")
	_arrows = get_node("markers")


func _part(title: String, every: int, turn: int, heeds: int, paint: Callable, face := Callable()) -> void:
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
	var shape := hash([_hud.size, menu, _hud.sound_available, _hud._portraits.count()])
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
	if whole or _frame % LOOK == 2:
		c.scan()
	if whole or _frame % LOOK == 3:
		_choose = true
		_round += 1
	if whole:
		_at = c.places()
	# One thing in hand can have a clock. A group only has numbers.
	_panel.every = 3 if view.sites.size() + view.army.size() < 2 else LOOK
	# A trace has no more than fifteen steps a second.
	if c.building().get("breaches", []):
		_panel.every = 4
	var pointer: Vector2 = _hud.pointer if menu == "" else Vector2(-1, -1)
	var moved := pointer != _pointer
	_pointer = pointer
	var room := true
	for sheet in _parts:
		var must := whole
		if moved:
			var now: Rect2 = sheet.under(pointer)
			if now != sheet.over or sheet.name == &"hint":
				sheet.over = now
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


## What the commander has in hand, whether the base knows it yet or not.
func _held() -> int:
	var c = _console
	var view: Dictionary = _hud.view
	return hash([c.tab, c.leaf, c.aside(), view.sites, view.army if view.army.size() <= Hacks.MOST else [], view.placing, view.planning, view.rallying,
		view.targeting, view.get("aim", ""), view.get("hack", {}), c.hacker().get("id", 0), c.parting(), _hud.camera.inspecting])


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
		var given := Radar.markers(_arrows, _console.hostiles)
		_console.outlying = _console.hostiles.filter(func(u): return u.pos in given)
	else:
		Radar.markers(_arrows, _console.outlying)
	_jumps = _hud.marker_positions.duplicate()
	_gather()


func _arrows_face() -> Array:
	var list := [_hud.menu, _lens(), _round]
	for u: Dictionary in _console.outlying:
		list.append([u.pos, u.hp > 0])
	return list


func _notes() -> void:
	if _hud.menu == "":
		_hud._receipt(_console.h)
		_hud._toast(_console.h)
