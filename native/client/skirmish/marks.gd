extends Node2D
## What a commander needs to know, drawn flat over the field: selection, health,
## orders, ranges, rally points, the ghost's price or problem, warnings over
## buildings that stand still, and where something just happened. Sizes are in
## screen pixels, so everything stays sharp at every zoom and camera turn.
##
## `view` is what the player is doing. Commands writes it, and field.gd, ghost.gd
## and this file read it:
##
##   selected   ids of selected units or buildings, of either side
##   hover      the id under the pointer, or 0
##   pointer    the map point under the mouse, or (-1, -1)
##   marquee    a box being dragged, in screen pixels
##   placing    the building in hand, or ""     valid, issue   whether it fits, and why not
##   angle      radians, as its record has it   from           where a drag began, or (-1, -1)
##   laying     what that drag does: lay a "wall" or a "line", "turn" the building, or ""
##   toward     where the pointer is while it turns what is in hand, or (-1, -1)
##   row        where the buildings of a line stand, with `blocked`, those left out of it,
##              and row_cost, the price of the rest
##   targeting  choosing an airstrike target
##   rallying   choosing a rally point          planning       marking sites for standing orders
##   intent     what a right click would do here: move, attack, guard, mend, repair,
##              capture, enter, rally, or "" when it would do nothing
##   hint       a line of help for the current mode, or ""
##   aim        "hack" while a target is being chosen for    hack    {"hacker": its id, "op": what it will do}
##              "patrol" while its points are being chosen   patrol  the first of them, or (-1, -1)
##              "mark" while buildings are marked for jets
##              "scan", "protect" or "fire_silo" while the selected building is aimed
##   zero       the place a missile would hit once it is confirmed, or (-1, -1)
##   reach      the player wants to see how far the selected unit shoots
const Aloft = preload("sky.gd")
const Armada = preload("armada.gd")
const Arsenal = preload("res://client/models/arsenal.gd")
const Brush = preload("brush.gd")
const Camera = preload("res://client/input/camera.gd")
const Chart = preload("chart.gd")
const Combat = preload("res://game/combat.gd")
const Effects = preload("res://client/world/effects.gd")
const Ghost = preload("ghost.gd")
const Glyphs = preload("glyphs.gd")
const Heading = preload("res://client/world/heading.gd")
const Ink = preload("res://client/world/ink.gd")
const Library = preload("res://client/models/library.gd")
const Ships = preload("res://client/models/ships.gd")
const Omens = preload("omens.gd")
const Door = preload("res://game/skirmish/jobs/door.gd")
const Structures = preload("res://game/catalogs/structures.gd")
const Terrain = preload("res://game/terrain.gd")
const Units = preload("res://game/catalogs/units.gd")
const FONT = preload("res://assets/fonts/BarlowCondensed-Bold.ttf")
const BODY = preload("res://assets/fonts/Barlow-SemiBold.ttf")
const Eyes = preload("eyes.gd")
const CYAN := Color("81eaff")
const GOLD := Color("ffca54")
const GREEN := Color("8df9a3")
const AMBER := Color("ffb443")
const RED := Color("ff6c59")
const MUTED := Color("aebcc4")
const DARK := Color("101b24dc")
const VIOLET := Color("b39bff")
## Around the bar of whatever is selected.
const FRAME := Color("f4fbff")
## What reaches into the sky, and only there.
const LIME := Color("c8f56a")
## What listens under water, and ships that come near.
const SEA := Color("5fb4ff")
## How clear the edge of what a selection can reach is.
const EDGE := 0.55
const DEEP := Color("8fd0ffb8")
const DEEP_EDGE := Color("0a2438")
const TINTS := {"move": CYAN, "attack": RED, "guard": GREEN, "mend": GREEN, "repair": GREEN, "capture": GOLD, "enter": GOLD, "rally": GOLD, "hold": CYAN,
	"patrol": CYAN, "home": GREEN, "strike": RED, "mark": RED, "board": GOLD, "unload": GOLD}
const FORTS := ["wall", "gate"]
const SQUADS := ["rifle", "rocket", "engineer", "operator"]
## A unit keeps its bar this long after the last hit.
const SORE := 5.0
## Ticks an aircraft without a pad has, and from when on its clock hurries.
const FUEL := 3600.0
const LAST := 900
## A bombing pass, half as long and half as wide as it hits, in map units.
const LANE := Vector2(135, 55)
const PING := 3.2
const NOWHERE := Vector2(-1, -1)
## Hackers: cyan for the player's own, red for somebody else's. A trace counts as
## close from here on.
const INTRUDER := Color("ff4a35")
const CLOSE := 0.66
const FAR := "Out of reach"
## Targets asked about on one frame, once all of them have an answer.
const ASKED := 8

var _game
var _camera: Camera
var _field
var _view := {}
var _clock := 0.0
var _hurt := {}
var _sweep := 0.0
var _pings: Array[Dictionary] = []
var _notes: Array[Dictionary] = []
var _brush := Brush.new()
var _chart := Chart.new(self)
var _omens := Omens.new(self)
# What is selected, by id. An army is asked for as often as it has units.
var _chosen := {}
# Kind -> the height of its roof at each level.
var _roofs := {}
var _sight := Transform2D.IDENTITY
var _window := Rect2()
# Where the next sign over a building in somebody's hands goes, by its id.
var _tops := {}
# Sites with a crew.
var _crewed := []
# The ways out of what has been asked about, for as long as nothing around them changes.
var _ways := {}
var _surroundings := []
# Aircraft that are running out of fuel: where their dial goes, and the ticks left.
var _dials: Array[Array] = []
# The answers to "can this be hacked", for one hacker and one operation.
var _answers := {}
var _question := []
var _turn := 0


static func blank() -> Dictionary:
	return {"selected": [], "hover": 0, "pointer": NOWHERE, "marquee": Rect2(), "placing": "", "angle": 0.0,
		"from": NOWHERE, "laying": "", "toward": NOWHERE, "row": [], "row_cost": 0, "blocked": [], "valid": false, "issue": "", "targeting": false, "planning": false, "rallying": false,
		"intent": "", "hint": "", "aim": "", "patrol": NOWHERE, "zero": NOWHERE, "reach": false}


func setup(game, camera: Camera, field) -> void:
	_game = game
	_camera = camera
	_field = field


func present(view: Dictionary, events: Array, clock: float) -> void:
	_view = view
	_clock = clock
	if clock >= _sweep:
		_sweep = clock + SORE
		for id in _hurt.keys():
			if clock - _hurt[id] >= SORE:
				_hurt.erase(id)
	for event: Dictionary in events:
		match event.type:
			"hit": _hurt[event.id] = clock
			"alert":
				# An alert has a place only if the player may know it. A hidden Silo has none.
				if event.side == "player" and event.has("pos"):
					_pings.append({"pos": event.pos, "kind": event.kind, "start": clock})
			"delivery", "pickup":
				if event.side == "player":
					_note(event.pos, "+%d" % event.amount, GOLD if event.type == "delivery" else GREEN)
			"refitted":
				if event.side == "player":
					_note(event.pos, "Mk %d fitted" % event.level, GOLD)
			"taken":
				if event.side == "player":
					_note(event.pos, Structures.spec(event.kind).name + " captured", GOLD)
			"trained":
				if event.side == "player":
					_note(event.pos, Units.spec(event.kind).name + " ready", CYAN)
			"siphon":
				if event.side == "player":
					_note(event.pos, "+%d" % event.amount, GOLD)
				elif _game.find(event.target).get("owner") == "player":
					_note(event.pos, "-%d" % event.amount, INTRUDER)
			"trade":
				if event.side == "player":
					_note(event.pos, "+%d" % event.amount if event.way == "sell" else "+%d alloy" % event.alloy, GOLD if event.way == "sell" else GREEN)
	_pings = _pings.filter(func(ping: Dictionary) -> bool: return clock - ping.start < PING)
	_notes = _notes.filter(func(note: Dictionary) -> bool: return clock - note.start < 1.5)
	_chosen.clear()
	for id: int in view.selected:
		_chosen[id] = true
	_ask()
	queue_redraw()


func _note(pos: Vector2, text: String, tint: Color) -> void:
	_notes.append({"pos": pos, "text": text, "tint": tint, "start": _clock})


func _draw() -> void:
	if _view.is_empty():
		return
	_look()
	_brush.begin(self)
	_picture()
	_brush.flush(self)


func _picture() -> void:
	var open: bool = not _camera.inspecting
	_supplies()
	if open:
		_omens.falling()
		_contacts()
		_blueprints()
		_choices()
		_passes()
		_standing()
		if not _field.signals.holds.is_empty():
			_guests()
	for note in _notes:
		Effects._label(_brush, _camera.to_screen(note.pos, 0.4), (_clock - note.start) / 1.5, note.text, note.tint)
	if open:
		_omens.holding()
		_finder()
		_omens.aiming(_view)
		_briefing()
		_placement()
	_alerts()
	var box: Rect2 = _view.marquee
	if box.has_area():
		_brush.draw_rect(box, Color(CYAN, 0.12))
		_brush.draw_rect(box, CYAN, false, 1.75)
	_pointer()


# Lookups ----------------------------------------------------------------------

func _record(id: int) -> Dictionary:
	var found: Dictionary = _game.find(id)
	if found and (found.owner == "player" or Eyes.see(_game, found)):
		return found
	return _game.scouted.get(id, {})


## Where something is drawn this frame, which is between two ticks for a unit.
func _spot(record: Dictionary) -> Vector2:
	if not record.has("ready"):
		var actor = _field.wing.find(record.id) if record.has("height") else (_field.armada.find(record.id) if Armada.sails(record) else _field.ranks.find(record.id))
		if actor:
			return actor.spot
	return record.pos


## The point of the screen above something, where its bar and its signs go.
func _above(record: Dictionary, more := 0.0) -> Vector2:
	if record.has("height"):
		return _camera.to_screen(_spot(record), _lifted(record) + 0.36 + more)
	return _camera.to_screen(_spot(record), _roof(record) + more)


## How high an aircraft is drawn, in metres.
func _lifted(record: Dictionary) -> float:
	var craft = _field.wing.find(record.id)
	return craft.at.y if craft else Aloft.lift(record)


func _shown(record: Dictionary) -> bool:
	return Eyes.see(_game, record) or _game.scouted.has(record.id)


func _roof(record: Dictionary) -> float:
	if record.has("ready"):
		if not _roofs.has(record.kind):
			_roofs[record.kind] = [1, 2, 3].map(func(level: int) -> float: return Library.height(record.kind, level))
		return _roofs[record.kind][maxi(1, record.level) - 1]
	if Armada.sails(record):
		return Ships.file(record.kind).TALL
	return 0.34 if record.get("kind", "") in SQUADS else (0.62 if record.has("rig") else 0.50)


## Read the camera once, for everything that only has to know whether it is in view.
func _look() -> void:
	var base := _camera.to_screen(Vector2.ZERO)
	_sight = Transform2D(_camera.to_screen(Vector2(1024, 0)) / 1024.0 - base / 1024.0, _camera.to_screen(Vector2(0, 1024)) / 1024.0 - base / 1024.0, base)
	# A mark stands on the roof, and may reach a little further than its building.
	_window = _camera.field_rect().grow(100.0 + 260.0 * _camera.zoom)


func _on_field(at: Vector2, margin := 60.0) -> bool:
	return _camera.field_rect().grow(margin).has_point(at)


# Ground marks -----------------------------------------------------------------

## A selection lasts for minutes, so what it can reach is only a breath of color on the
## ground with a thin edge. The clear line is for a place that is being chosen.
func _range(pos: Vector2, radius: float, tint: Color, dashes := false) -> void:
	if radius <= 0.0:
		return
	var r := radius * _camera.zoom
	_brush.draw_set_transform(_camera.to_screen(pos), 0, Vector2(1, Terrain.ASPECT))
	_brush.draw_circle(Vector2.ZERO, r, Color(tint, 0.03 if dashes else 0.05))
	if dashes:
		_brush.figure([r, &"range"], Vector2.ZERO, Color(tint, EDGE), _dashes.bind(r, 1.2, false))
	else:
		_brush.draw_circle(Vector2.ZERO, r, Color(tint, EDGE), false, 1.2, true)
	_brush.draw_set_transform_matrix(Transform2D.IDENTITY)


func _ring(pos: Vector2, radius: float, tint: Color, fill := 0.0, dashes := false) -> void:
	if radius <= 0.0:
		return
	var at := _camera.to_screen(pos)
	var r := radius * _camera.zoom
	_brush.draw_set_transform(at, 0, Vector2(1, Terrain.ASPECT))
	if fill > 0.0:
		_brush.draw_circle(Vector2.ZERO, r, Color(tint, fill))
	if dashes:
		_brush.figure(r, Vector2.ZERO, tint, _dashes.bind(r))
	else:
		_brush.draw_circle(Vector2.ZERO, r, Color("121f2985"), false, 4.5, true)
		_brush.draw_circle(Vector2.ZERO, r, tint, false, 2.0, true)
	_brush.draw_set_transform_matrix(Transform2D.IDENTITY)


## Where units will come out of these buildings, as the rules answer for what the player
## knows. They are asked again when a building moves, turns or changes its surroundings.
func _exits(kind: String, spots: Array, angle: float) -> Array:
	return _exits_of(spots.map(func(at: Vector2) -> Dictionary: return {"kind": kind, "pos": at, "angle": angle}))


func _exits_of(sites: Array) -> Array:
	var now := [_game.layout_revision, _game.scouted.keys()]
	if now != _surroundings or _ways.size() > 64:
		_surroundings = now
		_ways.clear()
	if not _ways.has(sites):
		var key := sites.duplicate(true)
		_ways[key] = _game.player.exits_of(key)
	return _ways[sites]


## What there is to say about a way out that isn't the front.
static func _detour(exit: Dictionary) -> String:
	if exit.is_empty():
		return "Nobody can get out here"
	if not exit.away:
		return "No road leads away from here"
	return "" if exit.front else "Front blocked. Units leave at the arrow"


## The way out as an arrow on the ground, in amber where it isn't the front.
func _way_out(pos: Vector2, radius: float, exit: Dictionary, tint: Color, fill := 0.9) -> void:
	if exit:
		_arrow(pos, radius, exit.bearing, tint if exit.front and exit.away or tint == RED else AMBER, fill)


func _arrow(pos: Vector2, radius: float, bearing: float, tint: Color, fill := 0.9) -> void:
	var middle := _camera.to_screen(pos)
	_brush.figure([&"way out", radius, bearing, fill, _camera.zoom, _camera.yaw], middle, tint, func() -> void:
		var outline := Heading.arrow(_camera, pos, radius, bearing)
		for i in outline.size():
			outline[i] -= middle
		_brush.draw_colored_polygon(outline, Color(Brush.INK, fill))
		outline.append(outline[0])
		_brush.draw_polyline(outline, DARK, 4.5, true)
		_brush.draw_polyline(outline, Brush.INK, 1.8, true))


func _dashes(r: float, wide := 2.0, rim := true) -> void:
	# Keep the dashes the same length on screen at any zoom.
	var count := clampi(roundi(r * TAU / 26.0), 12, 220)
	for i in count:
		var start := TAU * i / count
		if rim:
			_brush.draw_arc(Vector2.ZERO, r, start, start + TAU / count * 0.58, 5, DARK, 4.5, true)
		_brush.draw_arc(Vector2.ZERO, r, start, start + TAU / count * 0.58, 5, Brush.INK, wide, true)


## Four corners around a footprint, turned like the building itself.
func _corners(pos: Vector2, half: Vector2, turn: float, tint: Color, strong: bool) -> void:
	var middle := _camera.to_screen(pos)
	_brush.figure([half, turn, strong, _camera.zoom, _camera.yaw], middle, tint, func() -> void:
		var points := PackedVector2Array()
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			points.append(_camera.to_screen(pos + (corner * half).rotated(-turn) / Terrain.GROUND) - middle)
		for i in 4:
			var at := points[i]
			var arms := PackedVector2Array([at.lerp(points[(i + 3) % 4], 0.24), at, at.lerp(points[(i + 1) % 4], 0.24)])
			_brush.draw_polyline(arms, DARK, 6.0 if strong else 4.0, true)
			_brush.draw_polyline(arms, Brush.INK, 2.6 if strong else 1.5, true))


## Around what an order, an operation, a shield or a blast is for. A selection has none of
## this: its bar says enough.
func _brackets(record: Dictionary, tint: Color, strong: bool) -> void:
	if not _window.has_point(_sight * record.pos):
		return
	if record.has("height"):
		_tether(record, tint, strong)
	if Armada.sails(record):
		# A ship is three times as long as it is wide, so a circle would cut it in two.
		var ship = _field.armada.find(record.id)
		if ship:
			var file := Ships.file(record.kind)
			_corners(ship.spot, Vector2(file.LENGTH, file.BEAM) * Camera.UNITS * 0.5 + Vector2.ONE * 10.0, ship.yaw, tint, strong)
	elif not record.has("ready"):
		var radius: float = 34.0 if record.get("kind", "") in SQUADS else (58.0 if record.get("kind", "") == "siege" else 50.0)
		var r := maxf(radius * _camera.zoom, 9.0)
		_brush.figure([r, strong], _camera.to_screen(_spot(record)), tint, func() -> void:
			_brush.draw_set_transform(Vector2.ZERO, 0, Vector2(1, Terrain.ASPECT))
			for i in 4:
				var start := PI * 0.5 * i + PI * 0.25 - 0.52
				_brush.draw_arc(Vector2.ZERO, r, start, start + 1.04, 10, DARK, 5.0 if strong else 3.5, true)
				_brush.draw_arc(Vector2.ZERO, r, start, start + 1.04, 10, Brush.INK, 2.4 if strong else 1.4, true))
	elif record.kind in FORTS:
		_corners(record.pos, Vector2(82 if record.kind == "gate" else 30, 24), -record.angle, tint, strong)
	else:
		_corners(record.pos, Vector2.ONE * (record.radius + 6.0), Library.heading(record.kind, record.get("angle", 0.0)), tint, strong)


## A thin line from an aircraft down to a dot on the ground. That is where it is on the
## map, whatever it is drawn in front of. On its pad it needs neither.
func _tether(record: Dictionary, tint: Color, strong: bool) -> void:
	var rise := _lifted(record) - 0.10
	if rise < 0.3 or not _window.has_point(_sight * record.pos):
		return
	var foot := _camera.to_screen(_spot(record))
	var belly := _camera.to_screen(_spot(record), rise)
	_brush.draw_line(foot, belly, Color(DARK, 0.7), 3.0, true)
	_brush.draw_line(foot, belly, Color(tint, 0.9 if strong else 0.6), 1.2, true)
	_brush.figure([&"foot", strong], foot, tint, func() -> void:
		var r := 4.5 if strong else 3.5
		_brush.draw_set_transform(Vector2.ZERO, 0, Vector2(1, Terrain.ASPECT))
		_brush.draw_circle(Vector2.ZERO, r + 1.8, DARK, true, -1, true)
		_brush.draw_circle(Vector2.ZERO, r, Brush.INK, true, -1, true))


func _badge(kind: String, at: Vector2, size: float, tint: Color) -> void:
	_brush.figure([kind, size], at.round(), tint, func() -> void: Glyphs.badge(_brush, kind, Vector2.ZERO, size, Brush.INK))


## The point below a badge, which makes it say "this one".
func _tip(at: Vector2, tint: Color) -> void:
	_brush.figure(&"tip", at, tint, func() -> void:
		_brush.draw_colored_polygon(PackedVector2Array([Vector2(-7.5, 0), Vector2(7.5, 0), Vector2(0, 10.5)]), Glyphs.DARK)
		_brush.draw_colored_polygon(PackedVector2Array([Vector2(-5, 1), Vector2(5, 1), Vector2(0, 8)]), Brush.INK))


func _choices() -> void:
	if _view.placing != "" or _view.targeting:
		return
	var chosen := []
	for id: int in _view.selected:
		var record := _record(id)
		if not record.is_empty() and _shown(record):
			chosen.append(record)
	var single: bool = chosen.size() == 1
	var squad := chosen.filter(func(record: Dictionary) -> bool: return record.has("order") and record.owner == "player")
	if squad.any(func(record: Dictionary) -> bool: return record.has("aboard")):
		var lands: bool = "unload" in [_view.get("intent", ""), _view.get("aim", "")] and Terrain.inside(_view.pointer)
		_chart.beaches(_view.pointer if lands else Vector2.INF)
	_orders(squad)
	for record: Dictionary in chosen:
		if single:
			_reach(record)
		if record.has("height"):
			_tether(record, CYAN if record.owner == "player" else RED, true)
		if record.owner == "player" and Door.sends(record.get("jobs", {})):
			var exit: Dictionary = _exits(record.kind, [record.pos], record.angle)[0]
			_way_out(record.pos, record.radius, exit, CYAN, 0.35)
			if single and (exit.is_empty() or not exit.away):
				_plate(_camera.to_screen(record.pos) + Vector2(0, record.radius * Terrain.ASPECT * _camera.zoom + 22), _detour(exit), AMBER)
		if record.has("rally") and record.owner == "player" and record.rally != NOWHERE:
			_rally(record)
	var hover := _record(_view.hover)
	if not hover.is_empty() and hover.has("height") and not _chosen.has(_view.hover) and _shown(hover):
		_tether(hover, CYAN if hover.owner == "player" else RED, false)


## What the one selected thing can reach: fire, repairs, sight, cover or the haul. A gun
## stands where it stands, so its range is always there. A unit drives on, and its range
## only matters when somebody is about to attack or asks for it with Alt.
func _reach(record: Dictionary) -> void:
	var at := _spot(record)
	if record.has("order"):
		if _view.get("reach", false) or "attack" in [_view.get("intent", ""), _view.get("aim", "")]:
			_range(at, record.get("range", 0.0), _sky(record))
		_range(at, record.get("hack_reach", 0.0), CYAN, true)
		_range(at, record.get("sonar", 0.0), SEA, true)
		return
	if record.has("rig"):
		return
	var stats: Dictionary = record.stats
	var live: bool = record.working
	_omens.reach(record)
	if stats.get("reach", 0) > 0 and not ["hack", "silo", "bastion", "intercept"].any(func(job: String) -> bool: return record.jobs.has(job)):
		_range(at, stats.reach, GREEN, true)
	if stats.get("cover", 0) > 0:
		_range(at, stats.cover, VIOLET if live else RED, true)
	if record.jobs.has("hack"):
		_range(at, stats.reach, CYAN if live else RED, true)
	if stats.get("range", 0) > 0:
		_range(at, stats.range, _sky(stats) if live else RED, record.jobs.has("radar") or record.jobs.has("shield"))
	_range(at, stats.get("sonar", 0.0), SEA if live else RED, true)
	if stats.get("minimum", 0) > 0:
		_range(at, stats.minimum, RED)
	if record.jobs.has("garrison") and not record.garrison.is_empty():
		var far := 0.0
		for id: int in record.garrison:
			far = maxf(far, _game.find(id).get("range", 0.0))
		_range(at, far + stats.get("bonus", 50), CYAN)
	var truck: Dictionary = _game.find(record.get("truck", 0))
	if not truck.is_empty() and truck.kind != "freight" and Terrain.inside(truck.dock):
		var start := _camera.to_screen(truck.dock)
		for point: Vector2 in _field.estate.route(truck).slice(1):
			var end := _camera.to_screen(point)
			_path(start, end, GOLD, 0.9)
			start = end
		_ring(truck.ore, 73, GOLD)


## Anti-air has a colour of its own, so nobody takes it for cover against tanks.
static func _sky(stats: Dictionary) -> Color:
	return LIME if stats.get("aims", ["ground"]) == ["air"] else CYAN


func _path(start: Vector2, end: Vector2, tint: Color, alpha: float) -> void:
	_brush.draw_dashed_line(start, end, Color(DARK, alpha * 0.8), 4.0, 9, true, true)
	_brush.draw_dashed_line(start, end, Color(tint, alpha), 1.9, 9, true, true)


## Each unit's route in the colour of its order, ending in the order's own mark.
## A large group shares one line, or the field disappears under them.
func _orders(units: Array) -> void:
	var ends := {}
	var many: bool = units.size() > 8
	var middle := Vector2.ZERO
	for unit: Dictionary in units:
		middle += _spot(unit) / units.size()
	for unit: Dictionary in units:
		if unit.has("height"):
			_flight(unit, many, ends)
			continue
		var type: String = unit.order.type
		var target := _record(unit.order.target)
		if type == "hold" or (not unit.moving and target.is_empty()):
			continue
		if type == "patrol" and unit.order.has("to"):
			var beat := [type, unit.order.pos, unit.order.to]
			if not ends.has(beat):
				ends[beat] = [unit.order.pos, TINTS.patrol, {}]
				_beat(unit.order.pos, unit.order.to, TINTS.patrol)
			continue
		var tint: Color = TINTS.get(type, CYAN)
		var goal: Vector2 = target.pos if not target.is_empty() and _shown(target) else (unit.destination if unit.moving else unit.order.pos)
		if not many:
			var start := _camera.to_screen(_spot(unit))
			for point: Vector2 in unit.path:
				var end := _camera.to_screen(point)
				_path(start, end, tint, 0.85)
				start = end
			if not target.is_empty():
				_path(start, _camera.to_screen(goal, 0.15), tint, 0.5)
		var key := [type, unit.order.target if not target.is_empty() else unit.order.pos]
		if not ends.has(key):
			ends[key] = [goal if many or not target.is_empty() else unit.destination, tint, target]
		if target.is_empty() and unit.moving:
			var spot := _camera.to_screen(unit.destination)
			Ink.ellipse(_brush, spot, 7.0, Terrain.ASPECT, Color(DARK, 0.8), 4.0)
			Ink.ellipse(_brush, spot, 7.0, Terrain.ASPECT, tint, 1.8)
	for key: Array in ends:
		var tint: Color = ends[key][1]
		var target: Dictionary = ends[key][2]
		var at := _camera.to_screen(ends[key][0])
		if many:
			_path(_camera.to_screen(middle), at, tint, 0.9)
		if target.is_empty():
			Ink.ellipse(_brush, at, 15.0 + 5.0 * sin(_clock * 4.0), Terrain.ASPECT, tint, 1.8)
			_badge(key[0], at - Vector2(0, 26), 20.0, tint)
		else:
			# A sign that points down at a unit is enough. Arcs around one look like a
			# selection. A building can be wide, so it has its corners as well.
			var beat := 4.0 + 3.0 * sin(_clock * 5.0)
			if target.has("ready"):
				_brackets(target, tint, true)
			elif target.has("height"):
				_tether(target, tint, true)
			var sign := _above(target) - Vector2(0, 36 + beat * 0.5)
			_tip(sign.round() + Vector2(0, 11), tint)
			_badge(key[0], sign, 24.0, tint)


## Aircraft fly straight, so one line is enough. They turn on their way round a place,
## so the line leads to what they were told and not to where they steer.
func _flight(unit: Dictionary, many: bool, ends: Dictionary) -> void:
	var type: String = unit.order.type
	if unit.flight in ["parked", "rolling", "landing"] and type in ["hold", "home"]:
		return
	var tint: Color = TINTS.get(type, CYAN)
	var target := _record(unit.order.target)
	var goal: Vector2 = target.pos if not target.is_empty() and _shown(target) else unit.order.pos
	var start := _camera.to_screen(_spot(unit))
	if type == "patrol":
		var key := [type, unit.order.pos, unit.order.to]
		if not ends.has(key):
			ends[key] = [unit.order.pos, tint, {}]
			_beat(unit.order.pos, unit.order.to, tint)
		return
	if type in ["hold", "home"]:
		var craft = _field.wing.find(unit.id)
		if craft and craft.berth.is_finite() and not many:
			_path(start, _camera.to_screen(craft.berth), GREEN, 0.7)
		return
	if not many:
		_path(start, _camera.to_screen(goal), tint, 0.6)
	var key := [type, unit.order.target if not target.is_empty() else unit.order.pos]
	if not ends.has(key):
		ends[key] = [goal, tint, target]


## A patrol, with an arrow on either end of its line.
func _beat(from: Vector2, to: Vector2, tint: Color) -> void:
	var a := _camera.to_screen(from)
	var b := _camera.to_screen(to)
	_path(a, b, tint, 0.85)
	for end: Array in [[a, b], [b, a]]:
		Ink.ellipse(_brush, end[0], 9.0, Terrain.ASPECT, DARK, 4.5)
		Ink.ellipse(_brush, end[0], 9.0, Terrain.ASPECT, tint, 2.0)
	_badge("patrol", b - Vector2(0, 26), 20.0, tint)


## Where the bombs of each jet on its pass will fall. It flies on whatever happens
## to its target, so this is a promise.
func _passes() -> void:
	for unit: Dictionary in _game.player.aircraft:
		if not unit.run.is_empty() and (unit.order.type == "strike" or _attention(unit)):
			_lane(unit.run.from, unit.run.to, RED)
		elif unit.order.type == "strike" and unit.flight == "flying":
			# On their way to the strike the player has called in.
			var at := _camera.to_screen(unit.order.pos)
			Ink.ellipse(_brush, at, 22.0, Terrain.ASPECT, DARK, 5.0)
			Ink.ellipse(_brush, at, 22.0, Terrain.ASPECT, RED, 2.2)


func _lane(from: Vector2, to: Vector2, tint: Color) -> void:
	var ahead: Vector2 = ((to - from) * Terrain.GROUND).normalized()
	var across := ahead.orthogonal()
	var box := PackedVector2Array()
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		box.append(_camera.to_screen(to + (ahead * corner.x * LANE.x + across * corner.y * LANE.y) / Terrain.GROUND))
	_brush.draw_colored_polygon(box, Color(tint, 0.14))
	box.append(box[0])
	_brush.draw_polyline(box, Color(DARK, 0.8), 4.0, true)
	_brush.draw_polyline(box, tint, 1.6, true)


func _rally(record: Dictionary) -> void:
	var door: Vector3 = _field.estate.doorway(record.id)
	var start := _camera.to_screen(record.pos)
	if door.is_finite():
		start = _camera.to_screen(Vector2(door.x, door.z * Terrain.ASPECT) * Camera.UNITS)
	_path(start, _camera.to_screen(record.rally), GOLD, 0.9)
	_flag(_camera.to_screen(record.rally), GOLD)


func _flag(at: Vector2, tint: Color) -> void:
	Ink.ellipse(_brush, at, 13, Terrain.ASPECT, DARK)
	Ink.ellipse(_brush, at, 13, Terrain.ASPECT, tint, 2)
	var tip := at - Vector2(0, 36)
	_brush.draw_line(at, tip, DARK, 5, true)
	_brush.draw_line(at, tip, tint, 2, true)
	var cloth := PackedVector2Array([tip, tip + Vector2(23, 6), tip + Vector2(0, 14)])
	_brush.draw_colored_polygon(cloth, tint)
	cloth.append(tip)
	_brush.draw_polyline(cloth, DARK, 1.5, true)


## Sites and the rally point marked for standing orders, in building order.
func _blueprints() -> void:
	var orders: Object = _game.player.orders
	var plans: Variant = orders.get("plans")
	if plans is Array:
		# They will all stand one day, so they are looked at together.
		var ways := _exits_of(plans.filter(func(plan: Dictionary) -> bool: return not Structures.spec(plan.kind).is_empty()))
		var seen := 0
		for i in plans.size():
			var plan: Dictionary = plans[i]
			var at := _camera.to_screen(plan.pos)
			var spec := Structures.spec(plan.kind)
			if spec.is_empty():
				continue
			var way: Dictionary = ways[seen]
			seen += 1
			if not _on_field(at, 120.0) or not _game.intel.known(plan.pos):
				continue
			var gone: bool = _view.planning and _view.placing == "" and Terrain.distance(_view.pointer, plan.pos) <= spec.radius
			var tint := RED if gone else CYAN
			_ring(plan.pos, spec.radius, tint, 0.10, true)
			if Door.sends(spec.jobs):
				_way_out(plan.pos, spec.radius, way, tint, 0.35)
			var title: String = "REMOVE" if gone else spec.name.to_upper()
			var room: bool = FONT.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 40 < spec.radius * 2.0 * _camera.zoom
			_plate(at, "%d   %s" % [i + 1, title] if room or gone else str(i + 1), tint)
	var rally: Variant = orders.get("rally")
	if rally is Vector2 and Terrain.inside(rally) and _game.intel.known(rally):
		_flag(_camera.to_screen(rally), GOLD)


# Health and state -------------------------------------------------------------

func _standing() -> void:
	_tops.clear()
	_crewed.clear()
	# The rest of a line has a crew too. It is at work on another building of it.
	for line: Array in _game.player.projects.slice(0, _game.player.builders_used):
		_crewed.append_array(line.map(_game.find))
	_dials.clear()
	for record: Dictionary in _game.structures:
		if Eyes.see(_game, record):
			_building(record)
	for record: Dictionary in _game.units:
		if not record.inside and Eyes.see(_game, record):
			if record.owner == "player" and record.get("hidden", false):
				_hull(record)
			_mobile(record)
	for record: Dictionary in _game.trucks:
		if Terrain.inside(record.pos) and Eyes.see(_game, record):
			_mobile(record)
	_clocks()
	var hover := _record(_view.hover)
	if not hover.is_empty() and not _game.sees(hover.pos) and hover.owner != "player" and _game.scouted.has(hover.id):
		_name(hover, _camera.to_screen(hover.pos, _roof(hover)) - Vector2(0, 14), "LAST SEEN")


func _attention(record: Dictionary) -> bool:
	return _view.hover == record.id or _chosen.has(record.id)


func _building(record: Dictionary) -> void:
	if not _window.has_point(_sight * record.pos):
		return
	var fort: bool = record.kind in FORTS
	var top := _camera.to_screen(record.pos, _roof(record) + 0.06)
	if not _on_field(top, 90.0):
		return
	var focus := _attention(record)
	var damaged: bool = record.hp < record.max_hp
	var own: bool = record.owner == "player"
	var chosen: bool = _chosen.has(record.id)
	var wide := clampf(record.radius * 0.95 * _camera.zoom, 26.0, 130.0) if not fort else clampf(44.0 * _camera.zoom, 16.0, 60.0)
	var y := top.y - 8.0
	if focus or (damaged and (not fort or _clock - _hurt.get(record.id, -INF) < SORE)):
		_bar(Vector2(top.x, y), wide, float(record.hp) / record.max_hp, own, _clock - _hurt.get(record.id, -INF), chosen)
		if record.level > 1 and not fort:
			_pips(Vector2(top.x + wide * 0.5 + (8 if chosen else 6), y), record.level)
		y -= 12.0 if chosen else 9.0
	elif own and record.level > 1 and not fort and _camera.zoom > 0.55:
		_pips(_camera.to_screen(record.pos) + Vector2(record.radius * 0.94, record.radius * 0.30) * _camera.zoom, record.level)
	if not own:
		if _field.signals.holds.has(record.id):
			_tops[record.id] = Vector2(top.x, y)
			y -= 40.0
		if focus and _view.hover == record.id:
			_name(record, Vector2(top.x, y), "")
		return
	# Progress of a site or upgrade in gold, and of the unit being made in blue.
	if record.raising > 0 and not fort:
		_progress(Vector2(top.x, y), wide, record.work, GOLD)
		y -= 9.0
	elif not record.queue.is_empty() and not record.progress.is_empty():
		_progress(Vector2(top.x, y), wide, record.progress[0], RED if record.wait != "" else CYAN)
		y -= 9.0
	if record.jobs.has("shield") and record.working and (focus or record.charge < record.stats.shield):
		_cells(Vector2(top.x, y - 1), record.stats.shield, record.charge, CYAN)
		y -= 11.0
	elif record.jobs.has("garrison") and (focus or not record.garrison.is_empty()):
		_cells(Vector2(top.x, y - 1), record.stats.get("slots", 2), record.garrison.size(), GREEN)
		y -= 11.0
	var sign := _trouble(record, _crewed)
	if sign != "mend" and _field.signals.holds.has(record.id):
		# The hacker's own sign says it better.
		sign = ""
		if focus and record.why != "":
			_plate(Vector2(top.x, y - 10), record.why, INTRUDER)
			y -= 24.0
	if sign != "":
		var size := clampf(30.0 * sqrt(_camera.zoom), 17.0, 30.0)
		var tint := GREEN if sign == "mend" else AMBER
		var beat := 1.0 if sign == "mend" else 0.82 + 0.18 * sin(_clock * 4.5)
		_badge(sign, Vector2(top.x, y - size * 0.5 - 2), size, Color(tint, beat))
		y -= size + 6.0
		if focus and record.why != "":
			_plate(Vector2(top.x, y - 10), record.why, AMBER)
			y -= 24.0
	if _field.signals.holds.has(record.id):
		_tops[record.id] = Vector2(top.x, y)
		y -= 40.0
	if _view.hover == record.id and not _chosen.has(record.id):
		_name(record, Vector2(top.x, y), "")


## One sign for the thing that matters most over a building of the player.
static func _trouble(record: Dictionary, crewed: Array) -> String:
	if record.mending:
		return "mend"
	if record.kind in FORTS:
		return ""
	if record.raising > 0:
		return "" if crewed.any(func(b): return b.id == record.id) else "crew"
	if not record.on:
		return "off"
	if not record.powered:
		return "power"
	return "blocked" if record.why != "" else ""


## Dark water swallows a dark hull. Its owner, and nobody else, sees where it lies.
func _hull(record: Dictionary) -> void:
	var ship = _field.armada.find(record.id)
	if ship == null or not _window.has_point(_sight * ship.spot):
		return
	var file := Ships.file(record.kind)
	var half := Vector2(file.LENGTH, file.BEAM) * Camera.UNITS * 0.5
	var at := _camera.to_screen(ship.spot, Armada.WATER)
	_brush.figure([&"hull", record.kind, snappedf(ship.yaw, 0.02), _camera.zoom, _camera.yaw], at, DEEP, func() -> void:
		var line := PackedVector2Array()
		for i in 29:
			# Blunt at the bow and slim at the stern.
			var way := Vector2.from_angle(TAU * i / 28.0)
			var point := Vector2(way.x * half.x, way.y * half.y * (1.0 if way.x > 0.0 else 1.0 - 0.45 * way.x * way.x))
			line.append(_camera.to_screen(ship.spot + point.rotated(-ship.yaw) / Terrain.GROUND, Armada.WATER) - at)
		_brush.draw_polyline(line, Color(DEEP_EDGE, 0.55), 4.5, true)
		_brush.draw_polyline(line, Brush.INK, 1.6, true))


func _mobile(record: Dictionary) -> void:
	# Most of an army is whole and idle, and has nothing over it.
	if record.hp == record.max_hp and not _attention(record) and not record.get("refitting", false) \
			and not record.get("mending", false) and not record.get("retreating", false) and not record.get("left", 0) \
			and not (record.owner == "player" and (record.get("aboard", []) or not record.get("hidden", true))):
		return
	if not _window.has_point(_sight * record.pos):
		return
	var top := _above(record, 0.05)
	if not _on_field(top):
		return
	var focus := _attention(record)
	var own: bool = record.owner == "player"
	var sore: float = _clock - _hurt.get(record.id, -INF)
	var y := top.y - 5.0
	var wide := clampf(46.0 * _camera.zoom, 18.0, 62.0)
	var chosen: bool = _chosen.has(record.id)
	if focus or record.hp < record.max_hp:
		_bar(Vector2(top.x, y), wide, float(record.hp) / record.max_hp, own, sore, chosen)
		if record.level > 1 and (focus or _camera.zoom > 0.7):
			_pips(Vector2(top.x + wide * 0.5 + (7 if chosen else 5), y), record.level)
		y -= 12.0 if chosen else 9.0
	if record.get("refitting", false):
		_progress(Vector2(top.x, y), wide, record.refit_progress, GOLD)
		y -= 9.0
	if record.has("arms") and own and focus and record.kind != "drone":
		# A jet has bombs or none. On its pad they come back while it is armed.
		var craft = _field.wing.find(record.id)
		_progress(Vector2(top.x, y), wide, craft.arms if craft else record.arms, GOLD)
		y -= 9.0
	if record.get("left", 0) > 0 and own:
		_dials.append([Vector2(top.x, y - 13).round(), record.left])
		y -= 32.0
	if own and record.has("aboard") and (focus or not record.aboard.is_empty()):
		_hold(Vector2(top.x, y - 1), record)
		y -= 11.0
	if own and not record.get("hidden", true):
		# The enemy sees this submarine right now.
		var size := clampf(22.0 * sqrt(_camera.zoom), 14.0, 22.0)
		_badge("investigate", Vector2(top.x, y - size * 0.5 - 1), size, AMBER)
		y -= size + 4.0
	if record.has("rig") and focus and record.cargo > 0.0:
		_progress(Vector2(top.x, y), wide, record.cargo, GOLD)
		y -= 9.0
	if own and not record.has("height") and (record.get("mending", false) or record.get("retreating", false)):
		var size := clampf(22.0 * sqrt(_camera.zoom), 14.0, 22.0)
		_badge("mend" if record.mending else "retreat", Vector2(top.x, y - size * 0.5 - 1), size, GREEN if record.mending else AMBER)
		y -= size + 4.0
	if _view.hover == record.id and not _chosen.has(record.id):
		_name(record, Vector2(top.x, y), "")


# Hackers ----------------------------------------------------------------------

## Who is in each building: one sign for each of them, with the operation once it
## is known. The dial around it is the break-in while it runs, and then the trace.
func _guests() -> void:
	for id: int in _field.signals.holds:
		var hold = _field.signals.holds[id]
		var record := _record(id)
		if record.is_empty():
			continue
		var at: Vector2 = _tops.get(id, _camera.to_screen(record.pos, _roof(record) + 0.06) - Vector2(0, 8))
		if not _on_field(at, 60.0):
			continue
		var size := clampf(34.0 * sqrt(_camera.zoom), 21.0, 38.0)
		var count: int = hold.guests.size()
		for i in count:
			_guest(hold.guests[i], hold.own, at + Vector2((i - (count - 1) * 0.5) * (size + 9.0), -size * 0.5 - 7.0), size)


func _guest(guest, own: bool, at: Vector2, size: float) -> void:
	at = at.round()
	var r := size * 0.5
	var inside: bool = guest.state == "connected"
	var tint := CYAN if own else INTRUDER
	var close: bool = inside and guest.trace >= CLOSE
	var beat := 0.5 + 0.5 * sin(_clock * 9.0)
	_brush.draw_circle(at, r + 2.5, DARK, true, -1, true)
	if inside and not own:
		_brush.draw_circle(at, r - 2.5, Color(INTRUDER, 0.92), true, -1, true)
	_brush.draw_arc(at, r, 0, TAU, 36, Color(tint, 0.28), 2.6, true)
	var share: float = guest.trace if inside else guest.work
	# The trace is bad news for whoever it closes in on.
	var dial := tint
	if inside:
		dial = (RED if close else AMBER) if own else GREEN
		if close:
			dial = dial.lerp(Color.WHITE, beat * 0.55)
	if share > 0.0:
		_brush.draw_arc(at, r, -PI * 0.5, -PI * 0.5 + TAU * clampf(share, 0.0, 1.0), 36, dial, 3.0, true)
	var sign: String = guest.op if (inside or own) and guest.op != "" else "breach"
	var ink := Color(tint, 1.0 if inside else 0.72) if own or not inside else Color("2a0805")
	_brush.figure([sign, r, &"guest"], at, ink, func() -> void: Glyphs.stroke(_brush, sign, Vector2.ZERO, r * 0.62, Brush.INK))


## Every building the operation in hand works on, as far as the player knows of it.
func _finder() -> void:
	if _question.is_empty():
		return
	var plan: Dictionary = _view.hack
	var hacker := {}
	for own: Dictionary in _game.player.hackers:
		if own.id == plan.hacker:
			hacker = own
	if not hacker.is_empty():
		var seat: Dictionary = _game.find(hacker.unit if hacker.unit else hacker.seat)
		if not seat.is_empty():
			_ring(_spot(seat), seat.hack_reach if hacker.unit else seat.stats.reach, CYAN, 0.0, true)
	for id: int in _answers:
		var issue: String = _answers[id]
		var record := _record(id)
		var held: bool = _view.hover == id
		if record.is_empty() or (issue not in ["", FAR] and not held):
			continue
		var at := _camera.to_screen(record.pos, _roof(record) + 0.1)
		if not _on_field(at, 120.0):
			continue
		if issue == "":
			_brackets(record, Color.WHITE if held else CYAN, true)
			_badge(plan.op, at - Vector2(0, (52.0 if held else 17.0) + 2.5 * sin(_clock * 4.0)), 26.0 if held else 22.0, Color.WHITE if held else CYAN)
		else:
			_brackets(record, Color(MUTED, 0.45), false)
			if held:
				_plate(at - Vector2(0, 40), issue, AMBER)


## The rules say what can be done. A new question is put for every building at once.
## After that a few are asked again on each frame, because reach and reports change.
func _ask() -> void:
	var plan: Variant = _view.get("hack")
	if _view.get("aim", "") != "hack" or not plan is Dictionary or plan.is_empty():
		_answers.clear()
		_question = []
		return
	var question := [plan.hacker, plan.op]
	var known: Array = _game.scouted.keys()
	var all: bool = question != _question
	if all:
		_question = question
		_answers.clear()
	for id: int in _answers.keys():
		if not _game.scouted.has(id):
			_answers.erase(id)
	for id: int in known:
		if all or not _answers.has(id):
			_answers[id] = _game.player.hackable(plan.hacker, plan.op, id)
	if all:
		return
	for i in mini(ASKED, known.size()):
		_turn = (_turn + 1) % known.size()
		_answers[known[_turn]] = _game.player.hackable(plan.hacker, plan.op, known[_turn])


## Classic health bar in notches. It flashes white on a hit. The bar is also all that says
## who is selected. Theirs is thicker and has a white frame, so it stands out among damaged
## units even for somebody who can't tell the colours apart.
func _bar(at: Vector2, width: float, share: float, own: bool, sore: float, chosen := false) -> void:
	var tall := 6 if chosen else 4
	var r := Rect2((at - Vector2(width * 0.5, 3 + tall * 0.5)).round(), Vector2(roundf(width), tall))
	var tint := GREEN if share > 0.66 else (AMBER if share > 0.33 else RED)
	if not own:
		tint = Color("ff8a72") if share > 0.33 else Color("ff5340")
	tint = tint.lerp(Color.WHITE, clampf(1.0 - sore / 0.16, 0.0, 1.0) * 0.75)
	var full := maxf(1.0, roundf(r.size.x * share))
	_brush.figure(Vector4(r.size.x, full, float(width < 30.0), 1.0) if chosen else Vector3(r.size.x, full, float(width < 30.0)), r.position, tint, func() -> void:
		var bar := Rect2(Vector2.ZERO, r.size)
		if chosen:
			_brush.draw_rect(bar.grow(3.0), Color("0b1218b0"))
			_brush.draw_rect(bar.grow(2.0), FRAME)
			_brush.draw_rect(bar.grow(1.0), Color("0b1218"))
		else:
			_brush.draw_rect(bar.grow(1.5), Color("0b1218e6"))
		_brush.draw_rect(bar, Color("39201e"))
		_brush.draw_rect(Rect2(0, 0, full, tall), Brush.INK)
		if width < 30.0:
			return
		_brush.draw_rect(Rect2(0, 0, full, tall * 0.25), Color(1, 1, 1, 0.45 if chosen else 0.28))
		var notches := int(width / 9.0)
		for i in range(1, notches):
			_brush.draw_rect(Rect2(roundf(r.size.x * i / notches), 0, 1, tall), Color("0b121899")))


## What is left of the minute an aircraft has without a pad. All dials first and then all
## numbers, because every shape over a text costs a layer.
func _clocks() -> void:
	var r := clampf(13.0 * sqrt(_camera.zoom), 10.0, 15.0)
	for dial: Array in _dials:
		var at: Vector2 = dial[0]
		var tint := RED if dial[1] < LAST else AMBER
		if dial[1] < LAST:
			tint = tint.lerp(Color.WHITE, (0.5 + 0.5 * sin(_clock * 9.0)) * 0.5)
		_brush.draw_circle(at, r + 2.5, DARK, true, -1, true)
		_brush.draw_arc(at, r, 0, TAU, 30, Color(tint, 0.28), 2.6, true)
		_brush.draw_arc(at, r, -PI * 0.5, -PI * 0.5 + TAU * clampf(dial[1] / FUEL, 0.0, 1.0), 30, tint, 3.0, true)
	for dial: Array in _dials:
		_brush.draw_string(FONT, dial[0] + Vector2(-r, 5), str(ceili(dial[1] / 60.0)), HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 15, Color.WHITE)


func _progress(at: Vector2, width: float, share: float, tint: Color) -> void:
	var r := Rect2((at - Vector2(width * 0.5, 4)).round(), Vector2(roundf(width), 3))
	var full := roundf(r.size.x * clampf(share, 0.0, 1.0))
	_brush.figure(Vector4(r.size.x, full, 0, 0), r.position, tint, func() -> void:
		var bar := Rect2(Vector2.ZERO, r.size)
		_brush.draw_rect(bar.grow(1.5), Color("0b1218e6"))
		_brush.draw_rect(bar, Color(Brush.INK, 0.18))
		_brush.draw_rect(Rect2(0, 0, full, 3), Brush.INK))


func _cells(at: Vector2, count: int, full: int, tint: Color) -> void:
	var step := clampf(13.0 * _camera.zoom, 6.0, 14.0)
	var start := (at - Vector2(count * step * 0.5, 6)).round()
	_brush.draw_rect(Rect2(start, Vector2(count * step, 6)).grow(1.5), Color("0b1218e6"))
	for i in count:
		_brush.draw_rect(Rect2(start + Vector2(i * step + 1, 0), Vector2(step - 2, 6)), tint if i < full else Color("46545f"))


## Who is on board: a dot for soldiers, a block for a vehicle, and the free places.
func _hold(at: Vector2, craft: Dictionary) -> void:
	var step := clampf(13.0 * _camera.zoom, 8.0, 14.0)
	var start := (at - Vector2(craft.hold * step * 0.5, 7)).round()
	_brush.draw_rect(Rect2(start, Vector2(craft.hold * step, 7)).grow(1.5), Color("0b1218e6"))
	for i: int in craft.hold:
		var place := Rect2(start + Vector2(i * step + 1, 0), Vector2(step - 2, 7))
		if i >= craft.aboard.size():
			_brush.draw_rect(place, Color("46545f"))
		elif _game.find(craft.aboard[i]).get("kind", "") in SQUADS:
			_brush.draw_circle(place.get_center(), 3.2, GREEN, true, -1, true)
		else:
			_brush.draw_rect(place, GREEN)


## Chevrons for the second and third level.
func _pips(at: Vector2, level: int) -> void:
	# They sit on whole pixels, so the second is seven or eight above the first.
	var place := (at + Vector2(3, -3)).round()
	var rise := place.y - roundf(at.y - 7.5)
	_brush.figure(Vector2(level, rise), place, GOLD, func() -> void:
		for i in level - 1:
			var tip := Vector2(0, -i * rise)
			var line := PackedVector2Array([tip + Vector2(-4, 3), tip, tip + Vector2(4, 3)])
			_brush.draw_polyline(line, DARK, 5.0, true)
			_brush.draw_polyline(line, Brush.INK, 2.0, true))


func _plate(at: Vector2, text: String, tint: Color, size := 15) -> Rect2:
	var wide := FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var r := Rect2((at - Vector2(wide * 0.5 + 8, size * 0.5 + 4)).round(), Vector2(roundf(wide) + 16, size + 7))
	var field := _camera.field_rect().grow(-6)
	r.position = r.position.clamp(field.position, field.end - r.size)
	_brush.draw_rect(r, DARK)
	_brush.draw_rect(Rect2(r.position, Vector2(2, r.size.y)), tint)
	_brush.draw_string(FONT, r.position + Vector2(8, size + 1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, tint)
	return r


func _name(record: Dictionary, at: Vector2, note: String) -> void:
	var title := "Freight Truck" if record.kind == "freight" else "Ore Truck"
	if record.has("ready"):
		title = Structures.spec(record.kind).name
	elif not record.has("rig"):
		title = Units.spec(record.kind).name
	if record.owner != "player":
		title = "Union " + title
	if note != "":
		title += "   " + note
	_plate(at - Vector2(0, 12), title.to_upper(), Color.WHITE if record.owner == "player" else Color("ffb3a3"))


# Contacts, supplies and alerts ------------------------------------------------

func _contacts() -> void:
	for record: Dictionary in _game.units:
		# Radar doesn't hear a submarine either.
		if record.owner == "player" or record.inside or record.get("hidden", false) or not _window.has_point(_sight * record.pos) or _game.sees(record.pos):
			continue
		var at := _camera.to_screen(record.pos)
		# A hacker's trail leads to an operator for a while, radar or not.
		if _on_field(at) and (_game.detected(record.pos) or _game.player.traced.has(record.id)):
			var pulse := fposmod(_clock * 0.72 + record.pos.x * 0.0008, 1.0)
			var fade := 1.0 - smoothstep(0.15, 1.0, pulse)
			Ink.haze(_brush, at, Vector2.ONE * 15, Color(RED, fade * 0.58))
			_brush.draw_circle(at, 3, Color(RED, 0.33 + fade * 0.67), true, -1, true)
			_brush.draw_arc(at, 4 + 10 * pulse, 0, TAU, 22, Color(RED, fade), 1.4, true)


func _supplies() -> void:
	for i in Terrain.SUPPLIES.size():
		var pos: Vector2 = Terrain.SUPPLIES[i]
		if i in _game.claimed or not _game.sees(pos):
			continue
		var at := _camera.to_screen(pos, 0.76) + Vector2(0, 2 * sin(_clock * 2.6 + i))
		if _on_field(at):
			_brush.draw_circle(at, 10, DARK, true, -1, true)
			_brush.draw_arc(at, 10, 0, TAU, 28, GREEN, 1.5, true)
			for way: Vector2 in [Vector2.DOWN, Vector2.RIGHT]:
				_brush.draw_line(at - 5 * way, at + 5 * way, GREEN, 2.8, true)
	for id: int in _view.selected:
		if "lookout" in _game.find(id).get("can", []):
			for i in Terrain.CAMPS.size():
				if _game.intel.known(Terrain.CAMPS[i]):
					_ring(Terrain.CAMPS[i], 72, CYAN if i in _game.outposts else GOLD)
			break


## Rings that close in on a place where something just happened. The console and
## the threat markers point to places off the screen.
func _alerts() -> void:
	for ping in _pings:
		var age: float = _clock - ping.start
		var tint: Color = {"ready": GREEN, "blocked": AMBER, "power": AMBER, "sea": SEA}.get(ping.kind, RED)
		var at := _camera.to_screen(ping.pos)
		if _camera.inspecting or not _on_field(at, 100.0):
			continue
		var fade := 1.0 - smoothstep(PING - 0.8, PING, age)
		for i in 2:
			var u := fposmod(age * 0.9 - i * 0.28, 1.0)
			if age * 0.9 - i * 0.28 > 0.0:
				Ink.ellipse(_brush, at, lerpf(92.0, 26.0, u), Terrain.ASPECT, Color(tint, fade * sin(u * PI)), 3.0)


# The ghost and the pointer ----------------------------------------------------

func _placement() -> void:
	var pos: Vector2 = _view.pointer
	if _view.targeting and Terrain.inside(pos):
		_ring(pos, Combat.STRIKE_RADIUS, RED, 0.10)
		var at := _camera.to_screen(pos)
		for way: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			_brush.draw_line(at + way * 7, at + way * 23, RED, 3, true)
		return
	if _view.placing == "" or not Terrain.inside(pos):
		return
	var spec := Structures.spec(_view.placing)
	if spec.is_empty():
		return
	var stats := Structures.stats(_view.placing)
	var tint := GREEN if _view.valid else RED
	var fort: bool = _view.placing in FORTS
	_chart.site(_view.placing)
	if spec.jobs.has("truck"):
		for seam: Vector2 in Terrain.ORE:
			if _game.intel.known(seam):
				_ring(seam, 74, GOLD)
	# A line that leaves the ground one has seen is built as far as that goes.
	var row: Array = _view.get("row", [])
	if row.is_empty() and not _game.intel.known(pos):
		_plate(_camera.to_screen(pos) + Vector2(0, 34), "Scout this area first", RED)
		return
	if stats.get("range", 0) > 0:
		for at: Vector2 in row if row else [pos]:
			_ring(at, stats.range, (_sky(stats) if _view.valid else RED) if stats.has("aims") else tint, 0.0 if spec.jobs.has("radar") else (0.02 if row else 0.06))
	if stats.get("minimum", 0) > 0:
		_ring(pos, stats.minimum, RED, 0.04)
	if stats.get("cover", 0) > 0:
		# What is hidden already, and what this one would add.
		for tower: Dictionary in _game.player.veils:
			_ring(tower.pos, tower.stats.cover, Color(VIOLET, 0.45), 0.04, true)
		_ring(pos, stats.cover, VIOLET if _view.valid else RED, 0.08)
	_omens.site(spec, stats, pos, _view.valid)
	if spec.jobs.has("hack"):
		_ring(pos, stats.reach, CYAN if _view.valid else RED, 0.0, true)
	var foot := _camera.to_screen(pos) + Vector2(0, (spec.radius * Terrain.ASPECT) * _camera.zoom + 22)
	var price: int = spec.price
	var title: String = spec.name
	if row:
		var blocked: Array = _view.get("blocked", [])
		var stands := row.filter(func(at: Vector2) -> bool: return at not in blocked)
		var ways := _exits(_view.placing, stands, _view.angle) if Door.sends(spec.jobs) else []
		var detours := ways.map(_detour).filter(func(text: String) -> bool: return text != "")
		for at: Vector2 in row:
			_ring(at, spec.radius + 5, RED if at in blocked else tint)
			if ways and at in stands:
				_way_out(at, spec.radius + 5, ways[stands.find(at)], tint)
		if ways and pos in stands:
			foot = _below(foot, pos, spec, ways[stands.find(pos)])
		if detours and _view.valid:
			_plate(foot + Vector2(0, 54 if blocked else 27), "%d of %d: %s" % [detours.size(), ways.size(), detours[0]], AMBER)
		title = "%d × %s" % [row.size() - blocked.size() if blocked.size() < row.size() else row.size(), spec.name]
		price = _view.row_cost
		_price(foot, title, price)
		if not _view.valid:
			_plate(foot + Vector2(0, 27), _view.issue if _view.issue != "" else "Can't build here", RED, 16)
		elif blocked:
			_plate(foot + Vector2(0, 27), "%d of %d don't fit" % [blocked.size(), row.size()], AMBER)
		return
	if not fort:
		_ring(pos, spec.radius + 5, tint)
		var toward: Vector2 = _view.get("toward", NOWHERE)
		if toward != NOWHERE:
			_path(_camera.to_screen(pos), _camera.to_screen(toward), tint, 0.8)
		if Door.sends(spec.jobs):
			var exit: Dictionary = _exits(_view.placing, [pos], _view.angle)[0]
			_way_out(pos, spec.radius + 5, exit, tint)
			foot = _below(foot, pos, spec, exit)
			if _view.valid and _detour(exit) != "":
				_plate(foot + Vector2(0, 27), _detour(exit), AMBER)
		elif toward != NOWHERE:
			_arrow(pos, spec.radius + 5, Door.FRONT + _view.angle, tint)
			foot = _below(foot, pos, spec, {"bearing": Door.FRONT + _view.angle})
	elif _view.placing == "wall":
		var count: int = Ghost.line(_game, _view).size()
		title = "%d section%s" % [count, "" if count == 1 else "s"]
		price *= count
		foot.y -= 4
	if _view.valid:
		_price(foot, title, price)
		if spec.jobs.has("weapon") and not fort:
			var aims: Array = stats.get("aims", ["ground"])
			if "air" in aims:
				_plate(foot + Vector2(0, 27), "Only hits aircraft" if aims == ["air"] else "Hits ground and aircraft", LIME if aims == ["air"] else CYAN)
			elif aims == ["hull"]:
				_plate(foot + Vector2(0, 27), "Only hits ships", SEA)
			else:
				_plate(foot + Vector2(0, 27), "Can't hit aircraft", MUTED)
	else:
		_plate(foot, _view.issue if _view.issue != "" else "Can't build here", RED, 16)


## The price stands below the building, and below its arrow if that points down.
func _below(foot: Vector2, pos: Vector2, spec: Dictionary, exit: Dictionary) -> Vector2:
	if exit.is_empty():
		return foot
	var tip := _camera.to_screen(pos + Vector2.from_angle(exit.bearing) * (spec.radius + 5 + Heading.FAR) / Terrain.GROUND)
	return Vector2(foot.x, maxf(foot.y, tip.y + 20.0)) if absf(tip.x - foot.x) < 125.0 else foot


func _price(at: Vector2, title: String, price: int) -> void:
	var affordable: bool = _game.player.credits >= price
	var left := FONT.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var sum := "%d" % price
	var right := FONT.get_string_size(sum, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var r := Rect2((at - Vector2((left + right + 44) * 0.5, 12)).round(), Vector2(roundf(left + right) + 44, 24))
	_brush.draw_rect(r, DARK)
	_brush.draw_string(FONT, r.position + Vector2(9, 18), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
	var coin := r.position + Vector2(left + 23, 12)
	_brush.draw_circle(coin, 5, GOLD, true, -1, true)
	_brush.draw_circle(coin, 2.6, Color("a87718"), false, 1.2, true)
	_brush.draw_string(FONT, r.position + Vector2(left + 33, 18), sum, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, GOLD if affordable else RED)


## Points and targets for aircraft, while the player is choosing them.
func _briefing() -> void:
	var aim: String = _view.get("aim", "")
	var pos: Vector2 = _view.pointer
	if aim == "patrol" and Terrain.inside(pos):
		var first: Vector2 = _view.get("patrol", NOWHERE)
		if first != NOWHERE:
			_beat(first, pos, CYAN)
		else:
			var at := _camera.to_screen(pos)
			Ink.ellipse(_brush, at, 9.0, Terrain.ASPECT, DARK, 4.5)
			Ink.ellipse(_brush, at, 9.0, Terrain.ASPECT, CYAN, 2.0)
	var pilots: bool = _view.selected.any(func(id: int) -> bool: return _game.find(id).has("height") and _game.find(id).owner == "player")
	if aim != "mark" and not pilots:
		return
	var orders: Object = _game.player.orders
	for i in orders.marks.size():
		var target := _record(orders.marks[i])
		if target.is_empty():
			continue
		var at := _camera.to_screen(target.pos, _roof(target) + 0.1) - Vector2(32, 46)
		if _on_field(at):
			_badge("mark", at, 24.0, RED)
			_plate(at + Vector2(23, 0), str(i + 1), RED)
	if Terrain.inside(orders.watch_at):
		var at := _camera.to_screen(orders.watch_at)
		if _on_field(at):
			Ink.ellipse(_brush, at, 13.0, Terrain.ASPECT, DARK, 4.5)
			Ink.ellipse(_brush, at, 13.0, Terrain.ASPECT, CYAN, 2.0)
			_badge("investigate", at - Vector2(0, 26), 22.0, CYAN)


func _pointer() -> void:
	if _view.rallying and Terrain.inside(_view.pointer):
		_flag(_camera.to_screen(_view.pointer), GREEN if _view.valid else RED)
	var intent: String = _view.get("intent", "")
	if intent != "" and intent != "move" and Terrain.inside(_view.pointer):
		var at := _camera.to_screen(_view.pointer) + Vector2(20, 24)
		var tint: Color = TINTS.get(intent, CYAN)
		_badge(intent, at, 22.0, tint)
		_brush.draw_string_outline(FONT, at + Vector2(16, 6), intent.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 5, DARK)
		_brush.draw_string(FONT, at + Vector2(16, 6), intent.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, tint)
	var hint: String = _view.get("hint", "")
	if hint == "":
		return
	var field := _camera.field_rect()
	var wide := minf(BODY.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x, field.size.x - 120)
	var bar := Rect2(Vector2(field.get_center().x - (wide + 82) * 0.5, field.end.y - 57).round(), Vector2(wide + 82, 36))
	_brush.draw_rect(bar, DARK)
	_brush.draw_rect(Rect2(bar.position, Vector2(4, 36)), GOLD if _view.rallying else CYAN)
	_brush.draw_string(BODY, bar.position + Vector2(16, 24), hint, HORIZONTAL_ALIGNMENT_LEFT, wide + 4, 16, Color.WHITE)
	var key := Rect2(bar.end - Vector2(49, 29), Vector2(38, 22))
	_brush.draw_rect(key, Color.WHITE, false, 1)
	_brush.draw_string(FONT, key.position + Vector2(0, 16), "ESC", HORIZONTAL_ALIGNMENT_CENTER, 38, 15, Color.WHITE)
