extends SceneTree
## Aircraft on the field: they move without a jump from the hangar to the sky and back,
## are only drawn where the player may see them, drop their bombs where the game says,
## and come down when they are lost.
const Aircraft = preload("res://client/models/aircraft.gd")
const Aloft = preload("res://client/skirmish/sky.gd")
const Camera = preload("res://client/input/camera.gd")
const Field = preload("res://client/skirmish/field.gd")
const Marks = preload("res://client/skirmish/marks.gd")
const Pads = preload("res://game/skirmish/jobs/pads.gd")
const Save = preload("res://game/skirmish/save.gd")
const Stage = preload("res://tests/support/stage.gd")
const Terrain = preload("res://game/terrain.gd")
const OPEN := Vector2(2140, 1450)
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
	for test: Callable in [_smooth, _rollout, _asleep, _fog, _vanish, _hidden_pad, _turret, _pass, _hidden_pass, _lost_target, _missiles, _hidden_missile, _shot_down, _dry, _sides, _still, _many, _marks, _leave_match]:
		await test.call()
		await process_frame
	print("Wing: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed else 0)


func _raise(stage: Stage) -> Field:
	var camera := Camera.new()
	camera.size = Vector2(1600, 900)
	camera.center = stage.middle
	camera.zoom = 0.5
	var field := Field.new()
	root.add_child(field)
	field.setup(stage.game, camera)
	return field


func _play(stage: Stage, field: Field, seconds: float, dt := TICK) -> Array:
	var seen := []
	for i in roundi(seconds / dt):
		stage.game.update(dt)
		var events: Array = stage.game.events.duplicate()
		stage.game.events.clear()
		field.present(Marks.blank(), events, dt)
		seen.append_array(events)
	return seen


## Two headquarters, power and an Airfield of the player's in the middle.
func _base(level := 3, owner := "player") -> Dictionary:
	var stage := Stage.new("highland-reach", OPEN)
	stage.put("player", "hq", -1700, 900)
	stage.put("rival", "hq", 1700, 900)
	for i in 3:
		stage.put(owner, "power", -600, -200 + i * 190, 3)
	return {"stage": stage, "home": stage.put(owner, "airfield", 0, 0, level)}


# A sortie from pad to pad, on a display that is faster than the game. Nothing may
# jump, and nothing may turn on the spot.
func _smooth() -> void:
	for kind: String in ["drone", "jet", "gunship"]:
		var set := _base()
		var stage: Stage = set.stage
		var u := stage.based(set.home, kind, 0)
		stage.open()
		var field := _raise(stage)
		_play(stage, field, 0.2)
		stage.game.player.move([u.id], stage.middle + Vector2(900, -260))
		var craft = field.wing.find(u.id)
		var last: Vector3 = craft.at
		var yaw: float = craft.yaw
		var states := {}
		var worst := 0.0
		var swing := 0.0
		var dt := TICK / 1.5
		for i in 1800:
			if i == 500:
				stage.game.player.home([u.id])
			_play(stage, field, dt, dt)
			worst = maxf(worst, craft.at.distance_to(last) / dt)
			swing = maxf(swing, absf(angle_difference(yaw, craft.yaw)) / dt)
			last = craft.at
			yaw = craft.yaw
			states[u.flight] = true
		_check(states.has("flying") and states.has("landing") and u.flight == "parked", "The %s didn't come home: %s" % [kind, u.flight])
		var top: float = u.speed / Camera.UNITS
		_check(worst < top * 2.1, "The %s jumps, at %.1f metres a second instead of %.1f" % [kind, worst, top])
		_check(swing < 6.0, "The %s turns %.1f radians a second" % [kind, swing])
		var pad := Camera.ground(Pads.spot(set.home, 0), Aloft.DECK)
		_check(craft.at.distance_to(pad) < 0.02, "The %s stands %.2f m beside its pad" % [kind, craft.at.distance_to(pad)])
		_check(absf(angle_difference(craft.yaw, -Pads.heading(set.home))) < 0.02, "The %s doesn't face down the runway" % kind)
		field.free()


## A new aircraft leaves through the hangar door, which is open by then.
func _rollout() -> void:
	var set := _base(1)
	var stage: Stage = set.stage
	stage.open()
	stage.game.player.credits = 9000
	_check(stage.game.player.train(set.home.id, "drone") == "", "Can't order a drone")
	var field := _raise(stage)
	_play(stage, field, TICK)
	var hall = field.estate.find(set.home.id)
	var wide := 0.0
	var craft
	for i in 60 * 20:
		_play(stage, field, TICK)
		if stage.game.player.aircraft.is_empty():
			continue
		var u: Dictionary = stage.game.player.aircraft[0]
		craft = field.wing.find(u.id)
		_check(craft != null, "A new aircraft isn't drawn") if craft == null else null
		if Terrain.distance(u.pos, Pads.door(set.home)) < 12.0:
			wide = maxf(wide, hall.door)
		if u.flight == "parked":
			break
	_check(wide > 0.5, "It rolled through a door that was %d%% open" % roundi(wide * 100))
	_play(stage, field, 2.0)
	_check(hall.door == 0.0, "The hangar stays open")
	_check(hall.pose.pads == ["ready", ""], "The pads show %s" % [hall.pose.pads])
	field.free()


## Aircraft on their pads cost a glance, until something happens to them.
func _asleep() -> void:
	var set := _base()
	var stage: Stage = set.stage
	for i in 6:
		stage.based(set.home, ["jet", "gunship", "drone"][i % 3], i)
	stage.open()
	var field := _raise(stage)
	_play(stage, field, 1.5)
	_check(field.wing.visited == 0, "%d parked aircraft are posed on every frame" % field.wing.visited)
	var jet: Dictionary = stage.game.player.aircraft[0]
	jet.merge({"arms": 0.0, "cooldown": 6.0}, true)
	_play(stage, field, TICK * 2)
	_check(field.wing.visited == 1, "%d aircraft are posed while one is armed" % field.wing.visited)
	var craft = field.wing.find(jet.id)
	_check(absf(craft.arms - 0.5) < 0.05, "A jet that is half armed shows %.2f" % craft.arms)
	_check(field.estate.find(set.home.id).pose.pads[0] == "arming", "Its pad doesn't say that it is armed")
	field.free()


## Somebody else's aircraft are there as long as the player sees them, and not longer.
func _fog() -> void:
	var set := _base(3, "rival")
	var stage: Stage = set.stage
	var parked := stage.based(set.home, "jet", 0)
	var flies := stage.based(set.home, "gunship", 1, Vector2(300, 100))
	var eyes := stage.unit("player", "scout", -900, 0)
	stage.open()
	var field := _raise(stage)
	_play(stage, field, TICK * 3)
	_check(not field.wing.find(flies.id).stall.inside and not field.wing.find(parked.id).stall.inside, "Aircraft can be seen in the fog")
	eyes.pos = stage.middle + Vector2(120, 160)
	stage.game.player.intel.reset(stage.game.player)
	_play(stage, field, 0.4)
	_check(field.wing.find(flies.id).stall.inside and field.wing.find(parked.id).stall.inside, "Aircraft in plain sight aren't drawn")
	eyes.pos = stage.middle + Vector2(-1500, 0)
	stage.game.player.intel.reset(stage.game.player)
	_play(stage, field, 0.4)
	_check(not field.wing.find(flies.id).stall.inside and not field.wing.find(parked.id).stall.inside, "Aircraft stay in the picture after they are out of sight")
	field.free()


## Guns against aircraft look up at what they shoot.
func _turret() -> void:
	var stage := Stage.new("highland-reach", OPEN)
	stage.put("player", "hq", -1700, 900)
	stage.put("rival", "hq", 1700, 900)
	stage.put("player", "power", -600, 0, 3)
	var guns := [stage.put("player", "flak", 0, 0, 3), stage.put("player", "skyguard", -200, 100, 2)]
	var prey := stage.craft("rival", "drone", 250, 0, {"hp": 9000, "max_hp": 9000})
	stage.open(true)
	var field := _raise(stage)
	_play(stage, field, 1.0)
	for gun: Dictionary in guns:
		var actor = field.estate.find(gun.id)
		_check(actor.raise != INF, "The %s never shot" % gun.kind)
		var at: Vector3 = field.estate.muzzle(actor, field.wing.find(prey.id).at)
		_check(at.y > 0.3 and at.distance_to(actor.node.position) < 1.2, "The muzzle of the %s is at %s" % [gun.kind, at - actor.node.position])
		_check(absf(actor.pitch - actor.raise) < 0.15, "The %s aims %.2f high instead of %.2f" % [gun.kind, actor.pitch, actor.raise])
	_check(field.estate.find(guns[1].id).pose.rounds == guns[1].rounds, "The Skyguard shows another number of missiles")
	field.free()


## Six bombs fall, one for each that the game counts, and land where it says.
func _pass() -> void:
	var set := _base(3, "rival")
	var stage: Stage = set.stage
	stage.unit("player", "scout", 500, 0, {"sight": 1500.0})
	var goal := stage.middle + Vector2(700, 0)
	var u := stage.based(set.home, "jet", 0, Vector2(150, 0), {"run": {"from": goal - Vector2(500, 0), "to": goal, "dropped": 0}, "angle": 0.0})
	u.order = {"type": "strike", "target": 0, "pos": goal}
	stage.open(true)
	var field := _raise(stage)
	field._camera.center = goal
	var most := 0
	var shots := []
	var shares := []
	for i in 90:
		shots.append_array(_play(stage, field, TICK).filter(func(event: Dictionary) -> bool: return event.type == "shot" and event.kind == "bomb"))
		most = maxi(most, field.fire._bodies.busy())
		shares.append(field.wing.find(u.id).arms)
	_check(shots.size() == 6, "The game dropped %d bombs" % shots.size())
	_check(most >= 3 and most <= 6, "%d bombs were in the air at once" % most)
	_check(shares[0] == 1.0 and shares[-1] < 0.1, "The racks went from %.1f to %.1f" % [shares[0], shares[-1]])
	for i in range(1, shares.size()):
		_check(shares[i] <= shares[i - 1] + 0.1, "A bomb came back to its rack") if shares[i] > shares[i - 1] + 0.1 else null
	_play(stage, field, 1.0)
	_check(field.fire._bodies.busy() == 0, "%d bombs never landed" % field.fire._bodies.busy())
	field.free()


## Missiles fly from the rail to their target, also in a game that was just loaded.
func _missiles() -> void:
	var stage := Stage.new("highland-reach", OPEN)
	stage.put("player", "hq", -1700, 900)
	stage.put("rival", "hq", 1700, 900)
	stage.put("player", "power", -600, 0, 3)
	var gun := stage.put("player", "skyguard", 0, 0, 2)
	var prey := stage.craft("rival", "gunship", 760, 0, {"hp": 9000, "max_hp": 9000})
	prey.left = 3000
	stage.unit("player", "scout", 500, 0, {"sight": 1500.0})
	stage.open(true)
	var field := _raise(stage)
	var launched := 0
	var gaps := []
	var last := {}
	for i in 90:
		launched += _play(stage, field, TICK).filter(func(event: Dictionary) -> bool: return event.type == "shot" and event.kind == "skyguard").size()
		var flying: int = stage.game.shots.filter(func(shot: Dictionary) -> bool: return shot.has("homing")).size()
		_check(field.fire._hunters.size() == flying, "%d missiles are drawn and %d are flying" % [field.fire._hunters.size(), flying]) if field.fire._hunters.size() != flying else null
		for hunter in field.fire._hunters:
			if last.has(hunter):
				gaps.append(hunter.at.distance_to(last[hunter]) / TICK)
			last[hunter] = hunter.at
	_check(launched >= 2, "The Skyguard launched %d missiles" % launched)
	_check(not gaps.is_empty() and gaps.max() < 40.0, "A missile jumps at %.0f metres a second" % (gaps.max() if gaps else 0.0))
	while field.fire._hunters.is_empty():
		_play(stage, field, TICK)
	_play(stage, field, 0.2)
	var at: Vector3 = field.fire._hunters[0].at
	field.free()
	# The same game in a new field, as after loading.
	field = _raise(stage)
	_play(stage, field, TICK)
	_check(not field.fire._hunters.is_empty() and field.fire._hunters[0].at.distance_to(at) < 1.3, "A loaded game starts its missiles over")
	# It has nothing to hunt any more.
	stage.game.remove(prey)
	_play(stage, field, 0.1)
	_check(field.fire._hunters.is_empty(), "Missiles go on after nobody")
	field.free()
	_check(gun.hp > 0, "")


## Shot down it burns, falls and leaves a wreck where it hits the ground.
func _shot_down() -> void:
	for kind: String in ["drone", "jet", "gunship"]:
		for owner: String in ["player", "rival"]:
			var set := _base(3, owner)
			var stage: Stage = set.stage
			stage.unit("player", "scout", 300, 200, {"sight": 1500.0})
			var u := stage.based(set.home, kind, 0, Vector2(350, -100))
			u.order = {"type": "guard", "target": 0, "pos": stage.middle + Vector2(900, 0)}
			stage.open(true)
			var field := _raise(stage)
			_play(stage, field, 0.3)
			var craft = field.wing.find(u.id)
			var from: Vector3 = craft.at
			stage.game.Weapon.hit(stage.game, u, 9999, 0)
			stage.game.Weapon.resolve(stage.game)
			_play(stage, field, TICK)
			_check(field.wing.find(u.id) == null and field.wing.falling() == 1, "A %s is gone without a trace" % kind)
			var lowest := from.y
			for i in 90:
				_play(stage, field, TICK)
				_check(craft.at.y <= lowest + 0.05, "A falling %s goes up" % kind) if craft.at.y > lowest + 0.05 else null
				lowest = minf(lowest, craft.at.y)
			_check(field.wing.falling() == 0 and field.estate.wear.census().wrecks == 1, "The %s left no wreck" % kind)
			_check(Vector2(craft.at.x - from.x, craft.at.z - from.z).length() < 6.0 and craft.at.y < 0.1, "The wreck of the %s is at %s, %s" % [kind, craft.at, from])
			_play(stage, field, 17.0)
			_check(field.estate.wear.census().wrecks == 0 and not craft.stall.inside, "The wreck of the %s never goes" % kind)
			field.free()


## Out of fuel it glides down whole, lies there and sinks.
func _dry() -> void:
	var set := _base()
	var stage: Stage = set.stage
	var u := stage.craft("player", "gunship", 400, 0, {"flight": "circling", "left": 20})
	stage.game.remove(set.home)
	stage.open()
	var field := _raise(stage)
	_play(stage, field, TICK * 2)
	var craft = field.wing.find(u.id)
	var seen := _play(stage, field, 1.0)
	_check(seen.any(func(event: Dictionary) -> bool: return event.type == "destroy" and event.get("why", "") == "fuel"), "It never ran dry")
	_check(field.wing.falling() == 1 and craft.at.y > 0.5, "A dry Gunship drops like a stone")
	_play(stage, field, 3.0)
	_check(craft.stall.inside and craft.at.y < 0.1 and field.estate.wear.census().wrecks == 0, "A dry Gunship doesn't lie where it landed")
	_play(stage, field, 14.0)
	_check(field.wing.falling() == 0 and not craft.stall.inside, "A dry Gunship lies there forever")
	field.free()


## Both sides in their own paint, and every kind in one call with its own shadow.
func _sides() -> void:
	var stage := Stage.new("highland-reach", OPEN)
	stage.unit("player", "scout", 0, 0, {"sight": 1500.0})
	for i in 24:
		stage.craft("player" if i % 2 else "rival", ["drone", "jet", "gunship"][i % 3], -600 + (i % 8) * 160, -200 + (i / 8) * 180)
	stage.open()
	var field := _raise(stage)
	_play(stage, field, TICK * 3)
	_check(field.wing.herd.count() == 9 and field.wing.herd.rows() == 48, "24 aircraft take %d calls and %d rows" % [field.wing.herd.count(), field.wing.herd.rows()])
	for pen in field.wing.herd._pens.values():
		_check(pen.node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "An aircraft casts a second shadow")
	field.free()


## With the clock stopped nothing moves, whatever the camera does.
func _still() -> void:
	var set := _base()
	var stage: Stage = set.stage
	for i in 3:
		stage.based(set.home, ["jet", "gunship", "drone"][i], i, Vector2(-200 + i * 200, -200))
	stage.open()
	var field := _raise(stage)
	_play(stage, field, 1.0)
	var poses := func() -> Array: return field.wing._roster.map(func(craft) -> Array: return [craft.at, craft.stall.poses[0], craft.stall.motion])
	var before: Array = poses.call()
	for i in 20:
		field._camera.center.x += 3.0
		field.present(Marks.blank(), [], 0.0)
	_check(poses.call() == before, "Aircraft move while the game is paused")
	field.free()


## Sixty in the air and twenty guns that shoot at them, and nothing left of it after.
func _many() -> void:
	var stage := Stage.new("highland-reach", OPEN)
	stage.put("player", "hq", -1700, 900)
	stage.put("rival", "hq", 1700, 900)
	for s in 2:
		var owner: String = ["player", "rival"][s]
		for i in 6:
			stage.put(owner, "power", (-1 if s == 0 else 1) * (1000 + (i % 2) * 230), -600 + (i / 2) * 200, 3)
		for i in 10:
			stage.put(owner, "skyguard" if i % 3 == 0 else "flak", (-1 if s == 0 else 1) * (300 + (i % 2) * 200), -500 + (i / 2) * 240, 2)
		for i in 30:
			var u := stage.craft(owner, ["jet", "gunship", "drone"][i % 3], (-1 if s == 0 else 1) * (150 + (i % 6) * 90), -480 + (i / 6) * 220)
			u.merge({"flight": "circling", "left": 3000 + i, "post": u.pos}, true)
	stage.explore("player")
	stage.open(true)
	var field := _raise(stage)
	_play(stage, field, 12.0)
	_check(stage.game.units.size() < 60, "Nobody was shot down")
	for u: Dictionary in stage.game.units.duplicate():
		stage.game.remove(u)
	for b: Dictionary in stage.game.structures.duplicate():
		if b.kind != "hq":
			stage.game.remove(b)
	stage.game.ruins.clear()
	_play(stage, field, 22.0)
	_check(field.fire.count() == 0 and field.wing.herd.rows() == 0 and field.estate.wear.air.count() == 0,
		"Left over: %d rounds, %d rows, %d puffs" % [field.fire.count(), field.wing.herd.rows(), field.estate.wear.air.count()])
	field.free()


## The marks of sixty aircraft stay a handful of calls, whoever is selected.
func _marks() -> void:
	var stage := Stage.new("highland-reach", OPEN)
	stage.put("player", "hq", -1700, 900)
	stage.put("rival", "hq", 1700, 900)
	stage.scramble(60)
	stage.explore("player")
	stage.open(true)
	var field := _raise(stage)
	field._camera.zoom = 0.97
	var all := Marks.blank()
	all.selected = stage.game.player.aircraft.map(func(u: Dictionary) -> int: return u.id)
	for view: Dictionary in [Marks.blank(), all]:
		var most := 0
		for i in 12:
			stage.game.update(TICK)
			var events: Array = stage.game.events.duplicate()
			stage.game.events.clear()
			field.present(view, events, TICK)
			field.marks.queue_redraw()
			await process_frame
			most = maxi(most, field.marks._brush.calls)
		_check(most > 0 and most <= 16, "The marks of sixty aircraft take %d calls" % most)
	field.free()


func _hidden_pad() -> void:
	for owner in ["rival", "player"]:
		var set := _base(3, owner)
		var stage: Stage = set.stage
		var jet := stage.based(set.home, "jet", 0)
		stage.open()
		var field := _raise(stage)
		_play(stage, field, TICK * 3)
		var air = field.estate.wear.air
		for event in ["airborne", "landed"]:
			var before: int = air.count()
			Pads.signal_event(stage.game, jet, event)
			_play(stage, field, TICK)
			_check((air.count() > before) == (owner == "player"), "%s dust at the %s Airfield" % [event, owner])
		field.free()


func _hidden_pass() -> void:
	var set := _base(3, "rival")
	var stage: Stage = set.stage
	var goal := stage.middle + Vector2(700, 0)
	var jet := stage.based(set.home, "jet", 0, Vector2(150, 0), {"run": {"from": goal - Vector2(500, 0), "to": goal, "dropped": 0}, "angle": 0.0})
	jet.order = {"type": "strike", "target": 0, "pos": goal}
	stage.open(true)
	var field := _raise(stage)
	field._camera.center = goal
	var most := 0
	var bombs := 0
	for i in 90:
		for event in _play(stage, field, TICK):
			if event.type == "shot" and event.kind == "bomb":
				bombs += 1
		most = maxi(most, field.fire._bodies.busy())
	_check(bombs == 6 and not stage.game.sees(goal), "A bombing run outside sight")
	_check(most == 0, "%d bombs give away an unseen jet" % most)
	field.free()


func _lost_target() -> void:
	var set := _base()
	var stage: Stage = set.stage
	var drone := stage.based(set.home, "drone", 0, Vector2.ZERO)
	var tank := stage.unit("rival", "tank", 1300, 0)
	var eyes := stage.unit("player", "scout", 1300, 120)
	stage.open(true)
	var field := _raise(stage)
	var g := stage.game
	_check(g.player.attack([drone.id], tank.id) == "", "Follow the visible tank")
	var last: Vector2 = tank.pos
	eyes.pos = stage.middle
	tank.pos += Vector2(300, 0)
	g.player.intel.reset(g.player)
	_play(stage, field, TICK * 3)
	_check(not g.sees(tank.pos) and drone.order.target == tank.id, "Pursue the tank after losing sight")
	var ends := {}
	field.marks._flight(drone, true, ends)
	var end: Array = ends.values()[0]
	_check(end[0] == last and end[2].is_empty(), "An attack marker follows the hidden tank past its last known position")
	field.free()


func _vanish() -> void:
	var set := _base(3, "rival")
	var stage: Stage = set.stage
	var jet := stage.based(set.home, "jet", 0, Vector2(350, 0))
	var scout := stage.unit("player", "scout", 350, 100)
	stage.open(true)
	var field := _raise(stage)
	var g := stage.game
	g.rival.move([jet.id], stage.middle + Vector2(1200, 0))
	_play(stage, field, 0.2)
	var craft = field.wing.find(jet.id)
	_check(craft.steady and craft.stall.inside, "The scout sees a cruising jet")
	var leaks := 0
	for i in 8:
		scout.pos = stage.middle + (Vector2(-1400, 0) if i % 2 == 0 else Vector2(350, 100))
		g.player.intel.reset(g.player)
		_play(stage, field, TICK)
		if craft.stall.inside and not g.sees(jet.pos):
			leaks += 1
	_check(leaks == 0, "The jet keeps flying in the fog on %d frames" % leaks)
	scout.pos = stage.middle + Vector2(-1400, 0)
	g.player.intel.reset(g.player)
	g.refresh(g.player, true)
	g.Weapon.hit(g, jet, 9999, 0)
	g.Weapon.resolve(g)
	_play(stage, field, TICK)
	_check(not g.sees(jet.pos) and field.wing.falling() == 0, "A crash gives away the jet after the scout leaves")
	field.free()


func _hidden_missile() -> void:
	const Missiles = preload("res://game/skirmish/jobs/anti_air.gd")
	var stage := Stage.new("highland-reach", OPEN)
	stage.put("player", "hq", -1700, 900)
	stage.put("rival", "hq", 1700, 900)
	var far := stage.put("rival", "skyguard", 1800, 0)
	var hidden := stage.craft("rival", "jet", 2200, 0)
	var gun := stage.put("player", "skyguard", 0, 0)
	var target := stage.craft("rival", "drone", 300, 0)
	stage.open(true)
	var field := _raise(stage)
	var g := stage.game
	field.present(Marks.blank(), [], 0.0)
	# A gun turned against its own side fires in the fog before our gun fires.
	Missiles.fire(g, far, hidden, far.stats, {})
	Missiles.fire(g, gun, target, gun.stats, {})
	field.present(Marks.blank(), g.events, 0.0)
	var flying: Array = field.fire._hunters.duplicate()
	_check(flying.size() == 1 and flying[0].shot.homing == target.id, "Only our missile is in sight")
	field.present(Marks.blank(), [], 0.0)
	_check(field.fire._hunters == flying, "An unseen launch detonated and replaced a visible missile while paused")
	var scout := stage.unit("player", "scout", 1800, 150)
	g.player.intel.reset(g.player)
	g.refresh(g.player, true)
	field.present(Marks.blank(), [], 0.0)
	_check(field.fire._hunters.size() == 2 and field.fire._hunters.back() == flying[0], "Spotting a missile in flight restarted another")
	g.remove(scout)
	g.player.intel.reset(g.player)
	g.refresh(g.player, true)
	field.present(Marks.blank(), [], 0.0)
	_check(field.fire._hunters == flying, "Losing sight of an earlier missile restarted another")
	field.free()


func _leave_match() -> void:
	var set := _base()
	var stage: Stage = set.stage
	var jet := stage.based(set.home, "jet", 0)
	var tank := stage.unit("player", "tank", 300, 0)
	stage.open()
	var field := _raise(stage)
	_play(stage, field, TICK * 3)
	var air: WeakRef = weakref(field.wing.find(jet.id).stall)
	var ground: WeakRef = weakref(field.ranks.find(tank.id).stall)
	_check(air.get_ref().inside and ground.get_ref().inside, "Both units are on the field at the end of the match")
	field.free()
	_check(not air.get_ref(), "The aircraft's drawing rows keep each other alive after the match")
	_check(not ground.get_ref(), "The tank's drawing rows keep each other alive after the match")
