extends SceneTree
## Every kind of building and unit, at every level, of either side and in every state,
## is drawn and carries the marks a commander needs. A new kind is in this test as soon
## as it is in the catalogs.
const Brush = preload("res://client/skirmish/brush.gd")
const Camera = preload("res://client/input/camera.gd")
const Field = preload("res://client/skirmish/field.gd")
const Flash = preload("res://client/skirmish/flash.gd")
const Grip = preload("res://client/skirmish/grip.gd")
const Ledger = preload("res://tests/support/ledger.gd")
const Marks = preload("res://client/skirmish/marks.gd")
const Stage = preload("res://tests/support/stage.gd")
const Structures = preload("res://game/catalogs/structures.gd")
const Terrain = preload("res://game/terrain.gd")
const Units = preload("res://game/catalogs/units.gd")
const OPEN := Vector2(2140, 1450)
const TICK := 1.0 / 60.0
var _passed := 0
var _failed := 0
var _ledger := Ledger.new()


## Writes down how brightly each row is lit. Without a display nobody keeps its numbers.
class Book extends "res://client/skirmish/herd.gd":
	var lit := {}

	func _note(pen: Pen, row: int) -> void:
		if not lit.has(pen):
			lit[pen] = {}
		lit[pen][row] = pen.stalls[row].glow

	func move(stall: Stall) -> void:
		super(stall)
		for i in stall.slots.size():
			_note(stall.pens[i], stall.slots[i])

	func _write(pen: Pen, row: int) -> void:
		super(pen, row)
		_note(pen, row)

	## Does every row have the light of whoever stands in it?
	func right() -> bool:
		for pen: Pen in _pens.values():
			for row in pen.used:
				if lit[pen][row] != pen.stalls[row].glow:
					return false
				if pen.painted and DisplayServer.get_name() != "headless" and absf(pen.rows.get_instance_custom_data(row).a - pen.stalls[row].glow) > 0.01:
					return false
		return true


func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error(message)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for level in [1, 2, 3]:
		for owner: String in ["player", "rival"]:
			_buildings(owner, level)
			_units(owner, level)
			await process_frame
	for owner: String in ["player", "rival"]:
		_aircraft(owner)
	_bare()
	_targets()
	_flash()
	_rows_of_light()
	_coats()
	await _pause()
	_guns()
	_ranges()
	_plans()
	_ways_out()
	_detours()
	_rows()
	_harbor()
	_remembered_beach()
	_fleet_indices()
	_dashes()
	_fleet()
	_omens()
	await process_frame
	print("Marks: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed else 0)


func _raise(stage: Stage) -> Field:
	var camera := Camera.new()
	camera.size = Vector2(1600, 900)
	camera.center = stage.middle
	camera.zoom = 0.6
	var field := Field.new()
	root.add_child(field)
	for layer in [field.ranks, field.wing, field.armada, field.estate]:
		layer.herd.free()
		layer.herd = Book.new()
	field.setup(stage.game, camera)
	field.marks._brush = _ledger
	return field


func _play(stage: Stage, field: Field, seconds: float, view := Marks.blank()) -> void:
	for i in roundi(seconds / TICK):
		stage.game.update(TICK)
		var events: Array = stage.game.events.duplicate()
		stage.game.events.clear()
		field.present(view, events, TICK)


## The marks as they would be drawn now, with these selected and this under the mouse.
func _picture(field: Field, selected := [], hover := 0, more := {}) -> void:
	var view := Marks.blank()
	view.selected = selected
	view.hover = hover
	view.merge(more, true)
	field.marks.present(view, [], field.clock)
	_ledger.clear()
	field.marks._look()
	field.marks._picture()


## Set some fields of a record, look, and put them back.
func _with(field: Field, record: Dictionary, change: Dictionary, test: Callable) -> void:
	var was := {}
	for key: String in change:
		was[key] = record[key]
	record.merge(change, true)
	_picture(field)
	test.call()
	record.merge(was, true)


func _foe(owner: String) -> String:
	return "rival" if owner == "player" else "player"


## Somebody of the player's who sees everything.
func _light(stage: Stage) -> void:
	for x in [-800, 0, 800]:
		for y in [-550, 0, 550]:
			stage.unit("player", "scout", x + 20, y + 140, {"sight": 1500.0})


# Buildings --------------------------------------------------------------------

func _buildings(owner: String, level: int) -> void:
	var stage := Stage.new("highland-reach", OPEN)
	var kinds := Structures.ids()
	var all := []
	for i in kinds.size():
		all.append(stage.put(owner, kinds[i], -880 + (i % 7) * 290, -560 + (i / 7) * 290, level))
	_light(stage)
	stage.open()
	var field := _raise(stage)
	field._camera.zoom = 0.42
	_play(stage, field, TICK * 3)
	var own := owner == "player"
	for b: Dictionary in all:
		var label := "%s %d of the %s" % [b.kind, level, owner]
		var fort: bool = b.kind in Marks.FORTS
		var foot := field._camera.to_screen(b.pos)
		var top := field._camera.to_screen(b.pos, field.marks._roof(b))
		var reach: float = (b.radius + 60.0) * field._camera.zoom
		var actor = field.estate.find(b.id)
		_check(actor != null and (actor.node.visible or (actor.stall != null and actor.stall.inside)), label + " isn't drawn")
		_picture(field)
		_check(not _bar(top, b, own, true) and not _bar(top, b, own, false), label + " has a bar although it is whole")
		_picture(field, [b.id])
		_check(_bar(top, b, own, true) and not _bar(top, b, own, false), label + " has no strong bar when it is selected")
		_check(not _around(foot, reach), label + " has corners when it is selected")
		_picture(field, [], b.id)
		_check(_bar(top, b, own, false) and not _bar(top, b, own, true), label + " has no plain bar under the mouse")
		_check(not _around(foot, reach), label + " has corners under the mouse")
		_check(_ledger.says(("" if own else "UNION ") + Structures.spec(b.kind).name.to_upper()), label + " has no name under the mouse")
		field.marks._hurt[b.id] = field.clock
		for health: float in [0.9, 0.5, 0.2]:
			_with(field, b, {"hp": roundi(b.max_hp * health)}, func() -> void:
				_check(_bar(top, b, own, false) and not _bar(top, b, own, true), "%s has no plain bar at %d%% health" % [label, health * 100])
				_picture(field, [b.id])
				_check(_bar(top, b, own, true) and not _bar(top, b, own, false), "%s looks as if nobody had selected it at %d%% health" % [label, health * 100]))
		field.marks._hurt.erase(b.id)
		_check(_lights_up(field, b), label + " doesn't flash when it is selected")
		if not own:
			continue
		_with(field, b, {"mending": true, "hp": b.max_hp - 5}, func() -> void:
			_check(_ledger.badge(top, 90.0, "mend"), label + " doesn't say that it is repaired"))
		if fort:
			continue
		_with(field, b, {"raising": mini(level + 1, 3), "work": 0.5}, func() -> void:
			_check(_ledger.has(top, 70.0, Marks.GOLD, "rect"), label + " doesn't show how far its work is"))
		_with(field, b, {"on": false}, func() -> void:
			_check(_ledger.badge(top, 90.0, "off"), label + " doesn't say that it is switched off"))
		_with(field, b, {"powered": false}, func() -> void:
			_check(_ledger.badge(top, 90.0, "power"), label + " doesn't say that it has no power"))
		_with(field, b, {"why": "Something", "powered": true}, func() -> void:
			_check(_ledger.badge(top, 90.0, "blocked"), label + " doesn't say that it stands still"))
		if b.jobs.has("produce"):
			_with(field, b, {"queue": [b.jobs.produce.units[0]], "progress": [0.5]}, func() -> void:
				_check(_ledger.has(top, 70.0, Marks.CYAN, "rect"), label + " doesn't show how far its unit is"))
	field.free()


## The health bar over something, either the strong one of a selection or the plain one.
func _bar(top: Vector2, record: Dictionary, own: bool, strong: bool) -> bool:
	var share: float = float(record.hp) / record.max_hp
	var tint: Color = (Marks.GREEN if share > 0.66 else (Marks.AMBER if share > 0.33 else Marks.RED)) if own \
		else (Color("ff8a72") if share > 0.33 else Color("ff5340"))
	return _ledger.rows.any(func(row: Dictionary) -> bool:
		# It flashes white for a moment after a hit.
		return (row.key is Vector4 and row.key.w == 1.0 if strong else row.key is Vector3) and row.at.distance_to(top) < 75.0 and row.tint.r >= tint.r - 0.01 and row.tint.g >= tint.g - 0.01 and row.tint.b >= tint.b - 0.01)


## Are there corners, arcs or a ring around this place, for whatever reason?
func _around(at: Vector2, near: float) -> bool:
	return _ledger.rows.any(func(row: Dictionary) -> bool:
		return row.key is Array and (row.key[0] is Vector2 or (row.key[0] is float and row.key[-1] is bool)) and row.at.distance_to(at) <= near)


# The flash --------------------------------------------------------------------

## How brightly something is drawn on the field at this moment, by whatever draws it.
func _glow(field: Field, record: Dictionary) -> float:
	var hall = field.estate.find(record.id) if record.has("ready") else null
	var layer = field.wing if record.has("height") else (field.armada if Marks.Armada.sails(record) else field.ranks)
	var actor = hall if hall else layer.find(record.id)
	if actor.stall and actor.stall.inside and actor.stall.glow > 0.0:
		return actor.stall.glow
	if layer == field.ranks and not hall and actor.squad:
		var figures = actor.node.get_child(0)
		return figures._table.cells[figures._line * figures.TEXELS + 6].y
	if actor.get("node") == null:
		return 0.0
	var whole: Node = actor.node.get_meta(&"whole") if actor.node.has_meta(&"whole") else null
	if whole:
		var line: float = whole.get_instance_shader_parameter(&"line")
		_check(int(line + 0.5) == whole._line, "A lit %s reads the line of another building" % record.kind)
		return fposmod(line, 1.0) / whole.GLOW
	return actor.node.find_children("*", "MeshInstance3D", true, false).map(func(part: MeshInstance3D) -> float:
		var coat := part.material_overlay as ShaderMaterial
		while coat and coat.render_priority != 3:
			coat = coat.next_pass as ShaderMaterial
		return coat.get_shader_parameter(&"glow") if coat else 0.0).max()


## Select it from nothing, wait, and let go of it again.
func _lights_up(field: Field, record: Dictionary) -> bool:
	var game = field._game
	field.flash.present(game, [], 9.0)
	var dark := _glow(field, record) == 0.0
	field.flash.present(game, [record.id], 0.0)
	var bright := absf(_glow(field, record) - 1.0) < 0.001
	field.flash.present(game, [record.id], Flash.LASTS * 0.5)
	var half := _glow(field, record)
	field.flash.present(game, [record.id], Flash.LASTS)
	var gone := _glow(field, record) == 0.0
	field.flash.present(game, [], 0.0)
	return dark and bright and half > 0.05 and half < 0.9 and gone


# Units ------------------------------------------------------------------------

func _units(owner: String, level: int) -> void:
	var stage := Stage.new("highland-reach", OPEN)
	stage.put("player", "hq", -1700, 900)
	var all := []
	var ids: Array = Units.ids().filter(func(id: String) -> bool: return (owner == "player" or id != "vanguard"))
	for i in ids.size():
		var u := stage.unit(owner, ids[i], -560 + (i % 5) * 260, -330 + (i / 5) * 240)
		u.level = level
		all.append(u)
		if u.has("hidden"):
			u.merge({"hidden": false, "shown": 360}, true)
	_light(stage)
	stage.open()
	var field := _raise(stage)
	_play(stage, field, TICK * 3)
	var own := owner == "player"
	var tint: Color = Marks.CYAN if own else Marks.RED
	for u: Dictionary in all:
		var label := "%s %d of the %s" % [u.kind, level, owner]
		var air: bool = u.layer == "air"
		var sea: bool = u.layer == "sea"
		var actor = field.wing.find(u.id) if air else (field.armada.find(u.id) if sea else field.ranks.find(u.id))
		_check(actor != null and ((actor.stall != null and actor.stall.inside) or (not air and not sea and actor.node != null and actor.node.visible)), label + " isn't drawn")
		if actor == null:
			continue
		_check([field.ranks, field.wing, field.armada].filter(func(layer) -> bool: return layer.find(u.id) != null).size() == 1, label + " is drawn twice")
		var foot := field._camera.to_screen(actor.spot)
		var top: Vector2 = field.marks._above(u)
		_picture(field, [u.id])
		_check(_bar(top, u, own, true) and not _bar(top, u, own, false), label + " has no strong bar when it is selected")
		_check(not _around(foot, 60.0), label + " has a ring when it is selected")
		_check(_line_down(foot, top, tint) == air, label + (" has no line down to a dot" if air else " has a line to the ground"))
		_picture(field, [], u.id)
		_check(_bar(top, u, own, false) and not _bar(top, u, own, true), label + " has no plain bar under the mouse")
		_check(not _around(foot, 60.0), label + " has a ring under the mouse")
		_check(_line_down(foot, top, tint) == air, label + (" has no line down to a dot under the mouse" if air else " has a line to the ground under the mouse"))
		_check(_ledger.says(("" if own else "UNION ") + Units.spec(u.kind).name.to_upper()), label + " has no name under the mouse")
		for health: float in [0.9, 0.5, 0.2]:
			_with(field, u, {"hp": maxi(1, roundi(u.max_hp * health))}, func() -> void:
				_check(_bar(top, u, own, false) and not _bar(top, u, own, true), "%s has no plain bar at %d%% health" % [label, health * 100])
				_picture(field, [u.id])
				_check(_bar(top, u, own, true) and not _bar(top, u, own, false), "%s looks as if nobody had selected it at %d%% health" % [label, health * 100]))
		_picture(field)
		_check(not _bar(top, u, own, true) and not _bar(top, u, own, false), label + " has a bar although it is whole")
		_check(_lights_up(field, u), label + " doesn't flash when it is selected")
		if air or sea or not own:
			continue
		_with(field, u, {"refitting": true, "refit_progress": 0.5}, func() -> void:
			_check(_ledger.has(top, 70.0, Marks.GOLD, "rect"), label + " doesn't show how far its refit is"))
		_with(field, u, {"mending": true}, func() -> void:
			_check(_ledger.badge(top, 70.0, "mend"), label + " doesn't say that it is repaired"))
		_with(field, u, {"retreating": true}, func() -> void:
			_check(_ledger.badge(top, 70.0, "retreat"), label + " doesn't say that it retreats"))
	field.free()


## A line from an aircraft to a small dot below it.
func _line_down(foot: Vector2, top: Vector2, tint: Color) -> bool:
	return _ledger.has((foot + top) * 0.5, 60.0, tint, "line") and _ledger.rows.any(func(row: Dictionary) -> bool:
		return row.what == "circle" and row.at.distance_to(foot) < 3.0 and row.box.size.x < 12.0 and Color(row.tint, 1.0).is_equal_approx(tint))


# Aircraft ---------------------------------------------------------------------

## Each kind in each state of flight, above its place on the map and with what it needs to say.
func _aircraft(owner: String) -> void:
	var stage := Stage.new("highland-reach", OPEN)
	var own := owner == "player"
	stage.put("player", "hq", -1700, 900)
	stage.put("rival", "hq", 1700, 900)
	stage.put(owner, "power", 620, 300, 3)
	stage.put(owner, "power", 620, 100, 3)
	var all := []
	for i in 3:
		var kind: String = ["drone", "jet", "gunship"][i]
		var home := stage.put(owner, "airfield", -480 + i * 420, 0, 3)
		all.append([stage.based(home, kind, 0), "parked"])
		all.append([stage.based(home, kind, 1, Vector2.INF, {"flight": "rolling", "pos": stage.game.Pads.door(home)}), "rolling"])
		all.append([stage.based(home, kind, 2, Vector2(-480 + i * 420, -330)), "flying"])
		var lands := stage.based(home, kind, 3, Vector2.ZERO, {"flight": "landing", "height": 0.7})
		lands.pos = stage.game.Pads.spot(home, 3)
		all.append([lands, "landing"])
	_light(stage)
	for row: Array in all:
		row[0].order = {"type": "hold", "target": 0, "pos": row[0].pos}
		if row[1] == "flying":
			row[0].order.type = "guard"
	stage.open(true)
	var field := _raise(stage)
	_play(stage, field, TICK * 4)
	var tint: Color = Marks.CYAN if own else Marks.RED
	for row: Array in all:
		var u: Dictionary = row[0]
		var label := "A %s %s of the %s" % [row[1], u.kind, owner]
		_check(u.flight == row[1], "%s is %s" % [label, u.flight])
		var craft = field.wing.find(u.id)
		_check(craft != null and craft.stall.inside, label + " isn't drawn")
		if craft == null:
			continue
		var high: bool = craft.at.y > 1.0
		_check(high == (row[1] in ["flying", "landing"]), "%s is drawn %.2f m up" % [label, craft.at.y])
		var shade: Transform3D = craft.stall.poses[1]
		_check(Vector2(shade.origin.x - craft.at.x, shade.origin.z - craft.at.z).length() < 0.001 and shade.origin.y < 0.2, label + " has no shadow below it")
		var top: Vector2 = field.marks._above(u)
		_picture(field, [u.id])
		_check(_line_down(field._camera.to_screen(craft.spot), top, tint) == high, label + (" has no line down to a dot" if high else " has a line although it is on the ground"))
		_check(not _around(field._camera.to_screen(craft.spot), 60.0), label + " has a ring on the ground")
		_check(_lights_up(field, u), label + " doesn't flash when it is selected")
		if own and u.kind != "drone":
			_check(_ledger.has(top, 50.0, Marks.GOLD, "rect"), label + " doesn't show its arms")
		if not own:
			continue
		_with(field, u, {"left": 1800, "flight": "circling"}, func() -> void:
			_check(_ledger.says("30"), label + " doesn't say how long its fuel lasts"))
		_with(field, u, {"order": {"type": "patrol", "target": 0, "pos": stage.middle, "to": stage.middle + Vector2(300, 100)}, "flight": "flying"}, func() -> void:
			_picture(field, [u.id])
			_check(_ledger.has(field._camera.to_screen(stage.middle + Vector2(150, 50)), 4.0, Marks.CYAN, "path"), label + " doesn't show its patrol"))
		if u.kind == "jet":
			_with(field, u, {"run": {"from": stage.middle - Vector2(500, 0), "to": stage.middle, "dropped": 0}}, func() -> void:
				_picture(field, [u.id])
				_check(_ledger.has(field._camera.to_screen(stage.middle), 4.0, Marks.RED, "fill"), label + " doesn't show where its bombs fall"))
	field.free()


# Selections -------------------------------------------------------------------

## A selected unit at ease has its bar and nothing else.
func _bare() -> void:
	var stage := Stage.new("highland-reach", OPEN)
	var tank := stage.unit("player", "tank", 0, 0)
	stage.open()
	var field := _raise(stage)
	_play(stage, field, TICK)
	_picture(field)
	var before := _ledger.rows.duplicate()
	_picture(field, [tank.id])
	var more := _ledger.rows.filter(func(row: Dictionary) -> bool: return row not in before)
	_check(not more.is_empty() and more.all(func(row: Dictionary) -> bool: return row.what == "rect" and row.key is Vector4), "A selected Tank has more than its bar: %s" % [more.map(func(row: Dictionary) -> String: return row.what)])
	_check(_ledger.has(field.marks._above(tank), 20.0, Marks.FRAME, "rect"), "The bar of a selected Tank has no white frame")
	field.free()


## The target of an order has a sign over it. Only a building has corners as well.
func _targets() -> void:
	var stage := Stage.new("highland-reach", OPEN)
	var tank := stage.unit("player", "tank", -200, 0)
	var friend := stage.unit("player", "scout", -200, 200)
	var foe := stage.unit("rival", "tank", 250, 0)
	var high := stage.craft("rival", "gunship", 250, -250)
	var hall := stage.put("rival", "cannon", 200, 250)
	_light(stage)
	stage.open(true)
	var field := _raise(stage)
	_play(stage, field, TICK)
	for row: Array in [["attack", foe], ["attack", high], ["attack", hall], ["guard", friend]]:
		var target: Dictionary = row[1]
		_with(field, tank, {"order": {"type": row[0], "target": target.id, "pos": target.pos}}, func() -> void:
			_picture(field, [tank.id])
			_check(_ledger.badge(field.marks._above(target), 50.0, row[0]), "Nothing says that a %s is the target of an order" % target.kind)
			_check(_around(field._camera.to_screen(target.pos), 60.0) == target.has("ready"), "The marks around a %s that is the target of an order" % target.kind)
			_check(_line_down(field._camera.to_screen(target.pos), field.marks._above(target), Marks.RED) == target.has("height"), "The line below a %s that is the target of an order" % target.kind))
	field.free()


## Who was just added lights up, for a third of a second, and nobody else.
func _flash() -> void:
	var stage := Stage.new("highland-reach", OPEN)
	var tanks := range(4).map(func(i: int) -> Dictionary: return stage.unit("player", "tank", i * 120 - 200, 0))
	var squad := stage.unit("player", "rifle", 300, 0)
	stage.open()
	var field := _raise(stage)
	var game := stage.game
	var flash = field.flash
	var ids := tanks.map(func(u: Dictionary) -> int: return u.id)
	var lit := func() -> Array: return tanks.map(func(u: Dictionary) -> bool: return _glow(field, u) > 0.0)
	var view := Marks.blank()
	view.selected = [ids[0]]
	_play(stage, field, TICK, view)
	_check(flash.count() == 0 and lit.call() == [false, false, false, false], "A match that is loaded begins with a flash")
	flash.present(game, [ids[0], ids[1]], 0.0)
	_check(lit.call() == [false, true, false, false], "Adding one to a selection lights up %s" % [lit.call()])
	flash.present(game, [ids[0], ids[1]], 0.1)
	flash.present(game, [ids[0], ids[1], ids[2], squad.id], 0.1)
	_check(lit.call() == [false, true, true, false] and _glow(field, tanks[1]) < _glow(field, tanks[2]) and _glow(field, squad) > 0.0, "Each has a third of a second of its own")
	# A new pose writes the same texel of a squad.
	field.ranks.find(squad.id).node.get_child(0).tell(2, Vector4.ZERO)
	flash.present(game, [ids[0], ids[1], ids[2], squad.id], 0.05)
	_check(_glow(field, squad) > 0.0, "A squad that turns loses its light")
	flash.present(game, [ids[0], ids[2]], 0.0)
	_check(lit.call() == [false, false, true, false] and _glow(field, squad) == 0.0, "Who is no longer selected still flashes")
	flash.present(game, [ids[0], ids[2]], Flash.LASTS)
	_check(flash.count() == 0 and not lit.call().has(true), "The flash never ends")
	for i in 5:
		flash.present(game, [ids[0], ids[2]], 0.01)
		_check(flash.count() == 0, "The same selection flashes again")
	flash.present(game, [], 0.01)
	flash.present(game, ids, 0.01)
	_check(not lit.call().has(false), "A group that is called back doesn't flash")
	# A whole group, one of whom is lost in that moment.
	game.remove(tanks[0])
	_play(stage, field, TICK)
	flash.present(game, ids.slice(1), 0.01)
	_check(flash.count() == 3 and field.ranks.herd.right(), "Somebody who is gone still shines")
	field.free()


## One herd of Tanks where rows come, move and go while some of them are lit.
func _rows_of_light() -> void:
	var stage := Stage.new("highland-reach", OPEN)
	var tanks := range(30).map(func(i: int) -> Dictionary: return stage.unit("player", "tank", (i % 10) * 90 - 450, (i / 10) * 90 - 100))
	stage.open()
	var field := _raise(stage)
	_play(stage, field, TICK)
	var herd: Book = field.ranks.herd
	var stalls := tanks.map(func(u: Dictionary): return field.ranks.find(u.id).stall)
	_check(herd.right(), "Nobody is selected, and somebody shines")
	field.flash.present(stage.game, [], 0.0)
	field.flash.present(stage.game, [tanks[3].id, tanks[28].id, tanks[29].id], 0.0)
	_check(stalls[3].glow == 1.0 and stalls[4].glow == 0.0 and herd.right(), "The neighbors of a Tank light up with it")
	for i: int in [0, 29, 3, 27]:
		# The first, the last and a lit one leave, and the last row moves into each gap.
		herd.leave(stalls[i])
		_check(herd.right(), "The light stays behind when row %d moves" % i)
	for i: int in [3, 0]:
		herd.enter(stalls[i])
		_check(herd.right(), "Somebody comes back into view with the wrong light")
	# More than there is room for, so that every row is written again.
	var more := range(40).map(func(_i: int): return Book.Stall.new(stalls[0].pens))
	for stall in more:
		herd.enter(stall)
	_check(herd.right() and stalls[3].glow == 1.0, "The light is gone once there are more rows")
	for stall in more:
		herd.leave(stall)
	field.flash.present(stage.game, [tanks[3].id], 1.0)
	_check(herd.right() and stalls.all(func(stall) -> bool: return stall.glow == 0.0), "Somebody still shines")
	field.free()


## A building lights up in its own paint. What can't, as a hurt wall or a Tank in its rig, gets
## a coat of light, and that leaves alone what a hacker has put there.
func _coats() -> void:
	var stage := Stage.new("highland-reach", OPEN)
	var plant := stage.put("player", "power", 0, 0)
	var site := stage.site("player", "barracks", 300, 0, 0.5)
	var fixed := stage.unit("player", "tank", -300, 0, {"refitting": true, "refit_progress": 0.4})
	var hurt := stage.hurt(stage.put("player", "wall", 0, 300), 0.4)
	_light(stage)
	stage.open()
	var field := _raise(stage)
	_play(stage, field, TICK * 2)
	for record: Dictionary in [plant, site, fixed, hurt]:
		_check(_lights_up(field, record), "A %s doesn't flash" % record.kind)
	field.flash.present(stage.game, [plant.id, hurt.id], 0.0)
	_check(field.estate.find(plant.id).node.get_node("Whole").material_overlay == null, "A Power Plant is drawn twice while it flashes")
	var part: MeshInstance3D = Flash._walls(field.estate.find(hurt.id).node)[0]
	_check(part.material_overlay != null, "A hurt wall has no coat of light")
	field.flash.present(stage.game, [], 0.0)
	_check(part.material_overlay == null, "A coat stays on the wall")
	var mask := Grip._coat(Grip.MASK, false, 1)
	var edge := Grip._coat(Grip.EDGE, false, 2)
	mask.next_pass = edge
	part.material_overlay = mask
	_check(_lights_up(field, hurt) and part.material_overlay == mask and mask.next_pass == edge and edge.next_pass == null, "The flash disturbs what a hacker does to a building")
	# The hacker comes in that very moment.
	part.material_overlay = null
	field.flash.present(stage.game, [hurt.id], 0.0)
	part.material_overlay = mask
	field.flash.present(stage.game, [], 0.0)
	_check(part.material_overlay == mask and edge.next_pass == null, "The end of the flash takes the hacker's outline away")
	field.free()


## The player's own seconds count, so the flash also runs while the game stands still.
func _pause() -> void:
	var stage := Stage.new("highland-reach", OPEN)
	var tank := stage.unit("player", "tank", 0, 0)
	stage.open()
	var field := _raise(stage)
	var view := Marks.blank()
	_play(stage, field, TICK, view)
	var clock: float = field.clock
	view.selected = [tank.id]
	field.present(view, [], 0.0)
	_check(field.flash.glow(tank.id) == 1.0, "Nobody flashes in a pause")
	var passed := 0.0
	var last := 0.0
	while field.flash.count() > 0 and passed < 9.0:
		await process_frame
		# One slow picture counts as a tenth of a second.
		last = minf(field.get_process_delta_time(), 0.1)
		passed += last
		field.present(view, [], 0.0)
	_check(field.flash.count() == 0 and field.clock == clock, "A flash waits for the game to go on")
	_check(passed >= Flash.LASTS and passed - last < Flash.LASTS, "The flash was over after %.2f seconds" % passed)
	field.free()


# Ranges -----------------------------------------------------------------------

## Whoever selects or places a gun sees how far it shoots, and whether it can shoot up.
func _guns() -> void:
	var stage := Stage.new("highland-reach", OPEN)
	var guns := []
	var rows: Array = Structures.ids().filter(func(id: String) -> bool: return Structures.spec(id).jobs.has("weapon"))
	for i in rows.size():
		guns.append(stage.put("player", rows[i], -700 + (i % 5) * 320, -300 + (i / 5) * 320))
	for i in 8:
		stage.put("player", "power", -700 + i * 200, 520, 3)
	_light(stage)
	stage.open()
	var field := _raise(stage)
	_play(stage, field, TICK * 2)
	for gun: Dictionary in guns:
		var aims: Array = gun.stats.aims
		var tint: Color = Marks.LIME if aims == ["air"] else Marks.CYAN
		var at := field._camera.to_screen(gun.pos)
		_picture(field, [gun.id])
		var wide: float = gun.stats.range * field._camera.zoom
		var rings := _ledger.rows.filter(func(row: Dictionary) -> bool: return row.what in ["circle", "arc"] and absf(row.box.size.x * 0.5 - wide) < 2.0)
		_check(rings.any(func(row: Dictionary) -> bool: return row.at.distance_to(at) < 2.0 and Color(row.tint, 1.0).is_equal_approx(tint)),
			"Selecting a %s doesn't show how far it shoots" % gun.kind)
		_picture(field, [], 0, {"placing": gun.kind, "pointer": stage.middle + Vector2(0, 250), "valid": true})
		var line := "Only hits aircraft" if aims == ["air"] else ("Only hits ships" if aims == ["hull"] else ("Hits ground and aircraft" if "air" in aims else "Can't hit aircraft"))
		_check(_ledger.says(line), "Placing a %s doesn't say what it can hit" % gun.kind)
		_check(_ledger.has(field._camera.to_screen(stage.middle + Vector2(0, 250)), 2.0, tint if aims == ["air"] or "air" in aims else Marks.CYAN), "Placing a %s shows no range" % gun.kind)
	field.free()


## A selected unit has no wide circle around it. It comes when the player points at a
## target or holds Alt.
func _ranges() -> void:
	var stage := Stage.new("highland-reach", OPEN)
	var tank := stage.unit("player", "tank", 0, 0)
	var foe := stage.unit("rival", "tank", 200, 80)
	stage.open()
	var field := _raise(stage)
	_play(stage, field, TICK)
	var wide: float = tank.range * field._camera.zoom
	var shown := func() -> bool: return _ledger.rows.any(func(row: Dictionary) -> bool: return row.what == "circle" and absf(row.box.size.x * 0.5 - wide) < 2.0)
	_picture(field, [tank.id])
	_check(not shown.call(), "A selected Tank has a wide circle around it all the time")
	_picture(field, [tank.id], foe.id, {"intent": "attack", "pointer": foe.pos})
	_check(shown.call(), "Pointing at an enemy doesn't show how far the Tank shoots")
	_picture(field, [tank.id], 0, {"intent": "move"})
	_check(not shown.call(), "Pointing at the ground shows how far the Tank shoots")
	_picture(field, [tank.id], 0, {"reach": true})
	_check(shown.call(), "Holding Alt doesn't show how far the Tank shoots")
	field.free()


## Points and targets for aircraft while they are being chosen.
func _plans() -> void:
	var stage := Stage.new("highland-reach", OPEN)
	var target := stage.put("rival", "power", 300, 0)
	_light(stage)
	stage.open()
	var field := _raise(stage)
	_play(stage, field, TICK * 2)
	var first := stage.middle + Vector2(-400, 100)
	var second := stage.middle + Vector2(200, 200)
	_picture(field, [], 0, {"aim": "patrol", "pointer": second})
	_check(_ledger.has(field._camera.to_screen(second), 2.0, Marks.CYAN), "The first point of a patrol has no ring")
	_picture(field, [], 0, {"aim": "patrol", "patrol": first, "pointer": second})
	_check(_ledger.has(field._camera.to_screen((first + second) * 0.5), 3.0, Marks.CYAN, "path"), "A patrol has no line while it is chosen")
	stage.game.player.mark(target.id)
	_picture(field, [], 0, {"aim": "mark", "pointer": second})
	_check(_ledger.badge(field.marks._above(target), 70.0, "mark"), "A building marked for jets has no sign")
	stage.game.player.watch_over(second)
	_picture(field, [], 0, {"aim": "mark", "pointer": first})
	_check(_ledger.badge(field._camera.to_screen(second), 40.0, "investigate"), "The place a drone watches has no sign")
	field.free()


## The arrows on the ground, by their middle.
func _arrows() -> Array:
	return _ledger.rows.filter(func(row: Dictionary) -> bool: return row.what == "fill" and row.key is Array and row.key[0] is StringName and row.key[0] == &"way out")


## The colour of the last arrow, which its edge has in full.
func _arrow_tint() -> Color:
	var edges := _ledger.rows.filter(func(row: Dictionary) -> bool: return row.what == "line" and row.key is Array and row.key[0] is StringName and row.key[0] == &"way out" and row.tint != Marks.DARK)
	return Color(edges.back().tint, 1.0) if edges else Color.BLACK


## An arrow on the ground shows where units come out, in hand, as a mark for later and
## when the finished building is selected. Nothing else has one.
func _ways_out() -> void:
	var stage := Stage.new("highland-reach", OPEN)
	_light(stage)
	stage.open()
	var field := _raise(stage)
	_play(stage, field, TICK * 2)
	var at := stage.middle + Vector2(0, 100)
	for kind: String in Structures.ids():
		var jobs: Dictionary = Structures.spec(kind).jobs
		if kind in ["hq", "wall", "gate", "shipyard", "offshore"]:
			continue
		var sends: bool = jobs.has("produce") and not jobs.has("pads")
		_check(sends == (kind in ["factory", "barracks", "bureau"]), "Does a %s send anybody out on the ground?" % kind)
		for i in 8:
			var angle := (i - 3) * PI / 4.0
			_picture(field, [], 0, {"placing": kind, "pointer": at, "angle": angle, "valid": true})
			var arrows := _arrows()
			_check(arrows.size() == int(sends), "A %s in hand has %d arrows" % [kind, arrows.size()])
			if sends and arrows:
				var door: Vector2 = at + Vector2.from_angle(PI * 0.5 + 0.47 + angle) * (Structures.spec(kind).radius + 67.0) / Terrain.GROUND
				_check(arrows[0].at.distance_to(field._camera.to_screen(door)) < 16.0, "The arrow of a %s turned by %d isn't at its door" % [kind, (i - 3) * 45])
	_picture(field, [], 0, {"placing": "power", "pointer": at, "angle": 0.0, "valid": true, "laying": "turn", "toward": at + Vector2(300, 0)})
	_check(_arrows().size() == 1 and _ledger.has(field._camera.to_screen(at + Vector2(150, 0)), 3.0, Marks.GREEN, "path"), "While it is turned with the mouse, everything shows its front")
	var hall := stage.put("player", "factory", 0, 100, 1, {"angle": PI / 2.0})
	var theirs := stage.put("rival", "factory", 500, 100)
	stage.game.refresh(stage.game.player, true)
	_play(stage, field, TICK * 2)
	_picture(field, [hall.id])
	_check(_arrows().size() == 1 and _arrows()[0].at.x < field._camera.to_screen(hall.pos).x - 40.0, "A selected Vehicle Works has no arrow")
	_picture(field, [theirs.id])
	_check(_arrows().is_empty(), "Theirs shows where its doors are")
	stage.game.player.orders.plans.append({"kind": "barracks", "pos": stage.middle + Vector2(-400, 0), "angle": PI / 2.0})
	_picture(field)
	_check(_arrows().size() == 1, "A marked Barracks has no arrow")
	# The sites that are marked will all stand one day, and one can be in front of another.
	# The land is drawn for all of them together, as thirty times over stops the picture.
	var plans: Array = stage.game.player.orders.plans
	var open := _arrow_tint()
	var front: float = Marks.Door.front(plans[0])
	plans.append({"kind": "power", "pos": plans[0].pos + Vector2.from_angle(front) * 190 / Terrain.GROUND, "angle": 0.0})
	_picture(field)
	_check(_arrows().size() == 1 and open.is_equal_approx(Marks.CYAN) and _arrow_tint().is_equal_approx(Marks.AMBER), "A marked Barracks doesn't see that the next site blocks its front")
	for i in 28:
		plans.append({"kind": "barracks", "pos": stage.middle + Vector2(-1500 + (i % 7) * 300, 600 + (i / 7) * 260), "angle": 0.0})
	_picture(field)
	_check(_arrows().size() > 10 and stage.game._lands[26.0].key[2].size() == plans.size(), "%d marks are looked at one by one" % plans.size())
	field.free()


## Where the front opens to a gap, the arrow is amber, stands at the door that will be used
## and says so beside the price.
func _detours() -> void:
	const SAYS := "Front blocked. Units leave at the arrow"
	var stage := Stage.new("highland-reach", Vector2(3946.708, 4346.082))
	_light(stage)
	stage.open()
	var field := _raise(stage)
	_play(stage, field, TICK * 2)
	var at := stage.middle
	for angle: float in [0.0, -3.0 * PI / 4.0]:
		_picture(field, [], 0, {"placing": "factory", "pointer": at, "angle": angle, "valid": true})
		var exit: Dictionary = stage.game.player.exits("factory", [at], angle)[0]
		_check(exit.front == (angle == 0.0) and _arrows().size() == 1 and _arrows()[0].at.distance_to(field._camera.to_screen(exit.pos)) < 16.0, "The arrow isn't at the door that will be used at %.2f" % angle)
		_check(_arrow_tint().is_equal_approx(Marks.GREEN if exit.front else Marks.AMBER) and _ledger.says(SAYS) != exit.front, "A blocked front looks like an open one")
		_check(_ledger.says("Vehicle Works") and _ledger.says("1000"), "The price is gone")
	var row := [at, at + Vector2(500, 0)]
	_picture(field, [], 0, {"placing": "factory", "pointer": row[1], "angle": -3.0 * PI / 4.0, "valid": true, "laying": "line", "row": row, "row_cost": 2000})
	_check(_arrows().size() == 2 and _ledger.says("1 of 2: " + SAYS), "A line says nothing about the blocked one")
	var hall := stage.put("player", "factory", 0, 0, 1, {"angle": -3.0 * PI / 4.0})
	stage.game.refresh(stage.game.player, true)
	_play(stage, field, TICK * 2)
	_picture(field, [hall.id])
	_check(_arrows().size() == 1 and _arrow_tint().is_equal_approx(Marks.AMBER), "The finished one has forgotten it")
	field.free()
	stage = Stage.new("highland-reach", OPEN)
	_light(stage)
	hall = stage.put("player", "barracks", 20, 20)
	for i in 4:
		stage.wall("player", Vector2(-280, -230).rotated(i * PI / 2.0), Vector2(280, -230).rotated(i * PI / 2.0))
	stage.open()
	field = _raise(stage)
	_play(stage, field, TICK * 2)
	_picture(field, [hall.id])
	_check(_arrows().size() == 1 and _ledger.says("No road leads away from here"), "A walled-in Barracks doesn't say that nobody gets away")
	field.free()


## A line says how many it is, what all of them cost and how many don't fit.
func _rows() -> void:
	var stage := Stage.new("highland-reach", OPEN)
	_light(stage)
	stage.put("player", "hq", 1100, 0)
	stage.put("player", "power", 1100, -300, 3)
	stage.open()
	var field := _raise(stage)
	_play(stage, field, TICK * 2)
	var row := [stage.middle, stage.middle + Vector2(150, 0), stage.middle + Vector2(300, 0)]
	var view := {"placing": "power", "pointer": row[2], "angle": 0.0, "valid": true, "laying": "line", "row": row, "row_cost": 900}
	_picture(field, [], 0, view)
	_check(_ledger.says("3 × Power Plant") and _ledger.says("900"), "A line has no price for all of it")
	_check(row.all(func(p: Vector2) -> bool: return _ledger.has(field._camera.to_screen(p), 2.0, Marks.GREEN, "circle")), "Each building of a line has a ring")
	_picture(field, [], 0, view.merged({"blocked": [row[1]], "row_cost": 600}, true))
	_check(_ledger.says("2 × Power Plant") and _ledger.says("600") and _ledger.says("1 of 3 don't fit"), "A line with a gap has the wrong price")
	_check(_ledger.has(field._camera.to_screen(row[1]), 2.0, Marks.RED, "circle") and _ledger.has(field._camera.to_screen(row[0]), 2.0, Marks.GREEN, "circle"), "The one that is left out isn't red")
	_picture(field, [], 0, view.merged({"valid": false, "issue": "Insufficient credits"}, true))
	_check(_ledger.says("3 × Power Plant") and _ledger.says("Insufficient credits"), "A line that is too dear keeps its price to itself")
	# The crew of a line is on its way to the rest of it. A job beyond that has nobody.
	var s = stage.game.player
	s.credits = 9000
	var refused: String = s.place_line("power", row)
	_check(refused == "", "Lay it: " + refused)
	var line: Array = s.buildings.slice(-3)
	s.projects.append([stage.put("player", "district", 0, 320).id])
	s.buildings.back().raising = 2
	stage.game.refresh(s, true)
	_play(stage, field, TICK * 2)
	_picture(field)
	_check(line.all(func(b: Dictionary) -> bool: return not _ledger.badge(field.marks._above(b), 60.0, "crew")), "A site waits for a crew that it has")
	_check(_ledger.badge(field.marks._above(s.buildings.back()), 60.0, "crew"), "A site without a crew doesn't say so")
	field.free()


## Is there a line on the screen whose box comes close to this place?
func _line(at: Vector2, tint: Color) -> bool:
	return _ledger.rows.any(func(row: Dictionary) -> bool:
		return row.what == "line" and row.key == null and row.box.grow(6.0).has_point(at) and Color(row.tint, 1.0).is_equal_approx(tint))


## Where a building at the water belongs shows before the pointer finds it.
func _harbor() -> void:
	var stage := Stage.new("kestrel-sound", Terrain.START[0])
	var coast := Terrain.shore(Terrain.START[0])
	stage.middle = coast.pos
	stage.unit("player", "scout", 0, 0, {"sight": 1500.0})
	stage.open()
	var field := _raise(stage)
	_play(stage, field, TICK * 2)
	var camera := field._camera
	var inland: Vector2 = coast.pos - coast.normal * 220.0 / Terrain.GROUND
	var away: Vector2 = stage.middle + Vector2(-700, 300)
	_picture(field, [], 0, {"placing": "shipyard", "pointer": away})
	_check(_line(camera.to_screen(coast.pos), Marks.GOLD), "A Shipyard in hand doesn't show the shore")
	_picture(field, [], 0, {"placing": "coastal", "pointer": away})
	_check(_line(camera.to_screen(inland), Marks.GOLD), "A Coastal Battery in hand doesn't show how far inland it may stand")
	_check(not _line(camera.to_screen(coast.pos - coast.normal * 400.0 / Terrain.GROUND), Marks.GOLD), "The line for a Coastal Battery is too far inland")
	_picture(field, [], 0, {"placing": "power", "pointer": away})
	_check(not _line(camera.to_screen(coast.pos), Marks.GOLD), "A Power Plant in hand shows the shore")
	# Only deposits that the player has seen and that nobody uses.
	for i in Terrain.DEPOSITS.size():
		camera.center = Terrain.DEPOSITS[i]
		var free: bool = i in stage.game.player.offshore_deposits()
		_picture(field, [], 0, {"placing": "offshore", "pointer": away})
		_check(_ledger.has(camera.to_screen(Terrain.DEPOSITS[i]), 2.0, Marks.GOLD) == free, "Deposit %d is %s, and its ring says otherwise" % [i, "free" if free else "taken or unknown"])
	_check(not stage.game.player.offshore_deposits().is_empty(), "The scout sees no deposit, so this proved nothing")
	field.free()


## A craft says who is on board and where they can land, and a submarine who sees it.
func _fleet() -> void:
	var stage := Stage.new("kestrel-sound", Terrain.START[0])
	var coast := Terrain.shore(Terrain.START[0])
	stage.middle = coast.pos
	var out: Vector2 = coast.normal * 300.0 / Terrain.GROUND
	var craft := stage.unit("player", "lander", out.x, out.y)
	var boat := stage.unit("player", "boat", out.x + 260, out.y)
	var own := stage.unit("player", "submarine", out.x - 260, out.y)
	var foe := stage.unit("rival", "submarine", out.x, out.y + 200)
	var theirs := stage.unit("rival", "lander", out.x + 260, out.y + 160)
	var battery := stage.put("player", "coastal", -coast.normal.x * 150, -coast.normal.y * 150, 2)
	var guest := stage.unit("rival", "tank", 0, 0, {"inside": theirs.id, "pos": theirs.pos})
	theirs.aboard.append(guest.id)
	stage.open()
	battery.working = true
	var field := _raise(stage)
	_play(stage, field, TICK)
	battery.working = true
	for record: Dictionary in [craft, boat, own]:
		_picture(field, [record.id])
		_check(_bar(field.marks._above(record), record, true, true) and not _around(field._camera.to_screen(record.pos), 90.0), "A selected %s has corners, or no strong bar" % record.kind)
	var rings := func(tint: Color) -> Array: return _ledger.rows.filter(func(row: Dictionary) -> bool: return row.key is Array and row.key[-1] is StringName and row.key[-1] == &"range" and Color(row.tint, 1.0).is_equal_approx(tint))
	_picture(field, [boat.id])
	_check(not rings.call(Marks.SEA).is_empty(), "A Patrol Boat doesn't show how far it hears")
	_picture(field, [battery.id])
	_check(not rings.call(Marks.SEA).is_empty(), "A Coastal Battery doesn't show how far it hears")
	# Who is on board, for the player's own only.
	var places := func(record: Dictionary) -> int:
		var top: Vector2 = field.marks._above(record, 0.05)
		return _ledger.rows.filter(func(row: Dictionary) -> bool: return row.at.distance_to(top) < 50.0 and row.what in ["circle", "rect"] and row.key == null and Color(row.tint, 1.0).is_equal_approx(Marks.GREEN)).size()
	_picture(field)
	_check(places.call(craft) == 0, "An empty craft shows somebody on board")
	for kind: String in ["tank", "rifle"]:
		craft.aboard.append(stage.unit("player", kind, 0, 0, {"inside": craft.id, "pos": craft.pos}).id)
	stage.game.index_field(stage.game.player)
	_picture(field)
	_check(places.call(craft) == 2, "Two on board show as %d" % places.call(craft))
	_picture(field, [], theirs.id)
	_check(places.call(theirs) == 0, "The player can see who is on board of an enemy craft")
	# A submarine says when it is seen. One of the enemy's that is hidden says nothing.
	_with(field, own, {"hidden": true}, func() -> void:
		_check(not _ledger.badge(field.marks._above(own), 60.0, "investigate"), "A hidden submarine says that it is seen"))
	_with(field, own, {"hidden": false}, func() -> void:
		_check(_ledger.badge(field.marks._above(own), 60.0, "investigate"), "A submarine doesn't say that it is seen"))
	var line := func(ship: Dictionary) -> bool: return _ledger.rows.any(func(row: Dictionary) -> bool: return row.key is Array and row.key[0] is StringName and row.key[0] == &"hull" and row.at.distance_to(field._camera.to_screen(ship.pos)) < 40.0)
	_with(field, own, {"hidden": true}, func() -> void: _check(line.call(own), "A submarine under water has no outline for its owner"))
	_with(field, own, {"hidden": false}, func() -> void: _check(not line.call(own), "A submarine on the surface keeps the outline of one under water"))
	_with(field, foe, {"hidden": true}, func() -> void: _check(not line.call(foe), "The outline gives away an enemy submarine"))
	var without := []
	_with(field, foe, {"hidden": true}, func() -> void: without.append(_ledger.rows.size()))
	_picture(field, [foe.id], foe.id)
	_with(field, foe, {"hidden": true}, func() -> void: without.append(_ledger.rows.size()))
	_check(without[0] == without[1], "A hidden submarine changes the marks")
	# Where they can go ashore.
	var goal: Vector2 = coast.pos - coast.normal * 200.0 / Terrain.GROUND
	_picture(field, [craft.id])
	_check(_line(field._camera.to_screen(coast.pos), Marks.GOLD), "A selected craft shows no beach")
	_picture(field, [craft.id], 0, {"intent": "unload", "pointer": goal})
	var beach = field.marks._chart.beach(goal)
	_check(beach != null and Terrain.distance(beach.pos, goal) < 400.0, "No beach close to where the player points")
	_check(_ledger.badge(field._camera.to_screen(goal) + Vector2(20, 24), 4.0, "unload"), "The order to unload has no sign")
	_check(stage.game.player.unload(craft.id, goal) == "" and Terrain.distance(craft.order.pos, beach.pos) < 90.0,
		"The craft goes to a beach %d away from the mark" % Terrain.distance(craft.order.pos, beach.pos))
	field.free()


## The landing arrow and the gold line must tell the same story as the map.
func _remembered_beach() -> void:
	var stage := Stage.new("kestrel-sound")
	var coast := Terrain.shore(Terrain.START[0])
	stage.middle = coast.pos
	stage.open()
	var g := stage.game
	var field := _raise(stage)
	var camera := field._camera
	var chart = field.marks._chart
	for pos in Terrain.DEPOSITS:
		camera.center = pos
		_picture(field, [], 0, {"placing": "offshore", "pointer": Vector2.INF})
		_check(not g.intel.known(pos) and not _ledger.has(camera.to_screen(pos), 2.0, Marks.GOLD), "No ring on an unknown deposit")
	stage.explore("player")
	camera.center = coast.pos
	_picture(field, [], 0, {"placing": "shipyard", "pointer": coast.pos})
	var before := _ledger.rows.duplicate(true)
	var empty: Vector2 = chart.beach(coast.pos).pos
	var yard := g.structure(g.rival, "shipyard", coast.pos, coast.normal.angle())
	g.refresh(g.rival, true)
	_picture(field, [], 0, {"placing": "shipyard", "pointer": coast.pos})
	_check(not g.sees(coast.pos) and not before.is_empty() and before == _ledger.rows, "An unseen yard changes the line along the shore")
	_check(chart.beach(coast.pos).pos == empty, "An unseen yard moves the landing arrow")
	g.player.scouted[yard.id] = yard.duplicate(true)
	var blocked: Vector2 = chart.beach(coast.pos).pos
	_check(blocked != empty, "A scouted yard blocks the beach")
	g.remove(yard)
	g.refresh(g.rival, true)
	_check(chart.beach(coast.pos).pos == blocked, "Keep the remembered obstacle until the beach is seen again")
	field.free()


## A fleet's first move can grow the shared triangle list several times.
## Report the cost separately from the check, which also runs on busy hosts.
func _fleet_indices() -> void:
	var start := Time.get_ticks_usec()
	var small := Brush._indices(8192)
	var fleet := Brush._indices(21047)
	var again := Brush._indices(8192)
	print("Fleet mark indices in ", (Time.get_ticks_usec() - start) / 1000.0, " ms")
	_check(small == again and small == fleet.slice(0, small.size()), "Growing a fleet changed the earlier marks")
	var correct := fleet.size() == 21047 * 6
	for i in 21047:
		var v := i * 4
		if fleet.slice(6 * i, 6 * i + 6) != PackedInt32Array([v, v + 1, v + 2, v, v + 2, v + 3]):
			correct = false
			break
	_check(correct, "Every fleet mark has two complete triangles")
	# Forty ships with separate destinations just cross a power of two.
	var separate := Brush._indices(65624)
	_check(separate.size() == 65624 * 6 and Brush._corners.size() / 6 < 65624 + 4096,
		"Drawing 65,624 quads needlessly prepares another fleet of the same size")


## Dashes take a short path through the brush. They must still have the
## exact vertices, soft edges and corners of a two-point polyline.
func _dashes() -> void:
	var start := Vector2(300, 500)
	for smooth in [true, false]:
		for i in 24:
			var end := start + Vector2.from_angle(i * PI / 12.0) * i
			var dash := Brush.Shape.new()
			var path := Brush.Shape.new()
			dash.line(start, end, 1.9, smooth)
			path.stroke(PackedVector2Array([start, end]), 1.9, smooth)
			_check(dash.close().points == path.close().points, "A fleet dash differs from its path at turn %d" % i)


## Strategic weapons: every circle while it is aimed, what it would hold or hit, and where
## a missile comes down.
func _omens() -> void:
	var stage := Stage.new("highland-reach", OPEN)
	var hq := stage.put("player", "hq", 0, 0)
	stage.put("rival", "hq", 6000, 3000)
	for i in 6:
		stage.put("player", "power", -900 + i * 200, -700, 3)
	var made := {}
	for row: Array in [["satellite", -400, 300], ["bastion", -150, 300], ["silo", 100, 300], ["interceptor", 400, 300], ["reactor", 700, 300]]:
		made[row[0]] = stage.put("player", row[0], row[1], row[2], 1, {"clock": 0} if row[0] == "silo" else {})
	var tank := stage.unit("player", "tank", 700, -100)
	_light(stage)
	stage.open(true)
	var field := _raise(stage)
	field._camera.zoom = 0.4
	_play(stage, field, TICK * 3)
	# A ring of this many map units around this place, in this colour or a fainter one.
	var ring := func(pos: Vector2, radius: float, tint: Color) -> float:
		var at: Vector2 = field._camera.to_screen(pos)
		var wide: float = radius * 2.0 * field._camera.zoom
		var found := _ledger.rows.filter(func(row: Dictionary) -> bool:
			return row.what in ["circle", "arc"] and row.at.distance_to(at) < 2.0 and absf(row.box.size.x - wide) < 2.0 and Color(row.tint, 1.0).is_equal_approx(tint))
		return found.map(func(row: Dictionary) -> float: return row.tint.a).max() if found else 0.0
	var aim := func(what: String, kind: String, pos: Vector2, more := {}) -> void:
		_picture(field, [made[kind].id], 0, {"aim": what, "pointer": pos, "valid": true}.merged(more, true))
	var near: Vector2 = stage.middle + Vector2(650, -100)
	aim.call("scan", "satellite", near)
	_check(ring.call(near, 450.0, Marks.CYAN) > 0.9, "Aiming a scan doesn't show what it will see")
	aim.call("protect", "bastion", near)
	_check(ring.call(near, 350.0, Marks.CYAN) > 0.9, "Aiming a shield doesn't show its circle")
	_check(_ledger.says("Protects 1 unit"), "A shield doesn't say what it would hold for")
	_check(_ledger.rows.any(func(row: Dictionary) -> bool: return row.at.distance_to(field._camera.to_screen(tank.pos)) < 30.0 and Color(row.tint, 1.0).is_equal_approx(Marks.GREEN)), "What a shield would hold for isn't marked")
	aim.call("protect", "bastion", near, {"valid": false, "issue": "Out of projector range"})
	_check(ring.call(near, 350.0, Marks.RED) > 0.9 and _ledger.says("Out of projector range"), "A shield that can't stand there doesn't say so")
	# The pinned place is the one that counts.
	aim.call("fire_silo", "silo", hq.pos)
	_check(ring.call(hq.pos, 350.0, Marks.RED) > 0.9 and _ledger.says("Your headquarters is in reach"), "A missile on the own headquarters doesn't warn")
	aim.call("fire_silo", "silo", near, {"zero": hq.pos})
	_check(ring.call(near, 350.0, Marks.RED) < 0.5 and ring.call(near, 350.0, Marks.RED) > 0.0, "The pointer is as strong as the pinned place")
	_check(ring.call(hq.pos, 175.0, Marks.RED) > 0.5 and _ledger.says("Your headquarters is in reach"), "The pinned place isn't marked")
	# Selected, each shows what it does where it stands. A Silo does nothing there.
	_picture(field, [made.silo.id])
	_check(ring.call(made.silo.pos, 350.0, Marks.GREEN) == 0.0 and ring.call(made.silo.pos, 350.0, Marks.RED) == 0.0, "A Silo draws the circle of its missile around itself")
	_picture(field, [made.interceptor.id])
	_check(ring.call(made.interceptor.pos, 500.0, Marks.CYAN) > 0.5, "A battery doesn't show how far it reaches")
	_picture(field, [made.reactor.id])
	_check(ring.call(made.reactor.pos, 300.0, Marks.RED) > 0.5, "A reactor doesn't show what it would take along")
	for row: Array in [[stage.middle + Vector2(250, 0), true], [stage.middle + Vector2(0, 900), false]]:
		_picture(field, [], 0, {"placing": "reactor", "pointer": row[0], "valid": true})
		_check(ring.call(row[0], 300.0, Marks.RED) > 0.9, "A reactor in hand shows no blast")
		_check(_ledger.says("Its blast would reach your headquarters") == row[1], "The warning about the headquarters is %s" % ["missing" if row[1] else "false"])
	# On its way, with its seconds.
	stage.launch("rival", Vector2.ZERO, near, false, 400)
	_play(stage, field, TICK * 2)
	_picture(field)
	_check(_ledger.says("7") and _ledger.rows.any(func(row: Dictionary) -> bool: return row.what in ["circle", "arc"] and absf(row.box.size.x - 700.0 * 0.4) < 2.0 and row.at.distance_to(field._camera.to_screen(near)) < 2.0), "Nobody sees where a missile comes down, and when")
	# A pack can change the radius. The launch itself need never have been seen.
	field.tidings.missiles[0].reach = 520
	_picture(field)
	_check(_ledger.rows.any(func(row: Dictionary) -> bool:
		return row.what == "circle" and absf(row.box.size.x - 1040.0 * field._camera.zoom) < 2.0 and row.at.distance_to(field._camera.to_screen(near)) < 2.0),
			"The landing mark must show the blast radius on the public missile record")
	field.free()
