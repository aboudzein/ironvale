extends RefCounted
## Pointer capture keeps drags separate from building placement and HUD clicks. With a
## building in hand the left button holds on to it, and the middle one moves the map.
const Commands = preload("res://client/skirmish/commands.gd")
const SKIRMISH_KEYS := {
	KEY_V: "guard", KEY_X: "hold", KEY_J: "enter", KEY_K: "mend",
	KEY_Y: "capture", KEY_BACKSPACE: "alert", KEY_C: "economy", KEY_O: "directives",
	KEY_L: "auto/plan", KEY_Z: "patrol", KEY_COMMA: "land", KEY_PERIOD: "mark",
}
const DRAG_DISTANCE := 5.0
const MENU_KEYS := {KEY_P: "pause", KEY_E: "extensions", KEY_C: "economy", KEY_O: "directives"}
var _button := 0
var _pressed := ""
var _origin := Vector2.ZERO
var _dragging := false
var _selecting := false
var _append := false
var _double := false
var _sheltered := false
var _early := false
var _laying: Commands
var _survey
var _aim := ""
var _strike := false
var _rally := false
var _hack := {}
var _velocity := Vector2.ZERO
var _last_motion := 0


func reset() -> void:
	if _laying:
		_laying.let_go()
		_laying = null
	if _survey:
		_survey.let_go()
		_survey = null
	_aim = ""
	_strike = false
	_rally = false
	_hack = {}
	_double = false
	_sheltered = false
	_early = false
	_button = 0
	_dragging = false
	_selecting = false
	_append = false
	_pressed = ""
	_velocity = Vector2.ZERO


func edge_motion(pointer: Vector2, field: Rect2, screen: Vector2) -> Vector2:
	if _button != 0 or not Rect2(Vector2.ZERO, screen).has_point(pointer):
		return Vector2.ZERO
	if pointer.x >= screen.x - 6:
		return Vector2.RIGHT
	if not field.has_point(pointer):
		return Vector2.ZERO
	var edge := Vector2.ZERO
	const BAND := 12.0
	if pointer.x < BAND:
		edge.x = -1
	elif pointer.x >= field.end.x - BAND:
		edge.x = 1
	if pointer.y < BAND:
		edge.y = -1
	elif pointer.y >= field.end.y - BAND:
		edge.y = 1
	return edge.limit_length()


func direction(pointer: Vector2, camera) -> Vector2:
	if _selecting:
		return Vector2.ZERO
	var keys := Vector2(
		int(Input.is_physical_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) -
		int(Input.is_physical_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)),
		int(Input.is_physical_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)) -
		int(Input.is_physical_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP))
	)
	if keys != Vector2.ZERO:
		return keys
	return edge_motion(pointer, camera.field_rect(), camera.size)


func handle(event: InputEvent, app) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		_key(event, app)
	elif event is InputEventMouse:
		app.hud.pointer = event.position
		if event is InputEventMouseMotion:
			_motion(event, app)
		elif event is InputEventMouseButton:
			_click(event, app)
	elif event is InputEventMagnifyGesture and not _selecting and app.hud.menu == "" and app.camera.field_rect().has_point(event.position):
		app.camera.zoom_by(event.factor, event.position)
	elif event is InputEventPanGesture and not _selecting and app.hud.menu == "" and app.camera.field_rect().has_point(event.position):
		app.camera.drag(-event.delta * 24)


# Unlike a field drag, these gestures have no camera motion to consume
# the release. Drop capture even if the pointer comes back to the same control.
func _missile_drag(at: Vector2) -> bool:
	return (_pressed == "fire_silo" or (_pressed == "minimap" and _aim == "fire_silo")) \
			and _origin.distance_to(at) >= DRAG_DISTANCE


func _motion(event: InputEventMouseMotion, app) -> void:
	if not _button or app.hud.menu != "":
		return
	# PROTECT tolerates movement anywhere inside the same missile's button.
	if _missile_drag(event.position) or (_pressed.begins_with("shelter/") and app.hud.hit(event.position) != _pressed):
		reset()
	elif _laying:
		_laying.track(app.camera.to_world(event.position) if app.hud.hit(event.position) == "" else Vector2(-1, -1))
	elif _pressed == "minimap" and not _aim:
		app.camera.focus(app.map_point(event.position))
	elif _pressed == "":
		if not _dragging and _origin.distance_to(event.position) < DRAG_DISTANCE:
			return
		if _selecting:
			_marquee(event.position, app)
			return
		app.camera.drag(event.relative if _dragging else event.position - _origin)
		_dragging = true
		_velocity = event.velocity
		_last_motion = Time.get_ticks_msec()


func _marquee(at: Vector2, app) -> void:
	if not _dragging:
		# Stop any residual glide once the pointer is anchoring a selection.
		app.camera.drag(Vector2.ZERO)
		_dragging = true
	var rect := Rect2(_origin, at - _origin).abs()
	rect.size = rect.size.max(Vector2.ONE)
	app.orders.view.marquee = rect.intersection(app.camera.field_rect())


func _click(event: InputEventMouseButton, app) -> void:
	var at := event.position
	var key: String = app.hud.hit(at)
	var active: bool = app.hud.menu == ""
	var button := event.button_index
	if event.pressed:
		match button:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if active and key == "" and not _selecting:
					var step := 1.15 if button == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.15
					app.camera.zoom_by(pow(step, event.factor if event.factor else 1.0), at)
			MOUSE_BUTTON_RIGHT:
				if active:
					if _selecting:
						app.orders.view.marquee = Rect2()
						reset()
						return
					if app.orders.aiming():
						if app.orders is Commands:
							app.orders.disarm()
						else:
							app.orders.cancel()
						reset()
					elif app.orders is Commands and app.orders.at_desk(key not in ["", "minimap"]):
						app.action("cancel")
						reset()
					elif key == "minimap":
						app.orders.move(app.map_point(at))
					elif key == "":
						app.orders.move(app.camera.to_world(at))
			MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE:
				if _button:
					return
				# After a successful click the next missile may already occupy this button.
				var repeat := _sheltered and event.double_click and key.begins_with("shelter/")
				reset()
				if repeat:
					return
				_button = button
				_pressed = key
				_origin = at
				_append = event.shift_pressed
				_double = event.double_click
				if app.hud.menu == "survey" and key == "site" and button == MOUSE_BUTTON_LEFT:
					_survey = app.hud.survey
					_survey.hold(at)
				if active and app.orders is Commands:
					_early = app.orders.waiting_to_fire()
				_selecting = (active and key == "" and button == MOUSE_BUTTON_LEFT
					and app.camera.field_rect().has_point(at) and not event.alt_pressed
					and not app.orders.aiming())
				if active and key == "" and button == MOUSE_BUTTON_LEFT and not event.alt_pressed \
						and app.orders is Commands and app.camera.field_rect().has_point(at):
					var way: String = app.orders.grasp(event.shift_pressed)
					if way != "":
						_laying = app.orders
						_selecting = true
						app.camera.drag(Vector2.ZERO)
						_laying.hold_on(way, app.camera.to_world(at))
				if active and button == MOUSE_BUTTON_LEFT and key in ["", "minimap"] and app.orders is Commands:
					_strike = key == "" and app.orders.view.targeting
					_rally = key == "" and app.orders.view.rallying
					if app.orders.map_target() or key == "" and app.orders.view.aim != "":
						_aim = app.orders.view.aim
						_hack = app.orders.view.hack
				if active and key == "minimap" and not _aim:
					app.camera.focus(app.map_point(at))
	elif button == _button:
		var sheltered := false
		if _missile_drag(at):
			reset()
			return
		if _laying:
			if active and key == "" and app.camera.field_rect().has_point(at):
				_laying.click(app.camera.to_world(at), _append or event.shift_pressed)
		elif _selecting and active and (_dragging or _origin.distance_to(at) >= DRAG_DISTANCE):
			# Some window systems deliver a coalesced motion or only the release.
			_marquee(at, app)
			app.orders.select_area(_append or event.shift_pressed)
		elif active and _pressed == "" and not _dragging and _origin.distance_to(at) >= DRAG_DISTANCE:
			# A coalesced pan cannot double as a build, strike or field click.
			app.camera.drag(at - _origin)
		elif _dragging:
			if Time.get_ticks_msec() - _last_motion < 65:
				app.camera.release(_velocity)
		elif button == MOUSE_BUTTON_LEFT and key == _pressed:
			if _aim:
				# A loss, Escape or a different operation between press and
				# release must never turn this into a selection or camera jump.
				if active and _aim == app.orders.view.aim and is_same(_hack, app.orders.view.hack):
					var pos: Vector2 = app.map_point(at) if key == "minimap" else app.camera.to_world(at)
					if not _early or pos != app.orders.view.zero:
						app.orders.click(pos, _append or event.shift_pressed, _double,
							app.hud.map_rect.size if key == "minimap" else Vector2.ZERO)
			elif key == "" and active:
				if app.orders is Commands:
					if (not _strike or app.orders.view.targeting) and (not _rally or app.orders.view.rallying):
						app.orders.click(app.camera.to_world(at), _append or event.shift_pressed, _double)
				else:
					app.orders.click(app.camera.to_world(at), _append or event.shift_pressed)
			elif key != "minimap" and not (key == "fire_silo" and (_double or _early)):
				app.action(key)
				if key.begins_with("shelter/") and app.orders is Commands:
					sheltered = app.orders.shelter_spent
		reset()
		_sheltered = sheltered


func _key(event: InputEventKey, app) -> void:
	var key := event.keycode
	# A line can be turned and spread out while it is being laid.
	var line: bool = _laying and _laying.view.laying == "line"
	if app.hud.menu == "" and app.orders is Commands and app.orders.view.placing != "" and (line or not _laying):
		if event.alt_pressed and key in [KEY_Z, KEY_X]:
			app.orders.widen(1 if key == KEY_Z else -1)
			return
		if line and key in [KEY_BRACKETLEFT, KEY_BRACKETRIGHT]:
			app.orders.turn(1 if key == KEY_BRACKETRIGHT else -1)
			return
	if _laying or (_selecting and _dragging):
		if key == KEY_P and app.orders is Commands:
			app.action("pause")
		elif key == KEY_ESCAPE:
			app.orders.view.marquee = Rect2()
			reset()
		return
	if key == KEY_F11:
		var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
		return
	if app.hud.menu != "":
		if app.hud.menu == "survey" and key in [KEY_BRACKETLEFT, KEY_BRACKETRIGHT]:
			app.hud.survey.turn(1 if key == KEY_BRACKETRIGHT else -1)
			return
		if key == KEY_ESCAPE or MENU_KEYS.get(key, "") == app.hud.menu:
			app.action("back")
		return
	if app.orders is Commands:
		if key in [KEY_ENTER, KEY_KP_ENTER]:
			if not _button:
				var order: String = app.orders.strategic_key()
				if order:
					app.action(order)
			return
		if key == KEY_TAB:
			app.orders.cycle()
			return
		if key == KEY_J and app.orders.unload_shortcut():
			app.action("unload")
			return
		if SKIRMISH_KEYS.has(key):
			app.action(SKIRMISH_KEYS[key])
			return
		if key == KEY_U:
			app.action("refit" if not app.orders.view.army.is_empty() else "upgrade")
			return
		if key >= KEY_1 and key <= KEY_9:
			if event.ctrl_pressed or event.alt_pressed:
				app.orders.group(key - KEY_1 + 1, event.ctrl_pressed)
			elif event.shift_pressed and app.orders.view.placing == "":
				app.action(app.hud.console.group_key(key - KEY_1))
			else:
				app.action(app.hud.shortcut(key - KEY_1))
			return
	match key:
		KEY_ESCAPE:
			reset()
			if app.orders is Commands and (app.orders.map_target() or app.orders.view.aim == "patrol"):
				app.action("cancel")
			elif app.camera.inspecting:
				app.action("inspect")
			else:
				app.action("cancel" if app.orders.busy() else "pause")
		KEY_SPACE: app.action("primary")
		KEY_P: app.action("pause")
		KEY_N: app.action("survey")
		KEY_M: app.action("mute")
		KEY_E: app.action("extensions")
		KEY_F: app.action("speed")
		KEY_H, KEY_SLASH, KEY_F1: app.action("help")
		KEY_HOME, KEY_0: app.action("home")
		KEY_PLUS, KEY_EQUAL, KEY_KP_ADD: app.action("in")
		KEY_MINUS, KEY_KP_SUBTRACT: app.action("out")
		KEY_T: app.action("tank")
		KEY_I: app.action("inspect")
		KEY_U:
			if app.orders.view.selected >= 0 or not app.orders.view.sites.is_empty():
				app.action("upgrade")
			elif app.game.no_rush:
				app.action("refit")
		KEY_G: app.action("army")
		KEY_B: app.action("works")
		KEY_C:
			if app.game.no_rush:
				app.action("economy")
		KEY_O, KEY_L:
			if app.game.no_rush:
				reset()
				app.action("directives" if key == KEY_O else "auto/plan")
		KEY_Q: app.camera.orbit(-1)
		KEY_R: app.camera.orbit(1)
		KEY_BRACKETLEFT: app.action("prev")
		KEY_BRACKETRIGHT: app.action("next")
		_:
			if key >= KEY_1 and key <= KEY_6:
				app.action(app.hud.shortcut(key - KEY_1))
