extends RefCounted
## Names, hull strength, the attack order and scouting notes for rival sites.
## Every mark needs direct sight of its site, except the ring around an ordered
## headquarters. Its position is public, and the HUD marks it in the fog.
const Cinder = preload("res://client/models/cinder.gd")
const Effects = preload("res://client/world/effects.gd")
const Ink = preload("res://client/world/ink.gd")
const Terrain = preload("res://game/terrain.gd")
const ThreatReadout = preload("res://client/world/threat_readout.gd")
const FONT = preload("res://assets/fonts/BarlowCondensed-Bold.ttf")
const BODY = preload("res://assets/fonts/Barlow-SemiBold.ttf")
const NAMES := {"hq": "CINDER UNION HQ", "factory": "RIVAL FACTORY", "refinery": "RIVAL REFINERY"}
## Height of the name plate over each roof, clear of the flag.
const PEAK := {"hq": 2.38, "factory": 1.66, "refinery": 1.86}
const DARK := Color("120f10e6")
const CRIMSON := Color("a51d17")
const RED := Color("ff6c59")
const BONE := Color("eee4d2")
const MUTED := Color("b8aca4")
const GOLD := Color("ffca54")
const PEACE := Color("8df9a3")
const MARGIN := 8.0
const CARD := 276.0
const FALL := 2.1

var _game
var _camera
var _view := {}
var _clock := 0.0
# What the player last saw of each hull: strength, a trailing loss and repairs.
var _hulls := {}
var _falls: Array[Dictionary] = []


func setup(mission, camera) -> void:
	_game = mission
	_camera = camera


func _sites() -> Array:
	return [] if _game.factions == null else _game.factions.rival.sites.filter(
		func(site: Dictionary) -> bool: return _game.intel.visible(site.pos))


func present(view: Dictionary, events: Array, clock: float) -> void:
	var dt := maxf(0.0, clock - _clock)
	_view = view
	_clock = clock
	while not _falls.is_empty() and clock - _falls.front().start > FALL:
		_falls.pop_front()
	for event: Dictionary in events:
		# A site can fall out of sight. Its explosion would give that away.
		if event.type == "rival_destroyed" and _game.intel.visible(event.pos):
			_falls.append({"pos": event.pos, "start": clock, "big": event.kind == "hq"})
	var known := {}
	for site: Dictionary in _sites():
		# A site that returns to sight starts fresh. The player saw no change.
		var hull: Dictionary = _hulls.get(site.id, {"hp": site.hp, "shown": float(site.hp), "hit": -INF, "mended": -INF})
		if site.hp < hull.hp:
			hull.hit = clock
		elif site.hp > hull.hp:
			hull.mended = clock
		hull.hp = site.hp
		if clock - hull.hit > 0.35:
			hull.shown = move_toward(hull.shown, site.hp, site.max_hp * 0.55 * dt)
		hull.shown = maxf(hull.shown, site.hp)
		known[site.id] = hull
	_hulls = known


## Ring the target of the current attack order on the ground.
func ground(c: CanvasItem) -> void:
	if _game.factions == null or _camera.inspecting:
		return
	for site: Dictionary in _game.factions.rival.sites:
		if site.id != _game.factions.focus or site.hp <= 0:
			continue
		if site.id != "hq" and not _game.intel.visible(site.pos):
			continue
		var at: Vector2 = _camera.to_screen(site.pos)
		var radius: float = (site.radius + 34.0 + 3.0 * sin(_clock * 4.0)) * _camera.zoom
		Ink.ellipse(c, at, radius, Terrain.ASPECT, Color(GOLD, 0.05))
		c.draw_set_transform(at, 0, Vector2(1, Terrain.ASPECT))
		for i in 4:
			var turn := i * PI * 0.5 + _clock * 0.35
			c.draw_arc(Vector2.ZERO, radius, turn - 0.46, turn + 0.46, 18, Color("120f10b0"), 6.5, true)
			c.draw_arc(Vector2.ZERO, radius, turn - 0.46, turn + 0.46, 18, GOLD, 3.0, true)
			var tick := Vector2.from_angle(turn)
			c.draw_line(tick * radius * 0.90, tick * (radius + 9.0), GOLD, 2.6, true)
		c.draw_set_transform_matrix(Transform2D.IDENTITY)


# Name plates ------------------------------------------------------------------

func draw(c: CanvasItem) -> void:
	for fall in _falls:
		if _game.intel.visible(fall.pos):
			_detonate(c, fall)
	if _camera.inspecting:
		return
	var sites := _sites()
	if sites.is_empty():
		return
	var field: Rect2 = _camera.field_rect()
	var target := pick(_game, _camera, _view)
	var taken: Array[Rect2] = []
	var walls: Array[Rect2] = []
	for site: Dictionary in sites:
		walls.append(_bulk(site))
	if not target.is_empty():
		taken.append(_place(target, _card_size(target), field, taken, walls))
	# The ordered target claims its place first, then the headquarters.
	sites.sort_custom(func(a, b): return _rank(a) < _rank(b))
	for site: Dictionary in sites:
		if is_same(site, target):
			continue
		var reach: float = site.radius * _camera.zoom
		if not field.grow(reach * 0.6).has_point(_camera.to_screen(site.pos, 0.4)):
			continue
		for full: bool in [true, false]:
			if full and _camera.zoom < 0.46:
				continue
			var spot := _place(site, _size(site, full), field, taken, walls)
			if spot.has_area():
				taken.append(spot.grow(3))
				_plate(c, site, spot, full)
				break
	if not target.is_empty():
		_card(c, target, taken[0])


func _rank(site: Dictionary) -> int:
	if site.id == _game.factions.focus:
		return -1
	return {"hq": 0, "factory": 1, "refinery": 2}.get(site.id, 3) + (4 if site.hp <= 0 else 0)


func _title(site: Dictionary) -> String:
	if NAMES.has(site.id):
		return NAMES[site.id]
	return _game.catalog[site.kind].name.to_upper() if _game.catalog.has(site.kind) else site.kind.to_upper()


func _size(site: Dictionary, full: bool) -> Vector2:
	if full:
		return Vector2(FONT.get_string_size(_title(site), HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 52, 32)
	return Vector2(62, 20) if _camera.zoom >= 0.22 else Vector2(26, 25)


## The screen area a site's walls and roof cover, without its mast.
func _bulk(site: Dictionary) -> Rect2:
	var foot: Vector2 = _camera.to_screen(site.pos)
	var reach: Vector2 = Vector2(0.86, 0.80 * Terrain.ASPECT) * site.radius * _camera.zoom
	var roof: float = _camera.to_screen(site.pos, _peak(site) * 0.62).y
	return Rect2(foot.x - reach.x, roof, reach.x * 2.0, foot.y + reach.y - roof)


static func _peak(site: Dictionary) -> float:
	return PEAK.get(site.sprite, 1.3) if site.hp > 0 else 0.95


## Prefer the space over the roof, then under the footing, then either side,
## and keep the whole plate on the field. A spot across any building is a last
## resort. One across another plate is no spot at all, so try a smaller plate.
func _place(site: Dictionary, size: Vector2, field: Rect2, taken: Array[Rect2], walls: Array[Rect2]) -> Rect2:
	var foot: Vector2 = _camera.to_screen(site.pos)
	var reach: float = site.radius * _camera.zoom
	var low := field.position + Vector2(MARGIN, MARGIN)
	var spare := Rect2()
	for center: Vector2 in [
			_camera.to_screen(site.pos, _peak(site)) - Vector2(0, size.y * 0.5 + 6),
			foot + Vector2(0, reach * Terrain.ASPECT + size.y * 0.5 + 10),
			foot + Vector2(reach + size.x * 0.5 + 8, 0), foot - Vector2(reach + size.x * 0.5 + 8, 0)]:
		var spot := Rect2((center - size * 0.5).clamp(low, field.end - size - Vector2(MARGIN, MARGIN)).round(), size)
		if taken.any(func(other: Rect2) -> bool: return other.intersects(spot)):
			continue
		if not walls.any(func(other: Rect2) -> bool: return other.intersects(spot)):
			return spot
		if not spare.has_area():
			spare = spot
	return spare


func _plate(c: CanvasItem, site: Dictionary, r: Rect2, full: bool) -> void:
	var standing: bool = site.hp > 0
	var ordered: bool = standing and site.id == _game.factions.focus
	var chip := Rect2(r.position, Vector2.ONE * (r.size.y if full or r.size.x > 40 else 20.0))
	if not full and r.size.x <= 40:
		chip.position.x += 3
	c.draw_rect(r.grow(1) if full else chip.grow(1), DARK)
	c.draw_rect(chip, CRIMSON if standing else Color("3a3433"))
	emblem(c, chip.get_center(), chip.size.x * 0.78, BONE if standing else Color("8d827c"))
	if ordered:
		c.draw_rect(r.grow(2.5), GOLD, false, 2.0)
	if full:
		c.draw_string(FONT, r.position + Vector2(42, 17), _title(site), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, BONE if standing else MUTED)
		if standing:
			_strength(c, site, Rect2(r.position + Vector2(42, 22), Vector2(r.size.x - 52, 5)))
		else:
			c.draw_string(FONT, r.position + Vector2(42, 29), "DESTROYED", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, RED)
	elif standing:
		if r.size.x > 40:
			_strength(c, site, Rect2(r.position + Vector2(24, 8), Vector2(38, 4)))
		else:
			_strength(c, site, Rect2(r.position + Vector2(1, 22), Vector2(24, 3)))


func _strength(c: CanvasItem, site: Dictionary, r: Rect2) -> void:
	var hull: Dictionary = _hulls.get(site.id, {"shown": float(site.hp), "hit": -INF, "mended": -INF})
	c.draw_rect(r.grow(1.5), Color("0a0808"))
	c.draw_rect(r, Color("43211d"))
	c.draw_rect(Rect2(r.position, Vector2(r.size.x * hull.shown / site.max_hp, r.size.y)), Color("ffe1a8"))
	var fill: float = r.size.x * site.hp / site.max_hp
	var flash := clampf(1.0 - (_clock - hull.hit) / 0.16, 0.0, 1.0)
	var tint := RED.lerp(Color.WHITE, flash * 0.7)
	if _clock - hull.mended < 1.4:
		tint = RED.lerp(GOLD, 0.5 + 0.5 * sin(_clock * 9.0))
	c.draw_rect(Rect2(r.position, Vector2(maxf(fill, 1.0), r.size.y)), tint)


## The faction mark for the canvas, from the same outline as the flags.
static func emblem(c: CanvasItem, at: Vector2, size: float, color: Color) -> void:
	for blade: Array in Cinder.EMBLEM:
		var shape := PackedVector2Array()
		for point: Vector2 in blade:
			shape.append(at + Vector2(point.x, 0.04 - point.y) * size)
		c.draw_colored_polygon(shape, color)
		shape.append(shape[0])
		c.draw_polyline(shape, color, 0.8, true)


## A chain of blasts walks through the building as its walls come down.
func _detonate(c: CanvasItem, fall: Dictionary) -> void:
	var age: float = _clock - fall.start
	var scale := clampf(_camera.zoom, 0.3, 2.2) * (1.35 if fall.big else 1.0)
	var at: Vector2 = _camera.to_screen(fall.pos)
	var ring := age / 0.75
	if ring < 1.0:
		var fade := (1.0 - ring) * (1.0 - ring)
		Ink.ellipse(c, at, (60.0 + 250.0 * sqrt(ring)) * scale, Terrain.ASPECT, Color(1.0, 0.72, 0.40, fade * 0.75), 9.0 * fade + 1.5)
	for i in 8:
		var u := (age - i * 0.145) / 0.95
		if u <= 0.0 or u >= 1.0:
			continue
		var offset := Vector2.from_angle(i * 2.4) * (72.0 if i else 0.0) * (0.55 + 0.45 * (i % 3))
		var spot: Vector2 = at + (offset * Vector2(1, Terrain.ASPECT) - Vector2(0, 62.0 - i * 7.0)) * scale
		Effects.blast(c, spot, u, (112.0 if i == 0 else 66.0) * scale)


# Scouting card ----------------------------------------------------------------

## The standing site under the pointer, using a capsule like the one Orders
## clicks. Aiming modes and nearer vehicles keep the pointer to themselves.
static func pick(g, camera, view: Dictionary) -> Dictionary:
	if g.factions == null or camera.inspecting or view.targeting or view.planning or view.rallying or view.placing != "":
		return {}
	if not Terrain.inside(view.pointer) or view.marquee.has_area() or view.hover >= 0:
		return {}
	if not ThreatReadout.pick(g, camera, view).is_empty():
		return {}
	var pointer: Vector2 = camera.to_screen(view.pointer)
	if not camera.field_rect().has_point(pointer):
		return {}
	var best := 1.0
	var found := {}
	for site: Dictionary in g.factions.rival.sites:
		if site.hp <= 0 or not g.intel.visible(site.pos):
			continue
		var roof: Vector2 = camera.to_screen(site.pos, _peak(site) * 0.62)
		var nearest := Geometry2D.get_closest_point_to_segment(pointer, camera.to_screen(site.pos), roof)
		var score: float = ((pointer - nearest) * Terrain.GROUND / (site.radius * camera.zoom)).length()
		if score < best:
			best = score
			found = site
	return found


func _notes(site: Dictionary) -> Array[String]:
	var rival = _game.factions.rival
	var notes: Array[String] = []
	match site.kind:
		"hq":
			var hull: Dictionary = _hulls.get(site.id, {"mended": -INF})
			notes.append("Under repair by the factory" if _clock - hull.mended < 1.4 else "The war ends when it falls")
		"factory":
			var kind: String = rival.producing
			notes.append("Assembly line idle" if kind.is_empty() else "Building a %s  ·  %d%%" % [_vehicle(kind), floori(rival.progress() * 100.0)])
		"refinery": notes.append("Funds rival vehicles and repairs")
	if _game.phase == "prep":
		notes.append("Ceasefire  ·  declare war to attack")
	return notes


static func _vehicle(kind: String) -> String:
	return "siege vehicle" if kind == "siege" else kind


func _card_size(site: Dictionary) -> Vector2:
	return Vector2(CARD, 46 + 22 * _notes(site).size() + (30 if site.kind == "factory" else 0))


func _card(c: CanvasItem, site: Dictionary, r: Rect2) -> void:
	c.draw_rect(r.grow(1), Color("0a0808"))
	c.draw_rect(r, Color("151112f7"))
	c.draw_rect(Rect2(r.position, Vector2(38, 38)), CRIMSON)
	emblem(c, r.position + Vector2(19, 19), 30, BONE)
	c.draw_string(FONT, r.position + Vector2(47, 18), _title(site), HORIZONTAL_ALIGNMENT_LEFT, 150, 19, BONE)
	c.draw_string(FONT, r.position + Vector2(r.size.x - 96, 18), "%d / %d" % [site.hp, site.max_hp], HORIZONTAL_ALIGNMENT_RIGHT, 86, 17, MUTED)
	_strength(c, site, Rect2(r.position + Vector2(47, 26), Vector2(r.size.x - 57, 6)))
	var y := r.position.y + 57
	var notes := _notes(site)
	for i in notes.size():
		var tint := PEACE if _game.phase == "prep" and i == notes.size() - 1 else Color.WHITE
		c.draw_string(BODY, Vector2(r.position.x + 12, y), notes[i], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 22, 15, tint)
		y += 22
	if site.kind == "factory":
		_reserve(c, Vector2(r.position.x + 12, y - 5), r.size.x - 24)
		if not _game.factions.rival.producing.is_empty():
			c.draw_rect(Rect2(r.position.x, r.end.y - 3, r.size.x, 3), Color("43211d"))
			c.draw_rect(Rect2(r.position.x, r.end.y - 3, r.size.x * clampf(_game.factions.rival.progress(), 0.0, 1.0), 3), GOLD)
	if site.id == _game.factions.focus:
		c.draw_rect(r.grow(2.5), GOLD, false, 2.0)


## Finished vehicles waiting to deploy, nearest to the door first.
func _reserve(c: CanvasItem, at: Vector2, width: float) -> void:
	var stock: Array = _game.factions.rival.stock
	c.draw_string(FONT, at + Vector2(0, 11), "IN RESERVE", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, MUTED)
	if stock.is_empty():
		c.draw_string(FONT, at + Vector2(74, 11), "NONE", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, BONE)
		return
	var x := at.x + 78
	for i in stock.size():
		var size: Vector2 = {"scout": Vector2(13, 8), "tank": Vector2(16, 11), "siege": Vector2(19, 13)}.get(stock[i], Vector2(14, 9))
		if x + size.x + 7 > at.x + width:
			break
		_silhouette(c, Vector2(x, at.y + 6), size, stock[i])
		x += size.x + 13


static func _silhouette(c: CanvasItem, at: Vector2, size: Vector2, kind: String) -> void:
	# Seen from above and pointing right, in the Union's paint.
	var hull := Rect2(at - Vector2(0, size.y * 0.5), size)
	c.draw_rect(hull, Color("d8493a"))
	if kind != "scout":
		c.draw_rect(Rect2(hull.position, Vector2(size.x, 2)), Color("5b241e"))
		c.draw_rect(Rect2(hull.position + Vector2(0, size.y - 2), Vector2(size.x, 2)), Color("5b241e"))
	var turret := at + Vector2(size.x * 0.42, 0)
	for offset: float in ([-1.6, 1.6] if kind == "siege" else [0.0]):
		c.draw_line(turret + Vector2(0, offset), Vector2(hull.end.x + (2 if kind == "scout" else 6), at.y + offset), BONE, 1.6)
	c.draw_circle(turret, size.y * 0.27, BONE, true, -1, true)
