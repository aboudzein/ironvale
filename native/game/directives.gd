extends "res://game/automation/policy.gd"
## Standing orders issue the same commands as the player. No policy can bypass
## the mission's placement, route, power, price, crew or technology checks.
const Census = preload("res://game/automation/census.gd")
const HEAVY_FIRST := ["siege", "tank", "scout"]
var last := ""
var _blocked := ""


func _record(g, note: String) -> void:
	last = note
	g.events.append({"type": "automatic", "text": note})


func step(g, first: int) -> void:
	# A rally is a movement order for new arrivals, independent of spending.
	if dispatch.rally != Dispatch.IDLE:
		for i in range(first, g.events.size()):
			var event: Dictionary = g.events[i]
			if event.type == "trained":
				var error := dispatch.send(g, event.id)
				if not error.is_empty():
					g.events.append({"type": "rally_blocked", "text": error})
	if not enabled or not g.no_rush:
		return
	_ticks += 1
	if _ticks < Industry.TICKS_PER_SECOND:
		return
	_ticks = 0
	_blocked = ""
	var census := Census.new(g, levels)
	if priority == "army":
		_production(g, census, true)
		_city(g, census, true)
	else:
		var count: int = g.buildings.size()
		var top_level := census.top
		_city(g, census, true)
		# A new works or an upgrade can unlock heavy orders in this very tick.
		if count != g.buildings.size() or (top_level > 0 and not census.upgrades.factory.is_empty()):
			census = Census.new(g, levels)
		_production(g, census, true)


func _funds(g, cost: int, name: String) -> String:
	var shortfall: int = cost + reserve - g.credits
	if shortfall > 0:
		return "Saving %d more credits for %s" % [shortfall, name]
	return ""


func _city(g, census: Census, execute: bool) -> String:
	var waiting := ""
	# Try sites in the commander's order. A blocked lot must not prevent a
	# later power plant or refinery from getting the city moving again.
	for site in dispatch.plans:
		var spec: Dictionary = g.catalog[site.kind]
		var issue := _funds(g, spec.cost, spec.name)
		if issue.is_empty():
			issue = g.can_build(site.kind, site.pos)
		if issue.is_empty():
			if not execute:
				return "Build %s for %d credits" % [spec.name, spec.cost]
			issue = g.build(site.kind, site.pos)
			if issue.is_empty():
				_record(g, "Built %s    −%d credits" % [spec.name, spec.cost])
				return ""
			_blocked = issue
		if waiting.is_empty():
			waiting = issue
	# Upgrade the economy before heavier consumers. A power plant can
	# unblock a stalled construction site even if it was placed later.
	for department in ["power", "refinery", "district", "factory", "defense"]:
		for index: int in census.upgrades[department]:
			var b: Dictionary = g.buildings[index]
			var name: String = g.catalog[b.kind].name
			var cost: int = g.upgrade_cost(index)
			var issue := _funds(g, cost, name)
			if issue.is_empty():
				issue = g.can_upgrade(index)
			if not issue.is_empty():
				if waiting.is_empty():
					waiting = issue
				continue
			if not execute:
				return "Upgrade %s to level %d for %d credits" % [name, b.level+1, cost]
			if g.upgrade(index).is_empty():
				_record(g, "%s reached level %d    −%d credits" % [name, b.level, cost])
				return ""
	return waiting


func _production(g, census: Census, execute: bool) -> String:
	var waiting := ""
	for site in census.idle:
		for kind in HEAVY_FIRST:
			var unit: Dictionary = Industry.UNITS[kind]
			if not census.needs(kind, targets) or unit.level > g.buildings[site].level:
				continue
			var issue := _funds(g, unit.cost, unit.name)
			if issue.is_empty() and g.industry.alloy - unit.alloy < alloy:
				issue = "Waiting for %d more alloy for %s" % [alloy + unit.alloy - g.industry.alloy, unit.name]
			if issue.is_empty():
				issue = g.industry.can_enqueue(site, kind, g.credits, g.buildings, g.army)
			if not issue.is_empty():
				if waiting.is_empty():
					waiting = issue
				continue
			if not execute:
				return "Train %s for %d credits and %d alloy" % [unit.name, unit.cost, unit.alloy]
			if g.train(site, kind).is_empty():
				census.queued[kind] += 1
				_record(g, "Queued %s    −%d credits    −%d alloy" % [unit.name, unit.cost, unit.alloy])
				break
	if census.blocked:
		return "Factory exit blocked. Move vehicles away from the doors."
	if not waiting.is_empty():
		return waiting
	for kind in CLASSES:
		if not census.needs(kind, targets):
			continue
		if census.top == 0:
			return "Build or plan a Vehicle Works to begin training."
		var unit: Dictionary = Industry.UNITS[kind]
		if unit.level > census.top:
			return "%s needs a level %d Vehicle Works." % [unit.name, unit.level]
		return "Waiting for a free production line."
	if census.producing:
		return "Factories are finishing paid orders."
	return ""


func _status(g, census: Census) -> String:
	if not enabled:
		return "Spending paused. Paid orders still finish."
	if not _blocked.is_empty() and not dispatch.plans.is_empty():
		return _blocked
	var city := _city(g, census, false)
	var force := _production(g, census, false)
	if priority == "army" and not force.is_empty():
		return force
	if not city.is_empty():
		return city
	if not force.is_empty():
		return force
	if targets.values().max() == 0 and levels.values().max() == 1:
		return "Set targets or mark a site to give your city work."
	return "All current targets met. Standing by for new sites."


func report(g) -> Dictionary:
	var census := Census.new(g, levels)
	return {
		"enabled": enabled, "reserve": reserve, "alloy": alloy, "priority": priority,
		"targets": targets.duplicate(), "levels": levels.duplicate(),
		"active": census.active, "queued": census.queued, "sites": census.sites,
		"plans": dispatch.plans.size(), "rally": dispatch.rally,
		"reason": _status(g, census), "last": last if last != "" else "No recent automatic purchases.",
	}
