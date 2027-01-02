extends RefCounted
## What marks.gd draws for strategic weapons: where a missile comes down and in how many
## seconds, the circle of a scan, a shield or a missile while the player aims it, what it
## would hold or hit, and what a reactor would take along.
const Structures = preload("res://game/catalogs/structures.gd")
const Terrain = preload("res://game/terrain.gd")
const FONT = preload("res://assets/fonts/BarlowCondensed-Bold.ttf")
const CYAN := Color("81eaff")
const RED := Color("ff6c59")
const AMBER := Color("ffb443")
const GREEN := Color("8df9a3")
const DARK := Color("101b24dc")
const NOWHERE := Vector2(-1, -1)
const AIMS := ["scan", "protect", "fire_silo"]
var _marks


func _init(marks) -> void:
	_marks = marks


# In the air -------------------------------------------------------------------

## Every missile that is on its way. Everybody knows where it lands.
func falling() -> void:
	var tidings = _marks._field.tidings
	if tidings.missiles.is_empty():
		return
	var reach: float = Structures.stats("silo").reach
	for missile: Dictionary in tidings.missiles:
		var at: Vector2 = _marks._camera.to_screen(missile.to)
		if not _marks._on_field(at, reach * _marks._camera.zoom + 40.0):
			continue
		var left: float = missile.left / 60.0
		var tint := AMBER if missile.side == "player" else RED
		# In the last seconds it beats twice a second.
		var beat := 0.5 + 0.5 * cos(left * TAU * (2.0 if left < 4.0 else 1.0))
		_marks._ring(missile.to, reach, tint.lerp(Color.WHITE, beat * 0.35), 0.07 + 0.08 * beat)
		# A second ring closes in and is there when the missile is.
		var closing := fposmod(left, 3.0) / 3.0
		_marks._ring(missile.to, maxf(reach * closing, 8.0), Color(tint, 0.75))
		for i in 4:
			var way := Vector2.from_angle(PI * 0.5 * i) * Vector2(1, Terrain.ASPECT)
			_marks._brush.draw_line(at + way * reach * _marks._camera.zoom * 0.82, at + way * reach * _marks._camera.zoom, tint, 3.0, true)
		_number(at, str(ceili(left)), tint)


func _number(at: Vector2, text: String, tint: Color) -> void:
	at = at.round()
	_marks._brush.draw_string_outline(FONT, at + Vector2(-40, 14), text, HORIZONTAL_ALIGNMENT_CENTER, 80, 40, 9, DARK)
	_marks._brush.draw_string(FONT, at + Vector2(-40, 14), text, HORIZONTAL_ALIGNMENT_CENTER, 80, 40, tint.lerp(Color.WHITE, 0.25))


## How long a shield of the player's still stands, over its crown.
func holding() -> void:
	for dome: Dictionary in _marks._field.tidings.domes:
		if dome.side != "player":
			continue
		var drawn = _marks._field.domes.find(dome.id)
		var at: Vector2 = _marks._camera.to_screen(drawn.pos if drawn else dome.pos, dome.radius / 100.0 * 0.56)
		if _marks._on_field(at):
			_marks._plate(at - Vector2(0, 16), str(ceili(dome.left / 60.0)), CYAN)


# Aiming -----------------------------------------------------------------------

func aiming(view: Dictionary) -> void:
	var aim: String = view.get("aim", "")
	if aim not in AIMS or view.selected.is_empty():
		return
	var b: Dictionary = _marks._game.find(view.selected[0])
	if b.is_empty() or not b.has("stats"):
		return
	var pos: Vector2 = view.pointer
	var there := Terrain.inside(pos)
	match aim:
		"scan":
			if there:
				if b.stats.all:
					_foot(pos, 0.0, "Shows the whole map", CYAN)
				else:
					_circle(pos, b.stats.width, CYAN if view.valid else RED, 0.06)
		"protect":
			_marks._ring(b.pos, b.stats.away, Color(CYAN, 0.55), 0.0, true)
			if there:
				_circle(pos, b.stats.reach, CYAN if view.valid else RED, 0.08)
				if view.valid:
					_covered(pos, b.stats.reach)
		"fire_silo":
			var pin: Vector2 = view.get("zero", NOWHERE)
			var pinned := pin != NOWHERE
			if pinned:
				_target(pin, b.stats.reach)
			if there and pos != pin:
				# The pinned place is the one that counts. This one is only looked at.
				_marks._ring(pos, b.stats.reach, Color(RED, 0.40 if pinned else 1.0), 0.0 if pinned else 0.10)
				if not pinned:
					_victims(pos, b.stats.reach)
	if there and view.get("issue", "") != "":
		_foot(pos, 0.0, view.issue, RED)


func _circle(pos: Vector2, radius: float, tint: Color, fill: float) -> void:
	_marks._ring(pos, radius, tint, fill)
	var at: Vector2 = _marks._camera.to_screen(pos)
	for way: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		_marks._brush.draw_line(at + way * 6, at + way * 16, tint, 2.4, true)


## The pinned place of a missile, which waits to be confirmed.
func _target(pos: Vector2, reach: float) -> void:
	var beat := 0.5 + 0.5 * sin(_marks._clock * 6.0)
	_marks._ring(pos, reach, RED.lerp(Color.WHITE, beat * 0.3), 0.16)
	_marks._ring(pos, reach * 0.5, Color(RED, 0.6))
	var at: Vector2 = _marks._camera.to_screen(pos)
	for way: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		_marks._brush.draw_line(at + way * 8, at + way * 30, RED, 3.4, true)
	_victims(pos, reach)


func _foot(pos: Vector2, radius: float, text: String, tint: Color) -> void:
	_marks._plate(_marks._camera.to_screen(pos) + Vector2(0, radius * Terrain.ASPECT * _marks._camera.zoom + 24.0), text, tint)


static func _many(count: int, what: String) -> String:
	return "%d %s%s" % [count, what, "" if count == 1 else "s"]


## Everything of the player's that this shield would hold for.
func _covered(pos: Vector2, reach: float) -> void:
	var side = _marks._game.player
	var halls: Array = side.caught(pos, reach)
	var units: Array = side.units.filter(func(u: Dictionary) -> bool: return not u.inside and Terrain.distance(u.pos, pos) <= reach)
	for id: int in halls:
		_marks._brackets(_marks._game.find(id), Color(GREEN, 0.9), false)
	for unit: Dictionary in units:
		_marks._brackets(unit, Color(GREEN, 0.9), false)
	var said := []
	if not halls.is_empty():
		said.append(_many(halls.size(), "building"))
	if not units.is_empty():
		said.append(_many(units.size(), "unit"))
	_foot(pos, reach, "Protects " + " and ".join(said) if said else "Nothing of yours is here", CYAN if said else AMBER)


## What a missile would hit, as far as the player knows. Their own come first.
func _victims(pos: Vector2, reach: float) -> void:
	var game = _marks._game
	var own: Array = game.player.caught(pos, reach)
	for id: int in own:
		_marks._brackets(game.find(id), RED, true)
	var theirs := 0
	for b: Dictionary in game.scouted.values():
		theirs += int(Terrain.distance(b.pos, pos) <= reach)
	if not own.is_empty():
		_foot(pos, reach, "Your headquarters is in reach" if game.player.hq in own else "Hits %s of your own" % _many(own.size(), "building"), RED)
	elif theirs:
		_foot(pos, reach, "Hits " + _many(theirs, "known building"), AMBER)


# Standing and placing ---------------------------------------------------------

## The circles of a building of the third tier that is selected.
func reach(record: Dictionary) -> void:
	var stats: Dictionary = record.stats
	if record.jobs.has("bastion"):
		_marks._ring(record.pos, stats.away, CYAN if record.working else RED, 0.0, true)
	if record.jobs.has("intercept"):
		_marks._ring(record.pos, stats.reach, CYAN if record.working else RED, 0.06)
	if stats.get("blast", 0) > 0:
		_marks._ring(record.pos, stats.blast_reach, RED, 0.06)


## The same for one that is about to be placed, with what it would take along or guard.
func site(spec: Dictionary, stats: Dictionary, pos: Vector2, valid: bool) -> void:
	if spec.jobs.has("bastion"):
		_marks._ring(pos, stats.away, CYAN if valid else RED, 0.0, true)
	if spec.jobs.has("intercept"):
		for b: Dictionary in _marks._game.player.buildings:
			if b.jobs.has("intercept"):
				_marks._ring(b.pos, b.stats.reach, Color(CYAN, 0.45), 0.04, true)
		_marks._ring(pos, stats.reach, CYAN if valid else RED, 0.06)
	if stats.get("blast", 0) > 0:
		_marks._ring(pos, stats.blast_reach, RED, 0.08)
		var own: Array = _marks._game.player.caught(pos, stats.blast_reach)
		for id: int in own:
			_marks._brackets(_marks._game.find(id), Color(RED, 0.9), false)
		if _marks._game.player.hq in own:
			_marks._plate(_marks._camera.to_screen(pos) - Vector2(0, stats.blast_reach * Terrain.ASPECT * _marks._camera.zoom + 20.0), "Its blast would reach your headquarters", RED, 16)
