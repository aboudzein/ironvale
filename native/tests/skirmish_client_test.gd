extends SceneTree
## Exercise the same sidebar, minimap, menu and input routes as a human player.
const Main = preload("res://app/main.tscn")
const Maps = preload("res://kernel/maps.gd")
const Store = preload("res://app/city_store.gd")
const Extensions = preload("res://kernel/extensions.gd")
const Terrain = preload("res://game/terrain.gd")
var app
var passed := 0
var failed := 0


func _check(ok: bool, reason: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(reason)


func _initialize() -> void:
	_run.call_deferred()


func _click(at: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = at
		event.button_index = button
		event.pressed = pressed
		app._input(event)


func _drawn() -> void:
	await process_frame
	await process_frame


func _control(key: String) -> Rect2:
	for pair in app.hud.regions:
		if pair[1] == key:
			return pair[0]
	return Rect2()


func _press(key: String) -> void:
	var r := _control(key)
	var found: bool = r.has_area() and app.hud.hit(r.get_center()) == key
	_check(found, "Missing or obstructed control " + key)
	if found:
		_click(r.get_center())
	await _drawn()


func _switch_to_waves(mode: String) -> void:
	await _press("survey")
	await _press(mode)
	await _press("outpost")
	var g = app.game
	_check(g.factions == null and g.no_rush == (mode == "no_rush") and not _control("rival").has_area(),
			mode + " retained Skirmish controls or started in the wrong mode")
	var command := _control("primary")
	await _press("primary")
	_check(g.phase == "combat" and g.strike_ready, mode + " did not start the first wave")
	for step in 320:
		g.update(0.5)
		if g.phase != "combat":
			break
	await _drawn()
	_check(g.phase == "prep" and g.wave == 2 and _control("primary") == command
			and app.hud.hit(command.get_center()) == "primary", mode + " did not restore Start Wave")


func _run() -> void:
	var scratch := DirAccess.create_temp("ironvale_skirmish_client")
	var path := scratch.get_current_dir()
	app = Main.instantiate()
	app.maps = Maps.new("res://maps", path.path_join("maps"))
	app.cities = Store.new(path.path_join("slots.iv"))
	app.extensions = Extensions.new("res://extensions", path.path_join("packs"), path.path_join("prefs.json"))
	root.add_child(app)
	await _drawn()
	await _press("survey")
	_check(app.hud.survey.skirmish, "New game default")
	await _press("classic")
	await _press("skirmish")
	await _press("map_start")
	var chosen: Vector2 = app.hud.survey.site
	var preview: Vector2 = app.hud.survey.rival_hq
	await _press("deploy")
	var g = app.game
	_check(g.factions != null and g.phase == "prep" and g.buildings[0].pos == chosen, "Start as a faction at selected HQ")
	var home: Vector2 = g.factions.rival.sites[0].pos
	_check(not g.intel.visible(home) and preview == home, "Rival base preview or initial scouting incorrect")
	var command := _control("primary")
	var speed := _control("speed")
	_check(not command.intersects(speed) and command.position.x >= app.camera.field_rect().end.x,
			"Skirmish controls overlap or cover the map")
	await _press("speed")
	_check(app.hud.speed == 2 and g.phase == "prep", "Changing speed triggered war")
	await _press("speed")
	await _press("speed")
	_check(app.hud.speed == 1, "Speed cycle failed")
	await _press("rival")
	for i in 45:
		app.camera.advance(1.0/30, app.hud.size, Vector2.ZERO)
	_check(app.camera.field_rect().has_point(app.camera.to_screen(home)), "Locate HQ missed the target")
	await _press("primary")
	_check(g.phase == "combat" and g.strike_ready and g.enemies.is_empty(), "Declaration immediately generated a convoy")
	_check(_control("primary") == command and _control("speed") == speed, "Commands moved on declaration")
	await _press("primary")
	_check(app.orders.view.targeting, "Airstrike did not arm")
	await _press("primary")
	_check(not app.orders.view.targeting and g.strike_ready, "Cancelling a strike used its charge")
	await _press("tank")
	_click(app.camera.to_screen(home), MOUSE_BUTTON_RIGHT)
	_check(g.factions.focus == "hq" and g.tank.moving, "Right-click objective did not launch an assault")
	await _press("pause")
	await _press("help")
	await _press("back")
	await _press("save")
	await _press("slot/1")
	var slot: Dictionary = app.cities.list_slots()[1]
	_check(slot.valid and slot.mode == "Skirmish" and slot.phase == "combat", "Skirmish slot summary")
	await _press("pause")
	await _press("title")
	await _press("leave_ok")
	await _press("continue")
	g = app.game
	_check(g.factions != null and g.phase == "combat" and g.factions.focus == "hq" and g.tank.moving, "Resume lost attack orders")
	g.update(55)
	await _drawn()
	_check(g.intel.visible(home) and not g.tank.moving, "Scouting did not reveal the objective")
	_check(g.factions.rival.sites[0].hp < g.factions.rival.sites[0].max_hp, "Attack did not damage rival")
	app.camera.focus(home)
	for i in 40:
		app.camera.advance(1.0/30, app.hud.size, Vector2.ZERO)
	await _press("primary")
	_click(app.camera.to_screen(home))
	await _drawn()
	_check(not g.strike_ready and g.factions.strike_ticks > 0, "Aimed strike not spent")
	_check(app.hud.hit(command.get_center()) == "block" and _control("speed") == speed,
			"Recharging strike still responds or moved the speed button")
	_click(command.get_center())
	await _drawn()
	_check(not app.orders.view.targeting and not g.strike_ready, "Spent strike rearmed")
	g.update(240)
	await _drawn()
	_check(app.hud.menu in ["won", "lost"], "Battle did not open the results screen")
	await _press("new")
	_check(app.game.factions != null and app.game.phase == "prep" and app.game.buildings[0].pos == chosen, "Restart lost start or mode")
	_check(app.game.factions.rival.produced == 0 and app.game.hp == app.game.MAX_HP, "Restart carried over the old war")
	await _switch_to_waves("no_rush")
	await _switch_to_waves("classic")
	app.free()
	print("Skirmish client: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)
