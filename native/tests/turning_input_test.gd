extends SceneTree
## Turn what is in hand with keys and with the mouse, and lay lines, through the same
## events as the app. The rules behind it are in turning_test.gd.
const Builders = preload("res://game/skirmish/jobs/builders.gd")
const Buildings = preload("res://game/catalogs/structures.gd")
const Camera = preload("res://client/input/camera.gd")
const Commands = preload("res://client/skirmish/commands.gd")
const Controls = preload("res://client/input/controls.gd")
const Game = preload("res://game/skirmish/skirmish.gd")
const Door = preload("res://game/skirmish/jobs/door.gd")
const Survey = preload("res://client/ui/survey.gd")
const Terrain = preload("res://game/terrain.gd")
const EIGHTH := PI / 4.0
var game: Game
var side
var orders: Commands
var camera: Camera
var controls: Controls
var hud := Console.new()
var said: Array[String] = []
var home := Vector2.ZERO
var _passed := 0
var _failed := 0


class Console:
	var menu := ""
	var pointer := Vector2.ZERO
	var edge := 0.0
	var pages := 0
	var survey: Survey

	func hit(point: Vector2) -> String:
		if menu == "survey":
			return "site" if survey.camera.field_rect().has_point(point) else "block"
		return "" if point.x < edge else "block"

	func shortcut(_index: int) -> String:
		return ""

	func act(key: String) -> bool:
		if key in ["prev", "next"]:
			pages += 1 if key == "next" else -1
			return true
		return false


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error(label)


func action(key: String) -> void:
	if hud.menu == "survey":
		if key == "site":
			hud.survey.choose(hud.pointer)
	elif key == "pause":
		hud.menu = "pause"
	else:
		orders.action(key, hud)


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	home = Terrain.START[0]
	for test: Callable in [_keys, _stays, _drags, _steady, _cancels, _views, _lines, _gaps, _poor, _marks, _walls, _fixed, _site_map, _older_modes, _drawn_in, _over_everything]:
		test.call()
	print("Turning input: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed else 0)


func _begin(yaw := 0) -> void:
	game = Game.new({"commander": false}, Vector2(-1, -1))
	side = game.player
	side.credits = 20000
	for kind in ["yard", "barracks", "factory"]:
		game.structure(side, kind, home + Vector2(-1100, 300 * side.buildings.size() - 2000))
	game.refresh(side, true)
	game.update(Game.TICK)
	camera = Camera.new()
	camera.center = home + Vector2(0, -620)
	camera.orbit(yaw)
	camera.advance(1.0, Vector2(1600, 900), Vector2.ZERO)
	camera.advance(1.0, Vector2(1600, 900), Vector2.ZERO)
	hud = Console.new()
	hud.edge = camera.field_rect().end.x
	orders = Commands.new(game, camera)
	said.clear()
	orders.message.connect(func(text: String, _bad: bool) -> void: said.append(text))
	controls = Controls.new()


func _key(key: Key, alt := false, shift := false) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.alt_pressed = alt
	event.shift_pressed = shift
	event.pressed = true
	controls.handle(event, self)


func _button(at: Vector2, down: bool, shift := false, button := MOUSE_BUTTON_LEFT, alt := false) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.button_index = button
	event.pressed = down
	event.shift_pressed = shift
	event.alt_pressed = alt
	controls.handle(event, self)


func _motion(from: Vector2, to: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = to
	event.relative = to - from
	controls.handle(event, self)


## Press, move in a few steps with a frame after each, and let go.
func _drag(from: Vector2, to: Vector2, shift := false, button := MOUSE_BUTTON_LEFT, let_go := true) -> void:
	_button(from, true, shift, button)
	var last := from
	for i in range(1, 5):
		var at := from.lerp(to, i / 4.0)
		_motion(last, at)
		orders.track(camera.to_world(at) if hud.hit(at) == "" else Vector2(-1, -1))
		last = at
	if let_go:
		_button(to, false, shift, button)


## Clear ground north of the outpost.
func _spot(x := 0.0, y := 0.0) -> Vector2:
	return home + Vector2(x, y - 680)


func _front(angle: float) -> Vector2:
	return Vector2.from_angle(Door.FRONT + angle)


func _keys() -> void:
	_begin()
	_key(KEY_BRACKETRIGHT)
	_key(KEY_BRACKETRIGHT)
	_key(KEY_BRACKETLEFT)
	_check(hud.pages == 1 and orders.view.turn == 0.0, "With empty hands the brackets turn pages")
	orders.choose("power")
	var seen := []
	for i in 8:
		_key(KEY_BRACKETRIGHT)
		orders.track(_spot())
		seen.append(roundi(rad_to_deg(orders.view.angle)))
	_check(seen == [45, 90, 135, 180, -135, -90, -45, 0], "Eight steps go once around, clockwise: %s" % [seen])
	_check(orders.view.angle == 0.0 and hud.pages == 1, "And end exactly where they began, on the same page")
	_key(KEY_BRACKETLEFT)
	orders.track(_spot())
	_check(orders.view.angle == -EIGHTH and orders.view.valid, "The left one goes the other way")
	# Clockwise for somebody who looks down at the map.
	_check(_front(EIGHTH).cross(_front(0.0)) < 0, "Clockwise is clockwise")
	orders.click(_spot(), false)
	_check(side.buildings.back().angle == -EIGHTH, "It is built that way")


func _stays() -> void:
	_begin()
	orders.choose("power")
	_key(KEY_BRACKETRIGHT)
	_button(camera.to_screen(_spot(-200)), true)
	_button(camera.to_screen(_spot(-200)), false)
	_check(side.buildings.back().angle == EIGHTH and orders.view.placing == "", "Place one")
	orders.choose("district")
	orders.track(_spot(200))
	_check(orders.view.angle == EIGHTH, "The next building, of another kind, stands the same way")
	_key(KEY_ESCAPE)
	_check(orders.view.placing == "" and orders.view.angle == 0.0, "Put the card back")
	orders.choose("cannon")
	orders.track(_spot(200))
	_check(orders.view.angle == EIGHTH, "Putting a card back changes nothing")
	_key(KEY_BRACKETLEFT)
	orders.track(_spot(200))
	_check(orders.view.angle == 0.0, "Until the player turns it back")


func _drags() -> void:
	for yaw in [0, 1, -3]:
		for i in 8:
			_begin(yaw)
			var angle := (i - 3) * EIGHTH
			var at := camera.to_screen(_spot())
			var to := camera.to_screen(_spot() + _front(angle + 0.3) * 260 / Terrain.GROUND)
			var center := camera.center
			orders.choose("power")
			_button(at, true)
			_motion(at, to)
			orders.track(camera.to_world(to))
			_check(orders.view.pointer.is_equal_approx(_spot()) and orders.view.angle == angle and orders.view.valid, "The preview turns to the pointer and stays where it is")
			_button(to, false)
			var b: Dictionary = side.buildings.back()
			_check(b.kind == "power" and b.pos.distance_to(_spot()) < 1.0 and b.angle == angle and camera.center == center, "Dragging toward %d turns it to %d" % [roundi(rad_to_deg(angle)), roundi(rad_to_deg(b.angle))])
			_check(orders.view.turn == angle and orders.view.sites == [b.id], "The turn stays, and the building is selected")
	# Some window systems only deliver the release.
	_begin()
	orders.choose("power")
	_button(camera.to_screen(_spot()), true)
	_button(camera.to_screen(_spot() + _front(PI) * 260 / Terrain.GROUND), false)
	_check(side.buildings.back().angle == PI and side.buildings.back().pos.distance_to(_spot()) < 1.0, "A release without any motion turns it as well")


## A click by an unsteady hand is a click.
func _steady() -> void:
	_begin()
	orders.choose("power")
	_key(KEY_BRACKETRIGHT)
	var at := camera.to_screen(_spot())
	_drag(at, at + Vector2(9, -7))
	var b: Dictionary = side.buildings.back()
	_check(b.kind == "power" and b.angle == EIGHTH and b.pos.distance_to(_spot()) < 1.0, "A few pixels turn nothing and lose nothing")
	orders.choose("power")
	at = camera.to_screen(_spot(300))
	_drag(at, at + Vector2(0, 200), false, MOUSE_BUTTON_LEFT, false)
	_check(orders.view.angle != EIGHTH, "Out of the middle it turns")
	_motion(at + Vector2(0, 200), at + Vector2(4, 4))
	orders.track(camera.to_world(at + Vector2(4, 4)))
	_check(orders.view.angle == EIGHTH, "Back in the middle it is as before")
	_button(at, false)


func _cancels() -> void:
	_begin()
	var count: int = side.buildings.size()
	var at := camera.to_screen(_spot())
	orders.choose("power")
	_drag(at, at + Vector2(200, 0), false, MOUSE_BUTTON_LEFT, false)
	_key(KEY_ESCAPE)
	_button(at + Vector2(200, 0), false)
	orders.track(_spot())
	_check(side.buildings.size() == count and orders.view.placing == "power" and orders.view.angle == 0.0 and orders.view.turn == 0.0, "Esc lets go of the building and keeps the card")
	_drag(at, at + Vector2(200, 0), false, MOUSE_BUTTON_LEFT, false)
	_button(at + Vector2(200, 0), true, false, MOUSE_BUTTON_RIGHT)
	_button(at + Vector2(200, 0), false)
	_check(side.buildings.size() == count and orders.view.placing == "power", "So does a right click")
	_drag(at, Vector2(hud.edge + 50, at.y))
	_check(side.buildings.size() == count and orders.view.placing == "power" and orders.view.laying == "", "Letting go over the sidebar builds nothing")
	# Somewhere it can't stand, it turns all the same.
	var taken := camera.to_screen(Terrain.START[3])
	_drag(taken, taken + Vector2(0, -200))
	_check(side.buildings.size() == count and said.back() == "Site occupied" and orders.view.placing == "power" and orders.view.turn != 0.0, "A refusal keeps the card and the turn")
	_drag(at, at + Vector2(0, -200), true, MOUSE_BUTTON_LEFT, false)
	_key(KEY_P)
	_check(hud.menu == "pause", "P pauses during a drag")
	controls.reset()
	_check(orders.view.row.is_empty() and orders.view.laying == "", "And drops the line")


func _views() -> void:
	_begin()
	orders.choose("power")
	var at := camera.to_screen(_spot())
	var center := camera.center
	_drag(at, at + Vector2(130, 60), false, MOUSE_BUTTON_MIDDLE)
	_check(camera.center != center and orders.view.placing == "power" and orders.view.turn == 0.0, "The middle button still moves the map")
	center = camera.center
	_button(at, true, false, MOUSE_BUTTON_LEFT, true)
	_motion(at, at + Vector2(90, 0))
	_button(at + Vector2(90, 0), false)
	_check(camera.center != center and side.buildings.back().kind != "power", "So does Alt and the left one")
	# Q and R turn the view and not the building.
	_key(KEY_BRACKETRIGHT)
	for key in [KEY_Q, KEY_R, KEY_R]:
		_key(key)
		for i in 30:
			camera.advance(0.1, Vector2(1600, 900), Vector2.ZERO)
		orders.track(_spot())
		_check(orders.view.angle == EIGHTH and orders.view.placing == "power", "Turning the view turns the building in hand")


func _lines() -> void:
	_begin()
	var price := Buildings.price("power")
	var bank: int = side.credits
	var from := camera.to_screen(_spot(-420))
	var to := camera.to_screen(_spot(300, -40))
	orders.choose("power")
	_key(KEY_BRACKETLEFT)
	_drag(from, to, true, MOUSE_BUTTON_LEFT, false)
	var v := orders.view
	_check(v.row.size() == 5 and v.row_cost == 5 * price and v.blocked.is_empty() and v.valid, "The preview shows five and their price: %d, %d" % [v.row.size(), v.row_cost])
	_check(v.row[0].distance_to(_spot(-420)) < 1.0 and v.pointer == v.row[4], "The line begins where the drag did")
	_key(KEY_BRACKETLEFT)
	orders.track(camera.to_world(to))
	_check(v.angle == -2 * EIGHTH and v.row.size() == 5 and hud.pages == 0, "A line turns while it is being laid")
	var row: Array = v.row.duplicate()
	_button(to, false, true)
	var line: Array = side.buildings.slice(-5)
	_check(line.map(func(b): return b.pos) == row and line.all(func(b): return b.angle == -2 * EIGHTH), "All five are ordered where they were shown")
	_check(side.credits == bank - 5 * price and side.projects == [line.map(func(b): return b.id)], "Paid at once, and one crew has all of them")
	_check(v.placing == "power" and v.row.is_empty() and v.laying == "", "Shift keeps the card")
	# Shift and a click repeats, as ever.
	for x in [-420, -200]:
		var at := camera.to_screen(_spot(x, -210))
		_button(at, true, true)
		_button(at, false, true)
	_check(side.buildings.slice(-2).all(func(b): return b.kind == "power" and b.angle == -2 * EIGHTH) and side.projects.size() == 2 and v.placing == "power", "Two clicks with Shift, as far as the crews go: %s" % [said.slice(-1)])
	# Across something, the line leaves a gap.
	_begin()
	var gun := game.structure(side, "cannon", _spot(-60))
	game.refresh(side, true)
	orders.choose("power")
	_drag(camera.to_screen(_spot(-420)), camera.to_screen(_spot(300)), true, MOUSE_BUTTON_LEFT, false)
	v = orders.view
	var left: int = v.row.size() - v.blocked.size()
	_check(v.valid and v.blocked and v.row_cost == left * price, "The price is for what fits")
	bank = side.credits
	_button(camera.to_screen(_spot(300)), false, true)
	_check(side.credits == bank - left * price and side.projects[0].size() == left and game.find(gun.id), "And so is the bill")


func _gaps() -> void:
	_begin()
	Commands.gaps.clear()
	orders.choose("power")
	_drag(camera.to_screen(_spot(-420)), camera.to_screen(_spot(300)), true, MOUSE_BUTTON_LEFT, false)
	var v := orders.view
	var close: float = Terrain.distance(v.row[0], v.row[1])
	_key(KEY_Z, true)
	_key(KEY_Z, true)
	_key(KEY_Z, true)
	orders.track(camera.to_world(camera.to_screen(_spot(300))))
	_check(is_equal_approx(Terrain.distance(v.row[0], v.row[1]), close + 3 * Commands.GAP) and v.placing == "power", "Alt and Z moves them apart")
	_key(KEY_X, true)
	orders.track(_spot(300))
	_check(is_equal_approx(Terrain.distance(v.row[0], v.row[1]), close + 2 * Commands.GAP), "Alt and X brings them closer")
	_key(KEY_ESCAPE)
	orders.choose("cannon")
	for i in 30:
		_key(KEY_X, true)
	_check(Commands.gaps == {"power": 2 * Commands.GAP, "cannon": 0.0}, "Each kind keeps its own gap, and none is negative: %s" % [Commands.gaps])
	_begin()
	orders.choose("power")
	_drag(camera.to_screen(_spot(-420)), camera.to_screen(_spot(300)), true, MOUSE_BUTTON_LEFT, false)
	_check(is_equal_approx(Terrain.distance(orders.view.row[0], orders.view.row[1]), close + 2 * Commands.GAP), "The next match remembers it")
	Commands.gaps.clear()
	# Without a card both keys are orders.
	_begin()
	orders.action("army", hud)
	_key(KEY_X, true)
	_check(Commands.gaps.is_empty(), "With empty hands X means hold")


func _poor() -> void:
	_begin()
	side.credits = 700
	orders.choose("power")
	_drag(camera.to_screen(_spot(-420)), camera.to_screen(_spot(300)), true, MOUSE_BUTTON_LEFT, false)
	var v := orders.view
	_check(not v.valid and v.issue == "Insufficient credits" and v.row_cost == 1500, "Five are too dear: %s" % v.issue)
	_button(camera.to_screen(_spot(300)), false, true)
	_check(side.credits == 700 and not side.projects and v.placing == "power", "Nothing is built for half the price")
	_drag(camera.to_screen(_spot(-420)), camera.to_screen(_spot(-200)), true)
	_check(side.credits == 100 and side.projects[0].size() == 2, "Two are not")


func _marks() -> void:
	_begin()
	side.credits = 0
	orders.action("auto/plan", hud)
	_key(KEY_BRACKETRIGHT)
	_check(hud.pages == 1 and orders.view.turn == 0.0, "No card in hand, so the brackets turn pages")
	orders.choose("factory")
	_key(KEY_BRACKETRIGHT)
	var at := camera.to_screen(_spot(-420))
	_drag(at, camera.to_screen(_spot(380)), true, MOUSE_BUTTON_LEFT, false)
	_check(orders.view.row.size() == 5 and orders.view.valid and side.orders.plans.is_empty(), "Preview the sites: %d" % orders.view.row.size())
	_button(camera.to_screen(_spot(380)), false, true)
	_check(side.orders.plans.size() == 5 and side.orders.plans.all(func(p): return p.kind == "factory" and p.angle == EIGHTH), "One drag marks every site")
	_check(orders.view.planning and orders.view.placing == "factory", "And goes on marking")
	at = camera.to_screen(_spot(0, -250))
	_drag(at, at + Vector2(0, -110))
	_check(side.orders.plans.size() == 6 and side.orders.plans[5].angle != EIGHTH and side.orders.plans[5].pos.distance_to(_spot(0, -250)) < 1.0, "Without Shift it turns one site")
	_key(KEY_ESCAPE)
	orders.action("auto/plan", hud)
	orders.choose("wall")
	side.orders.plans.clear()
	_drag(camera.to_screen(_spot(-200)), camera.to_screen(_spot(200)), false)
	_check(side.orders.plans.size() == 9 and side.orders.plans.all(func(p): return p.kind == "wall" and absf(p.angle) < 0.01), "A wall marks each of its sections: %d" % side.orders.plans.size())
	orders.choose("power")
	orders.track(_spot(0, 120))
	_check(orders.view.wall.is_empty(), "A wall is forgotten with its card")


func _walls() -> void:
	_begin()
	orders.choose("power")
	_key(KEY_BRACKETRIGHT)
	orders.choose("wall")
	_key(KEY_BRACKETRIGHT)
	_check(orders.view.turn == EIGHTH and said.back().begins_with("A wall") and hud.pages == 0, "A wall isn't turned")
	_drag(camera.to_screen(_spot(-200)), camera.to_screen(_spot(200)))
	_check(side.forts.size() == 9 and side.forts.all(func(b): return absf(b.angle) < 0.01), "It follows its line, whatever was turned before")
	game.update(8)
	orders.choose("gate")
	orders.track(_spot())
	_check(orders.view.valid and absf(sin(orders.view.angle)) < 0.01, "A gate follows its wall: %s" % orders.view.issue)
	var center := camera.center
	_drag(camera.to_screen(_spot()), camera.to_screen(_spot()) + Vector2(80, 40))
	_check(camera.center != center and side.forts.size() == 9 and orders.view.placing == "gate", "There is nothing to turn about a gate, so the map moves")
	camera.center = center
	orders.click(_spot(), false)
	_check(side.forts.back().kind == "gate" and absf(sin(side.forts.back().angle)) < 0.01, "Put it in")


## On a shore the sea decides, and on a deposit the player does.
func _fixed() -> void:
	_check(not Builders.turns("shipyard") and not Builders.turns("gate") and not Builders.turns("wall") and not Builders.turns(""), "What the player can't turn")
	_check(Builders.turns("offshore") and not Builders.lines_up("offshore") and Builders.turns("coastal") and Builders.lines_up("coastal"), "What stands in the sea and beside it")
	_begin()
	orders.view.placing = "offshore"
	_check(orders.grasp(true) == "turn" and orders.grasp(false) == "turn", "A rig has no line")
	orders.view.placing = "shipyard"
	_check(orders.grasp(true) == "" and orders.grasp(false) == "", "A Shipyard has neither")
	orders.turn(1)
	_check(orders.view.turn == 0.0 and said.back().contains("sea"), "And says so")


## The headquarters, on the map where its site is chosen.
func _site_map() -> void:
	_begin()
	var survey := Survey.new()
	hud.survey = survey
	hud.menu = "survey"
	survey.skirmish = true
	survey.reset(Vector2(1600, 900))
	_key(KEY_BRACKETRIGHT)
	_key(KEY_BRACKETRIGHT)
	_check(survey.angle == 2 * EIGHTH and hud.pages == 0, "The brackets turn the HQ")
	var start: Vector2 = Terrain.current.starts[0]
	var at := survey.camera.to_screen(start)
	_button(at, true)
	survey.update(Vector2(1600, 900), at)
	_button(at, false)
	_check(survey.ready() and survey.site == start and survey.angle == 2 * EIGHTH, "Choose a start")
	_key(KEY_BRACKETLEFT)
	_check(survey.site == start and survey.angle == EIGHTH, "Turn it once it stands")
	at = survey.camera.to_screen(Terrain.current.starts[1])
	var to := at + Vector2(0, -60)
	_button(at, true)
	survey.update(Vector2(1600, 900), to)
	_check(survey.preview == Terrain.current.starts[1] and absf(angle_difference(_front(survey.angle).angle(), -PI / 2.0)) <= EIGHTH / 2, "Hold and drag turns it there")
	hud.pointer = to
	var angle := survey.angle
	_button(to, false)
	_check(survey.site == Terrain.current.starts[1] and survey.angle == angle, "It stays so when the button is let go")
	_button(at, true)
	survey.update(Vector2(1600, 900), at + Vector2(80, 0))
	_button(Vector2(1590, 300), false)
	_check(survey.angle == angle and survey.site == Terrain.current.starts[1], "Letting go beside the map changes nothing")
	survey.change_mode("no_rush")
	_key(KEY_BRACKETRIGHT)
	_check(survey.angle == 0.0, "The older modes have no turned HQ")
	survey.change_mode("skirmish")
	_check(survey.angle == angle, "And Skirmish remembers its own")


## Nothing turns in No Rush and Classic. Press, slide and let go: that is where it stands.
func _older_modes() -> void:
	_begin()
	var survey := Survey.new()
	hud.survey = survey
	hud.menu = "survey"
	for mode: String in ["no_rush", "classic"]:
		survey.change_mode(mode)
		survey.reset(Vector2(1600, 900))
		var spots := range(100, 1100, 20).filter(func(x: int) -> bool:
			return [x, x + 80].all(func(at: int) -> bool: return Survey.Deployment.problem(survey._location(Vector2(at, 450)), false) == ""))
		var from := Vector2(spots[0], 450)
		var to := from + Vector2(80, 0)
		_button(from, true)
		_motion(from, to)
		survey.update(Vector2(1600, 900), to)
		_check(survey.preview.distance_to(survey.camera.to_world(to)) < 1.0, mode + ": the preview stays behind the pointer")
		_button(to, false)
		_check(survey.site.distance_to(survey.camera.to_world(to)) < 1.0 and survey.angle == 0.0, mode + ": the HQ goes where the button went down")


## What a deposit or a numbered start draws to itself turns around the place where it
## stands, and not around the one where the button went down.
func _drawn_in() -> void:
	_begin()
	var survey := Survey.new()
	hud.survey = survey
	hud.menu = "survey"
	survey.skirmish = true
	survey.reset(Vector2(1600, 900))
	var start: Vector2 = Terrain.current.starts[0]
	var at := survey.camera.to_screen(start)
	for beside: Vector2 in [Vector2.ZERO, Vector2(-14, 0), Vector2(0, 14), Vector2(10, -10)]:
		for i in 8:
			survey.angle = 0.0
			var angle := (i - 3) * EIGHTH
			var to := survey.camera.to_screen(start + _front(angle) * 400 / Terrain.GROUND)
			_button(at + beside, true)
			survey.update(Vector2(1600, 900), to)
			hud.pointer = to
			_button(to, false)
			_check(survey.site == start and survey.angle == angle, "An HQ beside start 1 by %s looks %d and not %d" % [beside, rad_to_deg(survey.angle), rad_to_deg(angle)])
		survey.angle = 0.0
		_button(at + beside, true)
		_button(at + beside + Vector2(3, 2), false)
		_check(survey.site == start and survey.angle == 0.0, "A click beside a start turns the HQ")
	Terrain.use_map(Terrain.decode(load("res://maps/kestrel-sound.json").data))
	home = Terrain.START[0]
	_begin()
	for need in ["radar", "shipyard"]:
		game.structure(side, need, home + Vector2(-1100, 300 * side.buildings.size() - 2000))
	for i in side.intel.coverage.size():
		side.intel._remembered[i] = side.intel.MEMORY
		side.intel.coverage[i] = side.intel.MEMORY
	game.refresh(side, true)
	var rig: Vector2 = Terrain.DEPOSITS[side.offshore_deposits()[0]]
	camera.center = rig
	camera.advance(1.0, Vector2(1600, 900), Vector2.ZERO)
	orders.choose("offshore")
	for beside: Vector2 in [Vector2.ZERO, Vector2(-110, 0), Vector2(0, -75), Vector2(70, 60)]:
		for i in 8:
			orders.view.turn = 0.0
			var angle := (i - 3) * EIGHTH
			_button(camera.to_screen(rig + beside), true)
			orders.track(rig + _front(angle) * 260 / Terrain.GROUND)
			_check(orders.view.pointer == rig and orders.view.angle == angle, "A rig pressed %s beside its deposit looks %d and not %d" % [beside, rad_to_deg(orders.view.angle), rad_to_deg(angle)])
			controls.reset()
		orders.view.turn = EIGHTH
		_button(camera.to_screen(rig + beside), true)
		orders.track(rig + beside + Vector2(4, 3))
		_check(orders.view.pointer == rig and orders.view.angle == EIGHTH and orders.view.toward == Vector2(-1, -1), "A click beside a deposit turns the rig")
		controls.reset()
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	home = Terrain.START[0]


## A line may be dragged across water, rock, ore and supply crates. What it shows is what is
## built and paid for, and nothing stands on any of them.
func _over_everything() -> void:
	var met := {"water": 0, "rock": 0, "ore": 0, "crate": 0, "built": 0}
	for map: String in ["highland-reach", "kestrel-sound", "twin-lakes"]:
		Terrain.use_map(Terrain.decode(load("res://maps/%s.json" % map).data))
		home = Terrain.START[0]
		var goals: Array = Terrain.ORE.slice(0, 4) + Terrain.SUPPLIES.slice(0, 4)
		for i in 10:
			goals.append(Terrain.WORLD * Vector2(0.1 + 0.08 * i, 0.5 if i % 2 else 0.35))
		for goal: Vector2 in goals:
			for kind: String in ["power", "cannon"]:
				_begin()
				side.intel._remembered.fill(side.intel.MEMORY)
				side.intel.coverage.fill(side.intel.MEMORY)
				var way := Vector2.from_angle(goals.find(goal) * 0.7) * 520 / Terrain.GROUND
				camera.center = goal
				camera.advance(1.0, Vector2(1600, 900), Vector2.ZERO)
				orders.choose(kind)
				var from := (goal - way).clamp(Vector2.ZERO, Terrain.WORLD)
				orders.hold_on("line", from)
				orders.track((goal + way).clamp(Vector2.ZERO, Terrain.WORLD))
				var v := orders.view
				var radius: float = Buildings.spec(kind).radius
				var shown: Array = v.row.filter(func(p): return p not in v.blocked)
				for p: Vector2 in v.row:
					var reason := ""
					if Terrain.water(p):
						reason = "water"
					elif Terrain.ORE.any(func(q): return Terrain.distance(p, q) < radius + 20):
						reason = "ore"
					elif Terrain.SUPPLIES.any(func(q): return Terrain.distance(p, q) < radius + 40):
						reason = "crate"
					elif Terrain.blocked(p, radius):
						reason = "rock"
					if reason:
						met[reason] += 1
						_check(p in v.blocked, "%s: a %s on %s at %s" % [map, kind, reason, p.round()])
				var bank: int = side.credits
				var count: int = side.buildings.size()
				var issue: String = v.issue
				orders.click((goal + way).clamp(Vector2.ZERO, Terrain.WORLD), true)
				var built: Array = side.buildings.slice(count).map(func(b): return b.pos)
				# The Union may have something there that the player has never seen.
				shown = shown.filter(func(p): return p in built or not (game.rival.buildings + game.rival.units).any(func(u): return Terrain.distance(u.pos, p) < u.radius + radius + 8 and not side.shows(u)))
				_check(built == (shown if issue == "" else []) and side.credits == bank - built.size() * Buildings.price(kind), "%s: %d of %d are built near %s: %s" % [map, built.size(), shown.size(), goal.round(), issue])
				met.built += built.size()
	_check(met.values().min() > 5, "The lines have met too little: %s" % [met])
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	home = Terrain.START[0]
