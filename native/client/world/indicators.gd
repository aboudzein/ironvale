extends Node2D
## Screen-facing tactical graphics. Only the 3D scene draws physical objects.
const Terrain = preload("res://game/terrain.gd")
const Combat = preload("res://game/combat.gd")
const ThreatReadout = preload("res://client/world/threat_readout.gd")
const Behavior = preload("res://game/behavior.gd")
const Defenses = preload("res://game/defenses.gd")
const SupportStations = preload("res://client/models/support_stations.gd")
const Camera = preload("res://client/input/camera.gd")
const Ink = preload("res://client/world/ink.gd")
const Effects = preload("res://client/world/effects.gd")
const RivalMarks = preload("res://client/world/rival_marks.gd")
const FONT = preload("res://assets/fonts/BarlowCondensed-Bold.ttf")
const CYAN := Color("81eaff")
const GOLD := Color("ffca54")
const CLEAR := Color("8df9a3")
const BLOCKED := Color("ff6c59")
const DARK := Color("101b24dc")
var _game
var _camera: Camera
var _view := {}
var _time := 0.0
var _effects := Effects.new()
var _rival := RivalMarks.new()


func setup(mission, camera: Camera) -> void:
	_game = mission
	_camera = camera
	_effects.camera = camera
	_rival.setup(mission, camera)


func present(view: Dictionary, events: Array, t: float) -> void:
	_view = view
	_time = t
	_effects.advance(events, _game, _time)
	_rival.present(view, events, _time)
	queue_redraw()


func _draw() -> void:
	if _view.is_empty():
		return
	_effects.ground(self, _time)
	_rival.ground(self)
	_orders()
	if _game.no_rush and not _camera.inspecting:
		_dispatch()
	_selection()
	_markers()
	_effects.draw(self, _time)
	_rival.draw(self)
	ThreatReadout.draw(self, _game, _camera, _view)
	if _view.marquee.has_area():
		draw_rect(_view.marquee, Color(CYAN, 0.12))
		draw_rect(_view.marquee, CYAN, false, 1.75)
	if _view.planning or _view.rallying:
		_mode_hint()


func _zone(pos: Vector2, radius: float, tint: Color, fill := true) -> void:
	if radius <= 0:
		return
	var at := _camera.to_screen(pos)
	var r := radius * _camera.zoom
	if fill:
		Ink.ellipse(self, at, r, Terrain.ASPECT, Color(tint, 0.11))
	Ink.ellipse(self, at, r, Terrain.ASPECT, Color("121f2985"), 4.5)
	Ink.ellipse(self, at, r, Terrain.ASPECT, tint, 2.0)


func _coverage(pos: Vector2, stats: Dictionary, tint: Color, radar: bool) -> void:
	# At normal zoom the radar perimeter may extend beyond the entire screen.
	_zone(pos, stats.range, tint, not radar)
	if stats.get("minimum", 0) > 0:
		_zone(pos, stats.minimum, BLOCKED)


func _sweep(b: Dictionary) -> void:
	# The dish faces +Z. Project its heading onto the same ground plane as sight.
	var yaw := SupportStations.antenna_yaw(_time)
	var heading := _camera.yaw + PI / 2 - yaw
	var radius: float = b.stats.range * _camera.zoom
	var edge := Vector2.from_angle(heading) * radius
	draw_set_transform(_camera.to_screen(b.pos), 0, Vector2(1, Terrain.ASPECT))
	draw_polygon(PackedVector2Array([Vector2.ZERO, edge, edge.rotated(0.19)]),
			PackedColorArray([Color(CYAN, 0.055), Color(CYAN, 0.16), Color(CYAN, 0)]))
	draw_line(Vector2.ZERO, edge, Color(CYAN, 0.52), 1.6, true)
	draw_set_transform_matrix(Transform2D.IDENTITY)


func _orders() -> void:
	if _game.destination.x < 0:
		return
	var start := _camera.to_screen(_game.tank.pos)
	for waypoint in _game.tank_route():
		var end := _camera.to_screen(waypoint)
		draw_dashed_line(start, end, DARK, 4, 10, true, true)
		draw_dashed_line(start, end, CYAN, 2, 10, true, true)
		start = end
	Ink.ellipse(self, start, 15.0 + 9.0 * sin(_time * 4.0), Terrain.ASPECT, CYAN, 2.0)
	draw_circle(start, 4, CYAN, true, -1, true)


func _dispatch() -> void:
	var dispatch = _game.directives.dispatch
	for i in dispatch.plans.size():
		var site: Dictionary = dispatch.plans[i]
		var spec: Dictionary = _game.catalog[site.kind]
		var at := _camera.to_screen(site.pos)
		var radius: float = spec.radius * _camera.zoom
		if _camera.field_rect().grow(radius + 15).has_point(at) and _game.intel.known(site.pos):
			var remove: bool = _view.planning and _view.placing.is_empty() and Terrain.distance(_view.pointer, site.pos) <= spec.radius
			_blueprint(at, radius, i + 1, spec.name, remove)
	var rally: Vector2 = dispatch.rally
	if _game.intel.known(rally):
		_flag(_camera.to_screen(rally), GOLD)
	if _view.rallying and Terrain.inside(_view.pointer):
		var aim := _camera.to_screen(_view.pointer)
		var color := CLEAR if _view.valid else BLOCKED
		_flag(aim, color)
		for side in [Vector2.LEFT, Vector2.RIGHT]:
			draw_line(aim + side*10, aim + side*24, color, 2, true)


func _blueprint(at: Vector2, radius: float, number: int, title: String, remove: bool) -> void:
	var color := BLOCKED if remove else CYAN
	Ink.ellipse(self, at, radius, Terrain.ASPECT, Color(color, 0.14))
	Ink.ellipse(self, at, radius, Terrain.ASPECT, DARK, 3)
	draw_set_transform(at, 0, Vector2(1, Terrain.ASPECT))
	for i in 12:
		var start := TAU * i / 12.0
		draw_arc(Vector2.ZERO, radius, start, start + TAU / 16.0, 8, color, 2, true)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	# At wide zoom the numbered location remains legible without overlapping
	# neighboring names. Close up, keep the label within the footprint.
	if radius < 12:
		draw_circle(at, 4, color, true, -1, true)
		return
	var label := "REMOVE" if remove else title.to_upper()
	var size := FONT.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	if size + 43 <= radius * 1.95:
		var plate := Rect2((at - Vector2((size+40)*0.5,12)).round(), Vector2(size+40,24))
		draw_rect(plate, DARK)
		draw_string(FONT, plate.position + Vector2(32,18), label, HORIZONTAL_ALIGNMENT_LEFT, size+3, 16, color)
		at = plate.position + Vector2(13,12)
	draw_circle(at, 12, DARK, true, -1, true)
	draw_arc(at, 10, 0, TAU, 24, color, 1.3, true)
	draw_string(FONT, at + Vector2(-10,5), str(number), HORIZONTAL_ALIGNMENT_CENTER, 20, 14, color)


func _flag(at: Vector2, color: Color) -> void:
	Ink.ellipse(self, at, 16, Terrain.ASPECT, DARK)
	Ink.ellipse(self, at, 16, Terrain.ASPECT, color, 2)
	var tip := at - Vector2(0, 39)
	draw_line(at, tip, DARK, 5, true)
	draw_line(at, tip, color, 2, true)
	var flag := PackedVector2Array([tip, tip+Vector2(26,7), tip+Vector2(0,16)])
	draw_colored_polygon(flag, color)
	flag.append(tip)
	draw_polyline(flag, DARK, 1.5, true)


func _mode_hint() -> void:
	var mode := "RALLY" if _view.rallying else "PLAN"
	var tint := GOLD if _view.rallying else CYAN
	var hint := "Click a destination for new vehicles"
	if _view.planning:
		hint = "Pick a building card or click a marked site to remove it"
		if _view.placing != "":
			hint = "%s    /    Click to mark sites    •    Select the card again to stop placing" % _game.catalog[_view.placing].name
	if not _view.site_issue.is_empty():
		hint = _view.site_issue
		tint = BLOCKED
	var width := minf(FONT.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x, 620)
	var field := _camera.field_rect()
	var start := Vector2(field.get_center().x - (width + 144) * 0.5, field.end.y - 57).round()
	var panel := Rect2(start, Vector2(width + 144, 36))
	draw_rect(panel, DARK)
	draw_rect(Rect2(start, Vector2(4,36)), tint)
	draw_string(FONT, start + Vector2(13,24), mode, HORIZONTAL_ALIGNMENT_LEFT, 55, 18, tint)
	draw_string(FONT, start + Vector2(72,24), hint, HORIZONTAL_ALIGNMENT_LEFT, width + 2, 18, Color.WHITE)
	var key := Rect2(panel.end - Vector2(49,29), Vector2(38,22))
	draw_rect(key, Color.WHITE, false, 1)
	draw_string(FONT, key.position + Vector2(0,16), "ESC", HORIZONTAL_ALIGNMENT_CENTER, 38, 15, Color.WHITE)


func _ores() -> void:
	for p in Terrain.ORE:
		if _game.intel.known(p):
			_zone(p, 74.0 if _game.no_rush else Terrain.ORE_RANGE, GOLD, not _game.no_rush)


func _selection() -> void:
	var pos: Vector2 = _view.pointer
	if _view.targeting:
		if Terrain.inside(pos):
			_zone(pos, Combat.STRIKE_RADIUS, BLOCKED)
			var at := _camera.to_screen(pos)
			for dir in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				draw_line(at + dir * 7, at + dir * 23, BLOCKED, 3, true)
		return
	if _view.placing != "":
		var spec: Dictionary = _game.catalog[_view.placing]
		if spec.sprite == "refinery":
			_ores()
		if Terrain.inside(pos):
			var tint := CLEAR if _view.valid else BLOCKED
			if _game.intel.known(pos):
				_coverage(pos, spec, tint, spec.sprite == "radar")
			_zone(pos, spec.radius + 5, tint, false)
		return
	if _camera.inspecting:
		# Keep selection rings and tinted range discs off the close-up model.
		return
	for id in _view.army:
		var unit: Dictionary = _game.army.get_unit(id)
		if unit.is_empty():
			continue
		_zone(unit.pos, 55, CYAN, false)
		if _view.army.size() == 1 and not _view.tank_selected:
			_zone(unit.pos, unit.range, CYAN)
		if unit.moving:
			var dest := _camera.to_screen(unit.destination)
			draw_dashed_line(_camera.to_screen(unit.pos), dest, Color(CYAN, 0.65), 1.6, 8, true, true)
			Ink.ellipse(self, dest, 9, Terrain.ASPECT, CYAN, 2)
	if _view.tank_selected:
		if _view.army.is_empty():
			_zone(_game.tank.pos, Combat.TANK_RANGE, CYAN)
		_zone(_game.tank.pos, 57, CYAN, false)
	if _view.selected < 0 and not _view.get("sites", []).is_empty():
		for index: int in _view.sites:
			if index >= 0 and index < _game.buildings.size():
				var chosen: Dictionary = _game.buildings[index]
				_zone(chosen.pos, chosen.radius + 8, GOLD, false)
		return
	var site: int = _view.selected if _view.selected >= 0 else _view.hover
	if site >= 0 and site < _game.buildings.size():
		var b: Dictionary = _game.buildings[site]
		_zone(b.pos, b.radius + 8, GOLD if _view.selected == site else CYAN, false)
		if _view.selected == site:
			var online: bool = b.jammed <= 0 and (b.sprite != "shield" or b.charge > 0)
			_coverage(b.pos, b.stats, CYAN if online else BLOCKED, b.sprite == "radar")
			if b.sprite == "radar" and online:
				_sweep(b)
			if b.sprite == "refinery":
				if _game.no_rush:
					_haul_route(_game.hauling.trucks[b.pos])
				else:
					_ores()


func _haul_route(t: Dictionary) -> void:
	if t.path.is_empty():
		return
	_zone(t.ore, 73, GOLD, false)
	var start := _camera.to_screen(t.dock)
	for i in range(1, t.path.size()):
		var end := _camera.to_screen(t.path[i])
		draw_dashed_line(start, end, DARK, 4, 8, true, true)
		draw_dashed_line(start, end, GOLD, 1.8, 8, true, true)
		start = end
	_zone(t.pos, 54, GOLD, false)


func _health(at: Vector2, fraction: float, width: int, color: Color) -> void:
	var r := Rect2(at.round() - Vector2(width * 0.5, 2), Vector2(width, 5))
	draw_rect(r.grow(2), DARK)
	draw_rect(r, Color("432421"))
	r.size.x = roundf(width * fraction)
	draw_rect(r, color)


func _station_status(b: Dictionary) -> void:
	var at := _camera.to_screen(b.pos, 1.74 if b.sprite == "radar" else 1.24).round()
	if b.jammed > 0:
		if _camera.zoom < 0.35:
			draw_circle(at, 5, DARK, true, -1, true)
			draw_line(at - Vector2(3, 3), at + Vector2(3, 3), BLOCKED, 2.5, true)
			return
		draw_rect(Rect2(at - Vector2(30, 10), Vector2(60, 21)), DARK)
		draw_string(FONT, at + Vector2(-30, 5), "JAMMED", HORIZONTAL_ALIGNMENT_CENTER, 60, 15, BLOCKED)
		draw_rect(Rect2(at + Vector2(-30, 9), Vector2(60 * b.jammed / Defenses.JAM_TIME, 2)), BLOCKED)
	elif b.sprite == "shield":
		var step := clampf(roundf(15 * _camera.zoom), 5, 15)
		var start := at - Vector2(b.stats.shield * step * 0.5, 3)
		draw_rect(Rect2(start, Vector2(b.stats.shield * step, 6)).grow(2), DARK)
		for i in b.stats.shield:
			var pip := Rect2(start + Vector2(i * step + 1, 0), Vector2(step - 2, 6))
			draw_rect(pip, CYAN if i < b.charge else Color("596978"))


func _contact(pos: Vector2) -> void:
	var at := _camera.to_screen(pos)
	var pulse := fposmod(_time * 0.72 + pos.x * 0.0008, 1.0)
	var fade := 1.0 - smoothstep(0.15, 1.0, pulse)
	Ink.haze(self, at, Vector2.ONE * 15, Color(BLOCKED, fade * 0.58))
	draw_circle(at, 3, Color(BLOCKED, 0.33 + fade * 0.67), true, -1, true)
	draw_arc(at, 4 + 10 * pulse, 0, TAU, 22, Color(BLOCKED, fade), 1.4, true)


func _windup(unit: Dictionary) -> void:
	var progress := Behavior.progress(unit)
	var start := ThreatReadout.screen_at(_camera, _view, unit, 0.43)
	if unit.action == "deploy":
		var r := clampf(36 * _camera.zoom, 12, 58)
		for angle in [0.0, PI]:
			draw_arc(start, r, angle - 0.9, angle + 0.9, 14, DARK, 5, true)
			draw_arc(start, r, angle - 0.9, angle - 0.9 + progress * 1.8, 14, GOLD, 2.5, true)
		return
	var target := _camera.to_screen(unit.target, 0.65)
	var size := lerpf(34, 13, progress) * clampf(_camera.zoom, 0.63, 1.6)
	var tint := Color(BLOCKED, 0.55 + 0.45 * progress)
	if start.distance_to(target) > size + 12:
		var end := target.move_toward(start, size)
		draw_dashed_line(start, end, Color(DARK, 0.64), 3, 8, true, true)
		draw_dashed_line(start, end, tint, 1.5, 8, true, true)
	for i in 4:
		var angle := i * PI / 2
		draw_arc(target, size, angle - 0.48, angle + 0.48, 8, DARK, 4, true)
		draw_arc(target, size, angle - 0.48, angle + 0.48, 8, tint, 2, true)


func _markers() -> void:
	var bounds := _camera.field_rect().grow(65)
	for i in Terrain.SUPPLIES.size():
		var p: Vector2 = Terrain.SUPPLIES[i]
		if i in _game.claimed or not _game.intel.visible(p):
			continue
		var at := _camera.to_screen(p, 0.76) + Vector2(0, 2 * sin(_time * 2.6 + i))
		if bounds.has_point(at):
			draw_circle(at, 10, DARK, true, -1, true)
			draw_arc(at, 10, 0, TAU, 28, CLEAR, 1.5, true)
			for dir in [Vector2.DOWN, Vector2.RIGHT]:
				draw_line(at - 5 * dir, at + 5 * dir, CLEAR, 2.8, true)
	for i in Terrain.CAMPS.size():
		var p: Vector2 = Terrain.CAMPS[i]
		if _game.intel.known(p) and _view.tank_selected:
			_zone(p, 72, CYAN if i in _game.outposts else GOLD, false)
	for home in _game.hauling.trucks:
		var truck: Dictionary = _game.hauling.trucks[home]
		if truck.state in ["loading", "returning", "unloading"] and not _camera.inspecting:
			_health(_camera.to_screen(truck.pos, 0.85), truck.cargo, 48, GOLD)
	for unit: Dictionary in _game.enemies:
		if _game.intel.visible(unit.pos):
			if not _camera.inspecting and unit.get("action") in ["deploy", "aim"]:
				_windup(unit)
			_health(ThreatReadout.screen_at(_camera, _view, unit, 0.72), float(unit.hp) / unit.max_hp, 37, BLOCKED)
		elif not _camera.inspecting and bounds.has_point(_camera.to_screen(unit.pos)) and _game.detected(unit.pos):
			_contact(unit.pos)
	if _game.hp < 20 or _view.selected == 0:
		_health(_camera.to_screen(_game.buildings[0].pos, 2.20), _game.hp / 20.0, 82, CLEAR if _game.hp > 5 else BLOCKED)
	for unit: Dictionary in _game.army.units:
		if unit.refitting and not _camera.inspecting:
			_health(_camera.to_screen(unit.pos, 0.93), unit.refit_progress, 59, GOLD)
	for b: Dictionary in _game.buildings:
		if _camera.inspecting:
			continue
		if b.jammed > 0 or b.sprite == "shield":
			_station_status(b)
		if b.kind == "factory" and not _game.industry.queue_for(b.pos).is_empty():
			var waiting: bool = _game.industry.blocked(b.pos)
			var top := _camera.to_screen(b.pos, 0.97 + b.level * 0.3)
			_health(top, _game.industry.progress(b.pos), 78, BLOCKED if waiting else CYAN)
		if b.level > 1:
			var at := _camera.to_screen(b.pos) + Vector2(b.radius * _camera.zoom * 0.80, 0)
			draw_circle(at, 11, DARK, true, -1, true)
			draw_string(FONT, at + Vector2(-10, 6), str(b.level), HORIZONTAL_ALIGNMENT_CENTER, 20, 17, GOLD)
