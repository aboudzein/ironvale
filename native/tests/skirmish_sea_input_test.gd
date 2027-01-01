extends "res://tests/skirmish_input_test.gd"
## A placement preview must give both the builder and the standing plan
## the very same site, even if there was no motion event before release.
var refusal := ""


class Plans:
	var plans := []

	func _init(_owner) -> void:
		pass

	func plan(kind: String, pos: Vector2, angle: float) -> String:
		plans.append({"kind": kind, "pos": pos, "angle": angle})
		return ""


class Builder:
	var buildings := []
	var orders := Plans.new(self)
	var free_deposits := [0, 2]
	var issue := ""

	func missing(_kind: String) -> Array:
		return []

	func offshore_deposits() -> Array:
		return free_deposits

	func problem(_kind: String, _pos: Vector2, _angle: float) -> String:
		return issue

	func place(kind: String, pos: Vector2, angle: float) -> String:
		buildings.append({"id": 1, "kind": kind, "pos": pos, "angle": angle})
		return ""


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(preload("res://tests/fixtures/bay.json").data))
	_placement()
	print("Skirmish sea input: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _placement() -> void:
	var sites := {"shipyard": "shore", "coastal": "coast", "offshore": "deposit"}
	var added := []
	for kind in sites:
		if Buildings.spec(kind).is_empty():
			var rule := Buildings.PackWeapon.new()
			rule.SPEC = {"site": sites[kind]}
			Buildings._scripts[kind] = rule
			added.append(kind)
	var builder := Builder.new()
	orders = Commands.new({"player": builder}, camera)
	orders.message.connect(func(text, bad): refusal = text if bad else "")
	hud.edge = camera.field_rect().end.x
	var v := orders.view
	orders.choose("shipyard")
	for point: Vector2 in [Vector2(1620, 1800), Vector2(3500, 1860), Vector2(1850, 1270), Vector2(2530, 1720)]:
		var edge := Terrain.shore(point)
		for turn in 8:
			camera.center = point
			camera.yaw = turn * PI / 4
			orders.track(point)
			_check(v.valid and v.pointer.is_equal_approx(edge.pos), "Snap to the coast from either side")
			_check(Vector2.from_angle(v.angle).is_equal_approx(edge.normal), "Slip faces the sea at every camera turn")
			_click(camera.anchor(), MOUSE_BUTTON_LEFT, true)
			var site: Dictionary = builder.buildings.back()
			_check(site.pos.is_equal_approx(edge.pos) and is_equal_approx(site.angle, edge.normal.angle()), "Build the preview")
	var far := Vector2(1619, 1800)
	orders.track(far)
	_check(not v.valid and v.pointer == far and v.angle == 0 and v.site_issue == "Build it on the shore", "Beyond 120")
	orders.click(far, false)
	_check(refusal == v.site_issue and builder.buildings.size() == 32, "Do not pay for a refused site")
	builder.issue = "No way out to sea"
	orders.track(Vector2(1780, 1880))
	_check(not v.valid and v.pointer.x == 1740 and v.issue == builder.issue, "Keep a refused slip on the shore")
	orders.choose("coastal")
	builder.issue = "Too far from the shore"
	orders.track(far)
	_check(v.issue == builder.issue and v.pointer == far, "The battery stays where pointed")
	builder.issue = ""
	orders.choose("offshore")
	var deposit := Terrain.DEPOSITS[0]
	orders.track(deposit + Vector2(120, 0))
	_check(v.valid and v.pointer == deposit and v.angle == 0, "Snap to a known free deposit at 120")
	orders.track(deposit + Vector2(0, 121) / Terrain.GROUND)
	_check(not v.valid and v.issue == "Build it on an offshore deposit", "Measure in ground units")
	orders.track(Terrain.DEPOSITS[1] + Vector2(20, 0))
	_check(not v.valid and v.pointer != Terrain.DEPOSITS[1], "Never offer a hidden, occupied or burning deposit")
	orders.click(deposit + Vector2(30, 40), true)
	_check(builder.buildings.back().pos == deposit, "Place a rig at the center")
	_press(KEY_L)
	orders.track(deposit + Vector2(10, 0))
	_check(v.valid and builder.orders.plans.is_empty(), "Hover does not mark a deposit")
	builder.free_deposits.clear()
	orders.click(deposit + Vector2(10, 0), false)
	_check(not v.valid and builder.orders.plans.is_empty(), "Recheck before marking a deposit")
	orders.choose("shipyard")
	orders.click(Vector2(3450, 1800), false)
	var plan: Dictionary = builder.orders.plans.back()
	_check(plan.pos.is_equal_approx(Vector2(3410, 1800)) and Vector2.from_angle(plan.angle).is_equal_approx(Vector2.LEFT),
		"Standing orders keep the exact shore and bearing")
	for kind in added:
		Buildings._scripts.erase(kind)
