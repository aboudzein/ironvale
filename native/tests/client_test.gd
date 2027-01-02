extends SceneTree
## Exercise the real scene and input path without touching the player's preferences.
const Shroud = preload("res://client/world/shroud.gd")
const Recon = preload("res://game/recon.gd")
const Maps = preload("res://kernel/maps.gd")
const Store = preload("res://app/city_store.gd")
const Main = preload("res://app/main.tscn")
const Extensions = preload("res://kernel/extensions.gd")
const Loudness = preload("res://app/loudness.gd")
const ThreatReadout = preload("res://client/world/threat_readout.gd")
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
	_check(cam.anchor() == Vector2(642,450), "Unobstructed map should fill the left of the viewport")
	for step in 8:
		cam.orbit(1)
		for i in 52:
			cam.advance(1.0/60, screen, Vector2.ZERO)
		var world := Vector2(1720, 911)
		_check(cam.to_world(cam.to_screen(world)).distance_to(world) < 0.01, "Rotated pick missed the terrain")
	_check(absf(cam.yaw) < 0.001, "Full circle did not return north")
	cam.advance(0.1, Vector2(4200, 1200), Vector2.RIGHT)
	_check(cam.zoom >= cam.scale_min(), "Wide window exposed the edge of the map")


func _initialize() -> void:
	_run.call_deferred()


# A picture nobody looks at heats a laptop for nothing. The pause menu is open.
func _pace() -> void:
	var wish: int = app._playing
	app._playing = 90
	app._process(0.0)
	_check(Engine.max_fps == app.RESTING, "A menu draws fewer pictures than a battle")
	app._resume_play()
	app._process(0.0)
	_check(Engine.max_fps == 90, "Play as smoothly as the player has asked for")
	app.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	app._process(0.0)
	_check(Engine.max_fps == app.AWAY and app.hud.menu == "", "A ceasefire goes on behind another window, drawn rarely")
	app.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	app._warming = true
	_check(app._pace() == 0, "Nothing holds the curtain back")
	app._warming = false
	app._playing = wish
	app.action("pause")
	app._process(0.0)
	_check(app.hud.menu == "pause" and Engine.max_fps == app.RESTING, "Back in the menu")
	Engine.max_fps = 0


func _fog_texture() -> void:
	var fog := Shroud.new()
	root.add_child(fog)
	var intel := Recon.new()
	var camera := Camera.new()
	for step in 6:
		var point := Vector2(450 + step * 150, 555)
		if step == 0 or step == 5:
			intel.rebuild([], [], point)
		else:
			intel.scout(point)
		if step == 2:
			continue  # Skip one frame like the client at triple speed.
		fog.present(intel, camera)
		var correct := true
		for i in intel.coverage.size():
			if fog._pixels[4 * i + 3] != intel.coverage[i]:
				correct = false
				break
		_check(correct, "Fog texture diverged from sight at step %d" % step)
	fog.free()


class MenuText extends "res://client/ui/skin.gd":
	var labels := []

	func label(text: String, _x: float, _y: float, _px := 20, _color := WHITE, _w := -1.0,
			_align := HORIZONTAL_ALIGNMENT_LEFT, _font: Font = DISPLAY) -> void:
		labels.append(text)

	func tab(_key: String, _r: Rect2, _text: String, _active: bool, _px := 17) -> void:
		pass


func _pack_names() -> void:
	const Screens = preload("res://client/ui/screens.gd")
	var pack := {"structures": {}}
	var font: Font = app.hud.BODY
	_check(Screens._pack_rows(pack, font)[0].lines.is_empty(), "A pack of tips has no building list")
	var wanted := []
	for i in 16:
		var title := "Watchtower model %02d" % i
		pack.structures[i] = {"name": title}
		wanted.append(title)
	var shown := []
	var buttons := 0
	for row in Screens._pack_rows(pack, font):
		buttons += int(row.first)
		_check(row.lines.size() <= (1 if row.first else 3), "Leave room for the description")
		for line in row.lines:
			_check(font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x <= 605, "Keep building names clear of the switch")
			shown.append_array(line.trim_prefix("Buildings   •   ").split(", "))
	_check(buttons == 1 and shown == wanted, "Every building appears once, with one switch for the whole pack")


func _display() -> void:
	var hud = app.hud
	_check(not hud.smooth and hud.camera_shake and not app.Wear.still, "Use Cool and camera shake on first start")
	_click_action("frame_rate")
	_click_action("camera_shake")
	_check(hud.smooth and not hud.camera_shake and app.Wear.still and hud.display_saved, "Change both switches on the title screen")
	hud.smooth = false
	hud.camera_shake = true
	app.Wear.still = false
	app._read_display()
	_check(hud.smooth and not hud.camera_shake and app.Wear.still, "Remember both choices across starts")
	var wish: int = app._playing
	app._playing = 60
	app._refresh = 144
	app._check_screen_at = Time.get_ticks_msec() + 1000
	_check(app._pace() == 144, "Smooth follows the monitor")
	app._playing = 0
	_check(app._pace() == 0, "Keep an explicit uncapped run")
	app._playing = wish
	for broken in ["{", "[]", '{"smooth":true}', '{"smooth":true,"camera_shake":0}', " ".repeat(513)]:
		var file := FileAccess.open(app.display_path, FileAccess.WRITE)
		file.store_string(broken)
		file.close()
		hud.smooth = true
		hud.camera_shake = false
		app._read_display()
		_check(not hud.smooth and hud.camera_shake and not app.Wear.still, "Use both defaults after damaged display settings")
	var path: String = app.display_path
	app.display_path = path.path_join("missing/display.json")
	_click_action("frame_rate")
	_check(hud.smooth and not hud.display_saved, "An unwritable file leaves the new choice working for this session")
	app.display_path = path
	_click_action("frame_rate")
	_check(not hud.smooth and hud.display_saved, "A successful save clears the warning")


func _run() -> void:
	_camera()
	_fog_texture()
	var scratch := DirAccess.create_temp("ironvale_client")
	if not scratch:
		quit(1)
		return
	var path := scratch.get_current_dir()
	app = Main.instantiate()
	app.display_path = path.path_join("display.json")
	app.maps = Maps.new("res://maps", path.path_join("maps"))
	app.cities = Store.new(path.path_join("test-city.iv"))
	app.extensions = Extensions.new("res://extensions", path.path_join("packs"), path.path_join("prefs.json"))
	app.loudness = Loudness.new(path.path_join("sound.json"))
	root.add_child(app)
	await process_frame
	await process_frame
	var hud = app.hud
	_check(hud.game == app.game and hud.menu == "title" and hud.at_title and not hud.has_save, "Missing fresh title screen")
	_display()
	_pack_names()
	_click_action("load")
	await _drawn()
	_check(hud.menu == "load" and hud.slots.size() == 5 and not hud.slots[0].occupied, "No empty save browser")
	_key(KEY_ESCAPE)
	await _drawn()
	_click_action("extensions")
	await _drawn()
	_check(not hud.regions.any(func(region): return region[1] == "restart"), "Title packs offered to restart a backdrop")
	_key(KEY_ESCAPE)
	await _drawn()
	await _sound_page(path.path_join("sound.json"))
	_click_action("survey")
	await _drawn()
	_check(hud.menu == "survey" and Terrain.current.id == "highland-reach", "New Game should offer the large battlefield")
	_check(hud.survey.skirmish, "Skirmish should be the first choice for a new game")
	var copy := MenuText.new()
	hud.survey._rival_size(copy, 0, 0)
	_check("limit for the whole match" in copy.labels, "New Game must explain that the limit lasts through the war")
	copy.free()
	_click_action("no_rush")
	await _drawn()
	_click_action("outpost")
	await _drawn()
	_check(hud.menu == "" and not hud.at_title and app.game.credits == 850, "New Game did not start a fresh city")
	_check(app.modules.errors.is_empty(), "Source module failed to load")
	_check(hud.sound_available == ResourceLoader.exists("res://modules/sound/module.gd"), "Audio controls do not match the build")
	_check(hud.hit(hud.map_rect.get_center()) == "minimap", "Minimap hit region missing")
	_check(hud.marker_positions.is_empty(), "A marker disclosed a hidden enemy")
	_check(hud.hit(Vector2(440,870)) == "" and hud.hit(Vector2(810,25)) == "", "Old horizontal HUD still blocks the battlefield")
	_check(hud.map_rect.position.x >= app.camera.field_rect().end.x, "Radar is outside the right-hand panel")
	_check(app.world is Node3D and app.world.lens.is_current(), "No active 3D world")
	_check(app.world.shroud.texture != null and hud.fog_texture == app.world.shroud.texture, "World and radar do not share sight data")
	_check(app.controls.edge_motion(Vector2(1,300),app.camera.field_rect(),hud.size) == Vector2.LEFT, "Left edge did not scroll")
	_check(app.controls.edge_motion(hud.map_rect.get_center(),app.camera.field_rect(),hud.size) == Vector2.ZERO, "Radar should block edge motion")
	_check(Terrain.current.id == "highland-reach" and Terrain.WORLD == Vector2(11520, 7680), "App launched on the small battlefield")
	_check(app.camera.zoom < 0.8 and app.game.intel.visible(Terrain.START[0] + Vector2(1100,0)), "Opening view has no room to expand")
	_check(not app.game.intel.known(Terrain.current.starts[0]), "Large map revealed a remote base")
	_click_action("defense")
	await _drawn()
	_click_action("build/barrage")
	_check(app.orders.view.placing == "barrage", "Rocket Rack card did not arm placement")
	_click_action("next")
	await _drawn()
	for kind in ["gatling", "mortar", "shield", "radar"]:
		_click_action("build/" + kind)
		_check(app.orders.view.placing == kind, "Missing second-page card for " + kind)
	_key(KEY_ESCAPE)
	await _drawn()
	# The placement and camera fixtures below exercise the original village.
	_key(KEY_N)
	await _drawn()
	_click_action("map_prev")
	await _drawn()
	_click_action("outpost")
	await _drawn()
	_check(Terrain.current.id == "twin-lakes", "Original outpost unavailable")
	_threats()
	await _city(hud)
	_key(KEY_Q)
	for i in 12:
		app._process(0.08)
	_check(absf(app.camera.yaw + PI/4.0) < 0.001, "Camera orbit shortcut failed")
	var pick := Vector2(1700,1270)
	var projection: Vector2 = app.world.lens.unproject_position(Camera.ground(pick))
	_check(projection.distance_to(app.camera.to_screen(pick)) < 0.5, "Physical camera diverged from projected orders")
	_click(app.camera.to_screen(Terrain.START[0], 0.65))
	_check(app.orders.view.selected == 0, "Could not select a roof at a rotated angle")
	_key(KEY_ESCAPE)
	app.camera.focus(Vector2(2900,1500))
	for i in 14:
		app._process(0.08)
	await process_frame
	await process_frame
	_check(hud.marker_positions.values().has(Terrain.START[0]) == ResourceLoader.exists("res://modules/threats/module.gd"), "Off-screen HQ marker hook mismatch")
	_key(KEY_HOME)
	for i in 14:
		app._process(0.08)
	await process_frame
	await process_frame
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
	await _drawn()
	_click_action("frame_rate")
	_click_action("camera_shake")
	_check(hud.smooth and not hud.camera_shake and app._pace() == app.RESTING, "Pause offers both switches and still rests")
	_pace()
	_click_action("frame_rate")
	_click_action("camera_shake")
	_check(not hud.smooth and hud.camera_shake and not app.Wear.still, "Switch back to Cool with camera shake")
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
	var original = app.game
	_key(KEY_N)
	await process_frame
	await process_frame
	_check(hud.menu == "survey" and not app.world.shroud.visible, "Missing full map deployment view")
	_click(hud.survey.camera.to_screen(Terrain.FRONTS[0]))
	_check(not hud.survey.ready(), "Choosing an enemy approach should not discard the skirmish")
	_key(KEY_ESCAPE)
	await process_frame
	await process_frame
	_check(hud.menu == "" and app.game == original and app.world.shroud.visible, "Cancelling deployment changed the active game")
	app.action("survey")
	await process_frame
	await process_frame
	var chosen := Vector2(2200,1250)
	_click(hud.survey.camera.to_screen(chosen))
	_check(hud.survey.ready() and app.game == original, "Selecting a site must wait for confirmation")
	app.action("deploy")
	await process_frame
	await process_frame
	_check(app.game.buildings[0].pos.distance_to(chosen) < 0.01 and app.game.credits == 1800, "New skirmish used the wrong HQ")
	_key(KEY_HOME)
	_check(app.camera.headquarters.distance_to(chosen) < 0.01, "Home still uses the original coordinates")
	await _maps(path)
	await _standing_orders()
	await _session()
	app.free()
	_check(not has_group("ironvale_audio") and not has_group("ironvale_music") and not has_group("ironvale_markers"), "Left module nodes attached")
	print("Ironvale client: %d passed, %d failed" % [_passes, _failures])
	quit(1 if _failures else 0)


## What a module is told of the screen and the sliders.
class Ear extends Node:
	var heard := []

	func on_event(event: String, payload: Dictionary) -> void:
		if event in ["menu", "volume", "mute"]:
			heard.append([event, payload])


func _sound_page(file: String) -> void:
	var hud = app.hud
	var ear := Ear.new()
	app.modules._instances.append(ear)
	_check(hud.music_available == ResourceLoader.exists("res://modules/music/module.gd"), "The music slider does not match the build")
	_click_action("audio")
	await _drawn()
	_check(hud.menu == "audio" and ear.heard.any(func(h): return h == ["menu", {"page": "audio", "title": true}]), "Modules are not told about the open page")
	for row: Array in [["music", hud.music_available], ["effects", hud.sound_available]]:
		var key := "volume/%s/3" % row[0]
		_check(hud.regions.any(func(region): return region[1] == key) == row[1], "A slider for %s needs something to play them" % row[0])
		if not row[1]:
			continue
		_click_action(key)
		await _drawn()
		_check(is_equal_approx(hud.volumes[row[0]], 0.3) and ear.heard[-1][0] == "volume" and ear.heard[-1][1] == hud.volumes, "A step sets the volume of the %s" % row[0])
		_click_action("volume/%s/2" % row[0])
		await _drawn()
		_check(is_equal_approx(hud.volumes[row[0]], 0.2), "Minus takes one step")
		var again := Loudness.new(file)
		again.restore()
		_check(is_equal_approx(again.volumes[row[0]], 0.2), "The %s are as loud as ever after a restart" % row[0])
	if hud.music_available:
		_click_action("credits")
		await _drawn()
		_check(hud.menu == "credits", "The musicians are not named")
		_key(KEY_ESCAPE)
		await _drawn()
	_key(KEY_ESCAPE)
	await _drawn()
	_check(hud.menu == "title" and ear.heard[-1] == ["menu", {"page": "title", "title": true}], "The sound page does not lead back")
	app.modules._instances.erase(ear)
	ear.free()
	var broken := FileAccess.open(file, FileAccess.WRITE)
	broken.store_string('{"music": "loud", "effects": 7, "horn": 1}')
	broken.close()
	var fresh := Loudness.new(file)
	fresh.restore()
	_check(fresh.volumes == {"music": 0.8, "effects": 1.0}, "A damaged file must not change more than it can")


func _session() -> void:
	_key(KEY_SPACE)
	await _drawn()
	_key(KEY_P)
	await _drawn()
	_click_action("save")
	await _drawn()
	_click_action("slot/3")
	await _drawn()
	_check(app.cities.list_slots()[3].phase == "combat" and app.hud.menu == "", "Save through the pause screen mid-wave")
	_key(KEY_P)
	await _drawn()
	_click_action("title")
	await _drawn()
	_check(app.hud.menu == "leave", "Leaving a session needs confirmation")
	_click_action("leave_ok")
	await _drawn()
	_check(app.hud.menu == "title" and app.hud.has_save, "Return to Main Menu lost save slots")
	_click_action("continue")
	await _drawn()
	_check(not app.game.no_rush and app.game.phase == "combat" and app.hud.menu == "", "Continue failed to resume the most recent game")


func _drawn() -> void:
	await process_frame
	await process_frame


func _click_action(key: String) -> void:
	for area in app.hud.regions:
		if area[1] == key:
			_click(area[0].get_center())
			return
	_check(false, "Missing button " + key)


func _threats() -> void:
	var g = app.game
	_check(g.build("radar", Vector2(1500, 1300)) == "", "Could not set up radar")
	var view: Dictionary = app.orders.view.duplicate(true)
	var unit := {"kind": "tank", "pos": Vector2(400, 1280), "action": "aim", "target": g.buildings[1].pos}
	g.enemies.append(unit)
	view.pointer = unit.pos
	_check(g.detected(unit.pos) and ThreatReadout.pick(g, app.camera, view).is_empty(), "Radar revealed a hostile order")
	unit.pos = Vector2(1430, 1260)
	view.pointer = unit.pos
	_check(ThreatReadout.pick(g, app.camera, view) == unit, "Visible tank missing from hover readout")
	_check(ThreatReadout.describe(g, unit) == "Targeting Cannon", "Target name missing from readout")
	view.targeting = true
	_check(ThreatReadout.pick(g, app.camera, view).is_empty(), "Hover card covered an airstrike")
	g.enemies.clear()
	_check(g.sell(5) == "", "Could not retire test radar")
	g.credits = 850
	g.events.clear()


func _city(hud) -> void:
	_check(app.game.no_rush and app.game.enemies.is_empty(), "No Rush did not get a peaceful start")
	_check(hud.kinds.slice(0,4) == ["power","refinery","district","factory"], "Missing city buildings")
	var truck: Dictionary = app.game.hauling.trucks[Terrain.START[4]]
	_click(app.camera.to_screen(truck.pos, 0.25))
	await _drawn()
	_check(app.orders.view.harvester and app.orders.view.selected == 4, "Truck did not open its refinery panel")
	_click_action("inspect")
	_check(app.camera.inspecting, "Harvester follow button did not inspect the truck")
	_key(KEY_ESCAPE)
	_check(not app.camera.inspecting and app.orders.view.harvester, "Follow should return to the selected harvester")
	_click_action("build/factory")
	_click(app.camera.to_screen(Vector2(1550,1440)))
	await _drawn()
	_check(app.game.buildings.size() == 6 and app.orders.view.selected == 5, "Clicking Works did not open its production line")
	_click_action("train/scout")
	_key(KEY_1)
	_check(app.game.industry.queue_for(Vector2(1550,1440)).size() == 2, "Production shortcuts did not queue")
	await _drawn()
	_click_action("cancel_job")
	_check(app.game.credits == 360, "Undo last failed to refund the newest vehicle")
	_key(KEY_C)
	await _drawn()
	var progress: float = app.game.industry.progress(Vector2(1550,1440))
	app._process(0.1)
	_check(hud.menu == "economy" and progress == app.game.industry.progress(Vector2(1550,1440)), "Ledger did not pause the line")
	_key(KEY_C)
	_key(KEY_P)
	await _drawn()
	_click_action("save")
	await _drawn()
	_click_action("slot/0")
	_check(app.cities.exists() and hud.menu == "", "Save city did not resume gameplay")
	await _drawn()
	app.game.update(6)
	app._process(0.015)
	_check(app.game.army.units.size() == 1, "Factory did not deploy scout")
	_key(KEY_G)
	_check(app.orders.view.army == [-2], "Select army failed")
	_click(app.camera.to_screen(Vector2(1760,1550)), MOUSE_BUTTON_RIGHT)
	_check(app.game.army.units[0].moving, "Right-click did not issue a squad order")
	_key(KEY_ESCAPE)
	var center: Vector2 = app.camera.to_screen(app.game.army.units[0].pos)
	_click(center)
	_check(app.orders.view.army == [-2], "Couldn't select vehicle on the field")
	var destination: Vector2 = app.game.army.units[0].destination
	_click(app.camera.to_screen(Vector2(1910, 1070)))
	_check(not app.orders.busy() and app.game.army.units[0].moving and app.game.army.units[0].destination == destination,
			"Left-click on the battlefield should deselect without changing the scout's route")
	_button(center-Vector2(75,75),true)
	var box := InputEventMouseMotion.new()
	box.position = center+Vector2(75,75)
	box.relative = Vector2(150,150)
	app._input(box)
	_button(box.position,false)
	_check(app.orders.view.army == [-2] and not app.orders.view.marquee.has_area(), "Box selection failed")
	_key(KEY_I)
	for frame in 12:
		app._process(0.08)
	_check(app.camera.inspecting and app.camera.zoom > 4, "Inspect did not move close to the scout")
	_key(KEY_U)
	app._process(0.08)
	_check(app.game.army.units[0].refitting and app.world._models[-2].has("service"), "Refit order did not start the service rig")
	_key(KEY_P)
	var progress_before: float = app.game.army.units[0].refit_progress
	app._process(0.1)
	_check(progress_before == app.game.army.units[0].refit_progress, "Pause advanced a refit")
	_key(KEY_P)
	_key(KEY_ESCAPE)
	_check(not app.camera.inspecting, "Escape should release inspection")
	for frame in 48:
		app._process(0.10)
	_check(app.world._models[-2].level == 2 and not app.world._models[-2].has("service"), "Refit did not reveal the new scout")
	_key(KEY_HOME)
	for frame in 20:
		app._process(0.1)
	await _drawn()
	var a: Vector2 = app.camera.to_screen(app.game.army.units[0].pos)
	var b: Vector2 = app.camera.to_screen(app.game.tank.pos)
	_button(a.min(b) - Vector2(42,45), true)
	box.position = a.max(b) + Vector2(42,45)
	app._input(box)
	await _drawn()
	_check(app.orders.view.marquee.has_area() and app.world._overlay._view.marquee.has_area(), "Marquee never reached the visible overlay")
	_button(box.position, false)
	await _drawn()
	_check(app.orders.view.tank_selected and app.orders.view.army == [-2], "Vanguard and the scout were not grouped")
	_button(app.camera.to_screen(Vector2(2025,1065)), true)
	_button(app.camera.to_screen(Vector2(2260,1420)), false)
	await _drawn()
	_check(app.orders.view.sites.has(3) and app.orders.view.sites.has(4) and not app.orders.view.tank_selected, "Building-only box should select both structures")
	_key(KEY_P)
	await _drawn()
	_click_action("load")
	await _drawn()
	_click_action("slot/0")
	await _drawn()
	_click_action("restore_ok")
	await _drawn()
	_check(app.game.army.units.is_empty() and app.game.industry.queue_for(Vector2(1550,1440)).size() == 1, "Loading city lost the active factory job")
	_key(KEY_B)
	_check(app.orders.view.selected == 5, "Works shortcut did not find the saved factory")
	_key(KEY_P)
	await _drawn()
	_click_action("save")
	await _drawn()
	_click_action("slot/0")
	await _drawn()
	_check(hud.menu == "overwrite", "Save replaced existing progress without confirmation")
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE)
	_key(KEY_N)
	await _drawn()
	_click_action("classic")
	_click_action("outpost")
	await _drawn()
	_check(not app.game.no_rush and app.game.credits == 850 and not app.game.catalog.has("factory"), "Classic starting preset failed")


func _maps(path: String) -> void:
	var previous = app.game
	var original_camera: Vector2 = app.camera.center
	_key(KEY_N)
	await _drawn()
	_click_action("map_next")
	await _drawn()
	_check(Terrain.current.id == "highland-reach" and app.hud.survey.count == 2, "Survey did not preview the large map")
	_check(app.game == previous and app.camera.center == original_camera, "Browsing moved the live camera or replaced the mission")
	var lens: Camera3D = app.world.lens
	for corner in [Vector2.ZERO, Terrain.WORLD]:
		_check(lens.is_position_in_frustum(Camera.ground(corner.lerp(Terrain.WORLD/2, 0.01))), "Large map clipped by survey camera")
	_click_action("map_start")
	_check(app.hud.survey.ready() and app.hud.survey.site == Terrain.current.starts[0], "Suggested start did not snap")
	_key(KEY_ESCAPE)
	await _drawn()
	_check(Terrain.current.id == "twin-lakes" and app.game == previous and app.world._terrain.visible, "Cancel failed to restore the live terrain")
	_key(KEY_N)
	await _drawn()
	_click_action("map_next")
	await _drawn()
	_click_action("map_start")
	await _drawn()
	_click_action("deploy")
	await _drawn()
	_check(app.game != previous and app.game.buildings[0].pos == Terrain.current.starts[0], "Deployment ignored the selected large-map start")
	_check(app.world.shroud.texture.get_size() == Vector2(576,384), "Dynamic fog dimensions are wrong")
	_check(app.map_point(app.hud.map_rect.end) == Terrain.WORLD, "Radar does not cover the large map")
	_key(KEY_N)
	await _drawn()
	_click_action("map_import")
	await _drawn()
	_check(app._picker.visible, "Import button did not open the map chooser")
	app._picker.hide()
	var src := path.path_join("custom.json")
	var raw: Dictionary = Terrain.DEFAULT.data.duplicate(true)
	raw.id = "test-map"
	raw.name = "Custom fields"
	var file := FileAccess.open(src, FileAccess.WRITE)
	file.store_string(JSON.stringify(raw))
	file.close()
	app._picker.file_selected.emit(src)
	await _drawn()
	_check(Terrain.current.id == raw.id and app.hud.survey.count == 3, "Import did not select the new map")
	app._import_map(src)
	_check(not app.hud.survey.message.is_empty() and app.game.buildings[0].pos.x == 2320, "Duplicate import did not leave the current mission intact")
	_click_action("no_rush")
	_click_action("outpost")
	await _drawn()
	_check(app.cities.save(app.game), "Could not save an imported map")
	var custom := Terrain.current
	_key(KEY_N)
	await _drawn()
	_click_action("map_next")
	await _drawn()
	_click_action("outpost")
	await _drawn()
	var live := Terrain.current
	var target := path.path_join("maps/test-map.json")
	file = FileAccess.open(target, FileAccess.WRITE)
	raw.name = "Changed fields"
	file.store_string(JSON.stringify(raw))
	file.close()
	_check(not app.cities.resume({}, app.maps) and Terrain.current == live, "Changed map should not silently load")
	DirAccess.remove_absolute(target)
	_check(not app.cities.resume({}, app.maps) and Terrain.current == live, "Missing map should leave the game untouched")
	_check(app.maps.install(src).is_empty(), "Could not reinstall a map")
	app.action("restore_ok")
	await _drawn()
	_check(Terrain.current.digest == custom.digest and app.game.buildings[0].pos == Terrain.START[0], "Restoring city did not switch back to the imported map")


func _standing_orders() -> void:
	var g = app.game
	var d = g.directives
	_click_action("directives")
	await _drawn()
	_check(app.hud.menu == "directives" and not d.enabled, "Orders should open without spending")
	_click_action("auto/plan")
	await _drawn()
	_check(app.hud.menu == "" and app.orders.view.planning, "Mark Sites should return to the field")
	_click_action("build/factory")
	_click(app.camera.to_screen(Vector2(1550,1440)))
	_click_action("build/district")
	_click(app.camera.to_screen(Vector2(1910,1070)))
	_click_action("defense")
	await _drawn()
	_check(app.orders.view.planning and app.orders.view.placing.is_empty(), "Changing card pages left planning mode")
	_click_action("build/cannon")
	_click(app.camera.to_screen(Vector2(1750,1170)))
	_check(d.dispatch.plans.size() == 3 and g.credits == 850, "Planned construction spent money or lost a site")
	_key(KEY_O)
	await _drawn()
	_check(app.hud.menu == "directives" and not app.orders.view.planning, "O did not leave marking mode")
	_click_action("auto/undo")
	_click_action("auto/preset/army")
	_click_action("auto/more/alloy")
	_click_action("auto/more/reserve")
	_click_action("auto/tier/refinery/3")
	_click_action("auto/priority/city")
	var ticks: float = g.industry.cycle_progress()
	for frame in 15:
		app._process(0.1)
	_check(g.industry.cycle_progress() == ticks and g.buildings.size() == 5, "Planning screen did not pause the active city")
	_check(d.enabled and d.alloy == 5 and d.reserve == 400 and d.priority == "city" and d.levels.refinery == 3 and d.dispatch.plans.size() == 2, "Console lost a setting")
	_click_action("auto/rally")
	await _drawn()
	_check(app.hud.menu == "" and app.orders.view.rallying, "Set Point did not start aiming")
	var rally := Vector2(2220,1640)
	_click(app.camera.to_screen(rally))
	_check(d.dispatch.rally.distance_to(rally) < 0.1, "Map click did not place the rally point")
	for frame in 12:
		app._process(0.1)
	_check(g.buildings.size() == 6 and app.hud.order_time > 0, "Automatic construction never reached the live HUD")
	_key(KEY_O)
	await _drawn()
	_click_action("auto/toggle")
	_click_action("auto/clear_rally")
	_key(KEY_O)
	await _drawn()
	g.update(30)
	_check(g.buildings.size() == 6 and not d.enabled and d.dispatch.rally == Vector2(-1,-1), "Switching off did not stop new orders")
	_check(d.dispatch.set_rally(g, rally) == "" and g.train(5, "scout") == "", "Cannot dispatch a manual order")
	for frame in 51:
		app._process(0.1)
	_check(g.army.units[0].moving and app.world._models[-2].has("gate"), "Rally order skipped the factory rollout")
	for frame in 10:
		app._process(0.1)
	_check(not app.world._models[-2].has("gate"), "Rollout did not release the arriving vehicle")
	_key(KEY_N)
	await _drawn()
	_click_action("classic")
	_click_action("outpost")
	await _drawn()
	_key(KEY_O)
	_key(KEY_L)
	_check(not app.game.no_rush and not app.orders.view.planning and app.hud.menu == "", "Classic unexpectedly exposed standing orders")
