extends RefCounted
const Dock = preload("jobs/dock.gd")
const Sea = preload("jobs/sea.gd")
const Flight = preload("jobs/flight.gd")
const Pads = preload("jobs/pads.gd")
## A match owns all authoritative state. Arrays and the id index reference
## the same records. Appending and erasing preserve permanent id order.
const Rules = preload("res://game/rules.gd")
const Buildings = preload("res://game/catalogs/structures.gd")
const Units = preload("res://game/catalogs/units.gd")
const Targets = preload("field.gd")
const Terrain = preload("res://game/terrain.gd")
const Faction = preload("side.gd")
const Start = preload("start.gd")
const Builders = preload("jobs/builders.gd")
const Power = preload("jobs/power.gd")
const Wall = preload("jobs/wall.gd")
const Refit = preload("refit.gd")
const Hack = preload("jobs/hack.gd")
const Research = preload("jobs/research.gd")
const Capture = preload("capture.gd")
const Mend = preload("jobs/mend.gd")
const Garrison = preload("jobs/garrison.gd")
const Weapon = preload("jobs/weapon.gd")
const Shield = preload("jobs/shield.gd")
const Income = preload("jobs/income.gd")
const Truck = preload("jobs/truck.gd")
const Produce = preload("jobs/produce.gd")
const Recover = preload("jobs/recover.gd")
const Routes = preload("routes.gd")
const Movement = preload("movement.gd")
const Gate = preload("jobs/gate.gd")
const TICK := Rules.TICK

var mode := "skirmish"
var phase := "prep"
var tick := 0
var time := 0.0
var config := {"seed": 1, "rival_size": "medium", "style": "armor", "outpost": true}
var rng := RandomNumberGenerator.new()
var deployment_error := ""
var player := Faction.new(self, "player", "Vale Command")
var rival := Faction.new(self, "rival", "Cinder Union")
var sides := [player, rival]
var structures := []
var gate_walls := {}
var units := []
var trucks := []
var hackers := []
var intrusions := {}
var breach_rows := {}
var periods := {}
var syncing := false
var ruins := []
var shots := []
var strategic := preload("jobs/strategic.gd").new()
var shooters := []
var dead := []
var war_ticks := 0
var claimed := []
var outposts: Array = player.outposts
var events := []
var intel := player.intel
var scouted := player.scouted
var layout_revision := 0
var fleet := Truck.new()
var _planners := {}
var _channel: Routes
var _charted := []
var _chart_revision := -1
var _lands := {}
var _assaults := {}
var _bank := 0.0
var _next_id := 1
var _records := {}
var _alerts := []


func _init(options := {}, site := Rules.IDLE, restoring := false) -> void:
	config.merge(options, true)
	rng.seed = config.seed
	if restoring:
		return
	site = options.get("site", site)
	if site == Rules.IDLE and not config.outpost:
		site = Terrain.current.starts[0] if Terrain.current.starts else Terrain.START[0]
	config.outpost = site == Rules.IDLE
	deployment_error = Start.setup(self, site, config.get("turn", 0.0))
	if deployment_error == "":
		for s in sides:
			refresh(s, true)
		prepare_routes()
		fleet.discover(self)
		fleet.plan(self)
		_observe()


# A rebuilt match gets the same grids from its layout. No cached search
# results or mutable AStar state belong in a checkpoint.
func prepare_routes() -> void:
	if Terrain.coastal:
		charted_sea()
		for kind in Units.ids("shipyard"):
			planner(player.id, Units.spec(kind).radius, 0, true)
	for s in sides:
		for radius in [26.0, 40.0, 30.0]:
			planner(s.id, radius)
			if radius != 30.0: # Trucks never assault.
				assault_planner(s.id, radius, 0)


## The slip preview must not borrow the navy's knowledge of the far bank.
## Scouting a new building can change this chart without changing the layout.
func charted_sea() -> Routes:
	if not _channel:
		_channel = Routes.new([], Units.spec("frigate").radius, "", true)
		_channel.prepare()
	var known := player.scouted.keys()
	if _chart_revision != layout_revision or known != _charted:
		_chart_revision = layout_revision
		_charted = known
		_channel.set_obstacles(player.buildings + player.scouted.values(), player.id)
	return _channel


## The land around what the player has built and found, with `planned` sites as if they
## stood. A preview must not tell of anything else.
func charted_land(radius: float, planned := []) -> Routes:
	if not _lands.has(radius):
		_lands[radius] = {"routes": Routes.new([], radius), "key": []}
		_lands[radius].routes.prepare()
	var key := [layout_revision, player.scouted.keys(), planned]
	if _lands[radius].key != key:
		_lands[radius].key = key
		_lands[radius].routes.set_obstacles(player.buildings + player.scouted.values() + planned, player.id)
	return _lands[radius].routes


func assault_planner(owner: String, radius: float, ignore: int) -> Routes:
	var key := Vector2(radius, 0 if owner == "player" else 1)
	if not _assaults.has(key):
		var fresh := Routes.new([], radius)
		fresh._prepare_grid()
		_assaults[key] = fresh
	var routes: Routes = _assaults[key]
	routes.assault_mask(self, owner, ignore)
	return routes


func planner(owner: String, radius: float, ignore := 0, sea := false) -> Routes:
	# Ships use the same obstacles for both sides. A submarine and a tank
	# share a radius, so water needs its own key in both route caches.
	var key := Vector2(radius, 2 if sea else (0 if owner == "player" else 1))
	if not _planners.has(key):
		var routes := Routes.new([], radius, "", sea)
		routes.prepare()
		_planners[key] = routes
	var routes: Routes = _planners[key]
	routes.configure(self, owner, ignore)
	return routes


func side(owner: String) -> Faction:
	return player if owner == "player" else rival


func enemy(owner: String) -> Faction:
	return rival if owner == "player" else player


func sees(pos: Vector2) -> bool:
	return player.sees(pos)


func shows(record: Dictionary) -> bool:
	return player.shows(record)


func detected(pos: Vector2) -> bool:
	return player.detected(pos)


func find(id: int) -> Dictionary:
	return _records.get(id, {})


func finished() -> bool:
	return phase == "won" or phase == "lost" or deployment_error != ""


func event(s: Faction, type: String, data := {}) -> void:
	data.type = type
	data.side = s.id
	events.append(data)


func describe(record: Dictionary) -> Dictionary:
	return {"id": record.id, "site": record.id, "pos": record.pos, "kind": record.kind, "level": record.level}


func alert(kind: String, record: Dictionary) -> void:
	for a in _alerts:
		if a.kind == kind and a.owner == record.owner and Terrain.distance(a.pos, record.pos) <= 600:
			return
	_alerts.append({"owner": record.owner, "kind": kind, "pos": record.pos, "until": tick + 480})
	event(side(record.owner), "alert", {"kind": kind, "pos": record.pos, "id": record.id})


func register(s: Faction, record: Dictionary, group: Array, local: Array) -> void:
	record.id = _next_id
	record.owner = s.id
	_records[_next_id] = record
	_next_id += 1
	group.append(record)
	local.append(record)


func structure(s: Faction, kind: String, pos: Vector2, angle := 0.0, ready := true) -> Dictionary:
	var spec := Buildings.spec(kind)
	var stats := Buildings.stats(kind)
	var b := {
		"kind": kind, "pos": pos, "angle": angle, "radius": spec.radius, "armor": spec.get("hull", "building"),
		"level": 1, "hp": stats.health, "max_hp": stats.health, "ready": false,
		"work": 0.0, "raising": 1, "spent": 0, "on": true, "powered": false, "working": false,
		"why": "Under construction", "wait": "", "stats": stats, "jobs": spec.jobs,
		"group": spec.get("group", "production"), "cooldown": 0.0, "charge": 0,
		"queue": [], "progress": [], "garrison": [], "links": [], "open": 0.0,
		"repair_requested": false, "auto_repair": false,
		"rally": Rules.IDLE, "mending": false, "style": "vale" if s == player else "cinder",
		"fort": kind in ["wall", "gate"], "slots": Wall.slots(kind, pos, angle),
		"retry": 0, "truck": 0, "lost": false,
		"breaches": [], "spell": {}, "applied": [], "project": "", "research": 0.0, "finished": [],
		"trade": "hold", "freight": [], "replacements": 0,
	}
	if b.jobs.has("silo"):
		b.clock = stats.build * 60
		b.paid = true
		b.started = false
	if b.jobs.has("scan") or b.jobs.has("bastion"):
		b.ready_in = 0
	if b.jobs.has("intercept"):
		b.ration = false
		b.manual = false
	if stats.has("barrels"):
		b.second = 0
	if b.jobs.has("dock"):
		b.dock = []
	if b.jobs.has("pads"):
		b.pads = []
		b.booked = []
	if stats.has("rounds"):
		b.rounds = 0
	if stats.get("look") == "flak":
		b.bursts = 0
	register(s, b, structures, s.buildings)
	if b.jobs.has("weapon"):
		shooters.append(b)
	if kind == "hq":
		s.hq = b.id
	if b.fort:
		s.forts.append(b)
	else:
		s.size += 1
	if ready:
		finish_site(b)
	elif s.researched:
		Research.building(b, s.researched)
	return b


# Until completion the gate site reserves the old footprints too. Neither
# moving units nor another project can obstruct cancellation.
func reserve_walls(gate: Dictionary, walls: Array) -> void:
	gate_walls[gate.id] = walls
	for wall in walls:
		if wall.pos not in gate.slots:
			gate.slots.append(wall.pos)


func restore_walls(s: Faction, walls: Array) -> void:
	for wall in walls:
		_records[wall.id] = wall
		structures.append(wall)
		s.buildings.append(wall)
		s.forts.append(wall)
	for group in [structures, s.buildings, s.forts]:
		group.sort_custom(func(a, b): return a.id < b.id)


func finish_site(b: Dictionary) -> void:
	if gate_walls.erase(b.id):
		b.slots = Wall.slots(b.kind, b.pos, b.angle)
	b.level = b.raising
	b.spent += Buildings.price(b.kind, b.level)
	b.ready = true
	b.raising = 0
	b.work = 1.0
	var stats := Buildings.stats(b.kind, b.level)
	b.hp += stats.health - b.max_hp
	b.max_hp = stats.health
	b.charge += stats.shield - b.stats.shield if b.level > 1 else stats.shield
	if b.jobs.has("pads"):
		while b.pads.size() < stats.pads:
			b.pads.append(0)
	if b.has("clock") and b.level > 1:
		b.clock = ceili(b.clock * float(stats.build) / b.stats.build)
	if stats.has("rounds") and (b.level == 1 or b.rounds > 0 or b.has("ration")):
		b.rounds += stats.rounds - (b.stats.rounds if b.level > 1 else 0)
	b.stats = stats
	# An upgrade can finish while a slower barrel is still reloading.
	b.cooldown = minf(b.cooldown, stats.get("reload", stats.interval))
	if side(b.owner).researched:
		Research.building(b, side(b.owner).researched)
	while b.progress.size() < stats.get("lines", 0):
		b.progress.append(0.0)
	if b.kind == "hq":
		var v := find(side(b.owner).vanguard)
		if v:
			v.level = b.level
			v.damage = Units.stats("vanguard", b.level).damage


func spawn(s: Faction, kind: String, pos: Vector2, angle := 0.0, restoring := false) -> Dictionary:
	var level: int = find(s.hq).level if kind == "vanguard" else 1
	var u := Units.stats(kind, level)
	u.level = level
	u.merge({
		"kind": kind, "pos": pos, "angle": angle, "aim": angle, "hp": u.health, "max_hp": u.health,
		"moving": false, "path": [], "destination": Rules.IDLE, "post": pos, "inside": 0,
		"order": {"type": "hold", "target": 0, "pos": pos}, "refitting": false, "refit_progress": 0.0,
		"mending": false, "retreating": false, "slow": 0.0, "cooldown": 0.0, "breach": 0,
		"chasing": false, "route_revision": layout_revision,
	}, true)
	if s.researched:
		Research.unit(s, u)
	if u.layer == "ground":
		u.why = ""
	if u.layer == "air":
		Pads.initialize(u)
		s.aircraft.append(u)
	elif u.layer == "sea":
		Sea.initialize(s, u)
	elif u.weapon == "flak":
		u.bursts = 0
	register(s, u, units, s.units)
	if not restoring and "hack" in u.can:
		Hack.create(self, s, 0, u.id)
	if u.damage and u.layer != "air":
		shooters.append(u)
	if kind == "vanguard":
		s.vanguard = u.id
	return u


func remove(record: Dictionary) -> void:
	var s := side(record.owner)
	if hackers:
		Hack.removed(self, record, "It was destroyed" if record.hp <= 0 else "It was removed")
	if record.has("garrison") and record.garrison:
		Garrison.leave(self, s, record, true)
	if record.has("aboard"):
		for id in record.aboard.duplicate():
			var passenger := find(id)
			s.lost[passenger.kind] = s.lost.get(passenger.kind, 0) + 1
			s.orders.lost(passenger)
			remove(passenger)
	if record.has("ready") and record.has("dock") and record.dock:
		Dock.close(self, record)
	if record.get("layer") == "sea":
		Dock.leave(self, record)
	_records.erase(record.id)
	shooters.erase(record)
	if record.has("ready"):
		if record.jobs.has("pads"):
			Pads.evacuate(self, record)
		gate_walls.erase(record.id)
		structures.erase(record)
		s.buildings.erase(record)
		if record.fort:
			s.forts.erase(record)
		else:
			s.size -= 1
		for line in s.projects.duplicate():
			line.erase(record.id)
			if line.is_empty():
				s.projects.erase(line)
		if record.truck:
			remove(find(record.truck))
		for id in record.freight.duplicate():
			remove(find(id))
	elif record.has("rig"):
		if record.kind == "freight" and find(record.home):
			find(record.home).freight.erase(record.id)
		trucks.erase(record)
		s.trucks.erase(record)
	else:
		if record.inside:
			var bunker := find(record.inside)
			if bunker.has("aboard"):
				bunker.aboard.erase(record.id)
			elif bunker:
				bunker.garrison.erase(record.id)
			record.inside = 0
		if record.layer == "air":
			if shots:
				shots = shots.filter(func(shot): return shot.get("homing") != record.id)
			Pads.release(self, record)
			s.aircraft.erase(record)
		elif record.layer == "sea":
			s.ships.erase(record)
		units.erase(record)
		s.units.erase(record)
		if record.id == s.vanguard:
			s.vanguard = 0
			s.recovery = find(s.hq).stats.delay * 60 if find(s.hq) else 0


func refresh(s: Faction, layout := false) -> void:
	Power.refresh(self, s)
	Builders.assign(self, s)
	if hackers:
		Hack.sync(self)
	for u in s.aircraft:
		if u.flight == "parked":
			u.why = Pads.wait_reason(s, u, find(u.home))
	if layout:
		layout_revision += 1
		fleet.dirty = true
		Wall.links(s)
		s.intel.reset(s)
		index_field(s)


func index_field(s: Faction) -> void:
	var ground := s.intel.mobiles
	if s.aircraft or s.ships:
		ground = ground.filter(func(u): return u.armor != "air" and not u.get("hidden", false))
	s.sky = Targets.new(s.aircraft.filter(func(u): return u.armor == "air"))
	var records := s.buildings + ground + s.trucks
	records.sort_custom(func(a, b): return a.id < b.id)
	s.field_records = records
	s.field = Targets.new(records)


func _observe() -> void:
	player.intel.observe(player, rival, layout_revision)
	rival.intel.observe(rival, player, layout_revision)


func update(dt: float) -> void:
	if finished() or not is_finite(dt) or dt <= 0:
		return
	_bank += dt
	while _bank + 1e-10 >= TICK and not finished():
		_bank -= TICK
		tick += 1
		time = tick * TICK
		_step()


func _step() -> void:
	while not _alerts.is_empty() and _alerts[0].until <= tick:
		_alerts.pop_front()
	while not ruins.is_empty() and ruins[0].at + 60 <= time:
		ruins.pop_front()
	for s in sides:
		if s.commander != null:
			s.commander.tick(self, s)
		if s.last_cuts != s.orders.cuts:
			refresh(s)
		Builders.step(self, s)
		s.orders.step()
		if tick % 60 == 0:
			Income.step(self, s)
			if s.buildings.any(func(b): return b.lost and not b.truck and b.working and s.credits >= 250):
				fleet.dirty = true
		Recover.step(self, s)
	if hackers:
		Hack.step(self)
	for b in structures:
		if b.has("clock") or b.has("ration") or b.has("ready_in"):
			strategic.building(side(b.owner), b)
		if not b.queue.is_empty():
			Produce.step(self, b)
		if b.project:
			Research.step(self, b)
	var arrivals := []
	var breaches := {}
	for u in units:
		if u.layer == "air":
			Flight.step(self, side(u.owner), u)
			continue
		if u.refitting:
			Refit.step(self, u)
			continue
		if not u.inside:
			if u.moving or u.order.type == "attack" or u.slow > 0:
				Movement.step(self, u, breaches)
			if u.has("aboard") and u.aboard:
				for id in u.aboard:
					find(id).pos = u.pos
				if u.order.type == "unload":
					Faction.Landing.arrive(self, u)
			if u.order.type == "board":
				Faction.Landing.board(self, u)
			elif u.order.type == "enter":
				Garrison.arrive(self, u)
			elif u.order.type == "capture" and not u.moving:
				arrivals.append(u)
	for u in arrivals:
		Capture.arrive(self, u)
	fleet.advance(self)
	if Terrain.coastal:
		for s in sides:
			Sea.scan(self, s)
		for ruin in ruins:
			if ruin.burn:
				ruin.burn -= 1
	for s in sides:
		s.intel.advance()
		Weapon.Air.listen(self, s, enemy(s.id))
		if Terrain.coastal:
			Weapon.Air.listen(self, s, enemy(s.id), true)
		if tick % Mend.PULSE == 0:
			Mend.step(self, s)
		for b in s.forts:
			if b.jobs.has("gate"):
				Gate.step(s, b)
	strategic.advance(self)
	if phase == "combat":
		war_ticks += 1
		for s in sides:
			if war_ticks % 1800 == 0:
				Shield.step(s)
		Weapon.step(self)
	elif dead:
		Weapon.resolve(self)
	strategic.expire(self)
	_observe()



# A takeover changes fire control alone. Ownership, repair and power
# remain with the builder. Only a takeover can change this answer, so
# it is safe to ask about a remembered gun without checking live sight.
func weapon_owner(b: Dictionary) -> String:
	if intrusions.has(b.id) and intrusions[b.id].spell.has("takeover"):
		return enemy(b.owner).id
	return b.owner
