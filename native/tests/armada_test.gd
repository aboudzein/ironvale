extends SceneTree
## Ships on the field: they sail without a jump and turn like something heavy, go down
## where they were lost, and a submarine that nobody has found shows nowhere, in no
## layer, whatever else happens around it.
const Armada = preload("res://client/skirmish/armada.gd")
const Camera = preload("res://client/input/camera.gd")
const Field = preload("res://client/skirmish/field.gd")
const Harbor = preload("res://game/skirmish/jobs/harbor.gd")
const Ledger = preload("res://tests/support/ledger.gd")
const Library = preload("res://client/models/library.gd")
const Marks = preload("res://client/skirmish/marks.gd")
const Ships = preload("res://client/models/ships.gd")
const Stage = preload("res://tests/support/stage.gd")
const Terrain = preload("res://game/terrain.gd")
const SEA := Vector2(9300, 3800)
const TICK := 1.0 / 60.0
var _passed := 0
var _failed := 0


func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error(message)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for test: Callable in [_kinds, _sail, _sink, _unseen_loss, _secret, _secret_launch, _dive, _hold, _still, _shore, _slip, _battery, _plots, _wakes, _torpedo, _trails, _ramp, _column, _rush, _queue, _buoy, _fleet]:
		test.call()
		await process_frame
	print("Armada: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed else 0)


func _sea() -> Stage:
	var stage := Stage.new("kestrel-sound", SEA)
	stage.put("player", "hq", -5600, -2400)
	stage.put("rival", "hq", -5600, 2400)
	return stage


func _raise(stage: Stage) -> Field:
	var camera := Camera.new()
	camera.size = Vector2(1600, 900)
	camera.center = stage.middle
	camera.zoom = 0.6
	var field := Field.new()
	root.add_child(field)
	field.setup(stage.game, camera)
	return field


func _play(stage: Stage, field: Field, seconds: float, dt := TICK) -> Array:
	var heard := []
	for i in roundi(seconds / dt):
		stage.game.update(dt)
		var events: Array = stage.game.events.duplicate()
		stage.game.events.clear()
		field.present(Marks.blank(), events, dt)
		heard.append_array(events)
	return heard


## All four of both sides, in one row each, and by nobody else.
func _kinds() -> void:
	var stage := _sea()
	var all := []
	for i in Ships.KINDS.size():
		for owner: String in ["player", "rival"]:
			all.append(stage.unit(owner, Ships.KINDS[i], -400 + i * 250, -120 if owner == "player" else 160))
			if all[-1].has("hidden"):
				all[-1].merge({"hidden": false, "shown": 360}, true)
	stage.open()
	var field := _raise(stage)
	_play(stage, field, TICK * 3)
	for unit: Dictionary in all:
		var label := "The %s of the %s" % [unit.kind, unit.owner]
		var ship = field.armada.find(unit.id)
		_check(ship != null and ship.stall.inside, label + " isn't drawn")
		_check(field.ranks.find(unit.id) == null and field.wing.find(unit.id) == null, label + " is drawn twice")
		if ship:
			_check(absf(ship.at.y - Armada.WATER) < 0.001, label + " doesn't float")
	_check(field.armada.herd.count() == 8 and field.armada.herd.rows() == 8, "Eight ships take %d calls and %d rows" % [field.armada.herd.count(), field.armada.herd.rows()])
	field.free()


## There and back again, on a display that is faster than the game.
func _sail() -> void:
	for kind: String in Ships.KINDS:
		var stage := _sea()
		var unit := stage.unit("player", kind, 0, 0)
		stage.open()
		var field := _raise(stage)
		_play(stage, field, 0.2)
		_check(stage.game.player.move([unit.id], stage.middle + Vector2(300, -160)) == "", "The %s can't sail" % kind)
		var ship = field.armada.find(unit.id)
		var last: Vector3 = ship.at
		var yaw: float = ship.yaw
		var fastest := 0.0
		var swing := 0.0
		var dt := TICK / 1.5
		for i in 900:
			if i == 200:
				stage.game.player.move([unit.id], stage.middle + Vector2(-300, 100))
			_play(stage, field, dt, dt)
			fastest = maxf(fastest, ship.at.distance_to(last) / dt)
			swing = maxf(swing, absf(angle_difference(yaw, ship.yaw)) / dt)
			last = ship.at
			yaw = ship.yaw
		var top: float = unit.speed / Camera.UNITS
		_check(fastest > top * 0.9 and fastest < top * 1.1, "The %s sails at %.2f instead of %.2f" % [kind, fastest, top])
		_check(swing > 0.2 and swing <= Armada.SWING[kind] + 0.01, "The %s turns %.1f radians a second" % [kind, swing])
		field.free()


func _sink() -> void:
	for kind: String in Ships.KINDS:
		var stage := _sea()
		var unit := stage.unit("rival", kind, 100, 0)
		if unit.has("hidden"):
			unit.merge({"hidden": false, "shown": 360}, true)
		stage.unit("player", "boat", -100, 0)
		stage.open(true)
		var field := _raise(stage)
		_play(stage, field, 0.1)
		var at: Vector3 = field.armada.find(unit.id).at
		stage.game.Weapon.hit(stage.game, unit, 9999, 0)
		stage.game.Weapon.resolve(stage.game)
		_play(stage, field, TICK)
		_check(field.armada.find(unit.id) == null and field.armada.leaving() == 1, "A %s is gone without a trace" % kind)
		if field.armada.leaving() == 1:
			var ship = field.armada._leaving[0]
			_play(stage, field, ship.long * 0.9)
			_check(ship.stall.inside and ship.stall.poses[0].origin.y < Armada.WATER - 0.05, "The %s doesn't go down" % kind)
			_check(Vector2(ship.at.x - at.x, ship.at.z - at.z).length() < 1.0, "The %s goes down somewhere else" % kind)
			_play(stage, field, ship.long * 0.2)
			_check(field.armada.leaving() == 0 and not ship.stall.inside, "The %s never goes" % kind)
		field.free()


## Everything that is drawn, as numbers, without what the clock moves.
func _picture(field: Field) -> Array:
	var list := []
	for layer in [field.ranks.herd, field.wing.herd, field.armada.herd, field.estate.herd]:
		list.append([layer.count(), layer.rows()])
	list.append([field.fire.count(), field.estate.wear.air.count(), field.armada.leaving(), field.wire.count(), field.grip.count()])
	return list


## A hidden submarine sails right past a boat of the player's. Nothing may differ from
## the same sea without it: no row, no puff, no mark, no name under the mouse.
func _secret() -> void:
	var seen := []
	var marks := []
	for there: bool in [false, true]:
		var stage := _sea()
		var eyes := stage.unit("player", "frigate", -200, 0)
		stage.unit("rival", "boat", 420, 200)
		# A station whose radar reaches far beyond what anybody sees.
		stage.put("player", "power", -700, 300, 3)
		stage.put("player", "radar", -700, 100, 3)
		var unit := {}
		if there:
			unit = stage.unit("rival", "submarine", 60, 40)
			stage.hurt(unit, 0.3)
			stage.unit("rival", "submarine", 820, -60)
		stage.open()
		var field := _raise(stage)
		var ledger := Ledger.new()
		field.marks._brush = ledger
		if there:
			stage.game.rival.move([unit.id], stage.middle + Vector2(60, -300))
		var pictures := []
		for i in 90:
			_play(stage, field, TICK)
			pictures.append(_picture(field))
		if there:
			_check(unit.hidden and stage.game.sees(unit.pos) and unit.moving, "The test needs a hidden submarine in plain sight")
			_check(field.armada.find(unit.id) == null, "A hidden submarine has an actor")
			var far: Dictionary = stage.game.rival.ships[-1]
			_check(stage.game.detected(far.pos) and not stage.game.sees(far.pos), "The test needs another one in reach of the radar only")
		seen.append(pictures)
		for view: Dictionary in [{}, {"hover": unit.get("id", 0)}, {"selected": [unit.get("id", 0)]}]:
			var all := Marks.blank()
			all.merge(view, true)
			field.marks.present(all, [], 5.0)
			ledger.clear()
			field.marks._look()
			field.marks._picture()
			marks.append(ledger.rows.map(func(row: Dictionary) -> Array: return [row.what, row.at.round(), row.text]))
		_check(field.armada.find(eyes.id) != null, "The player's own ship is missing")
		if there:
			var shield := stage.shield("rival", unit.pos, 5.0)
			stage.game.Weapon.hit(stage.game, unit, 100, eyes.id, "player", true)
			var hits := _play(stage, field, TICK)
			_check(unit.hidden and hits.any(func(event): return event.type == "held" and event.id == unit.id),
					"The shield must hold for a submerged submarine")
			_check(field.domes.find(shield).next == 0, "A shield ripple gave away a submerged submarine")
		field.free()
	_check(seen[0] == seen[1], "A hidden submarine changes the picture")
	for i in 3:
		_check(marks[i] == marks[i + 3], "A hidden submarine has a mark when it is %s" % ["left alone", "under the mouse", "selected"][i])


## Its owner sees it under water. One that is found and lost again goes down where it was
## last seen, and nothing follows it from there.
func _dive() -> void:
	var stage := _sea()
	var own := stage.unit("player", "submarine", -200, 0)
	var foe := stage.unit("rival", "submarine", 200, 0)
	foe.merge({"hidden": false, "shown": 30}, true)
	stage.open()
	var field := _raise(stage)
	_play(stage, field, 0.1)
	_check(field.armada.find(own.id).risen == 0.0, "The player's own submarine isn't under water")
	_check(field.armada.find(foe.id) != null and field.armada.find(foe.id).risen > 0.4, "A submarine that was found isn't drawn")
	var last: Vector3 = field.armada.find(foe.id).at
	_play(stage, field, 0.5)
	_check(foe.hidden and field.armada.find(foe.id) == null and field.armada.leaving() == 1, "It didn't dive")
	stage.game.rival.move([foe.id], stage.middle + Vector2(200, 400))
	var ship = field.armada._leaving[0]
	_check(ship.unit.is_empty(), "One that dives is still tied to its record")
	_play(stage, field, 0.4)
	_check(ship.at.distance_to(last) < 0.05 and ship.at.distance_to(Camera.ground(foe.pos, Armada.WATER)) > 0.1, "It gives away where it goes")
	_play(stage, field, 2.0)
	_check(field.armada.leaving() == 0 and not ship.stall.inside, "It stays on the surface")
	field.free()


## Who is on board can be seen, and the ramp goes down for them.
func _hold() -> void:
	var stage := _sea()
	var craft := stage.unit("player", "lander", 0, 0)
	stage.open()
	var field := _raise(stage)
	_play(stage, field, 0.2)
	var ship = field.armada.find(craft.id)
	_check(ship.cargo == 0 and ship.tool == 0.0, "An empty craft carries %d" % ship.cargo)
	for kind: String in ["rifle", "tank"]:
		var unit := stage.unit("player", kind, 0, 0, {"inside": craft.id})
		craft.aboard.append(unit.id)
	stage.game.event(stage.game.player, "boarded", {"craft": craft.id, "id": craft.aboard[1], "ids": craft.aboard, "pos": craft.pos})
	_play(stage, field, 1.2)
	_check(ship.cargo == Ships.hold(["rifle", "tank"]) and ship.tool == 1.0, "Two on board show as %d, with the ramp at %.1f" % [ship.cargo, ship.tool])
	_play(stage, field, 4.0)
	_check(ship.tool == 0.0, "The ramp stays down")
	field.free()


func _still() -> void:
	var stage := _sea()
	for i in 4:
		stage.unit("player", Ships.KINDS[i], -300 + i * 200, 0)
	stage.open()
	var field := _raise(stage)
	_play(stage, field, 0.5)
	var poses := func() -> Array: return field.armada._vessels.values().map(func(ship) -> Array: return [ship.at, ship.stall.poses[0], ship.stall.motion])
	var before: Array = poses.call()
	for i in 10:
		field._camera.center.x += 2.0
		field.present(Marks.blank(), [], 0.0)
	_check(poses.call() == before, "Ships move while the game is paused")
	field.free()


## On every coast the yard looks out to sea, and the ship on its slip lies where the game
## puts it a moment later.
func _shore() -> void:
	var stage := _sea()
	var yards := []
	for x in [0.15, 0.4, 0.65]:
		var shore := Terrain.shore(Terrain.WORLD * Vector2(x, 0.5))
		yards.append(stage.put("player", "shipyard", shore.pos.x - SEA.x, shore.pos.y - SEA.y, 1, {"angle": shore.normal.angle()}))
	stage.open()
	var field := _raise(stage)
	_play(stage, field, TICK * 2)
	for b: Dictionary in yards:
		var actor = field.estate.find(b.id)
		var ahead: Vector3 = actor.node.basis.x
		var out := Camera.ground(Harbor.slip(b.pos, b.angle)) - Camera.ground(b.pos)
		_check(ahead.normalized().dot(out.normalized()) > 0.9999, "A Shipyard looks past the sea by %.2f" % ahead.angle_to(out))
		_check(not field.estate.lots.any(func(lot: Dictionary) -> bool: return lot.id == b.id and not lot.get("bare", false)), "Concrete is poured into the sea")
	var hall := Library.structure("hq")
	_check(absf(field.estate.find(stage.game.player.hq).node.rotation.y - hall.rotation.y) < 0.001, "Another building turned with it")
	hall.free()
	field.free()


## A hull that slides down the slip throws up the water when its bow gets there.
func _slip() -> void:
	var stage := _sea()
	var shore := Terrain.shore(Terrain.WORLD * Vector2(0.4, 0.5))
	var yard := stage.put("player", "shipyard", shore.pos.x - SEA.x, shore.pos.y - SEA.y, 1, {"angle": shore.normal.angle()})
	yard.merge({"queue": ["frigate"], "progress": [0.89]}, true)
	stage.open()
	var field := _raise(stage)
	field._camera.center = yard.pos
	_play(stage, field, TICK * 2)
	var air = field.estate.wear.air
	var calm: int = air.count()
	yard.progress = [0.92]
	_play(stage, field, TICK * 2)
	var wet: int = air.count()
	_check(wet > calm, "The ship goes into the water without a splash")
	_play(stage, field, 0.3)
	_check(air.count() <= wet, "It splashes again and again")
	field.free()


## The barrel comes up for a ship in reach and goes down after it. It says nothing about
## one that nobody has found.
func _battery() -> void:
	var stage := _sea()
	for i in 3:
		stage.put("player", "power", -700, -300 + i * 200, 3)
	var gun := stage.put("player", "coastal", 0, 0, 3)
	gun.stats = gun.stats.duplicate()
	gun.stats.sonar = 0
	var foe := stage.unit("rival", "submarine", 200, 0)
	stage.open(true)
	var field := _raise(stage)
	_play(stage, field, 2.0)
	var actor = field.estate.find(gun.id)
	_check(foe.hidden and stage.game.sees(foe.pos), "The test needs a hidden submarine in front of the battery")
	_check(actor.open_wide == 0.0, "The battery opens for a submarine that nobody has found")
	var prey := stage.unit("rival", "frigate", 250, 60, {"hp": 90000, "max_hp": 90000})
	stage.game.rival.intel.reset(stage.game.rival)
	stage.game.index_field(stage.game.rival)
	var heard := _play(stage, field, 3.0)
	_check(actor.open_wide == 1.0 and actor.pose.open == 1.0, "It stays %.0f%% shut with a Frigate in front of it" % (100 - 100 * actor.open_wide))
	_check(heard.any(func(event: Dictionary) -> bool: return event.type == "shot" and event.id == gun.id), "It never fires")
	var mouth: Vector3 = field.estate.muzzle(actor, field.armada.find(prey.id).at)
	_check(mouth.y > 0.3 and mouth.distance_to(actor.node.position) < 1.6, "It fires from %s" % [mouth - actor.node.position])
	actor.volley += 1
	_check(field.estate.muzzle(actor, field.armada.find(prey.id).at).distance_to(mouth) > 0.05, "Both barrels are one")
	prey.pos = stage.middle + Vector2(2500, 0)
	_play(stage, field, 2.5)
	_check(actor.open_wide == 0.0, "It stays open for nobody")
	field.free()


## Earth, slabs and rubble only lie on land.
func _plots() -> void:
	var stage := _sea()
	var shore := Terrain.shore(stage.middle)
	var rig := stage.site("player", "offshore", 0, 0, 0.3)
	var yard: Dictionary = stage.game.structure(stage.game.player, "shipyard", shore.pos, shore.normal.angle(), false)
	yard.work = 0.1
	stage.game.player.projects.append([yard.id])
	stage.open()
	var field := _raise(stage)
	_play(stage, field, TICK * 3)
	var wear = field.estate.wear
	_check(not wear._records[rig.id].site._yard.visible, "Somebody pours a slab into the open sea")
	var site = wear._records[yard.id].site
	_check(site._yard.visible and site._yard.position.x < -0.3, "The yard is dug in the middle of the slip")
	for b: Dictionary in [rig, yard]:
		b.hp = 0
		stage.game.dead.append(b)
	stage.game.Weapon.resolve(stage.game)
	_play(stage, field, 3.0)
	_check(wear._ruins.size() == 2, "%d of 2 ruins" % wear._ruins.size())
	_check(not wear._ruins[rig.id][0]._heap.visible and not wear._ruins[rig.id][0]._mark.visible, "Rubble floats on the sea")
	_check(wear._ruins[yard.id][0]._heap.visible, "A Shipyard leaves no rubble")
	field.free()


## A ship under way leaves foam and one at rest doesn't. Neither does one under water,
## whoever it belongs to. Nothing is left over when the last one has gone.
func _wakes() -> void:
	for kind: String in Ships.KINDS:
		var stage := _sea()
		var unit := stage.unit("player", kind, -200, 0)
		stage.open()
		var field := _raise(stage)
		_play(stage, field, 1.0)
		_check(field.fire.count() == 0, "A %s at rest leaves %d pieces of foam" % [kind, field.fire.count()])
		stage.game.player.move([unit.id], stage.middle + Vector2(300, 0))
		_play(stage, field, 2.0)
		_check((field.fire.count() > 4) != unit.get("hidden", false), "A %s%s leaves %d pieces of foam" % [kind, " under water" if unit.get("hidden", false) else "", field.fire.count()])
		stage.hurt(unit, 0.2)
		_play(stage, field, 0.5)
		_check((field.estate.wear.air.count() > 0) != unit.get("hidden", false), "A %s that burns has %d puffs" % [kind, field.estate.wear.air.count()])
		stage.game.remove(unit)
		_play(stage, field, 8.0)
		_check(field.fire.count() == 0 and field.estate.wear.air.count() == 0 and field.armada.herd.rows() == 0,
			"The %s left %d rows, %d puffs" % [kind, field.fire.count(), field.estate.wear.air.count()])
		field.free()


## As many lines of bubbles as the game has torpedoes in sight, each where its torpedo is.
func _torpedo() -> void:
	var stage := _sea()
	stage.unit("player", "submarine", -140, 0)
	var prey := stage.unit("rival", "frigate", 130, 0, {"hp": 9000, "max_hp": 9000})
	stage.open(true)
	var field := _raise(stage)
	var most := 0
	var off := 0.0
	for i in 200:
		_play(stage, field, TICK)
		var running: Array = stage.game.shots.filter(func(shot: Dictionary) -> bool: return shot.kind == "torpedo" and stage.game.sees(shot.pos))
		most = maxi(most, running.size())
		if field.fire._runners.size() != running.size():
			off = INF
		for k in mini(running.size(), field.fire._runners.size()):
			off = maxf(off, field.fire._runners[k].at.distance_to(Camera.ground(running[k].pos, Armada.WATER)))
	_check(most >= 1 and off < 0.05, "%d torpedoes at most, drawn %.2f m beside themselves" % [most, off])
	_check(prey.hp < 9000, "The torpedo never arrives")
	field.free()


## Soldiers and vehicles go over the ramp, and come back the same way without a jump.
func _ramp() -> void:
	var stage := _sea()
	var shore := Terrain.shore(stage.middle)
	var out: Vector2 = shore.normal / Terrain.GROUND
	var craft := stage.unit("player", "lander", 0, 0, {"pos": shore.pos + out * 54})
	var walkers := []
	for kind: String in ["rifle", "tank"]:
		walkers.append(stage.unit("player", kind, 0, 0, {"pos": shore.pos - out * (60 + walkers.size() * 40)}))
	stage.open()
	var field := _raise(stage)
	field._camera.center = shore.pos
	_play(stage, field, 0.2)
	for unit: Dictionary in walkers:
		unit.inside = craft.id
		unit.pos = craft.pos
		craft.aboard.append(unit.id)
		stage.game.event(stage.game.player, "boarded", {"craft": craft.id, "id": unit.id, "ids": [unit.id], "pos": craft.pos})
	_play(stage, field, TICK * 2)
	_check(field.ranks._fallen.size() == 2, "%d of 2 are on the ramp" % field.ranks._fallen.size())
	_play(stage, field, 2.4)
	_check(field.ranks._fallen.is_empty() and field.ranks.find(walkers[1].id) == null and field.ranks.herd.rows() == 0, "Somebody is still standing on the beach")
	var foot: Vector3 = field.armada.deck(craft.id, field.clock)
	for i in 2:
		walkers[i].inside = 0
		walkers[i].pos = shore.pos - out * (60 + i * 90)
	craft.aboard.clear()
	stage.game.event(stage.game.player, "ashore", {"craft": craft.id, "ids": walkers.map(func(unit: Dictionary) -> int: return unit.id), "pos": shore.pos})
	_play(stage, field, TICK * 2)
	for unit: Dictionary in walkers:
		var actor = field.ranks.find(unit.id)
		_check(actor != null and actor.at.distance_to(foot) < 0.2, "A %s is ashore before it has left the craft" % unit.kind)
	_play(stage, field, 2.0)
	for unit: Dictionary in walkers:
		_check(field.ranks.find(unit.id).at.distance_to(Camera.ground(unit.pos)) < 0.02, "A %s never arrives on the beach" % unit.kind)
	field.free()


## A craft at the beach with these on board, in a real match.
func _ferry(stage: Stage, kinds: Array) -> Dictionary:
	var shore := Terrain.shore(Terrain.START[0])
	stage.middle = shore.pos
	stage.put("player", "hq", 0, -2200)
	stage.put("rival", "hq", -2500, -2200)
	var craft := stage.unit("player", "lander", 0, 0, {"pos": shore.pos + shore.normal * 54.0 / Terrain.GROUND, "angle": (-shore.normal / Terrain.GROUND as Vector2).angle()})
	for kind: String in kinds:
		craft.aboard.append(stage.unit("player", kind, 0, 0, {"inside": craft.id, "pos": craft.pos}).id)
	return craft


## The outline of a vehicle as it is drawn, on the ground.
static func _outline(actor) -> PackedVector2Array:
	var box: AABB = actor.pose.pens[actor.pose.hull].rows.mesh.get_aabb()
	var place: Transform3D = actor.stall.poses[actor.pose.hull]
	var outline := PackedVector2Array()
	for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
		var at := place * (box.position + box.size * Vector3(corner.x, 0, corner.y))
		outline.append(Vector2(at.x, at.z))
	return outline


## Square metres that two drawn vehicles share, at most, of everyone in view.
static func _shared(field: Field) -> float:
	var outlines := []
	for actor in field.ranks._actors.values():
		if actor.stall and actor.stall.inside:
			outlines.append(_outline(actor))
	for row: Dictionary in field.ranks._fallen:
		if row.actor.stall and row.actor.stall.inside:
			outlines.append(_outline(row.actor))
	var most := 0.0
	for i in outlines.size():
		for k in i:
			for piece: PackedVector2Array in Geometry2D.intersect_polygons(outlines[i], outlines[k]):
				var area := 0.0
				for j in piece.size():
					area += piece[j - 1].cross(piece[j]) * 0.5
				most = maxf(most, absf(area))
	return most


## Four vehicles come ashore in one tick and over the ramp one after the other, and no
## two of them ever stand in the same place.
func _column() -> void:
	for kinds: Array in [["siege", "siege", "siege", "siege"], ["tank", "siege"], ["vanguard", "scout", "flaktrack", "tank"]]:
		var stage := Stage.new("kestrel-sound", SEA)
		var craft := _ferry(stage, kinds)
		stage.open()
		var field := _raise(stage)
		field._camera.center = craft.pos
		_play(stage, field, 0.3)
		var ids: Array = craft.aboard.duplicate()
		var ship = field.armada.find(craft.id)
		_check(ship.cargo == Ships.hold(kinds), "%s don't stand in the hold" % [kinds])
		_check(stage.game.player.unload(craft.id, craft.pos) == "", "They can't go ashore")
		var most := 0.0
		var came := {}
		var stowed := []
		for i in roundi(2.6 / TICK):
			_play(stage, field, TICK)
			most = maxf(most, _shared(field))
			stowed.append(ship.cargo)
			for id: int in ids:
				var actor = field.ranks.find(id)
				if actor.stall.inside and not came.has(id):
					came[id] = i * TICK
		_check(most < 0.01, "%s drive through each other, by %.3f square metres" % [kinds, most])
		var times := came.values()
		_check(times.size() == kinds.size() and times[0] < 0.05, "The first of %s comes after %s" % [kinds, times])
		for i in range(1, times.size()):
			_check(absf(times[i] - times[i - 1] - 0.4) < 0.05, "%s leave at %s" % [kinds, times])
		_check(stowed[0] != 0 and stowed[-1] == 0, "The hold is empty while they are still in it, or never")
		for id: int in ids:
			var actor = field.ranks.find(id)
			_check(actor.way == null and actor.at.distance_to(Camera.ground(stage.game.find(id).pos)) < 0.02, "One never arrives")
			_check(absf(actor.stall.poses[0].basis.get_scale().x - 1.0) < 0.01, "One stays small")
		field.free()


## An order, a hit or a craft that leaves doesn't wait for the picture, and nobody jumps.
func _rush() -> void:
	for cause: String in ["order", "hit", "sail"]:
		var stage := Stage.new("kestrel-sound", SEA)
		var craft := _ferry(stage, ["tank", "siege", "tank", "siege"])
		stage.open()
		var field := _raise(stage)
		field._camera.center = craft.pos
		_play(stage, field, 0.3)
		var ids: Array = craft.aboard.duplicate()
		stage.game.player.unload(craft.id, craft.pos)
		_play(stage, field, 0.55)
		match cause:
			"order":
				_check(stage.game.player.move(ids, craft.pos - Terrain.shore(craft.pos).normal * 500.0) == "", "They can't drive inland")
			"hit":
				for id: int in ids:
					stage.game.event(stage.game.player, "hit", {"id": id, "pos": stage.game.find(id).pos})
			"sail":
				stage.game.player.move([craft.id], craft.pos + Terrain.shore(craft.pos).normal * 300.0)
		var was := {}
		var step := 0.0
		for i in roundi(0.8 / TICK):
			_play(stage, field, TICK)
			for id: int in ids:
				var actor = field.ranks.find(id)
				if actor.stall.inside:
					if was.has(id):
						step = maxf(step, was[id].distance_to(actor.at))
					was[id] = actor.at
		_check(step < 0.20, "After %s one jumps by %.2f metres in a frame" % [cause, step])
		for id: int in ids:
			var actor = field.ranks.find(id)
			_check(actor.way == null and actor.at.distance_to(Camera.ground(stage.game.find(id).pos)) < 0.06, "0.8 seconds after %s one isn't where the game has it" % cause)
		field.free()


## Two who arrive together go aboard one behind the other.
func _queue() -> void:
	var stage := Stage.new("kestrel-sound", SEA)
	var craft := _ferry(stage, [])
	var shore := Terrain.shore(Terrain.START[0])
	var guests := []
	for side: float in [-50.0, 50.0]:
		var at: Vector2 = (shore.normal.orthogonal() * side - shore.normal * 60.0) / Terrain.GROUND
		guests.append(stage.unit("player", "siege", at.x, at.y, {"angle": (shore.normal / Terrain.GROUND as Vector2).angle()}))
	stage.open()
	var field := _raise(stage)
	field._camera.center = craft.pos
	_play(stage, field, 0.3)
	var before := _shared(field)
	for unit: Dictionary in guests:
		unit.inside = craft.id
		unit.pos = craft.pos
		craft.aboard.append(unit.id)
		stage.game.event(stage.game.player, "boarded", {"craft": craft.id, "id": unit.id, "ids": [unit.id], "pos": craft.pos})
	var most := 0.0
	var holds := []
	for i in roundi(2.0 / TICK):
		_play(stage, field, TICK)
		most = maxf(most, _shared(field))
		var cargo: int = field.armada.find(craft.id).cargo
		if holds.is_empty() or holds[-1] != cargo:
			holds.append(cargo)
	_check(before < 0.01 and most < 0.01, "Two drive aboard through each other, by %.3f square metres, and %.3f before" % [most, before])
	_check(holds == [0, Ships.hold(["siege"]), Ships.hold(["siege", "siege"])], "The hold fills up as %s" % [holds])
	field.free()


## A rig takes the place of its buoy, but only as far as the player knows.
func _buoy() -> void:
	var stage := _sea()
	var deposits := Terrain.DEPOSITS
	var at := func(i: int) -> Vector2: return deposits[i] - stage.middle
	stage.put("player", "offshore", at.call(0).x, at.call(0).y)
	var foe := stage.put("rival", "offshore", at.call(1).x, at.call(1).y)
	stage.open()
	var field := _raise(stage)
	# Without a screen the rows of a mesh keep nothing, so ask what the field has told them.
	var there := func(i: int) -> bool: return not field._drilled.has(i)
	_play(stage, field, 0.5)
	_check(not there.call(0), "The buoy stands in the player's own rig")
	_check(there.call(1) and not stage.game.sees(foe.pos), "A rig that nobody has found takes its buoy away")
	_check(there.call(2), "A free deposit has no buoy")
	# Somebody looks, and goes again.
	var scout := stage.unit("player", "boat", at.call(1).x + 250, at.call(1).y)
	var see := func() -> void:
		stage.side("player").intel.reset(stage.side("player"))
		stage.game.index_field(stage.side("player"))
	see.call()
	_play(stage, field, 0.5)
	_check(stage.game.sees(foe.pos) and not there.call(1), "The buoy stands in a rig that was found")
	var near: Vector2 = scout.pos
	scout.pos = stage.middle
	see.call()
	_play(stage, field, 0.5)
	stage.game.Weapon.hit(stage.game, foe, 999999, 0)
	_play(stage, field, 0.5)
	_check(not stage.game.sees(foe.pos) and stage.game.find(foe.id).is_empty(), "The rig should have fallen unseen")
	_check(not there.call(1), "The buoy tells of a rig that fell unseen")
	# The wreck burns for a while before anybody can build there again.
	_play(stage, field, 45.0, 0.1)
	_check(not there.call(1), "The buoy is back before somebody has looked")
	scout.pos = near
	see.call()
	_play(stage, field, 0.5)
	_check(there.call(1), "The buoy doesn't come back when somebody sees that the rig is gone")
	field.free()


## Forty ships under way: four calls for each side, and everything else in calls that
## were there before.
func _fleet() -> void:
	var stage := _sea()
	var all := []
	for i in 40:
		all.append(stage.unit("player", Ships.KINDS[i % 4], -700 + (i % 10) * 150, -400 + (i / 10) * 220))
	stage.open()
	var field := _raise(stage)
	for unit: Dictionary in all:
		unit.merge({"moving": true, "path": [unit.pos + Vector2(400, 0)], "destination": unit.pos + Vector2(400, 0)}, true)
	_play(stage, field, 1.5)
	_check(field.armada.herd.count() == 4 and field.armada.herd.rows() == 40, "40 ships take %d calls" % field.armada.herd.count())
	field.free()


## A submerged launch in visible water is still private.
func _secret_launch() -> void:
	var stage := _sea()
	stage.unit("player", "frigate", -200, 0)
	var sub := stage.unit("rival", "submarine", 60, 40)
	stage.open()
	var g := stage.game
	var field := _raise(stage)
	_play(stage, field, TICK)
	_check(g.sees(sub.pos) and not g.shows(sub), "The slip is visible and its submarine is not")
	var before := _picture(field)
	g.event(g.rival, "launched", g.describe(sub))
	_play(stage, field, TICK)
	_check(_picture(field) == before, "A hidden submarine splashes on launch")
	var boat := g.spawn(g.player, "boat", sub.pos)
	g.event(g.player, "launched", g.describe(boat))
	_play(stage, field, TICK)
	_check(field.fire.count() > 0 or field.estate.wear.air.count() > 0, "A launch in sight needs its splash")
	field.free()


## A torpedo in fog may precede one in sight. Keep the latter's trail as
## the first enters and leaves sight, even when both are still running.
func _trails() -> void:
	var stage := _sea()
	stage.unit("player", "frigate", -200, 0)
	stage.open()
	var field := _raise(stage)
	var g := stage.game
	var fog: Vector2 = Terrain.DEPOSITS.front()
	var first := {"kind": "torpedo", "pos": fog, "to": fog + Vector2(100, 0), "target": 0, "flight": 1.0}
	var last := {"kind": "torpedo", "pos": SEA, "to": SEA + Vector2(100, 0), "target": 0, "flight": 1.0}
	_check(not g.sees(fog) and g.sees(SEA), "Only the second torpedo should be visible")
	g.shots.append(first)
	g.shots.append(last)
	field.fire.present([], TICK)
	var runner = field.fire._runners.back()
	var records := _picture(field)
	field.fire.present([], TICK * 2)
	_check(field.fire._runners.back() == runner and records == _picture(field), "A hidden torpedo restarts a visible trail")
	first.pos = SEA + Vector2(20, 0)
	field.fire.present([], TICK * 3)
	_check(field.fire._runners.size() == 2 and field.fire._runners.back() == runner, "An earlier torpedo breaks the trail as it enters sight")
	first.pos = fog
	field.fire.present([], TICK * 4)
	_check(field.fire._runners.size() == 1 and field.fire._runners.back() == runner, "Leave the second trail alone on losing sight of the first")
	field.free()


## A ship was visible last frame, then sank after leaving sight.
func _unseen_loss() -> void:
	var stage := _sea()
	var scout := stage.unit("player", "frigate", -200, 0)
	var boat := stage.unit("rival", "boat", 60, 40)
	stage.open()
	var g := stage.game
	var field := _raise(stage)
	_play(stage, field, TICK)
	_check(field.armada.find(boat.id) != null, "Observe a ship before losing sight")
	g.remove(scout)
	g.refresh(g.player, true)
	_check(not g.sees(boat.pos), "The scout has left")
	g.Weapon.hit(g, boat, boat.hp, g.player.hq)
	g.Weapon.resolve(g)
	_play(stage, field, TICK)
	_check(not field.armada.leaving() and not field.estate.wear.air.count() and not field.fire.count(), "A ship last seen afloat sinks in fog")
	field.free()
