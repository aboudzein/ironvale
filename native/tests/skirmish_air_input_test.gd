extends "res://tests/skirmish_input_test.gd"
## Use the same pointer events, view and camera as a match. Positions on the
## glass are deliberately shared by a ground unit and the aircraft above it.
const Aloft = preload("res://client/skirmish/sky.gd")
const CENTER := Vector2(5760, 3840)


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	_picking()
	print("Skirmish air input: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _field() -> void:
	game = Game.new({"commander": false})
	camera = Camera.new()
	camera.center = CENTER
	hud.edge = camera.field_rect().end.x
	orders = Commands.new(game, camera)


func _aircraft(kind: String, pos: Vector2) -> Dictionary:
	var u := game.spawn(game.player, "scout", pos)
	u.merge({"kind": kind, "height": 1.0, "flight": "flying", "layer": "air",
		"home": 0, "pad": -1, "arms": 1.0, "left": 0, "run": {}, "radius": 21.0}, true)
	return u


func _picking() -> void:
	for kind in ["jet", "gunship", "drone"]:
		_field()
		var below := game.spawn(game.player, "tank", CENTER)
		var surface := game.structure(game.player, "factory", CENTER)
		var v := orders.view
		var craft := _aircraft(kind, CENTER)
		var peer := _aircraft(kind, CENTER)
		var far := _aircraft(kind, CENTER)
		craft.home = surface.id
		for phase in [["parked", 0.0], ["rolling", 0.0], ["flying", 0.35], ["flying", 1.0], ["landing", 0.65]]:
			craft.flight = phase[0]
			craft.height = phase[1]
			craft.layer = "ground" if craft.height == 0 else "air"
			for turn in 8:
				camera.yaw = turn * PI / 4
				for zoom: float in [camera.scale_min(), Camera.home_zoom(), Camera.MAX_ZOOM]:
					camera.zoom = zoom
					# At maximum zoom a high jet can be a whole screen above its shadow.
					camera.center = CENTER
					craft.pos = camera.to_world(camera.anchor() + camera.anchor() - Aloft.to_screen(camera, craft))
					var at := Aloft.to_screen(camera, craft)
					below.pos = camera.to_world(at)
					peer.pos = camera.to_world(at + Vector2(260, 0) + camera.anchor() - Aloft.to_screen(camera, peer))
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
					peer.pos = CENTER
