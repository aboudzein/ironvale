extends SceneTree
## Exercise the same sidebar, minimap, menu and input routes as a human player.
const Game = preload("res://game/skirmish/skirmish.gd")
const Rulebook = preload("res://client/skirmish/console/rulebook.gd")
const Buildings = preload("res://game/catalogs/structures.gd")
const Weapon = preload("res://game/skirmish/jobs/weapon.gd")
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
	# Pause automatic processing. Advance the camera and battle by explicit
	# intervals so a slow render never moves the target of the next click.
	app._process(0.0)
	while app._warming:
		await process_frame
		app._process(0.0)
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
	_key(KEY_N)
	await _drawn()
	await _press(mode)
	await _press("outpost")
	var g = app.game
	_check(g.mode == mode and g.no_rush == (mode == "no_rush") and not _control("rival").has_area(),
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


func _key(key: Key, ctrl := false, alt := false, shift := false) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = key
	event.ctrl_pressed = ctrl
	event.alt_pressed = alt
	event.shift_pressed = shift
	app._input(event)


func _settle() -> void:
	for i in 45:
		app.camera.advance(1.0 / 30, root.get_visible_rect().size, Vector2.ZERO)


func _curtain() -> void:
	# Headless matches normally skip preparation. Exercise the short curtain
	# here too, including a press whose release arrives after it opens.
	var g = app.game
	var tick: int = g.tick
	app._warming = true
	app.hud.pointer = _control("primary").get_center()
	g.event(g.player, "blocked")
	var waiting: Array = g.events.duplicate(true)
	app._process(0.1)
	_key(KEY_SPACE)
	_key(KEY_G)
	var click := InputEventMouseButton.new()
	click.position = _control("primary").get_center()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	app._input(click)
	app._process(0.1)
	_check(app.hud.pointer == Vector2(-1, -1), "Do not show a shortcut hint left over from deployment")
	_check(app._warming and g.tick == tick and g.events == waiting, "Hold the clock and pending events behind the curtain")
	_check(g.phase == "prep" and not app.orders.busy() and not app.controls._button, "Ignore orders and pointer capture during preparation")
	app._process(0.1)
	click.pressed = false
	app._input(click)
	_check(not app._warming and g.tick > tick and not g.events and g.phase == "prep", "Resume on reveal without a stray click")
	_key(KEY_G)
	_check(app.orders.busy(), "Accept fresh orders after preparation")
	_key(KEY_ESCAPE)


func _run() -> void:
	var scratch := DirAccess.create_temp("ironvale_skirmish_client")
	var path := scratch.get_current_dir()
	app = Main.instantiate()
	app.maps = Maps.new("res://maps", path.path_join("maps"))
	app.cities = Store.new(path.path_join("slots.iv"))
	app.extensions = Extensions.new(path.path_join("empty"), path.path_join("packs"), path.path_join("prefs.json"))
	root.add_child(app)
	app.set_process(false)
	await _drawn()
	await _press("survey")
	await _press("rival_size/small")
	await _press("map_start")
	var site: Vector2 = app.hud.survey.site
	var rival: Vector2 = app.hud.survey.rival_hq
	_key(KEY_BRACKETRIGHT)
	_key(KEY_BRACKETRIGHT)
	await _press("deploy")
	var g = app.game
	_check(g.find(g.player.hq).angle == PI / 2.0 and app.orders.view.turn == PI / 2.0, "The HQ stands as on the site map, and so will what comes next")
	_check(g is Game and g.find(g.player.hq).pos == site and g.find(g.rival.hq).pos == rival, "Deploy previewed bases")
	_check(g.config.rival_size == "small" and g.rival.commander.state.limit == 8, "Survey size reaches commander")
	_curtain()
	var seed_value: int = g.config.seed
	await _press("pause")
	await _press("restart")
	await _press("new")
	g = app.game
	_check(g.config.seed != seed_value and g.config.rival_size == "small" and g.find(g.player.hq).pos == site, "Fresh restart at the same site")
	_check(g.find(g.player.hq).angle == PI / 2.0, "And the same way round")
	await _turned_slot()
	g = app.game
	_key(KEY_N)
	await _drawn()
	await _press("rival_size/large")
	app.hud.survey.seed = 2
	app.hud.survey.preview_rival()
	rival = app.hud.survey.rival_hq
	await _press("outpost")
	g = app.game
	_check(g.find(g.player.hq).angle == 0.0 and app.orders.view.turn == 0.0, "A new site map begins without a turn")
	_check(g.config.style == "shadow" and g.rival.commander.state.style == "shadow", "The survey seed chooses the Union style")
	_check(g.config.outpost and g.rival.commander.state.limit == 22 and g.find(g.rival.hq).pos == rival, "Outpost preview and size")
	await _press("speed")
	_check(app.hud.speed == 2 and g.phase == "prep", "Speed in ceasefire")
	await _press("help")
	for page in [7, 2, 1]:
		await _press("manual/%d" % page)
		_check(app.hud.menu == "help" and app.hud.console.chapter == page - 1, "Change field manual chapter")
	await _press("back")
	_key(KEY_O)
	await _drawn()
	await _press("auto/fill")
	_check(g.player.orders.fill, "Standing orders change through the panel")
	await _press("auto/plan")
	_check(app.orders.view.planning and app.hud.menu == "", "Return to map planning")
	_key(KEY_ESCAPE)
	await _drawn()
	await _press("military")
	await _press("build/barracks")
	var at := Terrain.START[0] - Vector2(0, 245)
	_click(app.camera.to_screen(at))
	var barracks: Dictionary = g.player.buildings.back()
	_check(barracks.kind == "barracks" and not barracks.ready, "Two-click construction")
	g.update(14)
	await _drawn()
	_check(barracks.ready and app.hud.console.alerts.notes.size() > 0, "Completion reaches alerts")
	_key(KEY_ESCAPE)
	await _drawn()
	# Both key presses can arrive before the next draw.
	_key(KEY_B)
	_key(KEY_1)
	_check(barracks.queue == ["rifle"], "B then 1 trains from the newly selected producer")
	_settle()
	await _drawn()
	_check(app.orders.view.sites == [barracks.id], "B selects the next producer")
	# A gun against aircraft in two keys, whatever is selected. The brackets turn it while
	# it is in hand, and go through the groups when nothing is.
	_key(KEY_5, false, false, true)
	_check(app.hud.console.group() == "air" and app.orders.view.placing == "" and app.orders.view.sites == [barracks.id], "Shift and 5 opens the guns against aircraft")
	_key(KEY_1)
	_check(app.orders.view.placing == "flak", "Then 1 takes the Flak Battery")
	_key(KEY_BRACKETRIGHT)
	_check(app.hud.console.group() == "air" and app.orders.view.placing == "flak" and app.orders.view.turn == PI / 4.0, "A bracket turns the card in hand")
	_key(KEY_BRACKETLEFT)
	_check(app.orders.view.turn == 0.0, "The other one turns it back")
	_key(KEY_ESCAPE)
	_key(KEY_BRACKETRIGHT)
	_check(app.hud.console.group() == "protect" and app.orders.view.placing == "", "With empty hands it opens the next group")
	_key(KEY_BRACKETLEFT)
	_key(KEY_BRACKETLEFT)
	_check(app.hud.console.group() == "ground" and app.orders.view.turn == 0.0, "And back again")
	_key(KEY_1)
	# Shift is often still down from placing several.
	_key(KEY_4, false, false, true)
	_check(app.hud.console.group() == "ground" and app.orders.view.placing == "tesla", "With a card in hand, Shift and 4 takes the card that shows a 4")
	_key(KEY_ESCAPE)
	_key(KEY_6, false, false, true)
	_check(app.hud.console.group() == "ground", "Without a sea its number opens nothing")
	await _drawn()
	app.orders.click(barracks.pos, false)
	await _drawn()
	await _press("cancel_job")
	await _press("train/rifle")
	g.update(6)
	await _drawn()
	_key(KEY_G)
	_key(KEY_3, true)
	_key(KEY_T)
	_key(KEY_3, false, true)
	_check(app.orders.view.army.size() == 2, "Recall Vanguard and a trained squad")
	_key(KEY_V)
	_click(app.camera.to_screen(at + Vector2(300, 0)))
	_check(g.player.units.all(func(u): return u.order.type == "guard"), "Mixed attack-move")
	_key(KEY_X)
	var field: Dictionary = g.structure(g.player, "airfield", Terrain.START[0] + Vector2(450, 0))
	g.structure(g.player, "power", field.pos + Vector2(240, 0))
	g.structure(g.player, "district", field.pos + Vector2(240, 160))
	g.refresh(g.player, true)
	g.player.credits = 5000
	g.player.alloy = 80
	_check(g.player.train(field.id, "jet") == "" and g.player.train(field.id, "jet") == "", "Fill both pads")
	g.update(64)
	_key(KEY_SPACE)
	_check(g.phase == "combat" and g.player.strike_ready() == "", "War declared with two armed jets")
	app.camera.focus(field.pos)
	_settle()
	await _drawn()
	await _press("primary")
	_click(app.camera.to_screen(field.pos + Vector2(320, 0)))
	g.update(0.7)
	_check(g.player.aircraft.size() == 2 and g.player.aircraft.all(func(u): return u.order.type == "strike" and u.flight == "flying"), "Two jets on the way")
	_key(KEY_SPACE)
	_check(app.orders.view.sites == [field.id], "Space goes to the Airfield while both jets are away")
	var selected: int = field.pads[0]
	_settle()
	await _drawn()
	var plane = app.world.wing.find(selected)
	var at_plane := preload("res://client/skirmish/sky.gd").to_screen(app.camera, g.find(selected), plane.spot, plane.up)
	_click(at_plane)
	_check(app.orders.view.army == [selected], "Pick the jet where it is drawn on take-off")
	app.action("pad/%d" % selected)
	_settle()
	_key(KEY_I)
	_settle()
	await _drawn()
	var followed := preload("res://client/skirmish/sky.gd").to_screen(app.camera, g.find(selected), plane.spot, plane.up)
	_check(followed.distance_to(app.camera.anchor()) < 2, "Center the visible jet during take-off")
	_key(KEY_Z)
	_click(app.camera.anchor() + Vector2(90, 140))
	var point: Vector2 = app.orders.view.patrol
	_check(Terrain.inside(point), "Set the first point while following a jet")
	await _drawn()
	await _press("pause")
	await _press("save")
	await _press("slot/1")
	var slot: Dictionary = app.cities.list_slots()[1]
	_check(slot.valid and slot.mode == "Skirmish" and slot.phase == "combat" and slot.time == g.time, "Saved time and phase")
	await _press("pause")
	await _press("title")
	await _press("leave_ok")
	await _disabled_pack()
	await _press("continue")
	_check(app.game is Game and app.game.phase == "combat" and app.game.tick == g.tick
			and app.game.rival.commander != g.rival.commander, "Continue restores a separate commander")
	_check(app.game.rival.commander.state.style == "shadow", "Continue keeps the Union style")
	g = app.game
	await _press("pause")
	await _press("load")
	await _press("slot/1")
	await _press("restore_ok")
	_check(app.game != g and app.game.player.strike_ready() != "" and app.game.find(selected).pos == g.find(selected).pos,
			"Load restores the aircraft in flight")
	g = app.game
	_check(app.orders.view.army == [selected] and app.camera.inspecting and app.orders.view.aim == "patrol"
			and app.orders.view.patrol == point and g.find(selected).order.type == "strike", "Restore follow and the unfinished patrol")
	_key(KEY_ESCAPE)
	_key(KEY_I)
	for i in 60:
		if g.player.strike_ready() == "":
			break
		g.update(1)
	_check(g.player.strike_ready() == "", "Both jets return and rearm")
	# Put the final shot within one strike, then issue it through the field.
	var enemy: Dictionary = g.find(g.rival.hq)
	g.spawn(g.player, "scout", enemy.pos + Vector2(195, 0))
	g.refresh(g.player, true)
	Weapon.hit(g, enemy, enemy.hp - 50, g.player.hq)
	await _press("rival")
	_settle()
	_key(KEY_SPACE)
	_click(app.camera.to_screen(enemy.pos))
	g.update(32)
	await _drawn()
	_check(g.phase == "won" and app.hud.menu == "won", "Victory after the final airstrike")
	await _press("new")
	_check(app.game.phase == "prep" and app.game.config.outpost, "Play again from results")
	await _shelter()
	await _switch_to_waves("no_rush")
	await _switch_to_waves("classic")
	_key(KEY_N)
	await _drawn()
	await _press("skirmish")
	await _press("outpost")
	_check(app.game is Game and app.hud.console != null, "Back to Skirmish")
	await _survey()
	await _pause_drag()
	await _support_orders()
	await _press("pause")
	await _press("restart")
	await _press("new")
	await _construction()
	var legacy := "res://tests/fixtures/skirmish-010/war.iv"
	_check(DirAccess.copy_absolute(legacy, app.cities._file(4)) == OK, "Copy legacy slot")
	await _press("pause")
	await _press("load")
	await _press("slot/4")
	await _press("restore_ok")
	_check(app.game is Game and app.game.phase == "combat" and Terrain.current.id == "twin-lakes"
			and app.game.rival.commander != null, "0.10 save becomes a playable war")
	var home: Dictionary = app.game.find(app.game.player.hq)
	_begin_wall_drag()
	Weapon.hit(app.game, home, home.hp, app.game.rival.hq)
	Weapon.resolve(app.game)
	await _drawn()
	_check(app.hud.menu == "lost", "Defeat results")
	_key(KEY_P)
	_check(app.hud.menu == "lost", "An interrupted drag cannot open Pause over the results")
	await _press("leave_ok")
	_check(app.hud.at_title, "Leave results for title")
	_hidden_gun()
	_hidden_losses()
	app.free()
	print("Skirmish client: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


## Save and load through the slots while a line of turned buildings is under way.
func _turned_slot() -> void:
	var side = app.game.player
	side.credits = 9000
	var home: Vector2 = app.game.find(side.hq).pos
	app.orders.choose("power")
	_key(KEY_BRACKETLEFT)
	var from: Vector2 = app.camera.to_screen(home + Vector2(-240, 330))
	var to: Vector2 = app.camera.to_screen(home + Vector2(230, 330))
	for event in [[from, true], [to, false]]:
		var button := InputEventMouseButton.new()
		button.position = event[0]
		button.button_index = MOUSE_BUTTON_LEFT
		button.pressed = event[1]
		button.shift_pressed = true
		app._input(button)
	_key(KEY_ESCAPE)
	_check(side.projects.size() == 1 and side.projects[0].size() == 4, "Lay a line in the app: %d" % (side.projects[0].size() if side.projects else 0))
	app.game.update(15)
	var line: Array = side.projects[0].duplicate()
	await _drawn()
	await _press("pause")
	await _press("save")
	await _press("slot/3")
	await _press("pause")
	await _press("load")
	await _press("slot/3")
	await _press("restore_ok")
	_check(app.game.player != side and app.game.player.projects == [line], "The line goes on after loading")
	_check(app.game.find(app.game.player.hq).angle == PI / 2.0 and app.game.player.buildings.slice(1).all(func(b): return b.angle == PI / 4.0), "Everything stands as it did")


func _shelter() -> void:
	const Stack = preload("res://client/skirmish/console/stack.gd")
	if not app.hud.console.has_method("shelter"):
		return
	var g: Game = app.game
	var home: Vector2 = g.find(g.player.hq).pos
	var enemy: Vector2 = g.find(g.rival.hq).pos
	g.structure(g.player, "reactor", home + Vector2(0, 480))
	for dx in [-440, 440]:
		g.structure(g.player, "bastion", home + Vector2(dx, 0))
	g.structure(g.rival, "reactor", enemy + Vector2(0, 450))
	var silo := g.structure(g.rival, "silo", enemy + Vector2(360, 0))
	for side in g.sides:
		g.refresh(side, true)
	g.player.declare_war()
	silo.clock = 0
	_check(g.rival.fire_silo(silo.id, home) == "", "Launch at the player's HQ")
	await _drawn()
	await _card("power")
	var key := "shelter/%d" % g.player.missiles().front().id
	# The flight banner checks for changes once per drawing cycle.
	for frame in Stack.LOOK:
		if _control(key).has_area():
			break
		await _drawn()
	var button := _control(key)
	_check(button.has_area() and app.hud.hit(button.get_center()) == key, "PROTECT on the incoming missile banner")
	# Both releases can arrive before the next draw removes the button.
	_click(button.get_center())
	_click(button.get_center())
	for frame in Stack.LOOK:
		await _drawn()
		if not _control(key).has_area():
			break
	var domes := g.player.domes()
	_check(domes.size() == 1 and domes[0].pos == home, "One shield over the impact point")
	_check(app.orders.view.placing == "power" and not _control(key).has_area(), "Keep the building in hand after PROTECT")


# Continue should land on the Load page beside the affected slot. Use a
# copy of the checkpoint so another, healthy slot remains available.
func _disabled_pack() -> void:
	var data: Dictionary = app.cities._read(app.cities._file(1))
	data.packs = {"meteor.heavy": {"name": "Meteor", "version": "2.0.1"}}
	data.saved_usec += 1
	var path: String = app.cities._file(0)
	var bytes := var_to_bytes(data)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_32(bytes.size())
	file.store_buffer(bytes)
	file.store_buffer(Store._checksum(bytes))
	file.close()
	var before := FileAccess.get_sha256(path)
	var revision := Terrain.revision
	app.extensions.packs.append({"id": "meteor", "enabled": false, "version": "2.0.1"})
	await _press("continue")
	var h = app.hud
	_check(h.menu == "load" and h.chosen_slot == 0 and h.save_error.begins_with("Enable Meteor v2.0.1")
			and h.slots[0].pack_issue == h.save_error, "Show a disabled pack by the latest save")
	_check(not _control("slot/0").has_area() and _control("slot/1").has_area(), "Only the affected slot is unavailable")
	_check(Terrain.revision == revision and FileAccess.get_sha256(path) == before, "Continue preserves the map and save")
	await _press("back")
	app.extensions.packs.pop_back()
	DirAccess.remove_absolute(path)


## To a card in three clicks: the tab, the group or its page, and the card.
func _card(kind: String) -> void:
	await _press(Rulebook.tab_of(kind))
	if not _control("build/" + kind).has_area():
		var group: String = Rulebook.groups(Rulebook.tab_of(kind)).filter(func(each): return kind in Rulebook.cards(each))[0]
		var page: int = Rulebook.cards(group).find(kind) / app.hud.console.per_page()
		await _press("page/%s/%d" % [group, page + 1] if app.hud.console.pages(group) > 1 else "group/" + group)
	await _press("build/" + kind)
	_check(app.orders.view.placing == kind, "Arm the " + kind + " card")


func _ground(kind: String) -> Vector2:
	for ring in range(2, 9):
		for i in 32:
			var pos := Terrain.START[0] + Vector2.from_angle(i * TAU / 32) * ring * 120 / Terrain.GROUND
			if app.game.player.problem(kind, pos) == "":
				return pos
	return Vector2.INF


func _construction() -> void:
	# Give the fixture a budget. Everything from the card through the price,
	# footprint and construction clock goes through the live game.
	var g = app.game
	var side = g.player
	side.credits = 30000
	# This map has no sea. skirmish_sea_input builds what stands on a shore.
	var kinds := Buildings.ids().filter(func(k): return not Buildings.spec(k).has("site"))
	kinds.erase("hq")
	kinds.erase("wall")
	kinds.erase("gate")
	var cards := kinds.duplicate()
	var completed := {}
	var sizes := [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080)]
	while kinds:
		var index := kinds.find_custom(func(k): return side.missing(k).is_empty())
		if index < 0:
			_check(false, "Prerequisites for " + str(kinds))
			return
		var kind: String = kinds.pop_at(index)
		var pos := _ground(kind)
		if pos == Vector2.INF:
			_check(false, "Clear ground for " + kind)
			return
		root.content_scale_size = sizes[kinds.size() % sizes.size()]
		_key(KEY_R)
		app.camera.focus(pos)
		_settle()
		await _drawn()
		await _card(kind)
		var before: int = side.credits
		_click(app.camera.to_screen(pos))
		var b: Dictionary = side.buildings.back()
		_check(b.kind == kind and b.pos.is_equal_approx(pos) and not b.ready
				and side.credits == before - Buildings.price(kind), "Place " + kind + " in two clicks")
		g.update(Buildings.seconds(kind) + Game.TICK)
		_check(b.ready, "Finish " + kind)
		completed[b.kind] = b.ready
		await _drawn()
	_check(cards.all(func(kind): return completed.get(kind, false)), "Every building of the land")
	await _wall_and_gate()


func _wall_and_gate() -> void:
	var g = app.game
	var side = g.player
	# One of every building stands around here by now, so look farther out as well.
	for i in 160:
		var axis := Vector2.from_angle(i * TAU / 32)
		var mid := Terrain.START[0] + axis * (585 + 90 * floori(i / 32.0)) / Terrain.GROUND
		var start := mid - axis.orthogonal() * 208 / Terrain.GROUND
		var end := mid + axis.orthogonal() * 208 / Terrain.GROUND
		var slots: Array = side.wall_line(start, end)
		if slots.size() != 9 or slots.any(func(q): return side.problem("wall", q) != ""):
			continue
		app.camera.focus(mid)
		_settle()
		await _drawn()
		await _card("wall")
		var event := InputEventMouseButton.new()
		event.position = app.camera.to_screen(start)
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = true
		app._input(event)
		event.position = app.camera.to_screen(end)
		event.pressed = false
		app._input(event)
		_check(side.forts.size() == 9, "Drag a wall on a turned map")
		g.update(9)
		await _drawn()
		await _card("gate")
		_click(app.camera.to_screen(mid))
		_check(side.forts.size() == 7 and side.forts.back().kind == "gate", "Gate replaces the middle three sections")
		return
	_check(false, "No site for the wall")


func _support_orders() -> void:
	var center := Vector2(8000, 3700)
	var g = app.game
	var s = g.player
	var bunker: Dictionary = g.structure(s, "bunker", center)
	var rifle: Dictionary = g.spawn(s, "rifle", center - Vector2(220, 0))
	var engineer: Dictionary = g.spawn(s, "engineer", center + Vector2(0, 120))
	var plant: Dictionary = g.structure(g.rival, "power", center + Vector2(310, 0))
	for side in g.sides:
		g.refresh(side, true)
	app.camera.focus(center)
	_key(KEY_Q)
	_settle()
	await _drawn()
	_click(app.camera.to_screen(rifle.pos))
	_key(KEY_J)
	_click(app.camera.to_screen(bunker.pos))
	g.update(2)
	await _drawn()
	_check(rifle.inside == bunker.id, "J and click to enter a Bunker")
	_click(app.camera.to_screen(bunker.pos))
	await _drawn()
	await _press("leave")
	_check(not rifle.inside, "Leave the Bunker")
	bunker.hp -= 100
	_click(app.camera.to_screen(engineer.pos))
	_key(KEY_K)
	_click(app.camera.to_screen(bunker.pos))
	g.update(3)
	_check(bunker.hp > bunker.max_hp - 100, "K and click to repair a building")
	_key(KEY_SPACE)
	plant.hp = 300
	_key(KEY_Y)
	_click(app.camera.to_screen(plant.pos))
	g.update(6)
	await _drawn()
	_check(plant.owner == s.id and not g.find(engineer.id), "Y and click to capture a damaged building")


func _survey() -> void:
	var crates: Array = app.world._cargo.filter(func(crate): return crate.is_visible_in_tree())
	_check(not crates.is_empty(), "The outpost has visible supplies")
	_key(KEY_N)
	await _drawn()
	await _press("map_next")
	_check(crates.all(func(crate): return not crate.is_visible_in_tree()), "Supplies from the live match appear on a different map")
	await _press("back")
	_check(crates.all(func(crate): return crate.is_visible_in_tree()), "Restore the live supplies after cancelling New Game")


func _begin_wall_drag() -> InputEventMouseButton:
	app.action("build/wall")
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = app.camera.anchor()
	event.pressed = true
	app._input(event)
	return event


func _pause_drag() -> void:
	var event := _begin_wall_drag()
	_key(KEY_P)
	var tick: int = app.game.tick
	app._process(0.1)
	_check(app.hud.menu == "pause" and app.game.tick == tick, "P must pause during a wall drag")
	event.pressed = false
	app._input(event)
	_check(app.orders.view.wall.is_empty() and app.game.player.forts.is_empty(), "Pausing discards the unfinished drag")
	await _drawn()
	await _press("save")
	await _press("slot/2")
	await _press("pause")
	await _press("title")
	await _press("leave_ok")
	await _press("continue")
	_check(app.game.tick == tick and not app.orders.busy() and app.game.player.forts.is_empty(),
			"Continue must leave the discarded wall drag behind")


class Listener extends Node:
	var audio
	var cues := []
	var held := []
	var warnings := []

	func on_event(event: String, payload: Dictionary) -> void:
		if event == "combat":
			for change in payload.events:
				if change.type == "alert":
					warnings.append(change)
				if change.type == "held":
					held.append(change.pos)
				var sound: String = audio._cue(change)
				if sound:
					cues.append(sound)


func _hidden_gun() -> void:
	const Stage = preload("res://tests/support/stage.gd")
	var listener := Listener.new()
	listener.audio = app.get_node_or_null("Module_sound")
	if not listener.audio:
		listener.free()
		return
	app.modules._instances.append(listener)
	var stage := Stage.new("highland-reach", Vector2(2140, 1450))
	stage.put("player", "hq", -1400, 0)
	stage.put("player", "power", -1300, 250)
	var bureau := stage.put("player", "bureau", -700, 0, 3)
	stage.put("rival", "hq", 1350, 0)
	stage.put("rival", "power", 1200, 250)
	var gun := stage.put("rival", "cannon", 550, 0)
	var target := stage.put("rival", "lab", 730, 0, 1, {"hp": 1})
	stage.hacker(bureau, "takeover", gun, "connected")
	stage.open(true)
	var g := stage.game
	g.Hack.Fog.remember(g.player, gun)
	app._activate(g)
	g.update(0.1)
	_check(not g.sees(gun.pos) and not g.sees(target.pos) and not g.scouted.has(target.id), "Only the gun has been scouted")
	_check(g.events.any(func(e): return e.type == "shot" and e.target == target.id), "The captured gun fires into the fog")
	_check(g.events.any(func(e): return e.type == "collapse" and e.id == target.id), "The hidden Lab falls")
	app._process(0.0)
	_check("shot" not in listener.cues and "collapse" not in listener.cues, "A hidden battle should make no sound")
	var music: Node = app.get_node_or_null("Module_music")
	_check(not music or (music._war and music._heat == 0.0), "A hidden battle can be heard in the music")
	var plant: Dictionary = g.player.buildings[1]
	g.Weapon.hit(g, plant, plant.hp, gun.id)
	g.Weapon.resolve(g)
	app._process(0.0)
	_check("collapse" in listener.cues, "The fall of our own plant should still be heard")
	_check(not music or music._heat > 0.0, "The music misses the fall of our own plant")
	# Unlike collapse, these events are addressed to each witness.
	var unseen := stage.put("rival", "reactor", 1950, 0)
	g.Weapon.hit(g, unseen, unseen.hp, gun.id)
	g.Weapon.resolve(g)
	_check(g.events.any(func(e): return e.type == "meltdown") and not g.sees(unseen.pos), "The rival alone sees this meltdown")
	app._process(0.0)
	_check("meltdown" not in listener.cues, "A meltdown in the fog should make no sound")
	var nearby := stage.put("rival", "reactor", -1100, 0)
	g.Weapon.hit(g, nearby, nearby.hp, gun.id)
	g.Weapon.resolve(g)
	stage.launch("rival", gun.pos, stage.middle, false, 1)
	app._process(Game.TICK)
	_check(listener.cues.count("meltdown") == 1 and listener.cues.count("impact") == 1,
			"Both sides witness the blasts but we hear each one once")
	# Seeing the centre of a shield does not reveal a fight beyond our sight.
	stage = Stage.new("highland-reach", Vector2(2140, 1450))
	stage.put("player", "hq", 0, 0)
	stage.put("rival", "hq", 5000, 0)
	stage.open(true)
	g = stage.game
	var edge := 500
	while edge < 2000 and g.sees(stage.middle + Vector2(edge, 0)):
		edge += 50
	var visible := stage.put("rival", "power", edge - 150, 0)
	var hidden := stage.put("rival", "power", edge + 150, 0)
	stage.open(true)
	app._activate(g)
	var id := stage.shield("rival", visible.pos, 10)
	app._process(0.0)
	var shield = app.world.domes.find(id)
	_check(shield != null and g.sees(visible.pos) and not g.sees(hidden.pos), "Only half of their shield is in sight")
	listener.warnings.clear()
	g.Weapon.hit(g, hidden, 100, g.player.hq, "player", true)
	_check(g.events.any(func(event): return event.type == "held" and event.id == hidden.id), "The shield stops a hit in the fog")
	app._process(0.0)
	_check(listener.warnings.is_empty(), "A private attack warning revealed the hidden building to the modules")
	_check(shield.next == 0 and listener.held.is_empty(), "A hidden hit must not ring on the shield or reach the modules")
	_check(g.strategic.holds(g, visible), "The shield stops a hit in sight")
	app._process(0.0)
	_check(shield.next == 1 and listener.held == [visible.pos], "Only the visible hit rings on the shield")
	app.modules._instances.erase(listener)
	listener.free()


# A missile can sink a submarine in visible water before the player ever
# learns of it. Its record is gone by the time the modules hear the events.
func _hidden_losses() -> void:
	const Stage = preload("res://tests/support/stage.gd")
	var stage := Stage.new("kestrel-sound", Vector2(9300, 3800))
	stage.put("player", "hq", -5600, -2400)
	stage.put("rival", "hq", -5600, 2400)
	stage.unit("player", "frigate", -260, 0)
	var hidden := stage.unit("rival", "submarine", 60, 40)
	var seen := stage.unit("rival", "submarine", 160, 0, {"hidden": false, "shown": 360})
	var own := stage.unit("player", "submarine", 0, -100)
	stage.open()
	var g := stage.game
	app._activate(g)
	_check(g.sees(hidden.pos) and not g.shows(hidden) and g.shows(seen) and own.hidden, "Only one enemy submarine is known")
	g.strategic._blast(g, 1000, "player", "missile", stage.middle + Vector2(100, 0), 350, 3000, 600)
	Weapon.resolve(g)
	var news := g.events.filter(func(e): return e.type in ["hit", "destroy"])
	_check(news.filter(func(e): return e.id == hidden.id).size() == 2 and g.find(hidden.id).is_empty(), "A submerged ship was sunk")
	var heard := news.filter(app._in_sight)
	_check(heard.all(func(e): return e.id != hidden.id), "A hidden submarine gave its position to modules when it sank")
	for ship in [own, seen]:
		_check(heard.filter(func(e): return e.id == ship.id).map(func(e): return e.type) == ["hit", "destroy"],
				"Keep the hit and loss of a known submarine")
