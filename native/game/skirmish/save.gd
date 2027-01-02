extends RefCounted
## Version 6 keeps decisions, not generated weapons, navigation or field
## indexes. A commander supplies snapshot() -> Dictionary and restore(data)
## -> bool. Pass restore a factory Callable(game, side) returning a NEW
## commander. Never reuse a live commander for a candidate save.
const Game = preload("skirmish.gd")
const Check = preload("save_checks.gd")
const Rules = preload("res://game/rules.gd")
const Terrain = preload("res://game/terrain.gd")
const Buildings = preload("res://game/catalogs/structures.gd")
const Units = preload("res://game/catalogs/units.gd")
const Wall = preload("jobs/wall.gd")
const Upgrades = preload("upgrades.gd")
const Research = preload("jobs/research.gd")
const Crew = preload("jobs/crew.gd")
const Air = preload("save_air.gd")
const Strategic = preload("save_strategic.gd")
const VERSION := 6
const VERSIONS := [2, 3, 4, 5, VERSION]
const BASE := ["id", "kind", "owner", "pos", "angle", "level", "hp", "mending", "cooldown"]
const BUILDING := BASE + ["ready", "work", "raising", "on", "wait", "charge", "queue",
	"progress", "garrison", "open", "repair_requested", "auto_repair", "rally", "retry", "truck", "lost",
	"project", "research", "finished", "trade", "freight", "replacements"]
const UNIT := BASE + ["aim", "moving", "path", "destination", "post", "inside", "order",
	"refitting", "refit_progress", "retreating", "slow", "breach", "chasing", "route_revision"]
const SIDE := ["credits", "alloy", "earned", "per_minute", "tax_remainder", "history", "deposits",
	"outposts", "scouted", "projects", "recovery", "lost", "kills", "hackers", "traced", "researched", "flows"]
const TRUCK := ["id", "kind", "owner", "home", "level", "hp", "slow", "rig"]


static func _pick(record, keys: Array) -> Dictionary:
	var result := {}
	for key in keys:
		result[key] = record.get(key)
	return result


# References can outlive a building. Keep identity and version only, never
# the jobs, model or other rules from a pack.
static func _require(data: Dictionary, kind: String) -> void:
	if not kind.contains("."):
		return
	var spec := Buildings.spec(kind)
	if spec.has("pack"):
		data.get_or_add("packs", {})[kind] = {"name": spec.pack, "version": spec.pack_version}


static func capture(g: Game) -> Dictionary:
	if g.finished():
		return {}
	var data := {
		"version": VERSION, "mode": g.mode, "phase": g.phase, "config": g.config,
		"map_id": Terrain.current.id, "map_digest": Terrain.current.digest,
		"tick": g.tick, "war_ticks": g.war_ticks, "bank": g._bank, "random": g.rng.state,
		"next_id": g._next_id, "revision": g.layout_revision,
		"claimed": g.claimed, "ruins": g.ruins, "shots": g.shots, "alerts": g._alerts,
		"strategic": _pick(g.strategic, ["launches", "sweeps", "shields", "scars", "sticks"]),
		"dirty": g.fleet.dirty, "known": g.fleet.known,
		"structures": [], "units": [], "trucks": [], "gate_walls": {},
	}
	for s in g.sides:
		var row := _pick(s, SIDE)
		row.scouted = {}
		for id in s.scouted:
			row.scouted[id] = Upgrades.memory(s.scouted[id])
			_require(data, s.scouted[id].kind)
		row.orders = s.orders.snapshot()
		for plan in row.orders.plans:
			_require(data, plan.kind)
		# Every new match lists all buildings at level one. Unused packs
		# should not be needed to load a match.
		for kind in row.orders.levels.keys():
			if kind.contains(".") and row.orders.levels[kind] == 1:
				row.orders.levels.erase(kind)
			else:
				_require(data, kind)
		row.siren_until = s.siren_until
		if Terrain.coastal:
			row.sea_until = s.sea_until
		row.explored = s.intel.explored()
		row.samples = s.intel.samples()
		row.revision = s.intel.revision
		if s.commander != null:
			if not s.commander.has_method("snapshot") or not s.commander.has_method("restore"):
				return {}
			row.commander = s.commander.snapshot()
			if not row.commander is Dictionary:
				return {}
		data[s.id] = row
	for shot in g.shots:
		_require(data, shot.structure_kind)
	for row in g.ruins + g.strategic.launches:
		_require(data, row.kind)
	# Pack effects can outlive both the source and its ruin.
	for effect in g.strategic.sweeps + g.strategic.shields:
		if effect.has("kind"):
			_require(data, effect.kind)
	for b in g.structures:
		_require(data, b.kind)
		data.structures.append(_pick(b, BUILDING + Air.site_keys(b) + Strategic.keys(b) + Game.Sea.site_keys(b)))
	for id in g.gate_walls:
		data.gate_walls[id] = []
		for wall in g.gate_walls[id]:
			data.gate_walls[id].append(_pick(wall, BUILDING))
	for u in g.units:
		data.units.append(_pick(u, UNIT + Air.unit_keys(u) + Game.Sea.keys(u)))
	for t in g.trucks:
		data.trucks.append(_pick(t, TRUCK))
	return data.duplicate(true)


static func header(d: Dictionary) -> bool:
	if not d.get("version") is int or d.version not in VERSIONS or d.get("mode") != "skirmish" or d.get("phase") not in ["prep", "combat"]:
		return false
	if not d.get("map_id") is String or not d.get("map_digest") is String or d.map_digest.length() != 64:
		return false
	for key in ["config", "player", "rival", "known"]:
		if not d.get(key) is Dictionary:
			return false
	for key in ["structures", "units", "trucks", "ruins", "shots", "alerts", "claimed"]:
		if not d.get(key) is Array or d[key].size() > 16384:
			return false
	if d.structures.size() < 2 or not Check.integer(d.get("tick")) or not Check.integer(d.get("war_ticks"), 0, d.tick):
		return false
	if d.phase == "prep" and (d.war_ticks or d.shots):
		return false
	if not Check.integer(d.get("next_id"), 1) or not Check.integer(d.get("revision")) or not d.get("random") is int:
		return false
	if not Check.number(d.get("bank"), -1e-9, Rules.TICK) or not d.get("dirty") is bool:
		return false
	for owner in Check.OWNERS:
		if not Check.integer(d[owner].get("credits")) or not Check.integer(d.known.get(owner)):
			return false
	return d.config.get("seed") is int and d.config.get("outpost") is bool and d.config.get("style") is String \
			and d.config.get("rival_size") in Rules.LIMITS and Check.number(d.config.get("turn", 0.0), -INF)


static func restore(data: Dictionary, make_commander := Callable()) -> Game:
	if not header(data) or data.map_id != Terrain.current.id or data.map_digest != Terrain.current.digest:
		return null
	if not data.get("packs", {}) is Dictionary:
		return null
	for kind in data.get("packs", {}):
		var need: Variant = data.packs[kind]
		if not kind is String or not need is Dictionary or not need.get("name") is String \
				or not need.get("version") is String or Buildings.spec(kind).get("pack_version") != need.version:
			return null
	var d := data.duplicate(true)
	if d.version == 2 and not Upgrades.two_to_three(d):
		return null
	if d.version == 3 and not Upgrades.three_to_four(d):
		return null
	if d.version == 4 and not Upgrades.four_to_five(d):
		return null
	if d.version == 5 and not Upgrades.five_to_six(d):
		return null
	var g := Game.new(d.config, Rules.IDLE, true)
	g.phase = d.phase
	g.tick = d.tick
	g.time = g.tick * Game.TICK
	g.war_ticks = d.war_ticks
	g._bank = d.bank
	g.layout_revision = d.revision
	g.rng.state = d.random
	g.fleet.dirty = d.dirty
	g.fleet.known = d.known
	if not Check.ids(d.claimed, Terrain.SUPPLIES.size()):
		return null
	g.claimed = d.claimed
	# Health and cooldown limits must include completed research before
	# validating any record. A remembered site carries its own observations.
	for s in g.sides:
		var list: Variant = d[s.id].get("researched")
		if not list is Array or not Research.valid(list):
			return null
		s.researched = list
	if not _structures(g, d) or not _gate_walls(g, d.get("gate_walls", {})) or not _passages(g, d) \
			or not _units(g, d) or not _trucks(g, d) or not Air.restore(g):
		return null
	for walls in g.gate_walls.values():
		for wall in walls:
			if g.find(wall.id):
				return null
	g._next_id = d.next_id
	g.shooters.sort_custom(func(a, b): return a.id < b.id)
	if not Check.transients(g, d):
		return null
	g.shots = d.shots
	g.ruins = d.ruins
	for s in g.sides:
		if not _side(g, s, d[s.id], data.version < 6):
			return null
	if not Check.hackers(g):
		return null
	for s in g.sides:
		if s.hackers:
			Crew.count(s)
	Game.Hack.sync(g)
	if not Strategic.restore(g, d.get("strategic")):
		return null
	Check.routes(g)
	if Terrain.coastal:
		Game.Dock.restore(g)
		for s in g.sides:
			Game.Sea.scan(g, s, false)
	for i in g.player.outposts:
		if i in g.rival.outposts:
			return null
	g.scouted = g.player.scouted
	g.outposts = g.player.outposts
	g.events.clear()
	g._alerts = d.alerts
	for s in g.sides:
		if not d[s.id].has("commander"):
			continue
		if not d[s.id].commander is Dictionary or not make_commander.is_valid():
			return null
		s.commander = make_commander.call(g, s)
		if not s.commander or not s.commander.has_method("restore") or not s.commander.restore(d[s.id].commander):
			return null
	g.prepare_routes()
	return g


static func _structures(g: Game, d: Dictionary) -> bool:
	var last := 0
	for row in d.structures:
		if not Check.record(row, last, d.next_id) or Buildings.spec(row.kind).is_empty():
			return false
		var side := g.side(row.owner)
		if row.kind == "hq" and side.hq:
			return false
		last = row.id
		if not _site(g, side, row):
			return false
	return g.player.hq > 0 and g.rival.hq > 0


static func _site(g: Game, side, row: Dictionary, ignore := 0) -> Dictionary:
	g._next_id = row.id
	var b := g.structure(side, row.kind, row.pos, row.angle, false)
	if not row.has("replacements"):
		row.replacements = 0
	if b.has("second"):
		row.get_or_add("second", 0)
	var keys := BUILDING + Air.site_keys(b) + Strategic.keys(b) + Game.Sea.site_keys(b)
	if row.size() != keys.size() or not Check.fields(row, b, keys):
		return {}
	if row.ready:
		for level in range(1, row.level + 1):
			b.raising = level
			g.finish_site(b)
	if not Check.building(row, b) or not Air.site(row, b) or not Strategic.site(row, b):
		return {}
	for p in b.slots:
		if not Game.Builders.Harbor.fits(Buildings.spec(b.kind), p, b.angle):
			return {}
		for other in g.structures:
			if other.id == b.id or other.id == ignore:
				continue
			var gap: float = 39.98 if b.fort and other.fort else b.radius + other.radius
			for q in other.slots:
				if Terrain.distance(p, q) < gap:
					return {}
	b.merge(row, true)
	# Both unit and haul paths are checked before the full grid is rebuilt.
	# Gates draw no power and are passable as soon as they are on and ready.
	if b.jobs.has("gate"):
		b.working = b.ready and b.on
	return b


static func _gate_walls(g: Game, pending: Variant) -> bool:
	if not pending is Dictionary or pending.size() > g.structures.size():
		return false
	var seen := {}
	for id in pending:
		if not Check.integer(id, 1) or not pending[id] is Array or pending[id].size() != 3:
			return false
		var gate := g.find(id)
		if gate.get("kind") != "gate" or gate.ready:
			return false
		var walls := []
		for i in 3:
			var row: Variant = pending[id][i]
			if not Check.record(row, 0, id) or seen.has(row.id) or g.find(row.id) or row.kind != "wall" \
					or row.owner != gate.owner or Terrain.distance(row.pos, gate.slots[i]) > Wall.ALIGNMENT:
				return false
			seen[row.id] = true
			var wall := _site(g, g.side(row.owner), row, id)
			if not wall or wall.raising:
				return false
			walls.append(wall)
		for wall in walls:
			g.remove(wall)
		g.reserve_walls(gate, walls)
	return true


static func _units(g: Game, d: Dictionary) -> bool:
	var last := 0
	for row in d.units:
		if not Check.record(row, last, d.next_id) or Units.spec(row.kind).is_empty() or g.find(row.id):
			return false
		var s := g.side(row.owner)
		if row.kind == "vanguard" and (s.vanguard or row.level != g.find(s.hq).level):
			return false
		last = row.id
		g._next_id = last
		var u := g.spawn(s, row.kind, row.pos, row.angle, true)
		if u.layer == "air":
			# Early version 4 saves only had a side-wide quiet period.
			row.get_or_add("heard_at", -1)
			if not Check.integer(row.heard_at, -1, g.tick):
				return false
		if u.layer == "ground":
			row.get_or_add("why", "")
		var keys := UNIT + Air.unit_keys(u) + Game.Sea.keys(u)
		if row.size() != keys.size() or not Check.fields(row, u, keys):
			return false
		if u.layer == "sea":
			if not Terrain.coastal or not Check.ship(row, u, g):
				return false
		if u.layer == "air":
			if not Air.aircraft(row, u, d.next_id):
				return false
		elif not Check.unit(row, u, g, d.next_id) or (u.has("bursts") and not Check.integer(row.bursts)):
			return false
		u.merge(row, true)
		Research.unit(s, u)
	# A passenger can be older than its transport. Check both directions
	# only after every unit has its permanent ID again.
	for u in g.units:
		if u.inside:
			var host := g.find(u.inside)
			if host.get("owner") != u.owner or u.layer != "ground":
				return false
			if host.has("aboard"):
				u.pos = host.pos
				if u.id not in host.aboard:
					return false
				# Earlier sea matches allowed paid refits on board.
				if u.refitting:
					Game.Refit.finish(g, u)
			elif u.pos != host.pos or "garrison" not in u.can or u.id not in host.get("garrison", []):
				return false
		for id in u.get("aboard", []):
			if g.find(id).get("inside") != u.id:
				return false
	for b in g.structures:
		var previous := 0
		for id in b.garrison:
			if id <= previous or g.find(id).get("inside") != b.id:
				return false
			previous = id
	return true


static func _trucks(g: Game, d: Dictionary) -> bool:
	var last := 0
	var counts := {}
	for row in d.trucks:
		if not Check.truck(row, g, last, d.next_id) or g.find(row.id) or row.size() != TRUCK.size():
			return false
		last = row.id
		g._next_id = last
		var s := g.side(row.owner)
		var t := {"kind": row.kind, "max_hp": roundi(150 * s.boost("armor")), "radius": 30.0, "armor": "light"}
		t.merge(row)
		g.fleet._sync(t)
		if t.ore != Rules.IDLE:
			counts[t.ore] = counts.get(t.ore, 0) + 1
			if counts[t.ore] > 2:
				return false
		g.register(s, t, g.trucks, s.trucks)
	for b in g.structures:
		for id in b.freight:
			if g.find(id).get("home") != b.id:
				return false
		if b.truck and g.find(b.truck).get("home") != b.id:
			return false
		if b.ready and b.jobs.has("truck") and not b.truck and not b.lost and not d.dirty:
			return false
	return true


static func _side(g: Game, s, data: Dictionary, older: bool) -> bool:
	if not data.has("kills"):
		data.kills = {}
	if not data.has("lost"):
		data.lost = {}
	for key in SIDE:
		if typeof(data.get(key)) != typeof(s.get(key)):
			return false
	if data.flows.size() != s.flows.size():
		return false
	for key in s.flows:
		if not Check.integer(data.flows.get(key)):
			return false
	var started: Array = data.researched.duplicate()
	for b in s.buildings:
		if b.project:
			if b.project in started:
				return false
			started.append(b.project)
	for counts in [data.lost, data.kills]:
		for kind in counts:
			if not kind is String or not Check.integer(counts[kind], 1, g._next_id):
				return false
	for key in ["credits", "alloy", "per_minute", "earned", "revision"]:
		if not Check.integer(data.get(key)):
			return false
	if not Check.integer(data.recovery, 0, 3600) \
			or not Check.integer(data.tax_remainder, 0, 59) or not Check.ids(data.outposts, Terrain.CAMPS.size()):
		return false
	if (s.vanguard == 0) != (data.recovery > 0) or data.history.is_empty() or data.history.size() > 61:
		return false
	var previous := 0
	for n in data.history:
		if not Check.integer(n, previous, data.earned):
			return false
		previous = n
	for p in data.deposits:
		if p not in Terrain.ORE:
			return false
	for id in data.scouted:
		var b: Variant = data.scouted[id]
		if not Check.integer(id, 1) or not Check.record(b, 0, g._next_id) or b.id != id or b.owner == s.id \
				or not _remembered(b, g.find(s.hq)):
			return false
	if not Check.integer(data.get("siren_until", 0), 0, g.tick + Game.Weapon.Air.REPEAT):
		return false
	s.siren_until = data.get("siren_until", 0)
	if not Check.integer(data.get("sea_until", 0), 0, g.tick + Game.Weapon.Air.REPEAT):
		return false
	s.sea_until = data.get("sea_until", 0)
	if not s.orders.restore(data.get("orders")) or not _projects(g, s, data.projects):
		return false
	if not s.orders.marks.all(func(id): return data.scouted.has(id)):
		return false
	for key in SIDE:
		if key != "hackers":
			s.set(key, data[key])
	# Build the grid before validating hacker origins. Crew.count must never
	# see unvalidated seats, even in a damaged save.
	g.refresh(s)
	s.hackers = data.hackers
	Wall.links(s)
	if not data.get("explored") is PackedByteArray or not s.intel.restore(data.explored) \
			or not data.get("samples") is PackedVector2Array:
		return false
	var i := 0
	var resample := false
	for u in s.units:
		if u.inside:
			continue
		if i >= data.samples.size() or not Check.point(data.samples[i]):
			return false
		if Vector2i(data.samples[i] / 20) != Vector2i(u.pos / 20):
			if u.layer == "ground":
				return false
			# An obsolete landing or pass can leave a valid aircraft
			# away from its last sample. Repaint from its actual place.
			resample = true
		i += 1
	if i != data.samples.size():
		return false
	s.intel.reset(s, data.samples)
	if s.intel.explored() != data.explored and not older:
		return false
	s.intel.revision = data.revision
	if resample:
		s.intel.advance()
	g.index_field(s)
	return true


static func _projects(g: Game, s, projects: Array) -> bool:
	var seen := {}
	for line in projects:
		if not line is Array or line.is_empty():
			return false
		for id in line:
			if not Check.integer(id, 1) or seen.has(id):
				return false
			var b := g.find(id)
			if b.get("owner") != s.id or not b.get("raising") or (line.size() > 1 and not _lined(b, g.find(line[0]))):
				return false
			seen[id] = true
	for b in s.buildings:
		if (b.raising > 0) != seen.has(b.id):
			return false
	return true


# One crew works through a wall, or through new buildings of one kind.
static func _lined(b: Dictionary, first: Dictionary) -> bool:
	return b.kind == first.get("kind") and (b.kind == "wall" or not b.ready and Game.Builders.lines_up(b.kind))


# A sighting records the observed state. Rules, including pack weapons and
# the value of each paid level, always come from the installed catalogs.
static func _remembered(b: Dictionary, template: Dictionary) -> bool:
	var spec := Buildings.spec(b.kind)
	if not spec or (not Terrain.coastal and spec.has("site")) or not Check.integer(b.get("hp"), 1):
		return false
	for key in Upgrades.DERIVED:
		if b.has(key):
			return false
	b.jobs = spec.jobs
	if spec.jobs.get("weapon", {}).has("barrels"):
		b.get_or_add("second", 0)
	if not b.has("replacements"):
		b.replacements = 0
	var observed: Variant = b.get("applied", [])
	if not observed is Array or not Research.valid(observed) or not Check.number(b.get("cooldown")):
		return false
	Research.building(b, observed)
	if b.applied != observed:
		return false
	b.max_hp = b.stats.health
	b.hp = mini(b.hp, b.max_hp)
	b.group = spec.get("group", "production")
	b.armor = spec.get("hull", "building")
	b.radius = spec.radius
	b.breaches = []
	b.spell = {}
	b.spent = 0
	if b.size() != template.size() + Air.site_keys(b).size() + Strategic.keys(b).size() + Game.Sea.site_keys(b).size() or not Check.fields(b, template, template.keys()) or not Air.site(b, b) or not Strategic.site(b, b):
		return false
	if b.ready:
		for level in range(1, b.level + 1):
			b.spent += Buildings.price(b.kind, level)
	return b.style == ("vale" if b.owner == "player" else "cinder") and Check.building(b, b)


# Restore access before checking paths and blackouts before computing
# power. Otherwise a break-in begun in the dark can appear to lose power
# during loading. Check.hackers validates every connection afterwards.
static func _passages(g: Game, d: Dictionary) -> bool:
	for side in g.sides:
		if not d[side.id].get("hackers") is Array:
			return false
		for h in d[side.id].hackers:
			if not h is Dictionary:
				return false
			if h.get("op") not in ["open", "blackout"] or h.get("state") != "connected":
				continue
			if not Check.integer(h.get("target"), 1) or not Check.integer(h.get("id"), 1):
				return false
			var site := g.find(h.target)
			if not site or site.owner == side.id or not site.ready or not site.on:
				return false
			if h.op == "open" and (site.kind != "gate" or not site.working):
				return false
			site.spell[h.op] = h.id
			g.intrusions[site.id] = site
	return true
