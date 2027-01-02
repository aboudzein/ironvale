extends SceneTree
## Headless, command-only sparring. See scripts/union-matches.sh.
const Save = preload("res://game/skirmish/save.gd")
const Signals = preload("res://game/skirmish/commander/signals.gd")
const Veil = preload("res://game/skirmish/jobs/veil.gd")
const Base = preload("res://game/skirmish/commander/base.gd")
const Routes = preload("res://game/skirmish/routes.gd")
const Rules = preload("res://game/rules.gd")
const Game = preload("res://game/skirmish/skirmish.gd")
const Commander = preload("res://game/skirmish/commander/commander.gd")
const Terrain = preload("res://game/terrain.gd")
var previous := {}
var attacks := {}
var rush := false
var covered := {}
var known_units := {}
var last_hit := {}
var owners := {}
var usage := {}
var passing := {}


# Hold style, seed, budget and the two opening inventories fixed.
# A side without hackers can still unplug a breached building.
class Paired extends Commander:
	var using_hackers: bool

	func _init(style: String, size: String, enabled: bool) -> void:
		super(style, size)
		using_hackers = enabled

	func _offensive(_g) -> bool:
		return using_hackers

	func _guard(s) -> void:
		Signals.guard(s, state, using_hackers)


# Each trial changes only the choice to buy aircraft or anti-air.
class AirTrial extends Commander:
	var fly: bool
	var cover: bool

	func _init(style: String, size: String, owner: String, args: Array) -> void:
		super(style, size)
		fly = owner + "-flies" in args
		cover = owner + "-covers" in args

	func _air_plan(s, contacts: Array) -> void:
		Air.plan(s, state, contacts, fly, cover)


# Shore batteries are still available to the commander without ships.
class SeaTrial extends Commander:
	var sails: bool

	func _init(style: String, size: String, enabled: bool) -> void:
		super(style, size)
		sails = enabled

	func _fleet() -> bool:
		return sails


class Timed:
	var ai
	var cost := 0
	var peak := 0
	var expensive := 0
	var samples := PackedInt64Array()
	var clock: Callable
	var readings := {}
	var noticed := false
	var audit_ok := true

	func _init(brain) -> void:
		ai = brain

	func snapshot() -> Dictionary:
		return ai.snapshot()

	func restore(data: Dictionary) -> bool:
		return ai.restore(data)

	func next_attack() -> Dictionary:
		return ai.next_attack()

	func tick(g, s) -> void:
		var wait: int = clock.call() if clock.is_valid() else 0
		var start := Time.get_ticks_usec()
		ai.tick(g, s)
		var elapsed := Time.get_ticks_usec() - start
		if clock.is_valid():
			samples.append(maxi(0, elapsed - int(clock.call()) + wait))
		cost += elapsed
		peak = maxi(peak, elapsed)
		if elapsed > 1000:
			expensive += 1
		if g.tick % 60 == 31:
			_audit(g, s)

	func _audit(g, s) -> void:
		var st: Dictionary = ai.state
		var air: Dictionary = st.get("air", {})
		if not noticed and air.has("seen"):
			noticed = true
			print("CONTACT ", s.id, " ", air.seen, " cover=", air.get("flak", false))
		var by := ""
		var target := 0
		var size := 0
		var launch := {}
		for m in s.missiles():
			if m.side == s.id and m.left == 720:
				launch = m
		if launch:
			by = "missile"
			size = 1
			for site in s.scouted.values():
				if site.pos == launch.to:
					target = site.id
		elif st.launched == g.tick:
			by = "ground"
			target = st.target
			size = st.wave.size()
		elif st.get("sea", {}).get("launched") == g.tick:
			by = "sea"
			for ship in s.ships:
				if ship.order.type == "unload":
					# The landing order names the beach. The headquarters
					# behind it is the objective for the four passengers.
					target = st.goal
					if ship.aboard.size() != 4 or Terrain.distance(ship.order.pos, st.sea.mission.beach) > 450:
						audit_ok = false
					print("CROSSING ", s.id, " ", g.tick, " ", ship.id, " ", ship.aboard, " to ", ship.order.pos)
					size += 1
				elif ship.id == st.sea.get("escort", {}).get("id"):
					if ship.kind != "frigate" or ship.order.type != "guard" or ship.order.pos != st.sea.escort.post:
						audit_ok = false
					size += 1
				elif ship.order.type == "attack":
					if target and target != ship.order.target:
						audit_ok = false
					target = ship.order.target
					size += 1
		elif air.get("launched") == g.tick:
			by = "air"
			for u in s.aircraft:
				if u.order.type == "strike":
					# The simulation records the centre of the two passes.
					for e in g.events:
						if e.type == "strike" and e.side == s.id and u.id in e.ids:
							for b in s.scouted.values():
								if b.pos == e.pos:
									target = b.id
				elif u.order.type == "attack":
					if target and target != u.order.target:
						audit_ok = false
					target = u.order.target
				else:
					continue
				size += 1
		if by:
			var report: Dictionary = readings.get(g.tick - 1200, {})
			var ok: bool = report.get("by") == by and report.get("in") == 20 and report.get("target") == target
			if launch:
				ok = ok and report.get("pos") == launch.to and report.get("size") == 1
			audit_ok = audit_ok and ok and (by != "sea" or (size > 0 and report.get("size") == size))
			print("AUDIT ", JSON.stringify({"tick": g.tick, "side": s.id, "by": by, "size": size,
				"target": target, "target20": report.get("target", 0), "size20": report.get("size", 0),
				"eta": report.get("in", -1), "by20": report.get("by", ""), "ok": ok}))
		readings[g.tick] = next_attack()
		readings.erase(g.tick - 1200)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var map := Terrain.parse(FileAccess.get_file_as_string(args[0]))
	Terrain.use_map(map)
	var size := args[1]
	var seed := int(args[2])
	var style := args[3]
	var player := args[4]
	if size not in ["small", "medium", "large"] or style not in Commander.STYLES or \
			player not in Commander.STYLES + ["idle", "rush", "builder"]:
		quit(2)
		return
	var site := Rules.IDLE
	for option in args:
		if option.begins_with("start="):
			site = Terrain.current.starts[int(option.trim_prefix("start="))]
	var g := Game.new({"seed": seed, "rival_size": size, "style": style}, site)
	if g.deployment_error:
		push_error(g.deployment_error)
		quit(2)
		return
	if "swap" in args:
		g = _swapped(g)
		if not g:
			quit(2)
			return
	if "bank" in args:
		for side in g.sides:
			side.credits += 20000
	_geometry(g)
	var trial := "rival-flies" in args or "player-flies" in args or "ground-only" in args
	var navy := "rival-sails" in args or "player-sails" in args or "no-fleets" in args
	var paired := "rival-hacks" in args or "player-hacks" in args
	if navy:
		g.rival.commander = SeaTrial.new(style, size, "rival-sails" in args)
		g.rival.commander.prepare(g, g.rival)
	elif trial:
		g.rival.commander = AirTrial.new(style, size, "rival", Array(args))
		g.rival.commander.prepare(g, g.rival)
	elif paired:
		g.rival.commander = Paired.new(style, size, "rival-hacks" in args)
		g.rival.commander.prepare(g, g.rival)
	g.rival.commander = Timed.new(g.rival.commander)
	if navy:
		g.player.commander = Timed.new(SeaTrial.new(player, size, "player-sails" in args))
	elif trial:
		g.player.commander = Timed.new(AirTrial.new(player, size, "player", Array(args)))
	elif paired:
		g.player.commander = Timed.new(Paired.new(player, size, "player-hacks" in args))
	elif player in Commander.STYLES:
		g.player.commander = Timed.new(Commander.new(player, size))
	elif player == "builder":
		g.player.commander = Timed.new(Commander.new("armor", "medium"))
	elif player == "rush":
		g.player.move([g.player.vanguard], g.find(g.rival.vanguard).pos)
	else:
		g.player.declare_war()
	print("BEGIN ", args)
	var timing := "time" in args
	var samples := PackedInt64Array()
	var cpu := PackedInt64Array()
	# Keep the unadjusted wall clock distribution. On busy Linux hosts also
	# report wall time less time queued behind other runnable processes.
	var sched: FileAccess
	if timing and OS.get_name() == "Linux":
		sched = FileAccess.open("/proc/thread-self/schedstat", FileAccess.READ)
		if sched and "decisions" in args:
			g.rival.commander.clock = _wait_us.bind(sched)
	var opened := 0
	for second in 2400:
		if player == "rush":
			_opening(g)
		elif second == (60 if "early" in args else 300 if player == "builder" else 540) and g.phase == "prep":
			g.player.declare_war()
		if timing:
			for frame in 60:
				var queued := _wait_us(sched)
				var start := Time.get_ticks_usec()
				g.update(Game.TICK)
				var duration := Time.get_ticks_usec() - start
				samples.append(duration)
				if sched:
					cpu.append(maxi(0, duration - (_wait_us(sched) - queued)))
				if duration > 8000:
					print("SLOW ", g.tick, " ", duration, "us ", cpu[-1] if sched else "-", " ", g.layout_revision, " ", g.events.back().type if g.events else "-")
				if g.finished():
					break
		else:
			g.update(1)
		_log(g, second)
		g.events.clear()
		if g.finished():
			break
		# Validate the serialized copy without replacing the match being timed.
		if (second + 1) % 60 == 0:
			var raw := Save.capture(g)
			if raw.is_empty() or not Save.restore(bytes_to_var(var_to_bytes(raw)), func(_g, _s): return Commander.new()):
				push_error("Cannot reopen the match at tick %d" % g.tick)
				quit(1)
				return
			opened += 1
	print("SAVES opened ", opened)
	if timing:
		_distribution("TICKS", samples)
		if sched:
			_distribution("LESS_RUNQUEUE", cpu)
	print("USAGE ", JSON.stringify(usage))
	var timer = g.rival.commander
	if timer.samples:
		_distribution("DECISIONS_LESS_RUNQUEUE", timer.samples)
	print("RESULT %s %s %d %s %s %s %.2f mean=%.2fus peak=%dus over1ms=%d ticks=%d" % [
		map.id, size, seed, style, player, g.phase, g.time, float(timer.cost) / g.tick,
		timer.peak, timer.expensive, g.tick])
	var ok := g.phase in ["won", "lost"] and (not g.find(g.player.hq) or not g.find(g.rival.hq))
	for side in g.sides:
		if side.commander and not side.commander.audit_ok:
			push_error("Unannounced departure for " + side.id)
			ok = false
	ok = ok and g.time >= 720 and g.time <= 2400
	if player == "builder" and size == "small":
		ok = ok and g.phase == "won"
	if player in ["idle", "rush"]:
		ok = ok and g.phase == "lost" and (player != "rush" or rush)
	quit(0 if ok else 1)


func _opening(g) -> void:
	var p = g.player
	var ids := []
	var works := {}
	for b in p.buildings:
		if b.kind == "factory":
			works = b
	if not works:
		p.place("factory", Terrain.START[0] + Vector2(121, 210))
		return
	if works.level < 2:
		p.upgrade(works.id)
		return
	for u in p.units:
		if u.kind == "tank":
			ids.append(u.id)
	if rush:
		return
	if ids.size() + works.queue.size() < 2:
		p.train(works.id, "tank")
	if ids.size() == 2:
		p.declare_war()
		ids.append(p.vanguard)
		for b in p.scouted.values():
			if b.kind == "hq":
				rush = p.attack(ids, b.id) == ""
				if rush:
					print("RUSH ", g.time)


func _combat_log(g, stamp: String) -> void:
	# A lethal hit can remove either end of a shot before the end of
	# this second. Resolve it from the observer's previous roster.
	for s in g.sides:
		for r in s.units + s.buildings + s.trucks:
			known_units[r.id] = r.kind
	for e in g.events:
		if e.type in ["destroy", "collapse", "truck_lost"]:
			known_units[e.id] = e.kind
		elif e.type == "fired":
			known_units[e.id] = "strategic"
	for e in g.events:
		if e.type == "shot" and e.get("structure_kind") == "frigate":
			print(stamp, e.side, " frigate #", e.id, " fires at ", known_units.get(e.target, "unknown"), " #", e.target)
		elif e.type == "hit":
			last_hit[e.id] = e.from
			var source: String = known_units.get(e.from, "unknown")
			var target: String = known_units.get(e.id, "unknown")
			if source in Commander.GunLine.GUNS or source in ["strategic", "coastal"] or target in ["hq", "gate", "wall", "shipyard"]:
				print(stamp, e.side, " damage ", e.amount, " to ", target, " #", e.id, " from ", source, " #", e.from)
		elif e.type == "destroy" and e.kind == "frigate":
			var source: int = last_hit.get(e.id, 0)
			print(stamp, e.side, " frigate #", e.id, " sunk by ", known_units.get(source, "unknown"), " #", source)


# Observer only. Record the first completion and first service separately,
# including the starting inventory and weapons that are later sold.
func _service(s, b: Dictionary) -> bool:
	match b.kind:
		"hq", "power", "reactor":
			return b.stats.power < 0 and s.demand > 0
		"district", "offshore":
			return b.stats.income > 0
		"yard":
			return s.builders_used > 1 or (s.builders_used > 0 and s.rate > 1)
		"radar":
			return s.contacts().any(func(c): return not c.id)
		"veil":
			return s.buildings.any(func(t): return t.ready and t.id != b.id and Terrain.distance(t.pos, b.pos) <= b.stats.cover)
		"depot":
			for u in s.units:
				if u.layer == "ground" and u.armor != "soldier" and u.mending and not u.moving and not u.refitting \
						and Terrain.distance(u.pos, b.pos) <= Game.Mend.BAY_REACH \
						and not s.units.any(func(t): return t.order.type == "mend" and t.order.target == u.id):
					return true
		"gate":
			# Crossing the plane inside the gap is stricter than seeing
			# a gate slide open as a squad passes alongside.
			var axis := Vector2.from_angle(b.angle)
			for u in s.units + s.trucks:
				if u.get("inside", 0) or u.get("layer", "ground") != "ground":
					continue
				var now: Vector2 = (u.pos - b.pos) * Terrain.GROUND
				var key := Vector2i(b.id, u.id)
				var before: Vector2 = passing.get(key, now)
				passing[key] = now
				var cross: Variant = Geometry2D.segment_intersects_segment(before, now, -axis * 60, axis * 60)
				if cross != null and before.dot(axis.orthogonal()) * now.dot(axis.orthogonal()) <= 0 and before != now:
					print("PASS ", s.game.tick, " ", s.id, " ", u.kind, " #", u.id, " gate #", b.id)
					return true
	return false


func _usage(g, stamp: String) -> void:
	for s in g.sides:
		var row: Dictionary = usage.get_or_add(s.id, {"finished": {}, "used": {}})
		for b in s.buildings:
			owners[b.id] = s.id
			if b.ready:
				row.finished.get_or_add(b.kind, stamp)
			if b.working and b.kind not in row.used and _service(s, b):
				row.used[b.kind] = stamp
	for m in g.strategic.launches:
		if m.id not in owners:
			print(stamp, " ", m.side, " launch #", m.id, " at ", m.to)
		usage[m.side].used.get_or_add("silo", stamp)
		owners[m.id] = m.side
	for e in g.events:
		var id: int = e.get("id", 0)
		match e.type:
			"built":
				usage[e.side].finished.get_or_add(e.kind, stamp)
				continue
			"delivery": id = e.home
			"trained": id = e.site
			"entered": id = e.bunker
			"intercepted":
				id = e.by
				if e.what == "missile" and owners.get(id) == e.side:
					print(stamp, " ", e.side, " stopped missile at ", e.pos)
			"trade":
				usage[e.side].used.get_or_add("freight", stamp)
				continue
			"hit":
				if known_units.get(id) == "wall":
					usage[e.side].used.get_or_add("wall", stamp)
				continue
			"dome":
				if owners.get(id) == e.side:
					print(stamp, " ", e.side, " protected ", e.pos)
			"shot", "scan", "project", "shield": pass
			_: continue
		if owners.has(id):
			usage[owners[id]].used.get_or_add(known_units[id], stamp)


func _log(g, second: int) -> void:
	var stamp := "%02d:%02d " % [floori(g.time / 60), int(g.time) % 60]
	_combat_log(g, stamp)
	_usage(g, stamp.strip_edges())
	for e in g.events:
		if e.type in ["fired", "scan", "impact", "dome", "intercepted", "meltdown"]:
			print(stamp, e.side, " ", e.type, " ", e)
		elif e.type in ["boarded", "ashore"]:
			print(stamp, e.side, " ", e.type, " #", e.craft, " ", e.ids, " at ", e.pos)
		elif e.type == "hit" and Terrain.coastal and e.id == g.side(e.side).hq:
			print(stamp, e.side, " HQ hit ", e.amount, " by ", g.find(e.from).get("kind", "unknown"), " #", e.from)
		elif e.type == "hack":
			print(stamp, e.side, " hack ", e.op, " ", e.state, " #", e.target, " ", e.why)
		elif e.type == "trade":
			print(stamp, e.side, " trade ", e.way, " ", e.amount)
		elif e.type == "project":
			print(stamp, e.side, " researched ", e.project)
		elif e.type in ["airborne", "landed", "build", "sell", "built", "trained", "entered", "refitted", "taken", "collapse", "destroy", "blocked", "truck_lost", "war"]:
			var lot := " at " + str(e.pos) if e.type in ["build", "sell", "built", "collapse"] and e.has("pos") else ""
			print(stamp, e.side, " ", e.type, " ", e.get("kind", ""), " #", e.get("id", 0), " L", e.get("level", 1), lot)
	for s in g.sides:
		if not s.commander:
			continue
		if not covered.has(s.id) and g.find(s.hq) and Veil.covers(s, g.find(s.hq).pos):
			print(stamp, s.id, " veil covers headquarters")
			covered[s.id] = true
		var ai = s.commander.ai
		var st: Dictionary = ai.state
		if st.wave and not attacks.has(s.id):
			attacks[s.id] = st.wave.duplicate()
			if st.get("assault", {}).get("count", 0) >= 2:
				print(stamp, s.id, " repeated losses near ", st.assault.last, " support #",
						st.assault.get("support", 0), " gather at ", st.approach)
			print(stamp, s.id, " attack ", st.sortie, " with ", st.initial, " on ",
				s.scouted.get(st.target, {}).get("kind", "?"), " #", st.target)
		if attacks.has(s.id) and (not st.wave or g.finished()):
			var left: int = attacks[s.id].filter(func(id): return not g.find(id).is_empty()).size()
			print(stamp, s.id, " attack ended, ", left, " survivors, ", g.phase if g.finished() else ai.intent())
			attacks.erase(s.id)
		var action := "%s %s #%d" % [ai.intent(), st.wave.size(), st.target]
		if previous.get(s.id) != action:
			print(stamp, s.id, " ", action)
			previous[s.id] = action
		if second % 60 == 59:
			print(stamp, s.id, " sites ", s.size, " credits ", s.credits, " alloy ", s.alloy,
				" crew ", s.crew_used, "/", s.crew_total, " power ", s.supply - s.demand,
				" HQ ", g.find(s.hq).get("hp", 0), " goal ", st.goal, " need ", st.need)


# Reverse the HQ positions while retaining each side's opening inventory,
# budget, commander and seed. Map geometry, ore and fog rules stay fixed.
func _swapped(original: Game) -> Game:
	var g := Game.new(original.config, Rules.IDLE, true)
	var west: Vector2 = original.find(original.player.hq).pos
	var east: Vector2 = original.find(original.rival.hq).pos
	var opening := Base.opening(west, [])
	var outpost := Base.opening(east, opening.get("sites", []))
	if opening.get("sites", []).size() < 8 or outpost.get("sites", []).size() < 8:
		push_error("Could not exchange opening footprints")
		return null
	for i in Rules.OUTPOST.size():
		g.structure(g.player, Rules.OUTPOST[i], outpost.sites[[0, 5, 6, 1, 2][i]].pos)
	for b in opening.sites:
		g.structure(g.rival, b.kind, b.pos)
	g.spawn(g.player, "vanguard", outpost.apron)
	g.spawn(g.rival, "vanguard", opening.apron)
	for s in g.sides:
		g.refresh(s, true)
	g.fleet.discover(g)
	g.fleet.plan(g)
	g._observe()
	g.rival.commander = Commander.new()
	g.rival.commander.prepare(g, g.rival)
	g.prepare_routes()
	return g


func _geometry(g: Game) -> void:
	for s in g.sides:
		var home: Vector2 = g.find(s.hq).pos
		var apron: Vector2 = g.find(s.vanguard).pos
		var foe := g.find(g.enemy(s.id).hq)
		var routes := Routes.new(Routes.obstacles(g, s.id, foe.id), 40)
		var open := 0
		for y in range(-7, 8):
			for x in range(-7, 8):
				var offset := Vector2(x, y) * 100
				if offset.length() <= 700 and not Terrain.blocked(home + offset / Terrain.GROUND, 82):
					open += 1
		var path := routes.route(apron, foe.pos)
		if not s.trucks:
			print("BASE ", s.id, " ", home, " open=", open, " approach=", roundi(Routes.length_from(apron, path)))
			continue
		var t: Dictionary = s.trucks[0]
		print("BASE ", s.id, " ", home, " open=", open, " ore=", roundi(Terrain.distance(g.find(t.home).pos, t.ore)),
			" haul=", roundi(Routes.length_from(t.dock, t.rig.path)), " approach=", roundi(Routes.length_from(apron, path)))


func _wait_us(sched: FileAccess) -> int:
	if not sched:
		return 0
	sched.seek(0)
	return int(sched.get_buffer(128).get_string_from_ascii().get_slice(" ", 1)) / 1000


func _distribution(label: String, samples: PackedInt64Array) -> void:
	var n := samples.size()
	var worst := samples.find(Array(samples).max()) + 1
	var total := 0
	for us in samples:
		total += us
	samples.sort()
	print("%s us median=%d p95=%d p99=%d p99.9=%d peak=%d tick=%d over16ms=%d mean=%.2f" % [
		label, samples[ceili(n * 0.5) - 1], samples[ceili(n * 0.95) - 1],
		samples[ceili(n * 0.99) - 1], samples[ceili(n * 0.999) - 1], samples[-1], worst,
		n - samples.bsearch(16001), float(total) / n])
