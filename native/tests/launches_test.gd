extends SceneTree
## Strategic missiles, shields, scans and interceptions as the field draws them.
const Camera = preload("res://client/input/camera.gd")
const Field = preload("res://client/skirmish/field.gd")
const Launches = preload("res://client/skirmish/launches.gd")
const Marks = preload("res://client/skirmish/marks.gd")
const Rocketry = preload("res://client/models/rocketry.gd")
const Stage = preload("res://tests/support/stage.gd")
const Terrain = preload("res://game/terrain.gd")
const OPEN := Vector2(2140, 1450)
const TICK := 1.0 / 60.0
var _passed := 0
var _failed := 0
var _stage: Stage
var _field: Field


func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error(message)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for test: Callable in [_climb, _dive, _unseen, _met, _far, _shells, _salvo, _bombs, _plates, _held, _march, _lid, _whole, _clock, _secrets, _nowhere]:
		test.call()
		if _field:
			_field.free()
			_field = null
		await process_frame
	print("Launches: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed else 0)


## Two headquarters far apart, so that nobody wins, and a field to look at.
func _ground(war := true) -> void:
	_stage = Stage.new("highland-reach", OPEN)
	_stage.put("player", "hq", 0, 0)
	_stage.put("rival", "hq", 6000, 3000)
	_stage.unit("player", "scout", 300, 300, {"sight": 1500.0})
	_stage.open(war)


func _raise() -> void:
	var camera := Camera.new()
	camera.size = Vector2(1600, 900)
	camera.center = _stage.middle
	camera.zoom = 0.6
	_field = Field.new()
	root.add_child(_field)
	_field.setup(_stage.game, camera)


func _play(seconds: float, each := Callable()) -> void:
	for i in roundi(seconds / TICK):
		_stage.game.update(TICK)
		var events: Array = _stage.game.events.duplicate()
		_stage.game.events.clear()
		_field.present(Marks.blank(), events, TICK)
		if each.is_valid():
			each.call()


# The big one ------------------------------------------------------------------

## Up from the place where it stood, faster and faster, then out of sight.
func _climb() -> void:
	_ground()
	_raise()
	var from := _stage.middle + Vector2(200, 100)
	var id := _stage.launch("player", from, _stage.middle + Vector2(5000, 0))
	_play(TICK * 2)
	var missile = _field.launches.find(id)
	_check(missile != null and missile.body.visible and missile.tail.distance_to(Camera.ground(from, Launches.DECK)) < 0.05, "It doesn't start where it stood")
	var high := [missile.tail.y]
	for i in 4:
		_play(0.8)
		high.append(missile.tail.y)
	_check(high[1] - high[0] < high[2] - high[1] and high[2] - high[1] < high[3] - high[2], "It doesn't get faster: %s" % [high])
	_check(missile.tail.x > Camera.ground(from).x, "It doesn't lean towards its target")
	# A pause holds it.
	var held: Transform3D = missile.body.transform
	for i in 10:
		_field.present(Marks.blank(), [], 0.0)
	_check(missile.body.transform.is_equal_approx(held), "It flies on while the game is paused")
	_play(2.5)
	_check(not missile.body.visible and missile.flame < 0, "It is still in the picture after %.1f s" % 5.7)


## Down out of the sky, its tip on the ground in the tick in which it hits.
func _dive() -> void:
	_ground()
	_raise()
	var to := _stage.middle + Vector2(300, 200)
	var id := _stage.launch("rival", _stage.middle + Vector2(6000, 0), to, false)
	_play(9.0)
	var missile = _field.launches.find(id)
	_check(missile != null and not missile.body.visible, "It can be seen long before it comes down")
	var tip := Vector3.INF
	var was := Vector3.INF
	var jump := 0.0
	while _field.launches.find(id):
		if missile.body.visible:
			tip = missile.tail + missile.nose * Rocketry.TALL
			if was.is_finite():
				jump = maxf(jump, was.distance_to(tip))
			was = tip
		_play(TICK)
	_check(tip.distance_to(Camera.ground(to)) < 0.15, "Its tip ends %.2f m from where it hits" % tip.distance_to(Camera.ground(to)))
	_check(jump > 0.0 and jump < 0.2, "It moves %.2f m in a tick" % jump)
	_check(_field.launches.count() == 0 and _field.launches._pieces.is_empty(), "Something of it is left")
	_play(7.0)
	_check(_field.fire.count() == 0, "%d rows are left after it" % _field.fire.count())


## Nobody is told where a Silo stands that they haven't seen.
func _unseen() -> void:
	_ground()
	_raise()
	var from := _stage.middle + Vector2(250, 250)
	var id := _stage.launch("rival", from, _stage.middle + Vector2(-300, 0), false)
	var seen := [false]
	_play(8.0, func() -> void: seen[0] = seen[0] or _field.launches.find(id).body.visible or _field.fire.count() > 0 or _field.launches.find(id).from.is_finite())
	_check(not seen[0], "The start of a missile from an unknown Silo can be seen")


# Interception -----------------------------------------------------------------

## An Interceptor Battery of the player's with this many rounds, and power for it.
func _battery(x: float, y: float, rounds := 5) -> Dictionary:
	_stage.put("player", "power", x + 900, y - 500, 3)
	return _stage.put("player", "interceptor", x, y, 3, {"rounds": rounds, "cooldown": 20.0, "manual": true, "ration": false})


func _met() -> void:
	# One battery with three rounds, two that share it, and one that has too few.
	for rounds: Array in [[3], [2, 1], [2]]:
		_ground()
		for i in rounds.size():
			_battery(100 + i * 250, 300, rounds[i])
		_stage.open(true)
		_raise()
		var to := _stage.middle + Vector2(250, 150)
		var id := _stage.launch("rival", Vector2.ZERO, to, false, 120)
		var stops: bool = rounds != [2]
		_play(1.05)
		var missile = _field.launches.find(id)
		_check(missile != null and missile.body.visible, "It is gone before the darts are there")
		_check(_field.fire._darts.busy() == (0 if not stops else 3 if rounds.size() == 1 else 4), "%d darts of %s rounds fly" % [_field.fire._darts.busy(), rounds])
		var at := Vector3.ZERO
		var frames := 0
		while _field.launches.find(id) and frames < 120:
			at = missile.tail
			frames += 1
			_play(TICK)
		if stops:
			_check(frames > 10 and frames < 50 and at.y > 1.5, "It is met %.1f m above the ground after %d frames" % [at.y, frames])
			_check(_field.launches._pieces.size() == 3, "It breaks into %d pieces" % _field.launches._pieces.size())
			_play(4.0)
			_check(_field.launches._pieces.is_empty(), "A piece never comes down")
		else:
			_check(at.y < 1.3 and _field.launches._pieces.is_empty() and not _stage.game.player.craters().is_empty(), "Two rounds stop it")
		_field.free()
		_field = null


## Ours that is shot down by somebody nobody has found goes off in the air as well.
func _far() -> void:
	_ground()
	_raise()
	var id := _stage.launch("player", _stage.middle, _stage.middle + Vector2(4000, 2000), true, 120)
	_play(1.2)
	_stage.game.strategic.launches.clear()
	_play(TICK * 2)
	_check(_field.launches.find(id) == null and _field.launches._pieces.size() == 3, "It vanishes without a trace")


## A shell in the air, as the rules have it.
func _shot(kind: String, flight: float, to: Vector2, id := 77) -> void:
	var game = _stage.game
	var data := {"id": id, "kind": kind, "from": _stage.middle + Vector2(900, 100), "to": to, "flight": flight, "target": 0, "structure_kind": kind, "site": id}
	game.event(game.rival, "shot", data)
	if flight > 0.0:
		var shot := data.duplicate()
		shot.merge({"damage": 0, "weapon": {"mortar": "siege", "barrage": "rocket", "bomb": "bomb"}[kind], "splash": 0.0})
		game.shots.append(shot)


## One that lands leaves a crater. One that is met doesn't.
func _shells() -> void:
	for meets: bool in [false, true]:
		_ground()
		_battery(-200, 100, 5 if meets else 0)
		_stage.open(true)
		_raise()
		_play(0.2)
		var scars: int = _field.fire._next_scar
		_shot("mortar", 0.8, _stage.middle + Vector2(-300, 250))
		_play(0.4)
		_check(_field.fire._next_scar == scars, "The shell hits before it is there")
		_play(0.9)
		_check((_field.fire._next_scar > scars) != meets, "A shell that was %s" % ["met leaves a crater" if meets else "not met leaves no crater"])
		_check(_field.fire._bodies.busy() == 0 and _field.fire._rounds.is_empty(), "A shell hangs in the air")
		_field.free()
		_field = null


## One dart takes a whole salvo, and leaves the salvo of the next rack alone.
func _salvo() -> void:
	_ground()
	_battery(-300, 100, 1)
	_stage.open(true)
	_raise()
	_play(0.2)
	for i in 6:
		_shot("barrage", 0.5 + i * 0.05, _stage.middle + Vector2(-300, 250), 77)
		_shot("barrage", 0.5 + i * 0.05, _stage.middle + Vector2(-100, 250), 78)
	_play(TICK * 2)
	var left: Array = _field.fire._rounds.filter(func(round_) -> bool: return round_.what == "barrage")
	_check(left.size() == 6 and left.all(func(round_) -> bool: return round_.id == 78), "%d rockets go on" % left.size())
	_check(_field.fire._darts.busy() == 1, "%d darts for one salvo" % _field.fire._darts.busy())


## All bombs of a jet are met together.
func _bombs() -> void:
	_ground()
	_battery(-300, 100)
	_stage.open(true)
	_raise()
	_play(0.1)
	var scars: int = _field.fire._next_scar
	for i in 6:
		_shot("bomb", 0.2, _stage.middle + Vector2(-200 + i * 32, 250), 91)
	_play(1.0)
	_check(_field.fire._next_scar == scars and _field.fire._rounds.is_empty(), "Bombs that were met still hit")


# Buildings --------------------------------------------------------------------

## The doors open and the missile comes up over the last ten seconds, and the one that
## leaves starts from there.
func _clock() -> void:
	_ground()
	for i in 3:
		_stage.put("player", "power", -900 + i * 200, -500, 3)
	var silo := _stage.put("player", "silo", 300, 100, 1, {"started": true, "clock": 660})
	_stage.open(true)
	_raise()
	_play(0.5)
	var pose: Dictionary = _field.estate.find(silo.id).pose
	_check(pose.doors == 0.0 and pose.rise == 0.0 and pose.progress > 0.95, "The doors are open %.2f eleven seconds before" % pose.doors)
	_play(4.5)
	_check(pose.doors > 0.5 and pose.rise < 0.1, "Six seconds before the doors are open %.2f and the missile is up %.2f" % [pose.doors, pose.rise])
	_play(6.2)
	_check(silo.clock == 0 and pose.doors == 1.0 and pose.rise == 1.0 and not pose.empty, "A finished missile doesn't stand in the open doors")
	_check(_stage.game.player.fire_silo(silo.id, _stage.middle + Vector2(4000, 0)) == "", "It can't be fired")
	_play(TICK * 2)
	var missile = _field.launches._missiles.values()[0]
	_check(pose.empty and missile.body.visible, "There are two missiles, or none")
	_check(missile.from.distance_to(_field.estate.find(silo.id).node.position + Vector3(0, 0.3, 0)) < 0.01, "It starts from somewhere else than where it stood")
	_play(4.5)
	_check(pose.doors == 0.0 and not pose.empty, "The doors stay open")


## What the other side's buildings hold, and how far they are, isn't told by their models.
func _secrets() -> void:
	_ground()
	for i in 4:
		_stage.put("rival", "power", 900 + i * 200, -900, 3)
	var battery := _stage.put("rival", "interceptor", 300, -300, 3, {"rounds": 1, "cooldown": 20.0, "manual": true, "ration": false})
	var projector := _stage.put("rival", "bastion", -300, -300, 1, {"ready_in": 9000})
	var station := _stage.put("rival", "satellite", 0, -500, 1, {"ready_in": 3000})
	_stage.open(true)
	_raise()
	_play(0.3)
	_check(battery.working and not _field.estate.find(battery.id).pose.has("rounds"), "The player can count the rounds of somebody else's battery")
	for b: Dictionary in [projector, station]:
		_check(_field.estate.find(b.id).pose.ready == 1.0, "The %s of the Union shows how far it is" % b.kind)


## Events as the contract has them, for somebody who may not know the place, and then
## another event in the same picture. Nobody may trip over the first and miss the second.
func _nowhere() -> void:
	_ground()
	var hq: int = _stage.game.player.hq
	_raise()
	_play(0.1)
	var sound = load("res://modules/sound/module.gd").new() if ResourceLoader.exists("res://modules/sound/module.gd") else null
	var here := _stage.middle
	for event: Dictionary in [{"type": "alert", "kind": "silo", "id": 4711, "left": 300}, {"type": "alert", "kind": "silo", "id": 4711, "left": 0}, {"type": "silo", "id": 4711, "left": 60},
			{"type": "alert", "kind": "fired", "id": 4712, "pos": here}, {"type": "fired", "id": 4712, "to": here, "in": 12}, {"type": "impact", "pos": here, "by": "rival"},
			{"type": "intercepted", "what": "missile", "pos": here, "from": here, "by": 4713}, {"type": "intercepted", "what": "bomb", "pos": here, "from": here, "by": 4713},
			{"type": "dome", "id": 4714, "pos": here, "lasts": 12}, {"type": "held", "id": hq, "pos": here, "dome": 4714}, {"type": "scan", "id": 4715, "pos": here, "lasts": 20},
			{"type": "meltdown", "id": 4716, "pos": here, "reach": 300}]:
		var notes: int = _field.marks._notes.size()
		var pings: int = _field.marks._pings.size()
		event.side = "player"
		_field.present(Marks.blank(), [event, {"type": "pickup", "side": "player", "pos": here, "amount": 250}], 0.0)
		_check(_field.marks._notes.size() == notes + 1, "After %s the marks miss what comes next" % [event])
		_check(_field.marks._pings.size() == pings + int(event.type == "alert" and event.has("pos")), "%s points to a place, or fails to" % [event])
		if sound:
			_check(sound._cue(event) is String, "%s has no answer in the sounds" % [event])
	if sound:
		sound.free()


# Shields ----------------------------------------------------------------------

## The plates come, stay for as long as the rules say, and go.
func _plates() -> void:
	_ground()
	_raise()
	var id := _stage.shield("player", _stage.middle, 3.0)
	_play(TICK * 2)
	var dome = _field.domes.find(id)
	_check(dome != null and dome.node.visible and absf(dome.size - 3.5) < 0.001, "The shield doesn't cover its circle")
	_check(dome.paint.get_shader_parameter("age") < 0.1, "It is complete at once")
	_play(1.5)
	_check(dome.paint.get_shader_parameter("age") > 1.0 and dome.paint.get_shader_parameter("gone") < 0.0, "It goes before its time")
	_play(1.7)
	_check(_field.domes.find(id) == null and _field.domes.count() == 1, "It doesn't go out")
	_play(1.0)
	_check(_field.domes.count() == 0, "It never goes")
	# One that only falls out of sight doesn't play its end.
	_stage.shield("player", _stage.middle, 9.0, [], 6)
	_play(0.5)
	_stage.game.strategic.shields.clear()
	_play(TICK * 2)
	_check(_field.domes.count() == 0, "A shield that is out of sight goes out for everybody to see")
	# One that comes into sight, or from a save, stands there.
	_stage.shield("rival", _stage.middle, 5.0, [], 5)
	_stage.game.events.clear()
	_play(TICK * 2)
	_check(_field.domes.find(5).paint.get_shader_parameter("age") > 10.0, "A shield that was there before builds itself up again")


## Rounds end at the plates, whatever they were meant for, and leave no mark under them.
func _held() -> void:
	_ground()
	_raise()
	var id := _stage.shield("player", _stage.middle, 20.0)
	_play(1.5)
	var dome = _field.domes.find(id)
	var from := Camera.ground(_stage.middle + Vector2(900, 100), 0.3)
	var at: Vector3 = _field.domes.crossing(dome, from, Camera.ground(_stage.middle, 0.2))
	var flat := Vector2(at.x - dome.node.position.x, at.z - dome.node.position.z).length()
	_check(at.is_finite() and flat > 3.3 and flat < 3.51, "A flat shot meets the shield %.2f m from its middle" % flat)
	_check(not _field.domes.crossing(dome, Camera.ground(_stage.middle + Vector2(50, 0), 0.3), Camera.ground(_stage.middle, 0.2)).is_finite(), "A shot inside the shield meets it")
	var scars: int = _field.fire._next_scar
	_shot("mortar", 0.8, _stage.middle + Vector2(100, 200))
	_shot("siege", 0.0, _stage.middle + Vector2(-100, 250))
	_play(1.2)
	_check(_field.fire._next_scar == scars, "Shells leave craters under a shield")
	_check(_field.fire._rounds.is_empty(), "A round that was held is still there")
	# What the rules held rings on it.
	var ring: int = dome.next
	_stage.game.event(_stage.game.player, "held", {"id": _stage.game.player.hq, "pos": _stage.middle, "dome": id})
	_play(TICK)
	_check(dome.next != ring and absf(dome.hits[ring].w - _field.clock) < 0.05, "A hit that was held doesn't ring")
	var spot := Vector3(dome.hits[ring].x, dome.hits[ring].y / _field.domes.HIGH, dome.hits[ring].z)
	_check(absf(spot.length() - 1.0) < 0.02, "It rings %.2f away from the plates" % absf(spot.length() - 1.0))
	# Their own shield stops nothing of ours that stays outside, and nothing else.
	_check(_field.domes.between("rival", from, Camera.ground(_stage.middle)) == null, "A shield stops its own side's rounds")


## A shield over an army goes along with it, without steps.
func _march() -> void:
	_ground()
	var units := [_stage.unit("player", "tank", -300, 400), _stage.unit("player", "tank", -200, 400)]
	_raise()
	var ids: Array = units.map(func(unit: Dictionary) -> int: return unit.id)
	_stage.game.player.move(ids, _stage.middle + Vector2(900, 500))
	var id := _stage.shield("player", units[0].pos, 10.0, ids)
	_play(1.0)
	var dome = _field.domes.find(id)
	var was := [dome.node.position]
	var step := [0.0]
	_play(1.5, func() -> void:
		step[0] = maxf(step[0], dome.node.position.distance_to(was[0]))
		was[0] = dome.node.position)
	_check(dome.node.position.distance_to(Camera.ground((units[0].pos + units[1].pos) * 0.5)) < 0.1, "The shield stays behind")
	_check(step[0] < 0.08, "It jumps by %.2f m" % step[0])
	# One of them far from the others is gone. The shield glides to those who are left.
	var others := [_stage.unit("player", "tank", -300, 700), _stage.unit("player", "tank", 60, 700)]
	_stage.game.index_field(_stage.game.player)
	_stage.shield("player", others[0].pos.lerp(others[1].pos, 0.5), 10.0, others.map(func(unit: Dictionary) -> int: return unit.id), 9100)
	_play(0.5)
	dome = _field.domes.find(9100)
	was[0] = dome.node.position
	step[0] = 0.0
	# Nothing can hurt it in there, so it leaves the match another way.
	_stage.game.remove(others[1])
	_play(0.4, func() -> void:
		step[0] = maxf(step[0], dome.node.position.distance_to(was[0]))
		was[0] = dome.node.position)
	_check(step[0] > 0.05 and step[0] < 0.45, "It gets there in steps of %.2f m" % step[0])
	_check(dome.node.position.distance_to(Camera.ground(others[0].pos)) < 0.1, "After 0.4 s it is still %.2f m away from who is left" % dome.node.position.distance_to(Camera.ground(others[0].pos)))


# Scans ------------------------------------------------------------------------

## The fog over the circle lifts once, and only there.
func _lid() -> void:
	_ground()
	_raise()
	_play(0.2)
	_check(not _field.shroud._lifting, "A lid without a scan")
	var id := _stage.scan(_stage.middle + Vector2(3000, 0), 3.0)
	_play(TICK * 2)
	_check(_field.scans.count() == 1 and _field.shroud.lids.size() == 1 and _field.shroud._lifting, "The fog doesn't lift")
	_check(_field.shroud.lids[0][1] == 450.0 and _field.shroud.lids[0][2] == 0.0, "The lid begins open")
	_play(0.9)
	var half: float = _field.shroud.lids[0][2]
	_check(half > 0.2 and half < 0.9, "After 0.9 s the lid is %.2f open" % half)
	_play(1.0)
	_check(_field.shroud.lids.is_empty() and not _field.shroud._lifting and _field.scans.count() == 1, "The lid never goes")
	_play(3.0)
	_check(_field.scans.count() == 0, "The circle of scan %d stays after its end" % id)


## At level 3 a ring runs over the whole map.
func _whole() -> void:
	_ground()
	_raise()
	_play(0.1)
	_stage.scan(_stage.middle, 4.0, 0.0)
	_play(0.5)
	_check(_field.shroud.lids.size() == 1 and _field.shroud.lids[0][1] < 0.0 and _field.shroud.lids[0][2] > 500.0, "The ring doesn't run")
	_play(3.0)
	_check(_field.shroud.lids.is_empty() and not _field.scans._scans[0].node.visible, "The ring never leaves the map")
