extends SceneTree
## Exercise the real scene and input path without touching the player's preferences.
const Main = preload("res://app/main.tscn")
const Extensions = preload("res://kernel/extensions.gd")
const Terrain = preload("res://game/terrain.gd")
const Camera = preload("res://client/input/camera.gd")
var _passes := 0
var _failures := 0
var app


func _check(ok: bool, reason: String) -> void:
	if ok:
		_passes += 1
	else:
		_failures += 1
		push_error(reason)


func _key(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	app._input(event)


func _button(point: Vector2, pressed: bool, button := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.position = point
	event.pressed = pressed
	app._input(event)


func _click(point: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	_button(point, true, button)
	_button(point, false, button)


func _camera() -> void:
	var cam := Camera.new()
	var screen := Vector2(1600, 900)
	var here := Vector2(562, 340)
	var start := cam.to_world(here)
	cam.zoom_by(1.4, here)
	for i in 90:
		cam.advance(1.0 / 60, screen, Vector2.ZERO)
	_check(cam.to_screen(start).distance_to(here) < 0.1, "Mouse zoom lost its pivot")
	cam.drag(Vector2(12000, 9000))
	cam.release(Vector2(800, 400))
	cam.advance(0.06, screen, Vector2.ZERO)
	_check(cam.to_world(Vector2.ZERO).length() < 0.01, "Camera left the world")
	cam.home()
	for i in 90:
		cam.advance(1.0 / 60, screen, Vector2.ZERO)
	_check(cam.center.distance_to(Terrain.START[0]) < 0.1, "Home did not find HQ")
	cam.advance(0.1, Vector2(4200, 1200), Vector2.RIGHT)
	_check(cam.zoom >= cam.scale_min(), "Wide window exposed the edge of the map")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_camera()
	var scratch := DirAccess.create_temp("ironvale_client")
	if not scratch:
		quit(1)
		return
	var path := scratch.get_current_dir()
	app = Main.instantiate()
	app.extensions = Extensions.new("res://extensions", path.path_join("packs"), path.path_join("prefs.json"))
	root.add_child(app)
	await process_frame
	await process_frame
	var hud = app.hud
	_check(hud.game == app.game and hud.menu == "", "The game should open on a live battlefield")
	_check(app.modules.errors.is_empty(), "Source module failed to load")
	_check(hud.sound_available == ResourceLoader.exists("res://modules/sound/module.gd"), "Audio controls do not match the build")
	_check(hud.hit(hud.map_rect.get_center()) == "minimap", "Minimap hit region missing")
	_check(not hud.marker_positions.is_empty() == ResourceLoader.exists("res://modules/threats/module.gd"), "Threat marker hook mismatch")
	var start: Vector2 = app.camera.center
	_key(KEY_1)
	_check(app.orders.view.placing == "cannon", "Hotkey did not select a cannon")
	var pos := Vector2(500, 450)
	_button(pos, true)
	var drag := InputEventMouseMotion.new()
	drag.position = pos + Vector2(60, 15)
	drag.relative = drag.position - pos
	app._input(drag)
	_button(drag.position, false)
	_check(app.camera.center != start and app.game.buildings.size() == 5, "Camera drag placed a tower")
	_click(app.camera.to_screen(Vector2(1750, 1170)))
	_check(app.game.buildings.size() == 6 and app.game.credits == 700, "Building was not placed")
	_click(app.camera.to_screen(Vector2(1750, 1160)))
	_check(app.orders.view.selected == 5, "Building selection failed")
	app.action("upgrade")
	_check(app.game.buildings.back().level == 2, "Upgrade failed")
	app.action("sell")
	_check(app.game.buildings.size() == 5 and not app.orders.busy(), "Selling left a stale selection")
	_click(app.camera.to_screen(Terrain.SUPPLIES[0]), MOUSE_BUTTON_RIGHT)
	_check(app.game.tank.moving, "Tank order failed")
	_key(KEY_P)
	var tank: Vector2 = app.game.tank.pos
	app._process(0.1)
	_key(KEY_SPACE)
	_check(hud.menu == "pause" and app.game.phase == "prep" and app.game.tank.pos == tank, "Pause leaked an order or a simulation tick")
	app.action("extensions")
	app.action("rescan")
	if app.game.catalog.has("longbow.battery"):
		app.action("toggle/longbow")
		_check(not app.extensions.structures().has("longbow.battery") and app.game.catalog.has("longbow.battery"), "Toggle changed the active mission")
	_key(KEY_ESCAPE)
	_check(hud.menu == "pause", "Extensions did not return to pause")
	app.action("restart")
	app.action("new")
	await process_frame
	await process_frame
	_check(hud.menu == "" and not app.game.catalog.has("longbow.battery"), "New game failed to apply preferences")
	_check(app.game.credits == 850 and app.game.tank.pos == Terrain.TANK_START, "Restart did not reset the mission")
	_key(KEY_SPACE)
	_key(KEY_F)
	_check(app.game.phase == "combat" and hud.speed == 2, "Start or speed input failed")
	_key(KEY_SPACE)
	_click(app.camera.anchor())
	_check(not app.game.strike_ready and not app.orders.view.targeting, "Strike should use its charge")
	app.game.update(120)
	app._process(0.05)
	_check(app.game.wave == 2 and hud.alert.contains("01") and app.game.events.is_empty(), "Incorrect wave clear notification")
	for i in 12:
		if app.game.phase == "lost":
			break
		_key(KEY_SPACE)
		app.game.update(120)
		app._process(0.05)
	_key(KEY_ESCAPE)
	_check(app.game.phase == "lost" and hud.menu == "lost", "A finished mission should stay on results")
	app.action("new")
	_check(app.game.wave == 1 and hud.menu == "", "Play again failed")
	app.free()
	_check(not has_group("ironvale_audio") and not has_group("ironvale_markers"), "Left module nodes attached")
	print("Ironvale client: %d passed, %d failed" % [_passes, _failures])
	quit(1 if _failures else 0)
