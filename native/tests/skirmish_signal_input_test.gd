extends "res://tests/skirmish_input_test.gd"
## Exercise the controls with real seats, buildings, fog and refusals.
const Ops = preload("res://game/catalogs/operations.gd")
const CENTER := Vector2(8600, 1400)
var desk: Desk
var bureau: Dictionary
var targets := {}
var warning := ""


class Desk extends Console:
	var side
	var view: Dictionary
	var picked := 0
	var pending := 0
	var map_rect := Rect2(1300, 0, 270, 174)

	func look() -> void:
		pass

	func seated() -> Array:
		return side.hackers.filter(func(h): return h.seat in view.sites or h.unit in view.army)

	func hacker() -> Dictionary:
		for h in seated():
			if h.id == picked:
				return h
		return seated().front() if seated() else {}

	func spare() -> Dictionary:
		for h in side.hackers:
			if not h.op and not h.rest:
				return h
		return {}

	func defenseless() -> String:
		return "Every hacker is busy"

	func refusal(op: String) -> String:
		return side.hackable(hacker().id, op) if hacker() else "Hire a hacker first"

	func parting() -> int:
		return pending

	func act(key: String) -> bool:
		var id := key.get_slice("/", 1).to_int()
		pending = id if key.begins_with("dismiss/") and pending != id else 0
		if key.begins_with("hacker/"):
			picked = id
			return side.hacker(id) in seated()
		return pending != 0

	func shortcut(index: int) -> String:
		if index == 8:
			return "train/operator"
		if index == 7:
			return "unhack/%d" % hacker().id
		return "op/" + Ops.ids()[index]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	_operations()
	_shift()
	_minimap()
	_losses()
	_alerts()
	_industry()
	_slots()
	print("Skirmish signal input: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _field(for_save := false) -> void:
	game = Game.new({"commander": false})
	camera = Camera.new()
	camera.center = CENTER
	orders = Commands.new(game, camera)
	orders.message.connect(func(note, bad): warning = note if bad else "")
	var s := game.player
	var v := game.rival
	desk = Desk.new()
	hud = desk
	desk.side = s
	desk.view = orders.view
	desk.edge = camera.field_rect().end.x
	s.credits = 10000
	v.credits = 10000
	game.structure(s, "power", CENTER - Vector2(490, 400))
	bureau = game.structure(s, "bureau", CENTER - Vector2(490, 0))
	targets.clear()
	var kinds := ["power", "refinery", "factory", "cannon", "gate", "power", "power"]
	if for_save:
		kinds = ["power", "refinery", "factory"]
		game.structure(v, "power", CENTER + Vector2(490, -400))
	for i in kinds.size():
		var pos := CENTER + Vector2(245 + 245 * (i / 3), 200 * (i % 3 - 1))
		targets[i] = game.structure(v, kinds[i], pos)
	var scout := game.spawn(s, "scout", CENTER + Vector2(245, 0))
	game.refresh(s, true)
	game.refresh(v, true)
	game._observe()
	game.remove(scout)
	game.refresh(s, true)
	game._observe()
	_click(camera.to_screen(bureau.pos))
	_check(orders.view.sites == [bureau.id], "Select the Bureau")


func _hire() -> void:
	hud.card = "recruit/%d" % bureau.id
	_click(Vector2(1440, 320))


func _operations() -> void:
	_field()
	orders.track(CENTER)
	_check(orders.view.intent == "", "A right click to close the Bureau must not advertise a rally")
	var s := game.player
	var v := orders.view
	_press(KEY_1)
	_check(warning == "Hire a hacker first" and not orders.aiming(), "Empty seat explains hire")
	_hire()
	_hire()
	_check(s.hackers.size() == 2 and s.credits == 9400 and desk.hacker() == s.hackers[1], "Hire into the selected seat")
	_hire()
	_check(warning == "No free seats", "Full Bureau")
	var h: Dictionary = s.hackers.front()
	action("hacker/%d" % h.id)
	_press(KEY_3)
	_check(warning == "Only after war is declared" and not orders.aiming(), "Dark operation gives the reason")
	_press(KEY_1)
	_check(v.hack == {"hacker": h.id, "op": "investigate"}, "Use the picked seat")
	_press(KEY_1)
	_check(not orders.aiming() and not v.hack, "Repeat key disarms")
	_press(KEY_1)
	_press(KEY_ESCAPE)
	_check(not orders.aiming() and v.sites == [bureau.id], "Escape keeps the desk")
	_press(KEY_1)
	_click(Vector2(1440, 320), MOUSE_BUTTON_RIGHT)
	_check(not orders.aiming() and v.sites == [bureau.id], "Right click keeps the desk")
	s.declare_war()
	for index in 6:
		var op: String = Ops.ids()[index]
		var target: Dictionary = targets[[0, 1, 0, 2, 3, 4][index]]
		_press(KEY_1 + index)
		orders.track(CENTER - Vector2(50, 200))
		_check(not v.valid and v.site_issue != "", "Explain empty ground for " + op)
		if op == "blackout":
			orders.track(targets[2].pos)
			_check(not v.valid and v.site_issue == s.hackable(h.id, op, targets[2].id), "Show the simulation refusal")
			orders.click(targets[2].pos, false)
			_check(warning == v.site_issue and v.aim == "hack" and not h.op, "Bad click keeps the order")
		orders.track(target.pos)
		_check(v.valid and v.hover == target.id and v.hint == Ops.spec(op).name, "Target under fog for " + op)
		orders.click(target.pos, false)
		_check(h.op == op and h.target == target.id and not orders.aiming(), "Start " + op)
		action("hacker/%d" % h.id)
		_press(KEY_8)
		_check(not h.op, "Leave " + op)
		_press(KEY_1 + index)
		_check(not orders.aiming() and warning == s.hackable(h.id, op) and warning != "", "Explain the retry pause")
		game.update(1)
	_press(KEY_7)
	_check(h.op == "defend" and h.state == "connected" and not orders.aiming(), "Immediate defense")
	_press(KEY_8)
	var dismiss := "dismiss/%d" % h.id
	var balance := s.credits
	action(dismiss)
	_press(KEY_ESCAPE)
	_check(not desk.parting() and s.hackers.size() == 2 and v.sites == [bureau.id], "Back out of dismissal")
	action(dismiss)
	orders.click(CENTER - Vector2(50, 200), false)
	orders.click(bureau.pos, false)
	_check(not desk.parting(), "Closing the panel by a field click forgets the confirmation")
	action(dismiss)
	_check(desk.parting() == h.id and s.hackers.size() == 2, "Ask before dismissing")
	action(dismiss)
	_check(not s.hacker(h.id) and s.crew_used == 1 and s.credits == balance, "Confirmed dismissal without refund")
	_press(KEY_9)
	_check(bureau.queue == ["operator"], "Train a Field Operator")


func _shift() -> void:
	_field()
	var s := game.player
	_hire()
	_hire()
	var other := game.structure(s, "bureau", bureau.pos + Vector2(0, 200))
	game.refresh(s, true)
	s.recruit(other.id)
	s.declare_war()
	action("op/blackout")
	var center := camera.center
	for i in [0, 5, 6]:
		var t: Dictionary = targets[i]
		var h := s.hacker(orders.view.hack.hacker)
		orders.click(t.pos, true)
		_check(h.op == "blackout" and h.target == t.id, "Shift assigns one hacker per plant")
		if i == 0:
			orders.track(t.pos)
			_check(orders.view.site_issue == "Already connected there", "No stacking")
		if i == 5:
			_check(orders.view.sites == [other.id] and center == camera.center, "Next Bureau without jumping")
	_check(not orders.aiming() and not orders.view.hack, "Stop when nobody is free")


func map_point(point: Vector2) -> Vector2:
	return (point - desk.map_rect.position) / desk.map_rect.size * Terrain.WORLD


func _minimap() -> void:
	_field()
	_hire()
	_hire()
	var s := game.player
	var h := desk.hacker()
	var mark: Vector2 = desk.map_rect.position + desk.map_rect.size * targets[0].pos / Terrain.WORLD
	var aim := camera._aim
	hud.card = "op/investigate"
	_click(Vector2(1440, 320))
	_button(mark, true, MOUSE_BUTTON_LEFT, true)
	var event := InputEventMouseMotion.new()
	event.position = mark + Vector2.ONE
	controls.handle(event, self)
	_check(camera._aim == aim and not h.op, "Minimap press and motion hold the target")
	orders.track(map_point(mark.round()), desk.map_rect.size)
	_check(orders.view.hover == targets[0].id and orders.view.valid, "Hover the rounded minimap mark")
	_button(mark.round(), false)
	_check(h.target == targets[0].id and orders.aiming() and camera._aim == aim, "Shift on the minimap")
	_click(mark, MOUSE_BUTTON_RIGHT)
	_check(not orders.aiming() and orders.view.sites == [bureau.id], "Right click backs out of targeting")
	_click(mark, MOUSE_BUTTON_RIGHT)
	_check(not orders.busy(), "Second right click closes the panel")
	_click(mark)
	_check(camera._aim.is_equal_approx(targets[0].pos), "Minimap focuses again")
	action("hacker/%d" % s.hackers.front().id)
	_press(KEY_1)
	_button(mark, true)
	s.dismiss(s.hackers.front().id)
	orders.track(CENTER)
	_button(mark, false)
	_check(orders.view.sites == [bureau.id] and not orders.aiming(), "No surprise action after losing a seat mid-click")
	_press(KEY_ESCAPE)
	_check(not orders.busy(), "Escape closes the panel")
	_press(KEY_ESCAPE)
	_check(hud.menu == "pause", "Escape pauses after the desk closes")


func _losses() -> void:
	_field()
	_hire()
	var s := game.player
	s.declare_war()
	action("op/lock")
	game.remove(targets[2])
	orders.track(targets[2].pos)
	_check(orders.view.valid, "The loss of a hidden target stays hidden")
	s.scouted.erase(targets[2].id)
	orders.track(targets[2].pos)
	_check(not orders.aiming(), "No known targets of this kind remain")
	action("op/investigate")
	s.switch(bureau.id)
	orders.track(CENTER)
	_check(not orders.aiming() and warning == "The Bureau has no power", "Power loss disarms")
	s.switch(bureau.id)
	action("op/investigate")
	s.dismiss(s.hackers[0].id)
	orders.track(CENTER)
	_check(not orders.aiming(), "Dismissed hacker disarms")
	_hire()
	action("op/investigate")
	game.remove(bureau)
	orders.click(targets[0].pos, false)
	_check(not orders.busy(), "Lost source cannot issue or reinterpret a click")
	var unit := game.spawn(s, "operator", CENTER)
	action("hacker/%d" % s.hackers.back().id)
	_press(KEY_1)
	_check(orders.view.army == [unit.id] and orders.aiming(), "Work list selects the operator")
	unit.moving = true
	orders.track(CENTER)
	_check(not orders.aiming() and warning == "Stand still to connect", "Moving operator cannot keep aiming")


func _alerts() -> void:
	_field()
	_hire()
	var s := game.player
	var v := game.rival
	var enemy := game.structure(v, "bureau", CENTER + Vector2(490, 400))
	game.refresh(v, true)
	v.recruit(enemy.id)
	preload("res://game/skirmish/fog.gd").remember(v, bureau)
	v.hack(v.hackers[0].id, "investigate", bureau.id)
	_check(not bureau.breaches.is_empty(), "An incoming connection")
	orders.cancel()
	action("defend")
	_check(s.hackers[0].op == "defend", "Answer without selecting the Bureau")
	action("defend")
	_check(warning == "Every hacker is busy", "No free defender")
	action("shut/%d" % bureau.id)
	_check(not bureau.on and not bureau.breaches, "Shut the attacked building")
	action("shut/%d" % bureau.id)
	_check(not bureau.on and warning == "Building already switched off", "Stale alert cannot restore power")
	s.switch(bureau.id)
	action("shut/%d" % bureau.id)
	_check(bureau.on and warning == "The intruder has left", "Resolved alert cannot switch off a building")
	action("incoming")
	_check(camera._aim == desk.place_of("incoming"), "Jump to the attack")


func _industry() -> void:
	_field()
	var s := game.player
	var lab := game.structure(s, "lab", CENTER - Vector2(245, 200))
	var terminal := game.structure(s, "freight", CENTER - Vector2(245, -200))
	game.refresh(s, true)
	orders.click(lab.pos, false)
	action("research/armor")
	_check(lab.project == "armor", "Start research at the Lab")
	action("research/mining")
	_check(warning == s.researchable(lab.id, "mining"), "Explain an occupied Lab")
	action("abandon")
	_check(not lab.project, "Abandon the project")
	orders.click(terminal.pos, false)
	for mode in ["sell", "buy", "auto", "hold"]:
		action("trade/" + mode)
		_check(terminal.trade == mode, "Trade " + mode)
	for key in ["hack/count/3", "hack/watch", "hack/guard", "hack/strike", "hack/siphon/450",
			"stock/low/20", "stock/high/80", "project/ghost", "project/grid"]:
		action("auto/" + key)
	var report := s.orders.report()
	_check(report.hackers == 3 and report.watch and report.guard and report.strike and report.siphon == 450
			and report.stock == [20, 80] and report.projects == ["ghost", "grid"], "Standing orders reach the simulation")
	action("auto/stock/high/29")
	_check(warning != "" and s.orders.stock == [20, 80], "Bad trade thresholds explain why")


func _slots() -> void:
	const Save = preload("res://game/skirmish/save.gd")
	var scratch := DirAccess.create_temp("ironvale_signals")
	var path := scratch.get_current_dir()
	var app = preload("res://app/main.tscn").instantiate()
	app.maps = app.Maps.new("res://maps", path.path_join("maps"))
	app.cities = app.CityStore.new(path.path_join("slots.iv"))
	app.extensions = app.Extensions.new(path.path_join("empty"), path.path_join("packs"), path.path_join("prefs.json"))
	root.add_child(app)
	app.set_process(false)
	Terrain.use_map(app.maps.find("highland-reach"))
	_field(true)
	var s := game.player
	for level in [2, 3]:
		bureau.raising = level
		game.finish_site(bureau)
	game.refresh(s)
	for i in 4:
		_hire()
	s.declare_war()
	for i in 3:
		var op: String = ["blackout", "siphon", "lock"][i]
		_check(s.hack(s.hackers[i].id, op, targets[i].id) == "", "Start " + op + " before saving")
	game.update(31.8)
	_check(s.hackers[0].trace > 0.98 and s.hackers.slice(0, 3).all(func(h): return h.state == "connected"),
			"Three live connections and a nearly full trace")
	app._activate(game)
	app.orders.click(bureau.pos, false)
	app.hud.pointer = Vector2(-1, -1)
	app._process(0.0)
	_check(app.orders.view.pointer == app.Mission.IDLE, "Do not draw an order for a pointer outside the window")
	desk.view = app.orders.view
	var console = app.hud.console if app.hud.console.has_method("hacker") else desk
	app.orders.action("hacker/%d" % s.hackers.back().id, console)
	app.orders.action("op/investigate", console)
	var pending: Dictionary = app.orders.view.hack
	var before := Save.capture(game)
	for key in ["pause", "save", "slot/2"]:
		app.action(key)
	_check(pending.size() == 2 and app.orders.view.hack == pending and app.cities.list_slots()[2].valid,
			"Saving keeps the operation armed")
	app.orders.cancel()
	for key in ["pause", "load", "slot/2", "restore_ok"]:
		app.action(key)
	_check(app.game != game and Save.capture(app.game) == before, "Loading restores the three hackers without starting a fourth")
	_check(app.orders.view.sites == [bureau.id] and app.orders.view.aim == "hack" and app.orders.view.hack == pending,
			"Reopen the Bureau and restore the armed operation")
	if app.game != game:
		game.update(10)
		app.game.update(10)
		_check(Save.capture(app.game) == Save.capture(game), "The next 600 ticks including the trace agree")
	var after := Save.capture(app.game)
	for patch in [{"ids": ["bad"]}, {"ids": [targets[0].id]}, {"op": "defend"}, {"op": "unknown"}, {"hacker": -1}]:
		app.orders.cancel()
		app.orders.restore_panel(app.cities.resumed_panel.merged(patch, true), app.hud.console)
		_check(not app.orders.aiming() and Save.capture(app.game) == after, "Ignore unsafe panel data " + str(patch))
	app.orders.restore_panel(app.cities.resumed_panel, app.hud.console)
	app.orders.click(targets[1].pos, false)
	_check(app.game.player.hacker(pending.hacker).target == targets[1].id, "The restored operation accepts a target")
	app.free()
