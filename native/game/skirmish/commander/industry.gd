extends RefCounted
## Spend from the live ledger. An unstarted site is just a reservation.
const Ports = preload("ports.gd")
const GunLine = preload("gun_line.gd")
const Rampart = preload("rampart.gd")
const Strategy = preload("strategy.gd")
const Base = preload("base.gd")
const Air = preload("air.gd")
const Buildings = preload("res://game/catalogs/structures.gd")
const Projects = preload("res://game/catalogs/projects.gd")
const Siege = preload("siege.gd")
const Signals = preload("signals.gd")
const Refit = preload("../refit.gd")
const Units = preload("res://game/catalogs/units.gd")
const Terrain = preload("res://game/terrain.gd")
# Share the limit with emergency recruitment and the field commander.
const SMALL_BATTERY := 2
const ESSENTIAL := ["power", "reactor", "refinery", "factory"]
const DEFENCE := ESSENTIAL + ["barracks", "district", "radar", "cannon", "gatling", "bunker", "skyguard", "flak", "interceptor"] + GunLine.GUNS
const RESTORE := ["power", "refinery", "factory", "barracks", "district", "yard",
	"flak", "skyguard", "cannon", "gatling", "bunker", "radar", "airfield", "shield", "depot", "bureau", "veil", "lab", "freight", "shipyard", "coastal", "offshore", "reactor", "interceptor", "satellite", "silo", "bastion"] + GunLine.GUNS


# A squad marching to take a building has already promised its lot.
# Failed and cancelled captures release it along with the order.
static func committed_sites(s) -> int:
	var count: int = s.size
	for u in s.units:
		if u.order.type == "capture":
			count += 1
	return count


static func _place(s, state: Dictionary, site: Dictionary) -> bool:
	if Base.exposed_lot(s, state.plan, site.pos, site.kind):
		return false
	# A replacement does not own the lot after another project has
	# filled it. Count buildings again even when the plan says started.
	if committed_sites(s) >= state.limit and (s.credits < Buildings.price(site.kind) or not _convert(s, state, site, false, false)):
		return false
	var reason: String = s.place(site.kind, site.pos)
	if not reason:
		if site.pos not in state.started:
			state.started.append(site.pos)
		return true
	if site.kind == "bureau" and Base.unread(state) and reason in ["Cannot build here", "Unit in the way"]:
		var old: Vector2 = site.pos
		if reason == "Cannot build here":
			Signals.blocked(s, state, old)
		if _resite(s, state, site):
			if old in state.started:
				state.started[state.started.find(old)] = site.pos
			return false
	if reason != "Unit in the way":
		return false
	# Clear the whole squad together. Its usual rally point may be
	# the very reason this site is occupied.
	var blockers := []
	for u in s.units:
		if u.layer == "ground" and not u.moving and not u.inside and Terrain.distance(u.pos, site.pos) < site.radius + u.radius:
			blockers.append(u.id)
	if blockers:
		var rally: Vector2 = state.plan.apron
		if Terrain.distance(rally, site.pos) < site.radius + 250:
			for i in 8:
				var p: Vector2 = site.pos + state.plan.front.rotated(i * TAU / 8) * 390 / Terrain.GROUND
				if s.intel.known(p) and Base.clear(p, 40, state.plan.sites, 30):
					rally = p
					break
		s.move(blockers, rally)
	return false


static func _power(s, state: Dictionary, by_kind: Dictionary, occupied: Dictionary) -> void:
	var plants: Array = by_kind.get("power", [])
	for b in plants:
		if b.raising:
			return
	for b in plants:
		if b.level < 3:
			s.upgrade(b.id)
			return
	# A dock or a district can consume the last few watts before
	# the Factory reaches level three. Use the next reserved lot now.
	_expand(s, state, by_kind, occupied, 0, 0, ["power"])


# The oldest production building is usually the Refinery. Cut other
# groups first, then pause individual production loads if even the HQ
# cannot keep the whole group running. Remember only our own switches.
static func _recover(s, state: Dictionary, by_kind: Dictionary, occupied: Dictionary) -> bool:
	var shed: Array = state.get("shed", [])
	for id in shed.duplicate():
		var b: Dictionary = s.game.find(id)
		if b.get("owner") != s.id or not b.has("ready") or b.on or (
				b.stats.power <= s.supply - s.demand and not s.switch(id)):
			shed.erase(id)
	if not shed:
		state.erase("shed")
		if s.supply >= s.demand and by_kind.has("power"):
			# With both the ore road and the grid lost, reserve the
			# first tax receipts after restoring power for a new mill.
			return not by_kind.has("refinery") and s.credits < Buildings.price("refinery") and state.plan.sites.any(
					func(site): return site.kind == "refinery" and site.pos in state.started and not _exposed(s, site))
	var mills: Array = by_kind.get("refinery", [])
	var stalled := mills.is_empty() or mills.all(func(b): return b.id in s.dark)
	if stalled and mills:
		for i in s.orders.cuts.size():
			if s.orders.cuts.back() == "production":
				break
			s.orders.change("auto/cut/production/down")
		for b in s.buildings:
			if mills.any(func(m): return m.working):
				break
			if b.working and b.stats.power > 0 and b.kind != "refinery" and not b.jobs.has("builders") and not s.switch(b.id):
				shed.append(b.id)
				state.shed = shed
	if s.builders_used >= s.builders_total or s.buildings.any(func(b): return b.raising and b.stats.power < 0):
		return true
	# Do not liquidate the base during a temporary hacker blackout.
	if s.buildings.any(func(b): return b.stats.power < 0 and b.spell.has("blackout")):
		return true
	if stalled and s.credits < Buildings.price("power"):
		for kind in ["depot", "shield", "veil", "freight", "yard", "bunker", "barracks", "gatling", "cannon", "radar"]:
			for b in by_kind.get(kind, []):
				if b.spent > 0 and not _needed_at_home(s, b) and Base.may_sell(s, state.plan, b) and not s.sell(b.id):
					occupied.erase(b.pos)
					break
			if s.credits >= Buildings.price("power"):
				break
	for kind in ["power", "reactor"]:
		for site in state.plan.sites:
			if site.kind != kind or site.pos not in state.started or occupied.has(site.pos) or s.missing(kind):
				continue
			if s.credits < Buildings.price(kind):
				return true
			if Base.exposed_lot(s, state.plan, site.pos, site.kind) or _exposed(s, site) or s.problem(kind, site.pos) in ["Site occupied", "Unit in the way"]:
				var old: Vector2 = site.pos
				if _resite(s, state, site):
					state.started.erase(old)
				elif _exposed(s, site):
					continue
			if _place(s, state, site):
				return true
	_power(s, state, by_kind, occupied)
	if s.supply < s.demand and committed_sites(s) >= state.limit and s.builders_used < s.builders_total \
			and s.credits >= Buildings.price("power") and not s.buildings.any(func(b): return b.kind == "power" and (b.raising or b.level < 3)):
		_replace_lot(s, state, by_kind)
		return true
	# Losing the Lab and Reactor together can leave only maxed
	# Plants. A provisional Plant buys time to rebuild the Lab.
	if s.builders_used < s.builders_total and committed_sites(s) < state.limit and s.credits >= Buildings.price("power") \
			and s.supply < s.demand and not s.buildings.any(func(b): return b.kind == "power" and (b.raising or b.level < 3)):
		var site := {"kind": "power", "radius": Buildings.spec("power").radius, "pos": Vector2.INF}
		if _resite(s, state, site) and not s.place("power", site.pos):
			state.plan.get_or_add("retire", []).append(site.pos)
	return true


# A full base cannot restore the grid by upgrading a maxed plant.
static func _replace_lot(s, state: Dictionary, by_kind: Dictionary) -> void:
	for kind in ["shield", "depot", "freight", "veil", "yard", "bureau", "flak"]:
		if kind == "bureau" and Base.unread(state):
			continue
		for b in by_kind.get(kind, []):
			if not Base.may_sell(s, state.plan, b) or s.sell(b.id):
				continue
			state.started.erase(b.pos)
			state.plan.retire.erase(b.pos)
			var plant := {"kind": "power", "pos": b.pos, "radius": Buildings.spec("power").radius}
			if s.problem("power", plant.pos) and not _resite(s, state, plant):
				return
			for site in state.plan.sites:
				if site.pos == b.pos:
					site.merge(plant, true)
					_place(s, state, site)
					return
			if not s.place("power", plant.pos):
				state.plan.retire.append(plant.pos)
			return


static func _exposed(s, site: Dictionary) -> bool:
	for b in Base.ground_guns(s):
		var d := Terrain.distance(b.pos, site.pos)
		if d >= b.stats.get("minimum", 0) and d <= maxf(b.stats.range, 330 if b.jobs.has("garrison") else 0):
			return true
	return false


# In a short lane replacing each lost guard can cost the next upgrade.
static func _raided(s, state: Dictionary) -> bool:
	return state.limit > 8 and state.plan.has("threat") and not state.sortie and s.lost.get("truck", 0) > 0


static func _exhausted(s, state: Dictionary, kind: String) -> bool:
	var losses: int = s.lost.get(kind, 0)
	if state.limit > 8 and state.plan.has("threat") and s.game.phase == "combat" and not state.sortie and losses >= 2:
		return true
	return losses >= 2 and (Siege.reserve(s, state) or (losses >= 6 and Siege.active(s, state)))


static func _build(s, state: Dictionary, by_kind: Dictionary, occupied: Dictionary, regroup := false) -> void:
	if s.builders_used >= s.builders_total:
		return
	var plans: Array = state.plan.sites
	var plants: Array = by_kind.get("power", [])
	var reserve := 250 if s.trucks else 0
	var spare: int = s.supply - s.demand
	for b in s.buildings:
		if b.raising and b.stats.power > 0:
			spare -= b.stats.power if not b.ready else 5
	for kind in RESTORE:
		if regroup and kind not in DEFENCE:
			continue
		# A visible battery can outrange the guns on this footprint.
		# After two losses fund a mobile battery to clear it first.
		if kind in ["gatling", "cannon", "tesla", "bunker"] and _exhausted(s, state, kind):
			continue
		for site in plans:
			if site.kind != kind or occupied.has(site.pos) or site.pos not in state.started or s.missing(kind):
				continue
			# A forward crew still owes us a reading. At home, or once
			# the report is in, keep the existing layout and its exits.
			if kind == "bureau" and Base.unread(state) and site.get("forward") and state.plan.get("losses", {}).has(site.pos):
				var old: Vector2 = site.pos
				if s.credits < Buildings.price(kind):
					continue
				if s.scouted.has(state.goal):
					site.pos = Signals.forward_site(s, state, site, s.scouted[state.goal].pos)
				if site.pos == old and not _resite(s, state, site):
					continue
				state.started[state.started.find(old)] = site.pos
			elif Base.exposed_lot(s, state.plan, site.pos, site.kind):
				var old: Vector2 = site.pos
				if kind not in ESSENTIAL or not _resite(s, state, site):
					continue
				state.started[state.started.find(old)] = site.pos
			elif _exposed(s, site):
				continue
			if Buildings.spec(kind).power > maxi(0, spare):
				_power(s, state, by_kind, occupied)
				return
			# Rebuilding a traced Bureau is a chance to change sites.
			# Even a successful probe is too costly after three field losses.
			if kind == "bureau" and state.offensive and s.scouted.has(state.goal) and s.credits >= Buildings.price(kind) \
					and (Signals.stranded(s, state) or s.lost.get("operator", 0) >= 3):
				var target: Vector2 = s.scouted[state.goal].pos
				if Terrain.distance(site.pos, target) > Buildings.stats(kind).reach:
					var p := Signals.forward_site(s, state, site, target)
					if p != site.pos and Base.unread(state):
						site.forward = true
					state.started[state.started.find(site.pos)] = p
					site.pos = p
			if _place(s, state, site) or s.credits < Buildings.price(kind):
				return
	if regroup:
		_expand(s, state, by_kind, occupied, spare, 0, DEFENCE)
		return
	# The Lab needs forty spare power before it can unlock the
	# Reactor. A single maxed plant can be five short after housing.
	if state.has("strategy") and not by_kind.has("reactor") and plants and plants.all(func(b): return b.level == 3):
		var demand: int = 0 if by_kind.has("lab") else Buildings.spec("lab").power
		if not by_kind.has("radar"):
			demand += Buildings.spec("radar").power
		if state.strategy.get("alarm") and not by_kind.has("interceptor"):
			demand += Buildings.spec("interceptor").power
		if spare < demand:
			if _expand(s, state, by_kind, occupied, spare, 0, ["power"]):
				return
			for b in s.buildings:
				if b.pos in state.plan.retire and b.stats.power > 0 and not _needed_at_home(s, b) and Base.may_sell(s, state.plan, b) and not s.sell(b.id):
					state.plan.retire.erase(b.pos)
					return
	if spare < 0:
		_power(s, state, by_kind, occupied)
		return
	if state.get("strategy", {}).get("alarm") and not by_kind.has("interceptor"):
		if _expand(s, state, by_kind, occupied, spare, 0, Strategy.DEFENSE):
			return
	if state.get("line", {}).get("wanted") and not state.line.get("ready"):
		if _expand(s, state, by_kind, occupied, spare, reserve, GunLine.GUNS):
			return
	if Rampart.step(s, state):
		return
	if state.limit == 22 and state.get("line", {}).get("ready"):
		# A Yard pays for a second crew while there is still a queue of
		# new sites. Do not buy it for the final lot of a mature base.
		if not by_kind.has("yard") and s.size <= state.limit - 3 and spare >= Buildings.spec("yard").power \
				and s.credits >= Buildings.price("yard") + reserve and _expand(s, state, by_kind, occupied, spare, reserve, ["yard"]):
			return
		if _expand(s, state, by_kind, occupied, spare, reserve, GunLine.SPECIALTY[state.style]):
			return
	if state.get("strategy", {}).get("full"):
		if _expand(s, state, by_kind, occupied, spare, reserve, ["district"]):
			return
		for district in by_kind.get("district", []):
			if district.level < 3 and not district.raising:
				if spare < 5:
					_power(s, state, by_kind, occupied)
				elif s.credits >= Buildings.price("district", district.level + 1) + reserve:
					s.upgrade(district.id)
				return
	# New air sightings take precedence over optional upgrades. Use the
	# barracks if we have one, otherwise a radar battery on a small lot.
	var air: Dictionary = state.get("air", {})
	if air.get("flak"):
		if Air.Defense.move_flak(s, state):
			return
		var defense := ["flak", "skyguard"]
		if not plans.any(func(site): return site.kind == "flak"):
			defense.append("radar")
		if _expand(s, state, by_kind, occupied, spare, 0, defense):
			return
	if state.has("sea") and (state.sea.has("shipyard") or state.sea.has("coastal")):
		if _expand(s, state, by_kind, occupied, spare, reserve, ["radar", "district"] if not by_kind.has("district") else ["radar"]):
			return
		# Operators have the longest march on a coast. Send them before
		# the fleet, which needs several upgrades first.
		if state.limit < Base.LIMIT.large and Base.unread(state) and _expand(s, state, by_kind, occupied, spare, reserve, ["bureau"]):
			return
		if _expand(s, state, by_kind, occupied, spare, reserve, Ports.SITES):
			return
		if by_kind.has("shipyard") and s.ships and s.crew_total >= 14:
			var dock: Dictionary = by_kind.shipyard[0]
			if dock.working and not dock.raising and dock.level < 3 and s.credits >= Buildings.price("shipyard", dock.level + 1) + reserve:
				if spare < 5:
					_power(s, state, by_kind, occupied)
				else:
					s.upgrade(dock.id)
				return
	# During an ore blockade the first housing block and heavy guns
	# take precedence over a runway. Anti-air still has first call.
	var raided := _raided(s, state)
	if air.get("field") and not raided and _expand(s, state, by_kind, occupied, spare, reserve, ["radar", "airfield"]):
		return
	if (raided or by_kind.has("airfield")) and not by_kind.has("district") and _expand(s, state, by_kind, occupied, spare, reserve, ["district"]):
		return
	# More tax and crew first, then speed up the first ore run and unlock
	# heavy armor. Alternate growth and upgrades so neither starves.
	for step in [["hq", 2], ["refinery", 2], ["hq", 3], ["factory", 2],
			["district", 2], ["airfield", 2], ["factory", 3], ["refinery", 3], ["barracks", 2]]:
		var kind: String = step[0]
		if not by_kind.has(kind):
			continue
		var b: Dictionary = by_kind[kind][0]
		if b.pos in state.plan.retire or b.raising or b.level >= step[1] or s.missing(kind):
			continue
		if b.stats.power > 0 and spare < 5:
			_power(s, state, by_kind, occupied)
		elif s.credits >= Buildings.price(kind, b.level + 1) + reserve:
			s.upgrade(b.id)
		return
	for b in by_kind.get("veil", []):
		if b.working and b.level < 3 and not b.raising and b.stats.cover < Terrain.distance(b.pos, plans[0].pos):
			if spare < 5:
				_power(s, state, by_kind, occupied)
			elif s.credits >= Buildings.price("veil", b.level + 1) + reserve:
				s.upgrade(b.id)
			return
	if raided and s.credits < 1800 and by_kind.has("district") and s.crew_total - s.crew_used >= 3:
		return
	if state.get("strategy", {}).get("full") and not by_kind.has("silo"):
		if _expand(s, state, by_kind, occupied, spare, reserve, ["radar", "lab", "reactor", "satellite", "silo"]):
			return
	if state.has("strategy"):
		# A second district pays taxes throughout the long build and
		# keeps the factory working while the first column is away.
		if _expand(s, state, by_kind, occupied, spare, reserve, ["district", "radar", "lab"] + Strategy.SITES):
			return
	if _expand(s, state, by_kind, occupied, spare, reserve, []):
		return
	if Siege.reserve(s, state) and s.game.time >= 1200 and s.credits < 1800:
		return
	for kind in ["district", "refinery", "factory", "satellite", "silo", "bastion", "interceptor", "coastal", "offshore", "airfield", "flak", "skyguard", "yard", "bunker", "barracks", "cannon",
			"depot", "tesla", "gatling", "shield", "radar", "power", "lab", "freight"]:
		for b in by_kind.get(kind, []):
			if b.pos in state.plan.retire or b.raising or b.level == 3 or s.missing(kind):
				continue
			if b.stats.power > 0 and spare < 5:
				_power(s, state, by_kind, occupied)
			elif s.credits >= Buildings.price(kind, b.level + 1) + reserve:
				s.upgrade(b.id)
			return


static func _expand(s, state: Dictionary, by_kind: Dictionary, occupied: Dictionary, spare: int,
		reserve: int, priority: Array) -> bool:
	var plants: Array = by_kind.get("power", [])
	for site in state.plan.sites:
		if priority and site.kind not in priority:
			continue
		if site.kind == "yard" and s.size >= state.limit - 1 and state.get("strategy", {}).get("full") and state.plan.sites.any(
				func(other): return other.pos not in state.started and other.kind != "yard"):
			continue
		if site.kind == "veil" and not by_kind.has("bureau"):
			continue
		if site.pos in state.started or s.missing(site.kind):
			continue
		var urgent: bool = site.kind in GunLine.GUNS or site.kind in ["flak", "skyguard", "airfield", "power"] or (state.has("strategy") and site.kind not in Ports.SITES)
		if Base.exposed_lot(s, state.plan, site.pos, site.kind) and (site.kind not in ESSENTIAL or not _resite(s, state, site)):
			continue
		if _exposed(s, site) and (not urgent or not _resite(s, state, site)):
			continue
		if occupied.has(site.pos) and site.pos not in state.plan.retire:
			continue
		if Buildings.spec(site.kind).power > maxi(spare, 0):
			if site.kind in GunLine.GUNS and plants.all(func(b): return b.level == 3):
				if _expand(s, state, by_kind, occupied, spare, 0, ["power"]):
					return true
				continue
			_power(s, state, by_kind, occupied)
			return true
		# The Barracks is still needed to build the gate. A conversion
		# can take its lot after the wall or an unsuccessful survey.
		var keep: bool = state.limit > 8 and not state.plan.has("barrier") and not state.plan.has("wall_turn") and not state.danger
		if keep and by_kind.get("barracks", []).any(
				func(b): return Terrain.distance(b.pos, site.pos) < b.radius + site.radius + 8):
			if not _resite(s, state, site):
				continue
		# A retired gun can overlap the edge of the runway even when
		# their centres differ. Sell the obstruction before placement.
		var overlap: bool = s.buildings.any(func(b): return b.pos in state.plan.retire and \
				Terrain.distance(b.pos, site.pos) < b.radius + site.radius + 8)
		var cost := Buildings.price(site.kind) + reserve
		if s.credits < cost and not (site.kind in ["flak", "skyguard"] and state.plan.retire):
			return true
		if overlap and not _convert(s, state, site, true, keep):
			if not urgent or not _resite(s, state, site):
				continue
		if committed_sites(s) >= state.limit or s.credits < cost:
			if not _convert(s, state, site, false, keep) and not _free_lot(s, state, site, plants):
				continue
		if s.credits < cost:
			return true
		if urgent and s.problem(site.kind, site.pos) in ["Site occupied", "Scout this area first", "Unit in the way"]:
			if not _resite(s, state, site) and not s.intel.known(site.pos) and s.game.phase == "prep":
				for u in s.units:
					if u.kind == "scout" and not u.moving and not u.inside:
						s.move([u.id], site.pos)
						break
		if _place(s, state, site):
			return true
	return false


# An inherited outpost or an occupied shoreline can leave a reserved
# battery exposed. Check a few nearby lots against the same public
# placement rules as the player, keeping the factory exit clear.
static func _resite(s, state: Dictionary, site: Dictionary) -> bool:
	if s.credits < Buildings.price(site.kind):
		return false
	var home: Vector2 = state.plan.sites[0].pos
	var others: Array = state.plan.sites.filter(func(b): return b.pos != site.pos)
	var toward: Vector2 = state.plan.front * (-1 if site.kind == "airfield" else 1)
	if state.has("strategy"):
		others = others.filter(func(b): return b.pos in state.started or b.kind == "reactor")
	var rings := [300, 450, 600]
	if site.kind in Strategy.SITES or site.kind in GunLine.GUNS or site.kind in ["lab", "radar", "power", "airfield"] or state.has("strategy"):
		rings.append_array([750, 900, 375, 525, 675, 825, 975, 1050, 1125])
	# Try the gaps between spokes on a crowded base. Keep the
	# factory lane and the Reactor exclusion zone in both passes.
	for ring in rings.size() * 2:
		var distance: int = rings[ring % rings.size()]
		var tight := ring >= rings.size()
		for i in 12:
			var turn := ceili(i * 0.5) * (-1 if i % 2 else 1)
			var pos: Vector2 = home + toward.rotated((turn + (0.5 if tight else 0.0)) * TAU / 12) * distance / Terrain.GROUND
			if Terrain.distance(pos, state.plan.apron) < site.radius + 95 or not Base.clear(pos, site.radius, others, 20 if tight else 60):
				continue
			if Base.obstructs(state.plan, pos, site.radius) or Base.exposed_lot(s, state.plan, pos, site.kind):
				continue
			if site.kind == "bureau" and Signals.avoid(state, pos):
				continue
			if state.has("strategy") and not Strategy.safe({"sites": others}, site.kind, pos):
				continue
			if not s.problem(site.kind, pos) and not _exposed(s, {"pos": pos}):
				site.pos = pos
				site.erase("forward")
				return true
	return false


# Shore sites compete with the perimeter for lots. Keep guns engaged
# at home, and wait for a mobile guard before selling the last one.
static func _needed_at_home(s, b: Dictionary, unread := false) -> bool:
	if not Terrain.coastal or not b.working or not b.jobs.has("weapon") or "ground" not in b.stats.aims:
		return false
	# A visitor cannot fire during the truce. It must not hold up the
	# first Bureau indefinitely, but the last guard still has to stay.
	if not (unread and s.game.phase == "prep"):
		for c in s.contacts():
			if c.kind and c.kind not in ["truck", "freight"] and Terrain.distance(c.pos, b.pos) <= b.stats.range + 160 \
					and Units.spec(c.kind).get("layer") == "ground":
				return true
	if s.buildings.any(func(other): return other.id != b.id and other.working and other.jobs.has("weapon") and "ground" in other.stats.aims):
		return false
	var home: Vector2 = s.game.find(s.hq).pos
	return not s.units.any(func(u): return u.layer == "ground" and u.damage and "ground" in u.aims and not u.inside \
		and not u.retreating and not u.refitting and Terrain.distance(u.pos, home) < 750)


static func _convert(s, state: Dictionary, site: Dictionary, overlap: bool, keep_barracks: bool) -> bool:
	# A retired site may still be training or under construction.
	var plan: Dictionary = state.plan
	var choices := []
	for b in s.buildings:
		if b.pos not in plan.get("retire", []) or _needed_at_home(s, b, Base.unread(state)):
			continue
		if keep_barracks and b.kind == "barracks":
			continue
		if b.working and b.stats.power < 0 and s.supply + b.stats.power < s.demand + maxi(0, Buildings.spec(site.kind).power):
			continue
		if overlap and Terrain.distance(site.pos, b.pos) >= site.radius + b.radius + 8:
			continue
		choices.append(b)
	choices.sort_custom(func(a, b): return Terrain.distance(site.pos, a.pos) < Terrain.distance(site.pos, b.pos))
	for old in choices:
		if Base.may_sell(s, plan, old) and not s.sell(old.id):
			plan.retire.erase(old.pos)
			return true
	return false


# An inherited base can have more occupied housing than the new plan.
# Once the Reactor is live, the smaller backup Plant can yield its lot.
static func _free_lot(s, state: Dictionary, site: Dictionary, plants: Array) -> bool:
	if site.kind not in Strategy.SITES or not s.buildings.any(func(b): return b.kind == "reactor" and b.working):
		return false
	var spare: int = s.supply - s.demand - Buildings.spec(site.kind).power
	var smallest := {}
	for b in plants:
		if plants.size() > 1 and b.working and spare + b.stats.power >= 0 and (not smallest or b.level < smallest.level):
			smallest = b
	var choices := [smallest] if smallest else []
	for b in s.buildings:
		if b.kind in ["shield", "depot", "freight", "veil"] and b.kind not in state.get("line", {}).get("proven", []):
			choices.append(b)
	for b in choices:
		if Base.may_sell(s, state.plan, b) and not s.sell(b.id):
			state.started.erase(b.pos)
			state.plan.retire.erase(b.pos)
			return true
	return false


# Find an unexplored trade exit before sending the scout on another raid.
static func explore_trade_route(s, scout: Dictionary) -> bool:
	const Trade = preload("../jobs/trade.gd")
	for b in s.buildings:
		var lead := Trade.lead(s, b, scout)
		if lead.is_finite() and s.move([scout.id], lead) == "":
			return true
	return false


static func _services(s, state: Dictionary) -> void:
	for b in s.buildings:
		if not b.working:
			continue
		if b.kind == "freight":
			var mode := "sell" if s.alloy >= 40 and not state.danger else "hold"
			if b.trade != mode:
				s.trade(b.id, mode)
		if b.kind == "lab" and not b.project:
			var projects := ["armor" if state.style == "armor" else "mining",
				"ghost" if state.style == "shadow" else "loaders", "barrels"]
			# A staffed Shadow Bureau has its operators and can replenish
			# the treasury. Spend the hiring reserve on the first project.
			var reserve := 450
			if state.style == "shadow" and s.hackers and not s.researched and not state.danger:
				reserve = 0
			for id in projects:
				if id not in s.researched and s.credits >= Projects.spec(id).price + reserve and s.research(b.id, id) == "":
					break


# Compare full minutes so a single delivery does not set the budget.
# While the road is failing and the column is broken, replace fighting
# strength before restarting research, trade and other optional work.
static func _regroup(s, state: Dictionary) -> bool:
	var plan: Dictionary = state.plan
	if s.game.tick % 3600 == 1:
		if s.per_minute < plan.get("income", 0):
			plan.lean = s.game.tick + 120 * 60
		plan.income = s.per_minute
	if s.game.phase != "combat" or s.game.tick >= plan.get("lean", 0) or state.wave:
		return false
	if not state.failed and not state.danger and not plan.get("losses"):
		return false
	var ready := 0
	for u in s.units:
		if u.layer == "ground" and u.damage and not u.inside and not u.retreating and not u.refitting:
			ready += 1
	return ready < 4


# On a coast fill both halves of the assault before buying optional
# buildings and upgrades. Count orders already paid for, including cargo.
static func _battery(s, state: Dictionary, by_kind: Dictionary, counts: Dictionary) -> bool:
	if not state.has("sea") or s.game.time < Siege.JOINT_ASSAULT or not Siege.active(s, state):
		return false
	if not by_kind.has("refinery") or not by_kind.has("factory"):
		return false
	var guns: int = counts.get("siege", 0)
	var need := Siege.strength(s, state, guns) + (4 if state.sea.has("shipyard") else 0)
	if guns >= need:
		return false
	if by_kind.refinery.any(func(b): return b.lost) and s.credits < 250:
		return true
	if not counts.get("lander") and by_kind.has("shipyard"):
		var dock: Dictionary = by_kind.shipyard[0]
		if dock.working and not dock.queue and s.crew_used < s.crew_total:
			s.train(dock.id, "lander")
			return true
	if s.crew_total - s.crew_used < Units.spec("siege").crew:
		return false
	var ready := false
	for factory in by_kind.factory:
		if not factory.working or factory.level < 3:
			continue
		ready = true
		if factory.queue.size() < factory.stats.lines:
			s.train(factory.id, "siege")
			return true
	return ready


static func step(s, state: Dictionary) -> void:
	Base.service(s, state.plan)
	Base.watch(s, state.plan)
	var regroup := _regroup(s, state)
	var by_kind := {}
	var occupied := {}
	var counts := {}
	for b in s.buildings:
		if not by_kind.has(b.kind):
			by_kind[b.kind] = []
		by_kind[b.kind].append(b)
		occupied[b.pos] = true
		if b.jobs.has("produce") and not b.jobs.has("pads") and not b.has("dock"):
			var post: Vector2 = state.plan.apron
			if b.kind == "factory":
				post = Siege.rally(s, state)
			if b.rally != post:
				s.rally(b.id, post)
		for kind in b.queue:
			counts[kind] = counts.get(kind, 0) + 1
	for u in s.units:
		counts[u.kind] = counts.get(u.kind, 0) + 1
	if _recover(s, state, by_kind, occupied):
		return
	if _battery(s, state, by_kind, counts):
		return
	_build(s, state, by_kind, occupied, regroup)
	if regroup:
		if state.limit == 8 and counts.get("siege", 0) >= SMALL_BATTERY:
			return
		# A rebuilt Works needs an upgrade before it can replace tanks.
		# Let the Barracks defend it while the builders are occupied.
		var rebuilding := false
		for factory in by_kind.get("factory", []):
			if factory.working and factory.queue.size() < factory.stats.lines:
				if factory.level < Units.spec("tank").level:
					rebuilding = true
					if not factory.raising and s.builders_used < s.builders_total \
							and s.credits >= Buildings.price("factory", factory.level + 1):
						s.upgrade(factory.id)
					continue
				if factory.level == 3 and s.alloy >= Units.spec("siege").alloy:
					s.train(factory.id, "siege")
				else:
					s.train(factory.id, "tank")
				return
		for barracks in by_kind.get("barracks", []):
			if barracks.working and not barracks.queue:
				if barracks.level >= Units.spec("rocket").level:
					s.train(barracks.id, "rocket")
				elif rebuilding:
					s.train(barracks.id, "rifle")
				return
		return
	_services(s, state)
	# A captured refinery stops deliveries. The stockpile can still pay for troops.
	if not by_kind.has("power") or not by_kind.has("factory"):
		return
	# Spend surplus beyond the next replacement and training bill on
	# range. Never interrupt a march, emergency defence or withdrawal.
	var late := Siege.active(s, state)
	var contested := late and Siege.reserve(s, state)
	# Save for one site at a time. Keep replacing lost guns below
	# half strength, even while waiting for the expensive Silo.
	var saving := false
	if state.get("strategy", {}).get("full"):
		for kind in Strategy.SITES:
			if not by_kind.has(kind):
				saving = true
				break
		for silo in by_kind.get("silo", []):
			if silo.ready and not silo.paid and silo.clock:
				saving = true
	# Four pieces can hold the approaches. Keep the crews together
	# instead of spending the site budget on an endless scout war.
	if saving and s.credits < 6500 and s.game.time < Siege.clock(state, Siege.MOBILIZE):
		if counts.get("siege", 0) >= (6 if state.danger.get("kind") == "siege" else 4):
			return
		if by_kind.has("refinery") and s.alloy >= Units.spec("siege").alloy:
			for factory in by_kind.factory:
				if factory.working and factory.queue.size() < factory.stats.lines:
					s.train(factory.id, "siege")
					return
	var threshold := 700 if contested else (1350 if late else 2350)
	if not saving and s.credits >= threshold and s.alloy >= 26 and (not state.danger or contested):
		for u in s.units:
			if u.kind == "siege" and u.level < (2 if contested and s.credits < 1350 else 3) and not u.moving and not u.refitting \
					and not u.inside and not u.retreating and u.id not in state.wave and u.id not in state.get("sea", {}).get("troops", []):
				if state.has("countdown") and state.countdown <= Refit.DURATION[u.level - 1]:
					continue
				s.refit(u.id)
				break
	var small: bool = state.limit == 8
	var goals := {"rifle": 0 if small else 1, "tank": 1 if small else 2,
		"rocket": 0 if small else 3, "scout": 0 if small else (1 if state.style == "armor" else 3),
		"siege": SMALL_BATTERY if small else 15}
	if state.style == "shadow" and not small:
		goals.scout = 2
		goals.engineer = 1
	if small and s.game.time >= 1080 and s.crew_total >= 18 and state.get("air", {}).get("losses"):
		goals.scout = 1
	if state.counter:
		if not small:
			goals.siege += 3
		goals.tank = 0 if small else 1
	if late:
		# Leave crew and cash for heavy guns. Engineers follow the
		# assault and can take abandoned structures under observation.
		goals = {"siege": 17 if state.limit == 22 else 10, "engineer": 2, "scout": 1}
	# Do not keep pouring scouts and engineers into the same fight.
	for kind in ["engineer", "scout", "rocket", "rifle", "tank"]:
		if _exhausted(s, state, kind):
			goals.erase(kind)
	if state.get("air", {}).get("tracks") and state.air.get("tank"):
		goals = {"flaktrack": 1}.merged(goals)
	if state.get("air", {}).get("flak") and not by_kind.has("flak") and not by_kind.has("skyguard") and s.credits < 400:
		return
	var reserve := 250
	if state.has("sea"):
		reserve += Ports.train(s, by_kind, counts, state)
	reserve += Air.train(s, by_kind.get("airfield", []), counts, state)
	var seats := 0
	if by_kind.has("radar") and state.plan.sites.any(func(site): return site.kind == "bureau"):
		if not by_kind.has("bureau") or Signals.saving_for_move(s, state, by_kind.bureau[0]):
			reserve += Buildings.price("bureau")
		seats = maxi(0, (2 if state.get("breached") and state.offensive else 1) - s.hackers.size())
	for kind in goals:
		if counts.get(kind, 0) >= goals[kind]:
			continue
		var spec := Units.spec(kind)
		if s.alloy < spec.alloy or s.crew_used + spec.crew + seats > s.crew_total:
			continue
		for b in by_kind.get(spec.from, []):
			if b.pos in state.plan.retire or not b.working or b.level < spec.level or b.queue.size() >= b.stats.lines:
				continue
			if s.credits >= spec.price + reserve:
				s.train(b.id, kind)
			return


# Only active production lines count. Queued orders behind them have
# no reliable finish time, and a locked factory makes no progress.
static func arriving(s, seconds: int) -> int:
	var guns := 0
	for u in s.units:
		if u.kind == "siege" and u.refitting and (1.0 - u.refit_progress) * Refit.DURATION[u.level - 1] <= seconds:
			guns += 1
	for b in s.buildings:
		if not b.working or b.spell.has("lock") or "siege" not in b.queue:
			continue
		for i in mini(b.queue.size(), b.progress.size()):
			if b.queue[i] == "siege" and b.progress[i] < 1.0 and (1.0 - b.progress[i]) * Units.seconds("siege") <= seconds:
				guns += 1
	return guns


# A small outpost has only one production line and no spare crew.
# Fund the next column and the works to train it before emptying the base.
static func can_replace(s, seconds := 0) -> bool:
	var fund := Buildings.price("refinery")
	for level in [1, 2, 3]:
		fund += Buildings.price("factory", level)
	for u in s.units:
		if u.kind == "siege" and u.level < 3:
			return false
		if u.kind in ["siege", "tank"]:
			fund += Units.spec(u.kind).price
	return s.credits + floori(s.tax * seconds / 60.0) >= fund
