extends RefCounted
## Demand includes curtailed loads. Within each group the oldest site
## disconnects first, and a restored plant re-evaluates the complete grid.
const Crew = preload("crew.gd")


static func group(b: Dictionary) -> String:
	if b.jobs.has("weapon"):
		return "guns"
	if b.jobs.has("shield"):
		return "shields"
	if b.jobs.has("radar"):
		return "radar"
	return b.get("group", "production")


static func refresh(game, side) -> void:
	var low: bool = not side.dark.is_empty()
	side.dark.clear()
	side.supply = 0
	side.demand = 0
	var loads := {}
	for b in side.buildings:
		b.powered = b.ready and b.on
		if not b.powered or b.spell.has("blackout"):
			continue
		if b.stats.power <= 0:
			side.supply -= b.stats.power
		else:
			side.demand += b.stats.power
			var category := group(b)
			if not loads.has(category):
				loads[category] = []
			loads[category].append(b)
	var excess: int = side.demand - side.supply
	for category in side.orders.cuts:
		if category == "guns" and "grid" in side.researched:
			continue
		if excess <= 0:
			break
		for b in loads.get(category, []):
			b.powered = false
			side.dark.append(b.id)
			excess -= b.stats.power
			if excess <= 0:
				break
	side.builders_total = 0
	side.rate = 1.0
	side.radars.clear()
	side.veils.clear()
	side.shields.clear()
	side.tax = 0
	game.strategic.interceptors[side.id].clear()
	game.strategic.projectors[side.id].clear()
	game.strategic.silos[side.id] = false
	for b in side.buildings:
		b.working = b.ready and b.on and b.powered and not b.spell.has("blackout")
		if not b.working and b.has("second"):
			b.second = 0
		b.why = reason(b, side)
		if b.ready and b.has("clock"):
			game.strategic.silos[side.id] = true
		if b.ready and b.has("ration"):
			game.strategic.interceptors[side.id].append(b)
		if b.working:
			side.builders_total = mini(3, side.builders_total + b.stats.get("builders", 0))
			side.rate = maxf(side.rate, b.stats.get("rate", 1.0))
			side.tax += b.stats.get("income", 0)
			if b.jobs.has("bastion"):
				game.strategic.projectors[side.id].append(b)
			if b.jobs.has("veil"):
				side.veils.append(b)
			if b.jobs.has("radar"):
				side.radars.append(b)
			if b.jobs.has("shield"):
				side.shields.append(b)
	for s in game.sides:
		for battery in game.strategic.interceptors[s.id]:
			if not battery.manual:
				battery.ration = game.strategic.silos[game.enemy(s.id).id]
	if game.strategic.sweeps:
		game.enemy(side.id).intel.satellite(game.enemy(side.id))
	Crew.count(side)
	if low != (not side.dark.is_empty()):
		game.event(side, "power", {"low": not low})
		if not low:
			game.alert("power", game.find(side.dark[0]))
	side.last_cuts = side.orders.cuts.duplicate()


static func reason(b: Dictionary, side, include_upgrade := true) -> String:
	if b.spell.has("blackout"):
		return "Blacked out by hackers"
	if b.spell.has("lock"):
		return "Locked by hackers"
	if include_upgrade and b.ready and b.raising and b not in side.active:
		return "Waiting for a construction crew"
	if not b.ready:
		return "Under construction"
	if not b.on:
		return "Switched off"
	if not b.powered:
		return "Low power"
	if b.has("clock") and b.clock:
		if side.game.phase != "combat":
			return "Waiting for the ceasefire to end"
		if not b.paid and (side.credits < b.stats.price or side.alloy < b.stats.alloy):
			return "Needs %d credits and %d alloy" % [b.stats.price, b.stats.alloy]
	# The narrow truck row has a shorter caption than the site details.
	if b.jobs.has("trade") and b.wait:
		for id in b.freight:
			var truck: Dictionary = side.game.find(id)
			if truck and truck.rig.state == "blocked" and truck.rig.scanned == 0:
				return "Scout a way to the edge of the map"
	return b.wait
