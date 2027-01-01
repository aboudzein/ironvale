extends SceneTree
## Strategic missiles, shields, scans and interceptions as the field draws them, on
## matches where tests/support/armageddon.gd plays their rules.
const Armageddon = preload("res://tests/support/armageddon.gd")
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
var _war: Armageddon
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
	for test: Callable in [_climb, _dive, _unseen, _met, _shells, _salvo, _bombs, _plates, _held, _march, _lid, _whole]:
		test.call()
		if _field:
			_field.free()
			_field = null
		await process_frame
	print("Launches: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed else 0)


## Two headquarters far apart, so that nobody wins, and a field to look at.
func _ground(war := false) -> void:
	_stage = Stage.new("highland-reach", OPEN)
	_stage.put("player", "hq", 0, 0)
	_stage.put("rival", "hq", 6000, 3000)
	_stage.unit("player", "scout", 300, 300, {"sight": 1500.0})
	_war = Armageddon.new(_stage.game)
	_stage.open(war)


func _raise() -> void:
	var camera := Camera.new()
	camera.size = Vector2(1600, 900)
	camera.center = _stage.middle
	camera.zoom = 0.6
	_field = Field.new()
	root.add_child(_field)
	_field.setup(_stage.game, camera)
	_field.tidings.source = _war


func _play(seconds: float, each := Callable()) -> void:
	for i in roundi(seconds / TICK):
		_stage.game.update(TICK)
		_war.tick()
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
	var id := _war.launch("player", from, _stage.middle + Vector2(5000, 0))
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
	var id := _war.launch("rival", _stage.middle + Vector2(6000, 0), to, false)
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
	var id := _war.launch("rival", from, _stage.middle + Vector2(-300, 0), false)
	var seen := [false]
	_play(8.0, func() -> void: seen[0] = seen[0] or _field.launches.find(id).body.visible or _field.fire.count() > 0 or _field.launches.find(id).from.is_finite())
	_check(not seen[0], "The start of a missile from an unknown Silo can be seen")


# Interception -----------------------------------------------------------------

func _met() -> void:
	_ground()
	var battery := _stage.put("player", "skyguard", 100, 300, 3)
	_raise()
	var to := _stage.middle + Vector2(250, 150)
	var id := _war.launch("rival", Vector2.ZERO, to, false, 120)
	_play(1.1)
	_war.meet("missile", to, battery.pos, battery.id, id)
	_play(TICK * 2)
	var missile = _field.launches.find(id)
	_check(missile != null and missile.body.visible, "It is gone before the darts are there")
	_check(_field.fire._darts.busy() == 3, "%d darts fly" % _field.fire._darts.busy())
	var at := Vector3.ZERO
	var frames := 0
	while _field.launches.find(id) and frames < 120:
		at = missile.tail
		frames += 1
		_play(TICK)
	_check(frames > 10 and frames < 50 and at.y > 1.5, "It is met %.1f m above the ground after %d frames" % [at.y, frames])
	_check(_field.launches._pieces.size() == 3, "It breaks into %d pieces" % _field.launches._pieces.size())
	_play(4.0)
	_check(_field.launches._pieces.is_empty(), "A piece never comes down")


## Shells in the air, as the rules have them.
func _shot(kind: String, flight: float, to: Vector2, id := 77, i := 0) -> Dictionary:
	var game = _stage.game
	var data := {"id": id, "kind": kind, "from": _stage.middle + Vector2(900, 100), "to": to, "flight": flight, "target": 0, "structure_kind": kind, "site": id}
	game.event(game.rival, "shot", data)
	return data


func _blasts() -> int:
	return _field.estate.wear.air.count()


func _shells() -> void:
	_ground(true)
	var battery := _stage.put("player", "skyguard", 100, 300, 3)
	_raise()
	_play(0.2)
	var to := _stage.middle + Vector2(-300, 250)
	# One that lands leaves a crater. One that is met doesn't.
	for meets: bool in [false, true]:
		var scars: int = _field.fire._next_scar
		_shot("mortar", 0.8, to)
		_play(0.4)
		_check(_field.fire._next_scar == scars, "The shell hits before it is there")
		if meets:
			_war.meet("shell", to, battery.pos, battery.id)
		_play(0.9)
		_check((_field.fire._next_scar > scars) != meets, "A shell that was %s" % ["met leaves a crater" if meets else "not met leaves no crater"])
		_check(_field.fire._bodies.busy() == 0 and _field.fire._rounds.is_empty(), "A shell hangs in the air")
		_play(1.5)


## One dart takes a whole salvo, and leaves the salvo of the next rack alone.
func _salvo() -> void:
	_ground(true)
	var battery := _stage.put("player", "skyguard", 100, 300, 3)
	_raise()
	_play(0.2)
	var to := _stage.middle + Vector2(-300, 250)
	var far := _stage.middle + Vector2(350, -400)
	for i in 6:
		_shot("barrage", 0.5 + i * 0.05, to, 77)
		_shot("barrage", 0.5 + i * 0.05, far, 78)
	_play(0.2)
	_check(_field.fire._rounds.size() == 12, "%d rockets fly" % _field.fire._rounds.size())
	_war.meet("rocket", to, battery.pos, battery.id)
	_play(TICK)
	var left: Array = _field.fire._rounds.filter(func(round_) -> bool: return round_.what == "barrage")
	_check(left.size() == 6 and left.all(func(round_) -> bool: return round_.id == 78), "%d rockets go on" % left.size())
	_check(_field.fire._darts.busy() == 1, "%d darts for one salvo" % _field.fire._darts.busy())


## All bombs of a jet are met together, and it drops no more of them.
func _bombs() -> void:
	_ground(true)
	var battery := _stage.put("player", "skyguard", 100, 300, 3)
	_raise()
	_play(0.1)
	var to := _stage.middle + Vector2(-200, 250)
	for i in 6:
		_shot("bomb", 0.2, to + Vector2(i * 32, 0), 91)
	_play(0.05)
	var scars: int = _field.fire._next_scar
	_war.meet("bomb", to, battery.pos, battery.id)
	_play(1.0)
	_check(_field.fire._next_scar == scars and _field.fire._rounds.is_empty(), "Bombs that were met still hit")


# Shields ----------------------------------------------------------------------

## The plates come, stay for as long as the rules say, and go.
func _plates() -> void:
	_ground()
	_raise()
	var id := _war.shield("player", _stage.middle, 3.0)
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
	# One that comes into sight, or from a save, stands there.
	_war._domes.append({"id": 5, "side": "rival", "pos": _stage.middle, "radius": 350.0, "left": 300, "ids": []})
	_play(TICK * 2)
	_check(_field.domes.find(5).paint.get_shader_parameter("age") > 10.0, "A shield that was there before builds itself up again")


## Rounds end at the plates, whatever they were meant for, and leave no mark under them.
func _held() -> void:
	_ground(true)
	_raise()
	var id := _war.shield("player", _stage.middle, 20.0)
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
	var id := _war.shield("player", units[0].pos, 10.0, ids)
	_play(1.0)
	var dome = _field.domes.find(id)
	var was := [dome.node.position]
	var step := [0.0]
	_play(1.5, func() -> void:
		step[0] = maxf(step[0], dome.node.position.distance_to(was[0]))
		was[0] = dome.node.position)
	_check(dome.node.position.distance_to(Camera.ground((units[0].pos + units[1].pos) * 0.5)) < 0.1, "The shield stays behind")
	_check(step[0] < 0.08, "It jumps by %.2f m" % step[0])


# Scans ------------------------------------------------------------------------

## The fog over the circle lifts once, and only there.
func _lid() -> void:
	_ground()
	_raise()
	_play(0.2)
	_check(not _field.shroud._lifting, "A lid without a scan")
	var id := _war.scan(_stage.middle + Vector2(3000, 0), 3.0)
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
	_war.scan(_stage.middle, 4.0, 0.0)
	_play(0.5)
	_check(_field.shroud.lids.size() == 1 and _field.shroud.lids[0][1] < 0.0 and _field.shroud.lids[0][2] > 500.0, "The ring doesn't run")
	_play(3.0)
	_check(_field.shroud.lids.is_empty() and not _field.scans._scans[0].node.visible, "The ring never leaves the map")
