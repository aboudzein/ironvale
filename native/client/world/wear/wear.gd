extends Node3D
## The life of every building on the field, for either side: rising, hurt, being
## mended, dark, falling and gone, and the vehicles that die around them. The
## field scene owns the models and the clock. This node reads the structures the
## simulation describes and never changes them.
##
## Each frame, with `clock` from the mission and only for what the player may see:
##
##   for s in game.structures:            # your model stands at s.level, or at
##       var t = wear.building(s, model, clock, pose)     # level 1 while not ready
##       Library.animate(model, t, pose)  # t stops with the power and on a site
##   for r in game.ruins:
##       wear.ruin(r, clock, model)       # hand over the fallen model the first
##                                        # time. Later calls ignore it. After
##                                        # loading, make one if not wear.buried(id)
##   for a vehicle lost in sight:
##       wear.wreck(id, model, radius, clock)             # takes the model too
##   for a squad lost in sight:
##       wear.puff(model.position, clock)
##   wear.blasts(side.craters(), clock)   # before the ruins. Missiles and reactors
##   lens.position += wear.tremor(clock, camera.center, span)    # after the camera
##   wear.present(clock)                  # last. It clears what was not named
##
## A building that looks the same as last frame need not be named again. Say so with
## hold(id) after naming it, and ask settled(id) whether smoke, a flicker or a crew
## still needs the clock. release(id) lets it go. While it is held, time(id, clock)
## is what building() would have returned.
##
## Anything else you stop naming leaves at once, so fog needs no extra call. Something
## seen for the first time shows its current state without the change that led to
## it. A healthy building costs one lookup and owns nothing here.
##
## Reads from a structure: id, kind, level, radius, hp, max_hp, ready, work,
## raising, on, powered, mending, style. From a ruin: id, kind, level, radius,
## pos, angle, at, owner, and style if it is there.
const Air = preload("air.gd")
const Blast = preload("blast.gd")
const Coat = preload("res://client/models/coat.gd")
const Library = preload("res://client/models/library.gd")
const Camera = preload("res://client/input/camera.gd")
const Survey = preload("survey.gd")
const Terrain = preload("res://game/terrain.gd")
const Site = preload("site.gd")
const Damage = preload("damage.gd")
const Power = preload("power.gd")
const Ruin = preload("ruin.gd")
const Wreck = preload("wreck.gd")
const CINDER := "cinder"
## Footprints up to this many map units get the version made for long walls.
const LIGHT := 40.0
const SOUND := 0.94
const WRECKS := 24
## Somebody who doesn't want the picture to shake turns this on.
static var still := false

var air := Air.new()
var _records := {}
var _ruins := {}
var _wrecks: Array[Wreck] = []
# Every crater this side knows, and what still burns in the recent ones.
var _craters := []
var _burning := {}
# The frame in which each building was last named, and how far its machinery
# lags behind the clock after the power cuts it has been through.
var _met := {}
var _lag := {}
var _held := {}
var _sweep := 0.0
var _frame := 0


class Record:
	var model: Node3D
	var coat: Coat
	var seen: Dictionary
	var next: Node3D
	var next_coat: Coat
	var site: Site
	var raising := 0
	var damage: Damage
	var power: Power
	var work := -1.0
	var moved := -INF
	var named := 0


func _init() -> void:
	name = "Wear"
	air.name = "Air"
	add_child(air)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		# Pieces that were never put up still hold on to their show.
		for id: int in _burning:
			_burning[id].steps.clear()


## Show one building and return the time its machinery should run on. `pose` is
## the state you give Library.animate. It shapes the next level of a wall.
## `cut` says that its current was taken from outside, whatever its record says.
func building(s: Dictionary, model: Node3D, clock: float, pose := {}, cut := false) -> float:
	var id: int = s.id
	var fresh: bool = _met.get(id, -9) < _frame - 1 and not _held.has(id)
	_met[id] = _frame
	var light: bool = s.radius <= LIGHT
	var health: float = float(s.hp) / s.max_hp
	var lit: bool = not s.ready or (s.on and s.powered and not cut) or s.kind == "wall"
	var record: Record = _records.get(id)
	if record == null:
		if lit and s.raising == 0 and health >= SOUND and not s.mending:
			return clock - _lag.get(id, 0.0)
		record = Record.new()
		_records[id] = record
	record.named = _frame
	if record.model != model:
		_dress(record, s, model, light)
	var since := -INF if fresh else clock
	var ceiling := INF
	if s.raising > 0:
		_raise(record, s, light, pose)
		# Work that stood still for a moment means nobody is on the site.
		if s.work != record.work:
			if record.work >= 0.0:
				record.moved = clock
			record.work = s.work
		record.site.show_work(s.work, clock - record.moved < 0.35, clock)
		if s.raising == 1:
			ceiling = record.site.clad
			_lag[id] = clock
			# Nothing stands there yet to shade the ground.
			var contact := model.get_node_or_null("Contact") as Node3D
			if contact and light:
				contact.visible = s.work > 0.34
	elif record.site:
		_finish(record, clock)
	if health < SOUND or s.mending:
		if not record.damage:
			record.damage = Damage.new(air, record.seen, _place(model, record.seen), s.radius / Camera.UNITS, light)
		record.damage.present(health, s.mending, ceiling, clock, since)
	elif record.damage:
		record.damage.release(clock)
		record.damage = null
	if not lit and not record.power:
		record.power = Power.new()
		record.power.time = clock - _lag.get(id, 0.0)
		record.power.begin(not fresh, clock)
	var dark := 0.0
	if record.power:
		record.power.present(lit, clock)
		dark = record.power.dark
		_lag[id] = clock - record.power.time
		if record.power.idle:
			record.power = null
	var soot := record.damage.soot if record.damage else 0.0
	var embers := record.damage.embers if record.damage else 0.0
	record.coat.wear(soot, 0.0, dark, embers)
	record.coat.cool(1.0 - dark * 0.9)
	if record.next_coat:
		record.next_coat.wear(soot * 0.5, 0.0, dark)
	if not record.site and not record.damage and not record.power:
		record.coat.off()
		_records.erase(id)
	return clock - _lag.get(id, 0.0)


## Keep a building as it is until it is named again or released.
func hold(id: int) -> void:
	_held[id] = true


func release(id: int) -> void:
	# Whoever names it on this same frame carries on from here.
	if _held.erase(id):
		_met[id] = _frame - 1


func settled(id: int, clock: float) -> bool:
	var record: Record = _records.get(id)
	return record == null or ((record.site == null or clock - record.moved > 0.4) and (record.power == null or record.power.settled(clock)))


func time(id: int, clock: float) -> float:
	return clock - _lag.get(id, 0.0)


# The building's own frame, front along +Z, in the world.
static func _place(model: Node3D, seen: Dictionary) -> Transform3D:
	return Transform3D(model.transform.basis * seen.facing, model.position)


func _dress(record: Record, s: Dictionary, model: Node3D, light: bool) -> void:
	if record.coat:
		_drop(record)
	record.model = model
	record.seen = Survey.of(model, s.kind, s.level, s.style, s.radius / Camera.UNITS, light)
	record.coat = _coat(model, record.seen, s.style, light)


static func _coat(model: Node3D, seen: Dictionary, style: String, light: bool) -> Coat:
	return Coat.new(model, seen.top * 1.6 if light else minf(seen.top * 0.8, 0.9), style == CINDER, 9.0 if light else 7.5)


func _raise(record: Record, s: Dictionary, light: bool, pose: Dictionary) -> void:
	if record.site and record.raising == s.raising:
		return
	if record.site:
		_finish(record, 0.0)
	record.raising = s.raising
	record.site = Site.new()
	add_child(record.site)
	var seen := record.seen
	var coat := record.coat
	if s.raising > 1:
		var state := pose.duplicate()
		state.working = false
		record.next = Library.structure(s.kind, s.raising, s.style)
		record.next.name = "Next"
		record.next.transform = record.model.transform
		Library.animate(record.next, 0.0, state)
		add_child(record.next)
		seen = Survey.of(record.next, s.kind, s.raising, s.style, s.radius / Camera.UNITS, light)
		coat = _coat(record.next, seen, s.style, light)
		record.next_coat = coat
	record.site.transform = _place(record.model, seen)
	record.site.setup(air, seen, coat, record.coat if s.raising > 1 else null, s.style == CINDER, light, s.id)


func _finish(record: Record, clock: float) -> void:
	record.site.release(clock)
	record.site.free()
	record.site = null
	record.work = -1.0
	if record.next:
		record.next.free()
		record.next = null
		record.next_coat = null
	record.coat.rise(Coat.WHOLE)
	record.coat.strip(false)


func _drop(record: Record) -> void:
	if record.site:
		_finish(record, -INF)
	if record.damage:
		record.damage.drop()
		record.damage = null
	record.coat.off()


## Whether a ruin already has its model. Ask before building one for it.
func buried(id: int) -> bool:
	return _ruins.has(id)


## Show the remains of a building. The first call may hand over the model that
## stood there, and a half-built one then falls as it was. Without it, a whole
## building is made from the entry, and a wall without its neighbours. `stood` says that
## the player has seen it standing until now.
func ruin(entry: Dictionary, clock: float, model: Node3D = null, stood := false) -> void:
	if _ruins.has(entry.id):
		_ruins[entry.id][1] = _frame
		_ruins[entry.id][0].present(clock)
		return
	var style: String = entry.get("style", CINDER if entry.owner == "rival" else "vale")
	var light: bool = entry.radius <= LIGHT
	var radius: float = entry.radius / Camera.UNITS
	var record: Record = _records.get(entry.id)
	if record:
		_records.erase(entry.id)
		var reached := Vector3(Coat.WHOLE, Coat.WHOLE, Coat.WHOLE)
		if record.site and record.raising == 1:
			reached = Site.reach(record.work, record.seen.top, light)
		_drop(record)
		if model == record.model:
			entry = entry.merged({"reached": reached})
	if not model:
		model = Library.structure(entry.kind, entry.level, style)
		model.position = Camera.ground(entry.pos)
		if model.has_meta("file"):
			model.rotation.y = Library.heading(entry.kind, entry.get("angle", 0.0))
	elif model.get_parent():
		model.get_parent().remove_child(model)
	var heap := Ruin.new()
	add_child(heap)
	heap.add_child(model)
	var seen := Survey.of(model, entry.kind, entry.level, style, radius, light)
	var coat := _coat(model, seen, style, light)
	if entry.has("reached"):
		coat.rise(entry.reached.x, entry.reached.y, entry.reached.z)
	elif entry.get("work", 1.0) < 1.0:
		var reached := Site.reach(entry.work, seen.top, light)
		coat.rise(reached.x, reached.y, reached.z)
	var blast := _struck(entry)
	entry = entry.merged({"style": style})
	if not blast.is_empty():
		# It stands until the wave is there. When many fall at once the field brings them
		# one by one, and the last of them begin from where they are, not half way down.
		var reached: float = entry.at + Blast.wave(blast, entry.pos)
		entry.fell = entry.at
		entry.at = reached if not stood or clock - reached < 0.1 else minf(clock, reached + 1.2)
		entry.swept = not light
	heap.setup(air, entry, model, seen, coat, radius, light, clock)
	heap.present(clock)
	_ruins[entry.id] = [heap, _frame]


## The places where a missile has hit or a reactor has burst, as the side's craters()
## tells them. Each plays once, and a loaded game shows the rest of it.
func blasts(craters: Array, clock: float) -> void:
	_craters = craters
	for crater: Dictionary in craters:
		var show: Dictionary = _burning.get(crater.id, {})
		if show.is_empty():
			if clock - crater.at >= Blast.FROTH:
				continue
			show = Blast.play(crater, clock)
			_burning[crater.id] = show
		elif show.domes != crater.domes.size():
			# A shield held there, and the player has just found out.
			Blast.spare(air, crater, show)
		if not show.steps.is_empty():
			Blast.go_on(air, show, clock)


## When the wave of a big blast gets to a place where something was hit at `at`, or `at`
## itself if it was nothing of that kind. `slack` is for news that may be a few ticks old.
func arrival(pos: Vector2, radius: float, at: float, slack := 0.01) -> float:
	var blast := _struck({"pos": pos, "radius": radius, "at": at}, slack)
	return at if blast.is_empty() else blast.at + Blast.wave(blast, pos)


## How far the picture jumps when one of them goes off near the view, in metres. `span` is
## half of what the view shows, in map units.
func tremor(clock: float, center: Vector2, span: float) -> Vector3:
	var jolt := Vector3.ZERO
	if not still:
		for crater: Dictionary in _craters:
			jolt += Blast.shake(crater, clock, center, span)
	return jolt


# The blast that brought a building down, if it was one of the two. The rules settle all
# of it in one tick, so the time alone says it.
func _struck(entry: Dictionary, slack := 0.01) -> Dictionary:
	for crater: Dictionary in _craters:
		if absf(entry.at - crater.at) < slack and Terrain.distance(entry.pos, crater.pos) <= crater.reach + entry.radius:
			return crater
	return {}


## A vehicle dies where its model stands. `radius` is in map units.
func wreck(id: int, model: Node3D, radius: float, clock: float, style := "vale") -> void:
	if model.get_parent():
		model.get_parent().remove_child(model)
	if _wrecks.size() >= WRECKS:
		_clear(_wrecks.pop_front())
	var hull := Wreck.new()
	add_child(hull)
	hull.add_child(model)
	hull.setup(air, model, radius / Camera.UNITS, style == CINDER, clock, id)
	hull.present(clock)
	_wrecks.append(hull)


## A squad needs no more than this. Its figures fall by themselves.
func puff(at: Vector3, clock: float) -> void:
	air.burst("puff", at + Vector3(0, 0.03, 0), clock, 1.0, at.x + at.z)


func _clear(remains: Node3D) -> void:
	remains.release()
	remains.free()


## Call once, after everything in sight has been named.
func present(clock: float) -> void:
	# Healthy buildings keep clocks too. Retire missing ones in batches.
	if clock >= _sweep:
		_sweep = clock + 5.0
		for id in _met.keys():
			if _met[id] != _frame and not _held.has(id):
				_met.erase(id)
				_lag.erase(id)
	for id: int in _records.keys():
		if _records[id].named != _frame and not _held.has(id):
			_drop(_records[id])
			_records.erase(id)
	for id: int in _ruins.keys():
		if _ruins[id][1] != _frame:
			_clear(_ruins[id][0])
			_ruins.erase(id)
	for i in range(_wrecks.size() - 1, -1, -1):
		if not _wrecks[i].present(clock):
			_clear(_wrecks[i])
			_wrecks.remove_at(i)
	for id: int in _burning:
		var fires: Array = _burning[id].fires
		for i in range(fires.size() - 1, -1, -1):
			if clock > fires[i].until + 4.0:
				air.drop(fires[i])
				fires.remove_at(i)
	air.advance(clock)
	Coat.breathe(clock)
	_frame += 1


## Build the shared meshes of one building ahead of time, so its first site, fire
## or collapse does not hold up the picture. This takes 20 to 60 ms, most of it
## for the model itself. Call it for one building a frame while the map loads.
func prepare(kind: String, level: int, style: String, radius: float) -> void:
	var light := radius <= LIGHT
	var rust := style == CINDER
	var model := Library.structure(kind, level, style)
	var seen := Survey.of(model, kind, level, style, radius / Camera.UNITS, light)
	var coat := _coat(model, seen, style, light)
	var site := Site.new()
	site.setup(air, seen, coat, null if level == 1 else coat, rust, light, 0)
	site.free()
	for variant in 3:
		Ruin.rubble(seen, radius / Camera.UNITS, rust, light, variant).free()
	model.free()


## For tests and timings.
func census() -> Dictionary:
	return {"worn": _records.size(), "ruins": _ruins.size(), "wrecks": _wrecks.size(), "puffs": air.count(),
		"nodes": find_children("*", "", true, false).size()}
