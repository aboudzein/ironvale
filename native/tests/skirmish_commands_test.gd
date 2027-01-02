extends SceneTree
## Commands are tested against real sides and the orthographic camera. Only
## the sidebar's page, producer and alert lookups are supplied by the fixture.
const Game = preload("res://game/skirmish/skirmish.gd")
const Terrain = preload("res://game/terrain.gd")
const Camera = preload("res://client/input/camera.gd")
const Commands = preload("res://client/skirmish/commands.gd")
const Buildings = preload("res://game/catalogs/structures.gd")
const CENTER := Vector2(8000, 3700)
var passed := 0
var failed := 0
var producer_id := 0
var card := ""


func act(_key: String) -> bool:
	return false


func producer(_kind: String) -> int:
	return producer_id


func show_card(kind: String) -> void:
	card = kind


func place_of(_key: String) -> Vector2:
	return CENTER


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(label)


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	for size in [Vector2(1280, 900), Vector2(1920, 1080)]:
		for yaw in [0.0, PI / 4, -PI / 2]:
			_selection(size, yaw)
	_orders()
	_strike()
	_base()
	_groups()
	_lost_orders()
	_wall()
	_support()
	_blocked_attack()
	_plans()
	print("Skirmish commands: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _selection(size: Vector2, yaw: float) -> void:
	var g := Game.new()
	var s := g.player
	var a := g.spawn(s, "rifle", CENTER)
	var b := g.spawn(s, "rifle", CENTER + Vector2(110, 0))
	var c := g.spawn(s, "tank", CENTER + Vector2(0, 120))
	var far := g.spawn(s, "rifle", CENTER + Vector2(2000, 0))
	var site := g.structure(s, "factory", CENTER - Vector2(210, 0))
	g.refresh(s, true)
	var camera := Camera.new()
	camera.size = size
	camera.center = CENTER
	camera.yaw = yaw
	var cmd := Commands.new(g, camera)
	var v := cmd.view
	cmd.click(camera.to_world(camera.to_screen(site.pos, 0.92)), false)
	_check(v.sites == [site.id], "Pick a building by its roof")
	cmd.click(a.pos, false)
	cmd.click(c.pos, true)
	_check(v.army == [a.id, c.id] and v.sites.is_empty(), "Shift adds across unit kinds")
	cmd.click(a.pos, true)
	_check(v.army == [c.id], "Shift removes")
	cmd.move(CENTER + Vector2(260, 0))
	_check(c.moving and c.order.type == "move", "Move the selected tank")
	cmd.click(c.pos, false)
	_check(not cmd.busy() and c.moving, "Click again to deselect without stopping")
	cmd.click(b.pos, false, true)
	_check(v.army == [a.id, b.id] and far.id not in v.army, "Double click stays in view")
	cmd.group(7, true)
	cmd.click(CENTER + Vector2(350, 100), false)
	_check(not cmd.busy(), "Empty field deselects")
	cmd.group(7, false, 1000)
	_check(v.army == [a.id, b.id], "Recall stored IDs")
	camera.center = far.pos
	cmd.group(7, false, 1150)
	camera.advance(1, size, Vector2.ZERO)
	_check(camera.center.distance_to((a.pos + b.pos) / 2) < 1, "Second recall focuses the formation")
	g.remove(a)
	g.refresh(s, true)
	cmd.track(b.pos)
	_check(v.army == [b.id] and v.selected == [b.id] and v.hover == b.id, "A loss prunes only the missing ID")
	cmd.group(7, false, 1800)
	_check(v.army == [b.id], "Recall ignores lost units")
	v.marquee = camera.field_rect()
	cmd.select_area(false)
	_check(v.army == [b.id, c.id] and v.sites.is_empty(), "Units win over a factory in the box")
	v.marquee = Rect2(camera.to_screen(c.pos) - Vector2.ONE * 5, Vector2.ONE * 10)
	cmd.select_area(true)
	_check(v.army == [b.id], "Shift box toggles membership")
	cmd.action("inspect", self)
	_check(camera.inspecting, "Inspect a squad")
	g.remove(b)
	cmd.track(CENTER)
	_check(not camera.inspecting and not cmd.busy(), "Stop following a lost squad")


func _orders() -> void:
	var g := Game.new()
	var s := g.player
	var a := g.spawn(s, "rifle", CENTER)
	var b := g.spawn(s, "engineer", CENTER + Vector2(110, 0))
	var tank := g.spawn(s, "tank", CENTER + Vector2(210, 0))
	var enemy := g.spawn(g.rival, "scout", CENTER - Vector2(180, 0))
	var target := g.structure(g.rival, "power", CENTER - Vector2(0, 210))
	var bunker := g.structure(s, "bunker", CENTER + Vector2(0, 190))
	var depot := g.structure(s, "depot", CENTER + Vector2(300, 190))
	for side in g.sides:
		g.refresh(side, true)
	g.update(Game.TICK)
	var cmd := Commands.new(g, Camera.new())
	var v := cmd.view
	cmd.action("army", self)
	_check(v.army == [s.vanguard, a.id, b.id, tank.id], "Whole army including Vanguard")
	cmd.action("tank", self)
	_check(v.army == [s.vanguard], "Vanguard shortcut")
	cmd.click(a.pos, false)
	cmd.click(b.pos, true)
	cmd.track(g.find(g.rival.vanguard).pos)
	_check(not v.hover and v.intent == "move", "Fog conceals hostile units")
	cmd.track(enemy.pos)
	_check(v.hover == enemy.id and v.intent == "attack", "Visible enemy under pointer")
	cmd.move(enemy.pos)
	_check(a.order.type == "hold", "Ceasefire blocks an attack")
	cmd.action("primary", self)
	cmd.move(enemy.pos)
	_check(g.phase == "combat" and a.order.target == enemy.id and not b.order.target, "Only armed members attack")
	cmd.action("guard", self)
	cmd.click(CENTER - Vector2(320, 0), false)
	_check(a.order.type == "guard" and b.order.type == "guard" and not cmd.aiming(), "Attack-move the group")
	cmd.action("hold", self)
	_check(not a.moving and not b.moving and b.order.type == "hold", "Hold here")
	target.hp = target.max_hp / 4
	cmd.track(target.pos)
	_check(v.intent == "attack", "Quarter health is not below the threshold")
	target.hp -= 1
	cmd.track(target.pos)
	_check(v.intent == "capture" and cmd._eligible("capture") == [b.id], "Engineer captures a weak building")
	cmd.track(bunker.pos)
	_check(v.intent == "enter", "Squads can enter a Bunker")
	tank.hp -= 20
	cmd.track(tank.pos)
	_check(v.intent == "mend", "Engineer repairs a friendly vehicle")
	depot.hp -= 1
	cmd.track(depot.pos)
	_check(v.intent == "mend", "Engineer repairs a friendly building")
	cmd.click(tank.pos, true)
	cmd.track(depot.pos)
	_check(v.intent == "repair" and cmd._eligible("repair") == [tank.id], "Send only damaged vehicles to a Depot")


func _strike() -> void:
	var g := Game.new({"commander": false})
	var s := g.player
	var cmd := Commands.new(g, Camera.new())
	cmd.action("primary", self)
	cmd.action("primary", self)
	_check(card == "airfield" and not cmd.aiming(), "Missing jets lead to the Airfield card")
	g.structure(s, "power", CENTER + Vector2(240, 0))
	g.structure(s, "district", CENTER + Vector2(240, 200))
	var field := g.structure(s, "airfield", CENTER)
	g.refresh(s, true)
	cmd.action("primary", self)
	_check(cmd.view.sites == [field.id] and not cmd.aiming(), "Go to a field without armed jets")
	s.credits = 5000
	s.alloy = 80
	_check(s.train(field.id, "jet") == "" and s.train(field.id, "jet") == "", "Order two jets")
	g.update(64)
	cmd.action("primary", self)
	cmd.click(g.find(g.rival.hq).pos, false)
	_check(cmd.view.targeting and s.strike_ready() == "", "Refused strike stays armed")
	cmd.click(CENTER + Vector2(300, 0), false)
	_check(not cmd.view.targeting and s.strike_ready() != "" and s.aircraft.size() == 2
			and s.aircraft.all(func(u): return u.flight == "flying" and u.order.type == "strike"), "Both jets leave")
	cmd.action("primary", self)
	_check(cmd.view.sites == [field.id] and not cmd.aiming(), "Cannot send the same pair twice")


func _base() -> void:
	var g := Game.new()
	var s := g.player
	var cmd := Commands.new(g, Camera.new())
	var v := cmd.view
	var at := Terrain.START[0] - Vector2(0, 245)
	s.credits = 5000
	cmd.action("producer/barracks", self)
	_check(card == "barracks", "Missing producer opens its card")
	cmd.action("build/barracks", self)
	cmd.track(Terrain.START[0])
	_check(not v.valid and v.site_issue != "" and v.issue == v.site_issue, "Refusal displayed on occupied ground")
	cmd.click(at, true)
	var site: Dictionary = s.buildings.back()
	_check(v.placing == "barracks" and site.pos == at and not site.ready, "Shift repeats placement")
	cmd.click(at, false)
	_check(v.placing == "barracks", "Keep card after a refusal")
	cmd.action("build/barracks", self)
	_check(not cmd.aiming(), "Press again to put away the card")
	g.update(14)
	producer_id = site.id
	cmd.action("works", self)
	cmd.track(CENTER)
	_check(v.sites == [site.id] and v.intent == "rally", "Producer shortcut arms context rally")
	cmd.move(CENTER)
	_check(site.rally == CENTER, "Right-click sets rally")
	cmd.action("rally", self)
	cmd.click(at + Vector2(250, 0), false)
	_check(site.rally == at + Vector2(250, 0) and not cmd.aiming(), "Explicit rally")
	cmd.action("train/rifle", self)
	_check(site.queue == ["rifle"], "Queue a squad")
	cmd.action("cancel_job", self)
	_check(site.queue.is_empty(), "Cancel training")
	cmd.action("upgrade", self)
	_check(site.raising == 2, "Upgrade the producer")
	cmd.action("halt", self)
	_check(not site.raising, "Stop an upgrade")
	cmd.action("switch", self)
	_check(not site.on, "Power switch")
	cmd.group(3, true)
	cmd.cancel()
	cmd.group(3, false)
	_check(v.sites == [site.id], "Remember buildings too")
	cmd.action("sell", self)
	_check(not g.find(site.id) and not cmd.busy(), "Sale removes the old selection")


func _groups() -> void:
	var g := Game.new()
	var s := g.player
	var cmd := Commands.new(g, Camera.new())
	var home := g.find(s.hq)
	var plant := g.structure(s, "power", CENTER)
	g.refresh(s, true)
	cmd.click(home.pos, false)
	cmd.click(plant.pos, true)
	plant.hp -= 100
	cmd.action("repair", self)
	_check(plant.repair_requested, "A healthy HQ does not block repairs to the rest of the group")
	cmd.action("switch", self)
	_check(not plant.on, "The HQ has no switch but the rest of the group does")
	s.credits = 5000
	for level in [2, 3]:
		home.raising = level
		g.finish_site(home)
	cmd.action("upgrade", self)
	_check(plant.raising == 2, "A fully upgraded HQ does not block the next upgrade")


func _lost_orders() -> void:
	var g := Game.new()
	var s := g.player
	var cmd := Commands.new(g, Camera.new())
	var hall := g.structure(s, "barracks", CENTER)
	var tank := g.spawn(s, "tank", CENTER + Vector2(250, 0))
	var engineer := g.spawn(s, "engineer", CENTER - Vector2(250, 0))
	g.refresh(s, true)
	cmd.click(hall.pos, false)
	cmd.action("rally", self)
	_check(cmd.view.rallying, "Choose the Barracks rally point")
	g.remove(hall)
	cmd.track(tank.pos)
	_check(not cmd.busy(), "Losing the producer puts away its rally flag")
	cmd.cancel()
	cmd.click(tank.pos, false)
	cmd.click(engineer.pos, true)
	cmd.action("capture", self)
	_check(cmd.view.aim == "capture", "Arm capture for the engineer in a group")
	g.remove(engineer)
	cmd.track(tank.pos)
	_check(not cmd.aiming() and cmd.view.army == [tank.id], "A tank alone cannot finish a capture")


func _wall() -> void:
	var h := Terrain.START[0]
	var g := Game.new({}, h)
	var s := g.player
	var cmd := Commands.new(g, Camera.new())
	var v := cmd.view
	s.place("power", h + Vector2(0, 420))
	g.update(10)
	s.place("barracks", h - Vector2(0, 410))
	g.update(14)
	var a := h + Vector2(260,-260) / Terrain.GROUND
	var b := h + Vector2(260,260) / Terrain.GROUND
	cmd.choose("wall")
	cmd.hold_on("wall", a)
	cmd.track(b)
	_check(v.valid and v.wall.size() == 11 and v.wall_cost == 11 * Buildings.price("wall"), "Count and whole-line cost")
	var bank := s.credits
	s.credits = v.wall_cost - 1
	cmd.track(b)
	_check(not v.valid and not v.site_issue.is_empty(), "Check total price before ordering")
	s.credits = bank
	cmd.click(b, false)
	_check(s.forts.size() == 11 and s.projects.size() == 1 and s.credits == bank - 220, "One wall drag, one crew")
	g.update(9)
	cmd.choose("gate")
	var point := h + Vector2(265, 4)
	cmd.track(point)
	_check(v.valid and v.pointer.is_equal_approx(h + Vector2(260, 0)) and absf(cos(v.angle)) < 0.001, "Snap and turn a gate")
	cmd.click(point, false)
	_check(s.forts.size() == 9 and s.forts.back().kind == "gate", "Gate replaces three sections")


func _support() -> void:
	var g := Game.new()
	var s := g.player
	var cmd := Commands.new(g, Camera.new())
	var v := cmd.view
	var bunker := g.structure(s, "bunker", CENTER)
	var rifle := g.spawn(s, "rifle", CENTER - Vector2(220, 0))
	var engineer := g.spawn(s, "engineer", CENTER + Vector2(0, 120))
	var tank := g.spawn(s, "tank", CENTER - Vector2(420, 0))
	var depot := g.structure(s, "depot", CENTER - Vector2(850, 0))
	var plant := g.structure(g.rival, "power", CENTER + Vector2(310, 0))
	for side in g.sides:
		g.refresh(side, true)
	cmd.click(rifle.pos, false)
	cmd.click(tank.pos, true)
	cmd.move(bunker.pos)
	g.update(2)
	cmd.track(CENTER)
	_check(rifle.inside == bunker.id and v.army == [tank.id], "Only the squad enters the Bunker")
	cmd.click(CENTER, false)
	cmd.action("leave", self)
	_check(not rifle.inside and not bunker.garrison, "Empty a selected Bunker")
	tank.hp -= 70
	cmd.click(tank.pos, false)
	cmd.move(depot.pos)
	_check(tank.order.target == depot.id and tank.retreating, "Send the vehicle to service")
	g.update(12)
	_check(tank.hp == tank.max_hp and not tank.retreating, "Repaired vehicle returns to the field")
	cmd.action("refit", self)
	g.update(4)
	_check(tank.level == 2, "Refit the selected tank")
	cmd.click(engineer.pos, false)
	bunker.hp -= 100
	cmd.move(bunker.pos)
	g.update(3)
	_check(bunker.hp > bunker.max_hp - 100 and engineer.order.target == bunker.id, "Engineer repairs an allied structure")
	cmd.action("primary", self)
	plant.hp = 300
	cmd.move(plant.pos)
	_check(engineer.order.type == "capture", "Issue a capture order")
	g.update(6)
	cmd.track(plant.pos)
	_check(plant.owner == s.id and not g.find(engineer.id) and not v.army, "Capture consumes and deselects the engineer")


func _plans() -> void:
	var g := Game.new()
	var s := g.player
	var cmd := Commands.new(g, Camera.new())
	var v := cmd.view
	var book = s.orders
	var at := Terrain.START[0] - Vector2(0, 245)
	s.credits = 0
	cmd.action("auto/plan", self)
	cmd.choose("bunker")
	cmd.track(at)
	_check(v.planning and v.valid and not book.plans, "Preview a locked, unfunded site without adding it")
	cmd.click(at, false)
	cmd.track(at)
	_check(v.planning and not v.valid and book.plans.size() == 1, "Preview detects a duplicate plan")
	cmd.choose("bunker")
	cmd.track(at)
	_check(v.valid and book.plans.size() == 1, "Preview removal leaves the order in place")
	cmd.click(at, false)
	_check(not book.plans and not s.credits, "Unmark a site")
	cmd.action("auto/rally", self)
	cmd.track(at)
	_check(v.rallying and v.valid and book.rally != at, "Preview a global rally point")
	cmd.click(at, false)
	_check(not cmd.aiming() and book.rally == at, "Set a global rally point")
	var watch := Vector2(80, 90)
	cmd.action("auto/watch_at", self)
	cmd.track(watch)
	_check(v.valid and book.watch_at != watch, "Preview a drone watch without committing it")
	cmd.click(watch, false)
	_check(book.watch_at == watch and book.rally == at and not cmd.aiming(), "Drone watch leaves the rally point alone")
	cmd.action("auto/watch_at/clear", self)
	_check(book.watch_at == Vector2(-1, -1), "Clear the drone watch")
	cmd.action("auto/clear_rally", self)
	cmd.action("auto/fill", self)
	cmd.action("auto/more/retreat", self)
	_check(book.rally != at and book.fill and book.retreat == 45, "Standing orders through console keys")


func _blocked_attack() -> void:
	var g := Game.new()
	var s := g.player
	var cmd := Commands.new(g, Camera.new())
	var enemy := g.find(g.rival.hq)
	var free := g.find(s.vanguard)
	var boxed := g.spawn(s, "tank", g.find(s.hq).pos)
	s.scouted[enemy.id] = enemy
	g.refresh(s, true)
	var ids := [free.id, boxed.id]
	_check(cmd._attack(ids, enemy.id) == "Declare war first" and free.order.type == "hold", "All members respect the ceasefire")
	s.declare_war()
	var notices := []
	cmd.message.connect(func(text, bad): notices.append([text, bad]))
	_check(cmd._attack(ids, enemy.id) == "" and free.order.target == enemy.id and boxed.order.type == "hold",
			"One blocked vehicle cannot pin the whole army at home")
	_check(notices.size() == 1 and notices[0][1] and "1 of 2" in notices[0][0], "Tell the player how many could attack")
