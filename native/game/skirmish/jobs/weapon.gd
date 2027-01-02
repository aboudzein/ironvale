extends RefCounted
## Hits use live health. Deaths leave the index after all shots on this
## tick, including ordnance whose launcher has already been destroyed.
const Air = preload("anti_air.gd")
const Terrain = preload("res://game/terrain.gd")
const Damage = preload("../damage.gd")
const Movement = preload("../movement.gd")
const Shield = preload("shield.gd")
const Combat = preload("res://game/combat.gd")


static func hit(g, target: Dictionary, damage: int, source: int, fired_by := "", blast := false) -> void:
	if target.hp <= 0 or damage <= 0:
		return
	g.alert("attack", target)
	var s = g.side(target.owner)
	if not blast and s.orders.enabled and s.orders.dome in ["army", "both"] and target.has("order"):
		g.strategic.dome_order(s, true, target)
	if g.strategic.shields and g.strategic.holds(g, target):
		return
	if not blast and target.has("ready") and Shield.absorb(g, target):
		return
	var dealt := mini(damage, target.hp)
	target.hp -= dealt
	# A dead ship is gone from the index when the client receives these events.
	var damage_event := {"id": target.id, "amount": dealt, "from": source, "pos": target.pos}
	if target.get("hidden", false):
		damage_event.hidden = true
	g.event(s, "hit", damage_event)
	if target.hp == 0:
		var source_record: Dictionary = g.find(source)
		if not fired_by and source_record:
			fired_by = g.weapon_owner(source_record)
		if fired_by and fired_by != target.owner:
			var kills: Dictionary = g.side(fired_by).kills
			var kind := _loss_kind(target)
			kills[kind] = kills.get(kind, 0) + 1
		g.dead.append(target)


static func _loss_kind(record: Dictionary) -> String:
	return "freight_truck" if record.has("home") and record.kind == "freight" else record.kind


static func _impact(g, shot: Dictionary) -> void:
	var foe = g.enemy(shot.side)
	if shot.weapon == "bomb":
		for t in foe.field.candidates(shot.to, shot.splash + 135):
			if t.hp > 0 and Terrain.distance(shot.to, t.pos) <= shot.splash + t.radius:
				hit(g, t, Damage.amount("bomb", t.armor, shot.damage), shot.id, shot.side)
		return
	var splash := 0.5 if shot.get("structure_kind") == "frigate" else 0.7
	for t in foe.field.candidates(shot.to, shot.splash):
		if t.id == shot.id or t.hp <= 0 or Terrain.distance(shot.to, t.pos) > shot.splash:
			continue
		var scale := 1.0 if t.id == shot.target else splash
		hit(g, t, Damage.amount(shot.weapon, t.armor, shot.damage * scale), shot.id, shot.side)


static func _choose(g, u: Dictionary, stats: Dictionary, mobile: bool, committed := {}) -> Dictionary:
	var owner: String = u.owner if mobile else g.weapon_owner(u)
	var side = g.side(owner)
	var foe = g.enemy(owner)
	if mobile and u.order.type == "attack":
		var focus: Dictionary = g.find(u.breach if u.breach else u.order.target)
		if focus and Damage.aims_at(stats.aims, focus) and focus.owner != u.owner and focus.hp > 0 and not focus.get("inside", 0) \
				and (focus.id == u.order.target or g.weapon_owner(focus) != owner) \
				and Terrain.distance(u.pos, focus.pos) <= stats.range \
				and (not stats.get("spot", false) or side.detected(focus.pos)):
			return focus
	var sky: bool = "air" in stats.aims and not foe.aircraft.is_empty()
	if stats.aims[0] == "air":
		var aircraft := Air.choose(side, foe, u, stats, committed) if sky else {}
		if aircraft or stats.aims.size() == 1:
			return aircraft
		sky = false
	var grounded := _ground(g, side, foe, u, stats, mobile, owner)
	if sky and (not grounded or grounded.has("ready")):
		var aircraft := Air.choose(side, foe, u, stats, committed)
		if aircraft:
			return aircraft
	return grounded


static func _ground(g, side, foe, u: Dictionary, stats: Dictionary, mobile: bool, owner: String) -> Dictionary:
	var best := {}
	var rank := -1
	var priority: String = stats.get("priority", "")
	var minimum: float = stats.get("minimum", 0)
	var indirect: bool = stats.get("spot", false)
	if stats.aims[0] != "hull" and owner == u.owner and not priority and not minimum and not indirect and (not mobile or not u.breach):
		var first: Dictionary = foe.field.preferred(u.pos, stats.range)
		if not first or not g.intrusions or g.weapon_owner(first) != owner:
			return first
	for t in foe.field.candidates(u.pos, stats.range):
		if stats.aims[0] == "hull" and t.armor != "ship":
			continue
		if t.hp <= 0 or t.id == u.id or (g.intrusions and g.weapon_owner(t) == owner):
			continue
		var d := Terrain.distance(u.pos, t.pos)
		if d > stats.range or d < minimum or (indirect and not side.detected(t.pos)):
			continue
		if mobile and u.breach and t.id == u.order.target:
			continue
		var score := 0 if t.has("ready") else 1
		if priority == "heavy":
			score = 3 if t.kind == "siege" else (2 if t.kind == "tank" else score)
		elif priority == "scout" and t.kind == "scout":
			score = 3
		if score > rank:
			best = t
			rank = score
			if score == 3 or (score == 1 and priority == ""):
				break
	return best


static func _pursue(g, u: Dictionary, planners: Dictionary) -> void:
	var range_limit: float = u.range + Movement.LEASH
	var side = g.side(u.owner)
	for layer in u.aims:
		var index = g.enemy(u.owner).sky if layer == "air" else g.enemy(u.owner).field
		for t in index.candidates(u.post, range_limit):
			if t.hp > 0 and not t.has("ready") and Damage.aims_at(u.aims, t) and Terrain.distance(u.post, t.pos) <= range_limit and side.sees(t.pos):
				Movement.chase(g, u, t, planners)
				return
	Movement.chase(g, u, {}, planners)


static func _shot(g, u: Dictionary, kind: String, origin: Vector2, target: Dictionary, flight := 0.0) -> Dictionary:
	var data := {"from": origin, "to": target.pos, "kind": kind, "id": u.id,
		"site": u.id, "flight": flight, "target": target.id, "structure_kind": u.kind}
	g.event(g.side(g.weapon_owner(u)), "shot", data)
	return data


static func _fire(g, u: Dictionary, t: Dictionary, stats: Dictionary, mobile: bool, committed := {}) -> void:
	u.cooldown = stats.interval
	var look: String = stats.get("look", "tank")
	if mobile:
		u.aim = u.pos.angle_to_point(t.pos)
		if u.kind == "rifle":
			look = "rifle"
		elif u.kind == "rocket":
			look = "launcher"
	if stats.weapon == "torpedo":
		g.Sea.launch(g, u, t)
		return
	if stats.weapon == "flak":
		Air.fire(g, u, t, stats, committed)
		return
	if stats.has("flight") or u.kind == "frigate":
		for i in stats.get("salvo", 1):
			var flight: float = stats.get("flight", 1.2) + i * Combat.SALVO_DELAY
			var shot := _shot(g, u, look, u.pos, t, flight).duplicate()
			shot.merge({"damage": stats.damage, "weapon": stats.weapon, "splash": stats.splash})
			g.shots.append(shot)
		return
	_shot(g, u, look, u.pos, t)
	hit(g, t, Damage.amount(stats.weapon, t.armor, stats.damage), u.id)
	var foe = g.enemy(g.weapon_owner(u))
	if stats.splash > 0:
		var index = foe.sky if t.armor == "air" else foe.field
		for other in index.candidates(t.pos, stats.splash):
			if other.id != u.id and other.id != t.id and Terrain.distance(other.pos, t.pos) <= stats.splash:
				hit(g, other, Damage.amount(stats.weapon, other.armor, stats.damage * 0.5), u.id)
	if stats.weapon == "tesla":
		var struck := [u.id, t.id]
		if not t.has("ready"):
			t.slow = 0.85
		for factor in [0.7, 0.5]:
			var previous: int = t.id
			for other in foe.field.candidates(t.pos, 150):
				if other.hp <= 0 or other.id in struck or Terrain.distance(t.pos, other.pos) > 150 \
						or g.weapon_owner(other) != foe.id:
					continue
				struck.append(other.id)
				_shot(g, u, look, t.pos, other)
				hit(g, other, Damage.amount("tesla", other.armor, stats.damage * factor), u.id)
				if not other.has("ready"):
					other.slow = 0.85
				t = other
				break
			if t.id == previous:
				break


static func step(g) -> void:
	var remaining := []
	var committed := {}
	for shot in g.shots:
		if shot.weapon == "torpedo":
			if g.Sea.advance(g, shot):
				remaining.append(shot)
			continue
		if shot.has("homing"):
			if Air.advance(g, shot, committed):
				remaining.append(shot)
			continue
		shot.flight -= g.TICK
		if shot.flight <= 1e-10:
			_impact(g, shot)
		else:
			remaining.append(shot)
	g.shots = remaining
	# All pursuit queries in this phase see the same footprints. A
	# collapse or a gate change can only affect the next phase.
	var planners := {"player": {}, "rival": {}}
	for u in g.shooters:
		if u.hp <= 0:
			continue
		var mobile: bool = u.has("order")
		if (mobile and u.refitting) or (not mobile and not u.working):
			continue
		var previous: float = u.cooldown
		u.cooldown = maxf(0, previous - g.TICK)
		if not mobile and u.get("second", 0):
			u.second -= 1
			if u.second == 0:
				# Check power, fire control and eligible hulls again. The
				# first barrel started this cycle's five-second reload.
				var next := _choose(g, u, u.stats, false)
				if next:
					var remaining_time: float = u.cooldown
					_fire(g, u, next, u.stats, false)
					u.cooldown = remaining_time
			continue
		if u.cooldown > 1e-10:
			continue
		var stats: Dictionary = u if mobile else u.stats
		if stats.has("rounds") and not u.rounds:
			u.rounds = stats.rounds
		if mobile and u.inside:
			var bunker: Dictionary = g.find(u.inside)
			if not bunker.get("working", false) or bunker.hp <= 0:
				continue
			stats = u.duplicate()
			stats.range += bunker.stats.bonus
		var t := _choose(g, u, stats, mobile, committed)
		if t:
			_fire(g, u, t, stats, mobile, committed)
			if not mobile and stats.get("barrels", 1) == 2:
				u.second = g.Sea.FOLLOW_UP
			# A 0.375 second burst interval is 22.5 ticks. Carry the
			# fraction between consecutive shots, never across idle time.
			if u.has("bursts") and previous > 1e-10:
				u.cooldown += minf(0, previous - g.TICK)
		elif mobile and not u.inside and not u.moving and u.order.type in ["hold", "guard"] and (g.tick + u.id) % 15 == 0:
			_pursue(g, u, planners[u.owner])
	resolve(g)


static func resolve(g) -> void:
	if g.dead.is_empty():
		return
	g.strategic.meltdowns(g)
	g.dead.sort_custom(func(a, b): return a.id < b.id)
	var changed := {}
	for record in g.dead:
		if not g.find(record.id):
			continue
		var side = g.side(record.owner)
		var data: Dictionary = g.describe(record)
		if not record.has("aboard"):
			g.alert("lost", record)
		if record.has("ready"):
			var ruin := data.duplicate()
			ruin.merge({"owner": side.id, "radius": record.radius, "angle": record.angle,
				"style": record.style, "work": record.work, "at": g.time, "burn": record.stats.get("burn", 0) * 60})
			g.ruins.append(ruin)
			g.event(side, "collapse", data)
			changed[side.id] = true
		elif record.has("rig"):
			var home: Dictionary = g.find(record.home)
			home.lost = true
			if record.kind == "freight":
				home.replacements += 1
			home.truck = 0
			g.fleet.dirty = true
			data.home = home.id
			data.kind = _loss_kind(record)
			g.event(side, "truck_lost", data)
		else:
			if record.layer == "sea":
				data.layer = "sea"
				data.why = "sunk"
				if record.get("hidden", false):
					data.hidden = true
				data.angle = record.angle
				if record.has("aboard"):
					data.aboard = record.aboard.map(func(id): return g.find(id).kind)
					g.event(side, "alert", {"kind": "lost", "id": record.id, "pos": record.pos, "aboard": data.aboard})
			if record.layer == "air":
				data.layer = "air"
				data.angle = record.angle
				if record.flight == "circling" and not record.left:
					data.why = "fuel"
			g.event(side, "destroy", data)
		if not changed.has(side.id):
			changed[side.id] = false
		side.lost[data.kind] = side.lost.get(data.kind, 0) + 1
		side.orders.lost(record)
		g.remove(record)
	g.dead.clear()
	for s in g.sides:
		if changed.has(s.id):
			g.refresh(s, changed[s.id])
			if not changed[s.id]:
				s.intel.reset(s)
				g.index_field(s)
	if Terrain.coastal:
		for s in g.sides:
			g.Sea.scan(g, s, false)
	if not g.find(g.player.hq) or not g.find(g.rival.hq):
		g.phase = "won" if not g.find(g.rival.hq) else "lost"
		g.event(g.player, "victory" if g.phase == "won" else "defeat")
