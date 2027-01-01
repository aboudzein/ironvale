extends "res://tests/skirmish_input_test.gd"
## Use the same pointer events, view and camera as a match. Positions on the
## glass are deliberately shared by a ground unit and the aircraft above it.
const Aloft = preload("res://client/skirmish/sky.gd")
const CENTER := Vector2(5760, 3840)


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	_picking()
	_follow()
	_orders()
	_mixed_attack()
	_marks()
	_lost_strike()
	_restore()
	print("Skirmish air input: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _field() -> void:
	game = Game.new({"commander": false})
	camera = Camera.new()
	camera.center = CENTER
	hud.edge = camera.field_rect().end.x
	orders = Commands.new(game, camera)


class DrawnWing:
	var planes := {}

	func find(id: int):
		return planes.get(id)


func _picking() -> void:
	for kind in ["jet", "gunship", "drone"]:
		_field()
		var below := game.spawn(game.player, "tank", CENTER)
		var surface := game.structure(game.player, "airfield", CENTER)
		orders.wing = DrawnWing.new()
		var v := orders.view
		var craft := game.spawn(game.player, kind, CENTER)
		var peer := game.spawn(game.player, kind, CENTER)
		var far := game.spawn(game.player, kind, CENTER)
		craft.home = surface.id
		for phase in [["parked", 0.0], ["rolling", 0.0], ["flying", 0.35], ["flying", 1.0], ["landing", 0.65]]:
			craft.flight = phase[0]
			craft.height = phase[1]
			craft.armor = "light" if craft.height == 0 else "air"
			for turn in 8:
				camera.yaw = turn * PI / 4
				for zoom: float in [camera.scale_min(), Camera.home_zoom(), Camera.MAX_ZOOM]:
					camera.zoom = zoom
					# At maximum zoom a high jet can be a whole screen above its shadow.
					camera.center = CENTER
					craft.pos = camera.to_world(camera.anchor() + camera.anchor() - Aloft.to_screen(camera, craft))
					var at := Aloft.to_screen(camera, craft)
					orders.wing.planes.clear()
					if craft.height > 0 and craft.height < 1:
						# Move the record beyond the pick radius along the ground
						# or in height alone. Its wingman is drawn on screen too.
						orders.wing.planes[craft.id] = {"spot": craft.pos, "up": craft.height}
						if craft.flight == "landing":
							craft.height = 0.0
						else:
							craft.pos = camera.to_world(camera.to_screen(craft.pos) + Vector2(140, 0) * zoom)
					below.pos = camera.to_world(at)
					peer.pos = camera.to_world(at + Vector2(400, 0) + camera.anchor() - Aloft.to_screen(camera, peer))
					if orders.wing.planes:
						orders.wing.planes[peer.id] = {"spot": peer.pos, "up": peer.height}
						peer.pos = camera.to_world(at + Vector2(750, 0))
					far.pos = camera.to_world(at + Vector2(0, -448))
					var label := "%s %s, turn %d, zoom %.2f" % [kind, phase[0], turn, zoom]
					orders.track(camera.to_world(at))
					_check(v.hover == craft.id, "Hover " + label)
					_click(at)
					_check(v.army == [craft.id] and not v.sites, "Pick " + label)
					_click(at, MOUSE_BUTTON_LEFT, false, true)
					_check(v.army == [craft.id, peer.id], "Double-click " + label)
					below.pos = camera.to_world(at - Vector2(340, 0))
					_button(at - Vector2(6, 6), true)
					_button(at + Vector2(6, 6), false)
					_check(v.army == [craft.id], "Box " + label)
					orders.cancel()
					craft.pos = CENTER
					craft.height = phase[1]
					peer.pos = CENTER


func _follow() -> void:
	_field()
	var jet := game.spawn(game.player, "jet", CENTER)
	var drone := game.spawn(game.player, "drone", CENTER + Vector2(240, 0))
	_click(Aloft.to_screen(camera, jet))
	_click(Aloft.to_screen(camera, drone), MOUSE_BUTTON_LEFT, true)
	_press(KEY_2, true)
	_press(KEY_T)
	_press(KEY_2, false, true)
	_check(orders.view.army == [jet.id, drone.id], "Recall both aircraft")
	_press(KEY_2, false, true)
	camera.advance(1, camera.size, Vector2.ZERO)
	var mid := (Aloft.to_screen(camera, jet) + Aloft.to_screen(camera, drone)) / 2
	_check(mid.distance_to(camera.anchor()) < 1, "Center the group at flight height")
	for craft in [jet, drone, jet]:
		_press(KEY_TAB)
		_check(orders.view.army == [craft.id], "Tab stays within the flight")
	_press(KEY_I)
	camera.advance(1, camera.size, Vector2.ZERO)
	var scale := camera.zoom
	for turn in 8:
		camera.orbit(1)
		camera.advance(1, camera.size, Vector2.ZERO)
		var yaw := camera.yaw
		for corner in [Vector2.ZERO, Vector2(Terrain.WORLD.x, 0), Terrain.WORLD, Vector2(0, Terrain.WORLD.y)]:
			for step in 16:
				jet.pos = corner.lerp(CENTER, step * 0.001)
				jet.height = sin(PI * step / 16.0)
				camera.advance(1.0 / 30.0, camera.size, Vector2.ZERO)
				orders.track(Vector2(-1, -1))
				var drawn := Aloft.to_screen(camera, jet)
				_check(drawn.distance_to(camera.anchor()) < 2 and is_equal_approx(camera.yaw, yaw)
					and is_equal_approx(camera.zoom, scale), "Follow the jet without rolling or changing zoom")
	_press(KEY_I)
	camera.advance(1, camera.size, Vector2.ZERO)
	_check(not camera.inspecting and is_equal_approx(camera.zoom, Camera.home_zoom()), "Return from flight inspection")


func _orders() -> void:
	_field()
	var base := Vector2(8000, 3700)
	camera.center = base
	var s := game.player
	var strip := game.structure(s, "airfield", base + Vector2(370, 20))
	var tank := game.spawn(s, "tank", base - Vector2(150, 0))
	var drone := game.spawn(game.player, "drone", base)
	var jet := game.spawn(game.player, "jet", base + Vector2(150, 0))
	var enemy := game.structure(game.rival, "power", base + Vector2(0, 180))
	game.refresh(s, true)
	s.declare_war()
	var v := orders.view
	var ids := [tank.id, drone.id, jet.id]
	var group := [tank, drone, jet]
	for u in group:
		_click(Aloft.to_screen(camera, u), MOUSE_BUTTON_LEFT, u != tank)
	_check(v.army == ids, "Select both layers")
	var start := base + Vector2(250, -230)
	var end := base + Vector2(350, -110)
	_click(camera.to_screen(start), MOUSE_BUTTON_RIGHT)
	_check(group.all(func(u): return u.order.type == "move") and drone.order.pos == start, "Move both layers")
	_press(KEY_V)
	_click(camera.to_screen(end))
	_check(group.all(func(u): return u.order.type == "guard") and drone.order.pos == end, "Guard with both layers")
	_click(camera.to_screen(enemy.pos), MOUSE_BUTTON_RIGHT)
	_check(group.all(func(u): return u.order.target == enemy.id), "Include the unarmed drone in attacks")
	orders.track(strip.pos)
	_check(v.intent == "home", "Show return order over an Airfield")
	_click(camera.to_screen(strip.pos), MOUSE_BUTTON_RIGHT)
	_check(drone.order.type == "home" and jet.order.type == "home" and tank.order.target == enemy.id, "Return only aircraft to their pads")
	_press(KEY_Z)
	_click(camera.to_screen(start))
	orders.track(end)
	_check(v.aim == "patrol" and v.patrol == start and v.pointer == end and v.valid and jet.order.type == "home", "Preview a patrol")
	_click(camera.to_screen(start))
	_check(jet.order.type == "home" and v.patrol == start, "Reject a point patrol")
	_click(camera.to_screen(end))
	_check(jet.order.type == "patrol" and drone.order.pos == start and drone.order.to == end and not orders.aiming(), "Commit patrol on second click")
	for key in [KEY_ESCAPE, KEY_Z, KEY_COMMA]:
		_press(KEY_Z)
		_click(camera.to_screen(start))
		_press(key)
		_check(v.patrol == Vector2(-1, -1) and not orders.aiming() and v.army == ids, "Clear unfinished patrol, keep selection")
	_check(jet.order.type == "home" and drone.order.type == "home" and tank.order.target == enemy.id, "Home key does not move the tank")
	action("pad/%d" % jet.id)
	_check(v.army == [jet.id], "A pad selects its aircraft")
	_click(camera.to_screen(tank.pos))
	_press(KEY_Z)
	_press(KEY_COMMA)
	_check(not orders.aiming() and tank.order.target == enemy.id, "Ground units cannot fly")


func _mixed_attack() -> void:
	_field()
	var base := Vector2(8000, 3700)
	camera.center = base
	var s := game.player
	var jet := game.spawn(s, "jet", base - Vector2(240, 0))
	var drone := game.spawn(s, "drone", base - Vector2(120, 0))
	var rocket := game.spawn(s, "rocket", base)
	var flak := game.spawn(s, "flaktrack", base + Vector2(120, 0))
	var tank := game.spawn(s, "tank", base + Vector2(240, 0))
	var foe := game.spawn(game.rival, "drone", base + Vector2(0, 210))
	foe.flight = "flying"
	foe.height = 1.0
	foe.armor = "air"
	game.refresh(s, true)
	s.declare_war()
	for u in [jet, drone, rocket, flak, tank]:
		_click(Aloft.to_screen(camera, u), MOUSE_BUTTON_LEFT, u != jet)
	_check(orders.view.army.size() == 5, "Select weapons for both layers")
	_click(Aloft.to_screen(camera, foe), MOUSE_BUTTON_RIGHT)
	_check([rocket, flak, drone].all(func(u): return u.order.target == foe.id)
			and not jet.order.target and not tank.order.target, "Attack a flying target with anti-air and a watching drone")
	foe.flight = "parked"
	foe.height = 0.0
	foe.armor = "light"
	s.hold([flak.id])
	_click(Aloft.to_screen(camera, foe), MOUSE_BUTTON_RIGHT)
	_check([jet, drone, rocket, tank].all(func(u): return u.order.target == foe.id)
			and flak.order.type == "hold", "Attack a parked aircraft with ground weapons")


class AirDesk extends Console:
	var map_rect := Rect2(1300, 0, 270, 174)


func map_point(at: Vector2) -> Vector2:
	return (at - hud.map_rect.position) / hud.map_rect.size * Terrain.WORLD


func _marks() -> void:
	hud = AirDesk.new()
	_field()
	var s := game.player
	var strip := game.structure(s, "airfield", CENTER + Vector2(345, 140))
	var jet := game.spawn(game.player, "jet", CENTER)
	var hidden := game.structure(game.rival, "power", CENTER - Vector2(355, 50))
	s.scouted[hidden.id] = hidden.duplicate(true)
	var v := orders.view
	var at := camera.to_screen(hidden.pos)
	var mini: Vector2 = (hud.map_rect.position + hidden.pos / Terrain.WORLD * hud.map_rect.size).round()
	_click(Aloft.to_screen(camera, jet))
	_press(KEY_PERIOD)
	orders.track(CENTER)
	_check(v.aim == "mark" and not v.valid and not v.hover, "Only a scouted enemy site can be marked")
	_click(camera.anchor())
	_check(not s.orders.marks and v.aim == "mark", "Try a different target")
	orders.track(hidden.pos)
	_check(v.valid and v.hover == hidden.id, "Find a known building through fog")
	_click(at)
	_check(s.orders.marks == [hidden.id] and not orders.aiming(), "Mark from a jet")
	_click(camera.to_screen(strip.pos))
	_press(KEY_PERIOD)
	var previous := camera._aim
	_button(mini, true)
	var motion := InputEventMouseMotion.new()
	motion.position = mini + Vector2.ONE
	controls.handle(motion, self)
	orders.track(map_point(mini), hud.map_rect.size)
	_check(v.hover == hidden.id and v.valid and camera._aim == previous, "Minimap target holds the camera still")
	_button(mini, false)
	_check(not s.orders.marks and not orders.aiming() and v.sites == [strip.id], "Unmark from an Airfield")
	_press(KEY_PERIOD)
	_click(mini, MOUSE_BUTTON_LEFT, true)
	_check(v.aim == "mark" and s.orders.marks == [hidden.id], "Keep marking with Shift")
	_click(at)
	_check(not s.orders.marks and not orders.aiming(), "Unmark in the field")
	_press(KEY_PERIOD)
	_button(mini, true)
	game.remove(strip)
	orders.track(CENTER)
	_button(mini, false)
	_check(not orders.busy() and camera._aim == previous and not s.orders.marks, "Loss between press and release cancels marking")


func _restore() -> void:
	_field()
	var jet := game.spawn(game.player, "jet", CENTER)
	var tank := game.spawn(game.player, "tank", CENTER + Vector2(200, 0))
	var start := CENTER + Vector2(240, 140)
	var prior: Dictionary = jet.order.duplicate(true)
	_click(Aloft.to_screen(camera, jet))
	_press(KEY_I)
	_press(KEY_Z)
	_click(camera.to_screen(start))
	var saved: Dictionary = bytes_to_var(var_to_bytes(orders.panel(hud)))
	camera = Camera.new()
	orders = Commands.new(game, camera)
	orders.restore_panel(saved, hud)
	_check(orders.view.army == [jet.id] and camera.inspecting, "Resume the selected jet in follow mode")
	_check(orders.view.patrol == start and orders.view.aim == "patrol" and jet.order == prior, "Keep the first point without issuing patrol")
	var end := CENTER + Vector2(350, 240)
	_click(camera.to_screen(end))
	_check(jet.order.type == "patrol" and jet.order.pos == start and jet.order.to == end, "Finish patrol after loading")
	orders.cancel()
	for patch in [{"flight": [jet.id, jet.id]}, {"flight": [tank.id]}, {"flight": [game.player.hq]},
			{"flight": [game.rival.vanguard]}, {"flight": ["jet"]}, {"follow": 1},
			{"patrol": Vector2.INF}, {"patrol": Vector2(-50, 10)}, {"patrol": "bad"}]:
		orders.restore_panel(saved.merged(patch, true), hud)
		_check(not orders.busy() and not camera.inspecting, "Ignore invalid aircraft panel")
	orders.restore_panel({"flight": [tank.id, jet.id], "follow": false}, hud)
	_check(orders.view.army == [jet.id, tank.id] and not orders.aiming(), "Restore mixed selection")


func _lost_strike() -> void:
	_field()
	var side := game.player
	var strip := game.structure(side, "airfield", CENTER + Vector2(350, 0))
	game.structure(side, "power", CENTER + Vector2(600, 200))
	for pad in 2:
		var jet := game.spawn(side, "jet", game.Pads.spot(strip, pad))
		game.Pads.bind(jet, strip, pad)
		game.Flight._park(game, jet, strip)
	var tank := game.spawn(side, "tank", CENTER)
	game.refresh(side, true)
	side.declare_war()
	_click(camera.to_screen(tank.pos))
	_press(KEY_SPACE)
	_check(orders.view.targeting and orders.view.army == [tank.id], "Aim a strike over a selected tank")
	var at := camera.to_screen(strip.pos)
	_button(at, true)
	side.switch(strip.id)
	orders.track(strip.pos)
	_button(at, false)
	_check(not orders.aiming() and orders.view.army == [tank.id], "Losing an airstrike between press and release picked a building")
