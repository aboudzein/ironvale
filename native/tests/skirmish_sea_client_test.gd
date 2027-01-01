extends "res://tests/skirmish_client_test.gd"
## Use the app's own survey, saved slots and mode switches. An imported
## coast stays in the catalog even when the wave survey leaves it out.


func _run() -> void:
	var scratch := DirAccess.create_temp("ironvale_sea_client")
	var path := scratch.get_current_dir()
	app = Main.instantiate()
	app.maps = Maps.new("res://maps", path.path_join("maps"))
	app.cities = Store.new(path.path_join("slots.iv"))
	app.extensions = Extensions.new(path.path_join("empty"), path.path_join("packs"), path.path_join("prefs.json"))
	root.add_child(app)
	app.set_process(false)
	await _drawn()
	await _press("survey")
	var survey = app.hud.survey
	var land: Array = app.maps.items.filter(func(m): return not m.has("sea"))
	var sea: Dictionary = app.maps.find("kestrel-sound")
	_check(sea.has("sea") and survey.count == app.maps.items.size(), "New Game includes Kestrel Sound")
	for mode in ["classic", "no_rush"]:
		await _find_map("kestrel-sound")
		await _press("map_start")
		_check(survey.ready(), "Select a coastal start")
		await _press(mode)
		_check(not Terrain.coastal and survey.count == land.size() and survey.message.is_empty() and not survey.ready(),
			"Changing to " + mode + " silently clears the sea and its start")
		for key in ["map_prev", "map_next"]:
			for i in land.size():
				await _press(key)
				_check(not Terrain.coastal and Terrain.current.digest == land[survey.index].digest, mode + " cycles land only")
		await _press("map_start")
		var point: Vector2 = survey.site
		if mode == "classic":
			app._import_map("res://tests/fixtures/bay.json")
			await _drawn()
			_check(survey.message.is_empty() and survey.count == land.size() and not Terrain.coastal, "Keep an imported sea off the wave list")
		await _press("skirmish")
		_check(survey.count == app.maps.items.size() and survey.site == point, "Restore the full list and preserve a land start")
	await _find_map("bay")
	await _find_map("kestrel-sound")
	await _press("outpost")
	_check(app.game is Game and Terrain.current.digest == sea.digest, "Deploy on Kestrel Sound")
	var seed_value: int = app.game.config.seed
	var crossing := _crossing()
	await _press("pause")
	await _press("save")
	await _press("slot/0")
	_key(KEY_N)
	await _drawn()
	await _press("classic")
	await _press("outpost")
	_check(not Terrain.coastal and app.game.mode == "classic", "Leave the sound for a wave map")
	await _press("pause")
	await _press("load")
	await _press("slot/0")
	await _press("restore_ok")
	_check(app.game is Game and app.game.config.seed == seed_value and Terrain.current.digest == sea.digest,
		"Load the same Skirmish and coastal map from a wave game")
	var craft: Dictionary = app.game.find(crossing.id)
	_check(craft.pos == crossing.pos and craft.aboard == [app.game.player.vanguard] and craft.order.type == "unload",
		"Restore the crossing, passenger and landing order")
	_check(app.orders.view.army == [craft.id] and app.camera.inspecting, "Continue following the craft")
	app.game.update(80)
	var tank: Dictionary = app.game.find(app.game.player.vanguard)
	_check(not craft.aboard and not tank.inside and not Terrain.water(tank.pos) and tank.pos.y > Terrain.WORLD.y / 2,
		"Complete the landing on the far shore after loading")
	_key(KEY_N)
	await _drawn()
	await _press("no_rush")
	await _press("back")
	_check(Terrain.current.digest == sea.digest, "Cancel returns to the live coast")
	_contacts()
	app.free()
	print("Skirmish sea client: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _find_map(id: String) -> void:
	for i in app.hud.survey.count:
		if Terrain.current.id == id:
			break
		await _press("map_next")
	_check(Terrain.current.id == id, "Browse to " + id)


func _crossing() -> Dictionary:
	var g = app.game
	var beach := Terrain.shore(Terrain.START[0])
	var craft: Dictionary = g.spawn(g.player, "lander", beach.pos + beach.normal * 120 / Terrain.GROUND)
	g.refresh(g.player, true)
	_key(KEY_T)
	_key(KEY_J)
	app.camera.center = craft.pos
	_click(app.camera.to_screen(craft.pos))
	g.update(18)
	_check(craft.aboard == [g.player.vanguard], "Board the Vanguard from the field")
	_click(app.camera.to_screen(craft.pos))
	var other := Vector2(5800, 6120)
	app.camera.center = other
	_click(app.camera.to_screen(other), MOUSE_BUTTON_RIGHT)
	_key(KEY_I)
	g.update(20)
	_check(craft.order.type == "unload" and Terrain.shore(craft.pos).distance > 120, "Save while crossing open water")
	return craft


func _contacts() -> void:
	var g = app.game
	var point: Vector2 = Terrain.DEPOSITS[0]
	var remote: Dictionary = g.spawn(g.rival, "lander", Terrain.DEPOSITS.back())
	for event in ["boarded", "ashore"]:
		_check(not app._in_sight({"type": event, "side": remote.owner, "craft": remote.id, "pos": remote.pos}),
			"Keep a distant enemy transport quiet on " + event)
	var sub: Dictionary = g.spawn(g.rival, "submarine", point)
	var own: Dictionary = g.spawn(g.player, "submarine", point + Vector2(170, 0))
	g.refresh(g.player, true)
	_check(g.sees(point) and not g.shows(sub), "Unseen submarine in visible water")
	for event in ["trained", "launched", "surfaced"]:
		_check(not app._in_sight({"type": event, "side": sub.owner, "id": sub.id, "pos": point}),
			"A hidden enemy submarine never announces " + event)
		_check(app._in_sight({"type": event, "side": own.owner, "id": own.id, "pos": own.pos}),
			"Keep our own " + event + " event")
	g.Sea.reveal(g, sub)
	_check(app._in_sight({"type": "surfaced", "side": sub.owner, "id": sub.id, "pos": point}),
		"A revealed contact reaches sound and warning modules")
