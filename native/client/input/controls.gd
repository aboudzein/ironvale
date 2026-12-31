extends RefCounted
## Pointer capture keeps drags separate from building placement and HUD clicks.
const DRAG_DISTANCE := 5.0
var _button := 0
var _pressed := ""
var _origin := Vector2.ZERO
var _dragging := false
var _velocity := Vector2.ZERO
var _last_motion := 0


func reset() -> void:
	_button = 0
	_dragging = false
	_pressed = ""
	_velocity = Vector2.ZERO


func direction() -> Vector2:
	return Vector2(
		int(Input.is_physical_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) -
		int(Input.is_physical_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)),
		int(Input.is_physical_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)) -
		int(Input.is_physical_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP))
	)


func handle(event: InputEvent, app) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		_key(event, app)
	elif event is InputEventMouse:
		app.hud.pointer = event.position
		if event is InputEventMouseMotion:
			_motion(event, app)
		elif event is InputEventMouseButton:
			_click(event, app)
	elif event is InputEventMagnifyGesture and app.hud.menu == "":
		app.camera.zoom_by(event.factor, event.position)
	elif event is InputEventPanGesture and app.hud.menu == "":
		app.camera.drag(-event.delta * 24)


func _motion(event: InputEventMouseMotion, app) -> void:
	if not _button or app.hud.menu != "":
		return
	if _pressed == "minimap":
		app.camera.focus(app.map_point(event.position))
	elif _pressed == "":
		if not _dragging and _origin.distance_to(event.position) < DRAG_DISTANCE:
			return
		app.camera.drag(event.relative if _dragging else event.position - _origin)
		_dragging = true
		_velocity = event.velocity
		_last_motion = Time.get_ticks_msec()


func _click(event: InputEventMouseButton, app) -> void:
	var at := event.position
	var key: String = app.hud.hit(at)
	var active: bool = app.hud.menu == ""
	var button := event.button_index
	if event.pressed:
		match button:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if active and key == "":
					var step := 1.15 if button == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.15
					app.camera.zoom_by(pow(step, event.factor if event.factor else 1.0), at)
			MOUSE_BUTTON_RIGHT:
				if active:
					if app.orders.view.placing != "" or app.orders.view.targeting:
						app.orders.cancel()
					elif key == "minimap":
						app.orders.move(app.map_point(at))
					elif key == "":
						app.orders.move(app.camera.to_world(at))
			MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE:
				reset()
				_button = button
				_pressed = key
				_origin = at
				if active and key == "minimap":
					app.camera.focus(app.map_point(at))
	elif button == _button:
		if _dragging:
			if Time.get_ticks_msec() - _last_motion < 65:
				app.camera.release(_velocity)
		elif button == MOUSE_BUTTON_LEFT and key == _pressed:
			if key == "" and active:
				app.orders.click(app.camera.to_world(at), event.shift_pressed)
			elif key != "minimap":
				app.action(key)
		reset()


func _key(event: InputEventKey, app) -> void:
	var key := event.keycode
	if key == KEY_F11:
		var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
		return
	if app.hud.menu != "":
		if key == KEY_ESCAPE or (key == KEY_P and app.hud.menu == "pause") or (key == KEY_E and app.hud.menu == "extensions"):
			app.action("back")
		return
	match key:
		KEY_ESCAPE: app.action("cancel" if app.orders.busy() else "pause")
		KEY_SPACE: app.action("primary")
		KEY_P: app.action("pause")
		KEY_M: app.action("mute")
		KEY_E: app.action("extensions")
		KEY_F: app.action("speed")
		KEY_H, KEY_SLASH, KEY_F1: app.action("help")
		KEY_HOME, KEY_0: app.action("home")
		KEY_PLUS, KEY_EQUAL, KEY_KP_ADD: app.action("in")
		KEY_MINUS, KEY_KP_SUBTRACT: app.action("out")
		KEY_T: app.action("tank")
		KEY_BRACKETLEFT: app.action("prev")
		KEY_BRACKETRIGHT: app.action("next")
		_:
			if key >= KEY_1 and key <= KEY_6:
				var index: int = app.hud.page * app.hud.PER_PAGE + key - KEY_1
				if index < app.hud.kinds.size():
					app.action("build/" + app.hud.kinds[index])
