extends "res://tests/skirmish_input_test.gd"
## Drive the orders through the same controls as a match on River Bay.
const WEST := Vector2(1740, 1820)
var refusal := ""


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(preload("res://tests/fixtures/bay.json").data))
	_placement()
	print("Skirmish sea input: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _field() -> void:
	game = Game.new({"commander": false})
	camera = Camera.new()
	camera.center = WEST
	hud.edge = camera.field_rect().end.x
	orders = Commands.new(game, camera)
	orders.message.connect(func(text, bad): refusal = text if bad else "")
	refusal = ""


func _placement() -> void:
	_field()
	var s := game.player
	s.credits = 50000
	game.structure(s, "factory", WEST + Vector2(-440, 600))
	game.structure(s, "radar", WEST - Vector2(300, 0))
	game.refresh(s, true)
	var v := orders.view
	orders.choose("shipyard")
	for point: Vector2 in [WEST - Vector2(120, 0), Vector2(3500, 1860), Vector2(1850, 1270), Vector2(2530, 1720)]:
		var edge := Terrain.shore(point)
		for turn in 8:
			camera.yaw = turn * PI / 4
			orders.track(camera.to_world(camera.to_screen(point)))
			_check(v.pointer.is_equal_approx(edge.pos), "Snap to either bank, the bend and the island")
			_check(Vector2.from_angle(v.angle).is_equal_approx(edge.normal), "Slip faces the sea at every camera turn")
	var far := WEST - Vector2(121, 0)
	orders.track(far)
	_check(not v.valid and v.pointer == far and v.angle == 0 and v.site_issue == "Build it on the shore", "Beyond 120")
	var before := s.credits
	orders.click(far, false)
	_check(refusal == v.site_issue and s.credits == before, "Do not pay for a refused site")
	orders.choose("coastal")
	orders.track(WEST - Vector2(221, 0))
	_check(not v.valid and v.issue == "Too far from the shore", "Battery needs a nearby shore")
	orders.track(far)
	_check(v.valid and v.pointer == far, "The battery stays where pointed")
	orders.choose("shipyard")
	_press(KEY_L)
	orders.track(WEST - Vector2(120, 0))
	_check(v.valid and s.orders.plans.is_empty(), "Hover does not mark a shore")
	orders.click(WEST - Vector2(120, 0), false)
	var plan: Dictionary = s.orders.plans.back()
	_check(plan.pos.is_equal_approx(WEST) and is_zero_approx(plan.angle), "Plan at the snap limit")
	_press(KEY_L)
	orders.choose("shipyard")
	_click(camera.to_screen(WEST + Vector2(110, 0)))
	var yard: Dictionary = s.buildings.back()
	_check(yard.kind == "shipyard" and yard.pos.is_equal_approx(plan.pos) and yard.angle == plan.angle, "Build the same site as the plan")
	game.update(Buildings.seconds("shipyard") + 0.1)
	orders.choose("offshore")
	var deposit := Terrain.DEPOSITS[0]
	orders.track(deposit + Vector2(120, 0))
	_check(v.valid and v.pointer == deposit and v.angle == 0, "Snap to a known free deposit at 120")
	orders.track(deposit + Vector2(0, 121) / Terrain.GROUND)
	_check(not v.valid and v.issue == "Build it on an offshore deposit", "Measure in ground units")
	orders.track(Terrain.DEPOSITS[1] + Vector2(20, 0))
	_check(not v.valid and v.pointer != Terrain.DEPOSITS[1], "Never offer a hidden deposit")
	orders.click(deposit + Vector2(30, 40), true)
	_check(s.buildings.back().kind == "offshore" and s.buildings.back().pos == deposit, "Place a rig at the center")
	_press(KEY_L)
	var count: int = s.orders.plans.size()
	orders.click(deposit + Vector2(10, 0), false)
	_check(not v.valid and s.orders.plans.size() == count, "Do not plan on an occupied deposit")
	_press(KEY_L)
	game.update(Buildings.seconds("offshore") + 0.1)
	orders.choose("coastal")
	var battery := WEST + Vector2(-150, 220)
	_click(camera.to_screen(battery))
	_check(s.buildings.back().kind == "coastal" and s.buildings.back().pos.is_equal_approx(battery),
		"Build on land without snapping the battery to the water")
