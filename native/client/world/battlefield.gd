extends Node2D
## Read-only presentation. Camera and command handling live in the client.
## Only animation state is kept here, so replacing a mission clears all effects.

const Landscape = preload("res://client/world/landscape.gd")
const Actors = preload("res://client/world/actors.gd")
const Indicators = preload("res://client/world/indicators.gd")
const Effects = preload("res://client/world/effects.gd")

var _game
var _view := {}
var _fx := Effects.new()
var _time := 0.0
var _headings := {}
var _flipped := {}
var _last_shot := -1.0


func setup(mission) -> void:
	_game = mission
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(Landscape.new())


func present(view: Dictionary, events: Array, dt: float) -> void:
	_view = view
	_time += dt
	for event: Dictionary in events:
		if event.type == "sell":
			_flipped.erase(event.pos)
		elif event.type == "shot":
			match event.kind:
				"tank":
					_last_shot = _time
				"cannon", "missile":
					_flipped[event.from] = event.to.x > event.from.x
	_fx.advance(events, _game, _time)

	# Blend across path corners without modifying the headings used by combat.
	var turn := 1.0 - exp(-19.0 * dt)
	var next := {}
	for unit: Dictionary in _game.enemies:
		next[unit.id] = lerp_angle(_headings.get(unit.id, unit.angle), unit.angle, turn)
	var angle: float = _game.tank.angle
	next[-1] = lerp_angle(_headings.get(-1, angle), angle, turn)
	_headings = next
	queue_redraw()


func _draw() -> void:
	if _view.is_empty():
		return
	var bounds := (get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()).grow(265)
	_fx.ground(self, _time)
	Indicators.markers(self, _game, _time, bounds)
	Indicators.ranges(self, _game, _view, _time)
	_draw_actors(bounds)
	for unit: Dictionary in _game.enemies:
		if bounds.has_point(unit.pos):
			Actors.enemy_health(self, unit)
	Actors.health(self, _game.buildings[0].pos, _game.hp)
	_fx.draw(self, _time)
	Indicators.preview(self, _game, _view)


func _draw_actors(bounds: Rect2) -> void:
	var visible_units := []
	for site in _game.buildings.size():
		var b: Dictionary = _game.buildings[site]
		if bounds.has_point(b.pos):
			visible_units.append({"actor": b, "site": site})
	for unit: Dictionary in _game.enemies:
		if bounds.has_point(unit.pos):
			visible_units.append({"actor": unit, "site": -2})
	if bounds.has_point(_game.tank.pos):
		visible_units.append({"actor": _game.tank, "site": -1})
	visible_units.sort_custom(func(a, b): return a.actor.pos.y < b.actor.pos.y)
	for item: Dictionary in visible_units:
		var u: Dictionary = item.actor
		if item.site == -2:
			Actors.vehicle(self, u, _time, _headings[u.id], _game.phase == "combat", false, false, 0)
		elif item.site == -1:
			var kick := 4 * pow(maxf(0, 1 - (_time - _last_shot) / 0.15), 2)
			Actors.vehicle(self, u, _time, _headings[-1], u.moving, true, _view.tank_selected, kick)
		else:
			var focused: bool = item.site == _view.selected or item.site == _view.hover
			Actors.structure(self, u, _game.catalog[u.kind], _time, _flipped.get(u.pos, false), focused)
