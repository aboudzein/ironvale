extends RefCounted
## A paused snapshot. Delivery totals are historical receipts, separate from
## the fixed income due on the next city cycle.
const Industry = preload("res://game/industry.gd")
const Terrain = preload("res://game/terrain.gd")
const SIZE := Vector2(1000, 666)
const ALLOY := Color("aacbff")


static func _source() -> Dictionary:
	return {"count": 0, "credits": 0, "alloy": 0, "crew": 0}


static func report(game) -> Dictionary:
	var data := {
		"hq": _source(), "district": _source(), "refinery": _source(),
		"ore": game.hauling.totals.duplicate(), "needs_ore": false, "route_blocked": false,
		"factories": 0, "top_level": 0, "blocked": false,
		"deployed": {}, "queued": {}, "orders": 0,
		"crew": game.industry.capacity(game.buildings), "assigned": game.industry.used(game.army),
		"power": game.capacity(), "used": game.used(),
	}
	for b: Dictionary in game.buildings:
		if b.sprite == "factory":
			data.factories += 1
			data.top_level = maxi(data.top_level, b.level)
			data.blocked = data.blocked or game.industry.blocked(b.pos)
			for kind in game.industry.queue_for(b.pos):
				data.queued[kind] = data.queued.get(kind, 0) + 1
				data.orders += 1
		elif b.sprite in ["hq", "district", "refinery"]:
			var source: Dictionary = data[b.sprite]
			source.count += 1
			source.credits += Industry.credits_for(b)
			source.crew += Industry.crew_for(b)
			source.alloy += Industry.alloy_for(b)
	for truck: Dictionary in game.hauling.trucks.values():
		data.needs_ore = data.needs_ore or truck.state == "idle"
		data.route_blocked = data.route_blocked or truck.state == "blocked"
	for unit in game.army.units:
		data.deployed[unit.kind] = data.deployed.get(unit.kind, 0) + 1
	return data


static func draw(h) -> void:
	var game = h.game
	var data := report(game)
	var p: Vector2 = (h.size - SIZE) / 2
	h.panel(Rect2(p, SIZE))
	h.label(Terrain.current.name.to_upper().left(32) + ("    /    SKIRMISH" if h.game.factions else "    /    NO RUSH"), p.x+32, p.y+32, 18, h.GOLD)
	h.label("CITY LEDGER", p.x+32, p.y+75, 42)
	var progress: float = game.industry.cycle_progress()
	var seconds := (1.0 - progress) * Industry.CYCLE_SECONDS
	h.label("NEXT CYCLE    /    PAUSED", p.x+695, p.y+47, 17, h.MUTED)
	h.label("%.1f s" % seconds, p.x+886, p.y+46, 24, h.WHITE, 82, HORIZONTAL_ALIGNMENT_RIGHT)
	h.box(Rect2(p+Vector2(695,70), Vector2(273,6)), h.INK, Color.TRANSPARENT, 2)
	if progress > 0:
		h.draw_rect(Rect2(p+Vector2(695,70), Vector2(273 * progress,6)), h.GOLD)

	var at := p + Vector2(32, 118)
	var interval := " every %d s" % Industry.CYCLE_SECONDS
	var spare: int = data.power - data.used
	var free: int = data.crew - data.assigned
	_metric(h, at, "CREDITS", str(game.credits), "+%d" % game.income() + interval, h.GOLD)
	_metric(h, at+Vector2(237,0), "ALLOY", str(game.industry.alloy), "+%d" % game.industry.output(game.buildings) + interval, ALLOY)
	_metric(h, at+Vector2(474,0), "CREW", "%d / %d" % [data.assigned, data.crew], "%d available" % free, h.GREEN if free > 0 else h.RED)
	_metric(h, at+Vector2(711,0), "POWER", "%d / %d" % [data.used, data.power], "%d spare" % spare, h.CYAN if spare > 0 else h.RED)

	_sources(h, p + Vector2(32,244), data)
	_factories(h, p + Vector2(592,244), data)
	h.line(p+Vector2(32,562), p+Vector2(968,562), h.EDGE)
	h.label("NEXT STEP", p.x+32, p.y+586, 17, h.GOLD)
	h.paragraph(_advice(game, data), p.x+32, p.y+601, 718, 2, h.WHITE, 18)
	h.button("back", Rect2(p+Vector2(782,583), Vector2(186,55)), "BACK", true, 22)


static func _metric(h, p: Vector2, title: String, amount: String, detail: String, color: Color) -> void:
	h.box(Rect2(p, Vector2(225,108)), h.INK, h.EDGE, 4)
	var center := p + Vector2(24,23)
	match title:
		"CREDITS": h.bullion(center, 0.75)
		"POWER": h.bolt(center, 10.0)
		"ALLOY":
			for i in 3:
				var a := center + Vector2(-11, -7 + i * 6)
				h.poly([a, a+Vector2(4,-4), a+Vector2(21,-4), a+Vector2(17,0)], color)
		"CREW":
			for offset in [-6, 6, 0]:
				var head := center + Vector2(offset, -7 if offset == 0 else -4)
				h.draw_circle(head, 3.6, color, true, -1, true)
				h.box(Rect2(head+Vector2(-4.5,5), Vector2(9,9)), color, Color.TRANSPARENT, 3)
	h.label(title, p.x+46, p.y+22, 18, color)
	h.label(amount, p.x+15, p.y+55, h.fitted(amount, 193, 36), h.WHITE, 193)
	h.label(detail, p.x+16, p.y+88, 17, h.MUTED, 193, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)


static func _sources(h, p: Vector2, data: Dictionary) -> void:
	h.box(Rect2(p, Vector2(544,298)), h.INK, h.EDGE, 4)
	h.label("CITY OUTPUT", p.x+18, p.y+26, 23)
	h.label("PER %d S CYCLE" % Industry.CYCLE_SECONDS, p.x+308, p.y+26, 16, h.MUTED, 216, HORIZONTAL_ALIGNMENT_RIGHT)
	h.line(p+Vector2(18,49), p+Vector2(526,49), h.EDGE)
	h.label("SOURCE", p.x+18, p.y+70, 16, h.MUTED)
	var right := [269, 361, 445, 526]
	for i in right.size():
		h.label(["SITES", "CREDITS", "ALLOY", "CREW"][i], p.x+right[i]-70, p.y+70, 16, h.MUTED, 70, HORIZONTAL_ALIGNMENT_RIGHT)
	var rows := [
		["Headquarters", "4 / 6 / 8 crew at levels 1–3", data.hq],
		["Housing", "6 / 10 / 15 crew at levels 1–3", data.district],
		["Refineries", "3 / 5 / 8 alloy at levels 1–3", data.refinery],
	]
	for i in rows.size():
		var y := p.y + 107 + i * 51
		var row: Dictionary = rows[i][2]
		var tint: Color = h.WHITE if row.count else h.MUTED
		h.label(rows[i][0], p.x+18, y-5, 20, tint)
		h.label(rows[i][1], p.x+18, y+14, 15, h.MUTED, 217, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)
		var values := [row.count, row.credits, row.alloy, row.crew]
		for j in values.size():
			var text := str(values[j]) if values[j] or j == 0 else "–"
			var color: Color = [tint, h.GOLD, ALLOY, h.GREEN][j] if values[j] else h.EDGE
			h.label(text, p.x+right[j]-71, y, h.fitted(text, 71, 22), color, 71, HORIZONTAL_ALIGNMENT_RIGHT)
	h.line(p+Vector2(18,241), p+Vector2(526,241), h.EDGE)
	h.label("ORE DELIVERIES", p.x+18, p.y+259, 19, h.WHITE)
	h.label("All time", p.x+18, p.y+279, 15, h.MUTED, 135, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)
	var receipts := [["LOADS", data.ore.deliveries, h.WHITE], ["CREDITS", data.ore.credits, h.GOLD], ["ALLOY", data.ore.alloy, ALLOY]]
	for i in receipts.size():
		var x := p.x + 172 + i * 122
		var text := str(receipts[i][1])
		h.label(receipts[i][0], x, p.y+256, 15, h.MUTED, 110, HORIZONTAL_ALIGNMENT_RIGHT)
		h.label(text, x, p.y+278, h.fitted(text, 110, 22), receipts[i][2], 110, HORIZONTAL_ALIGNMENT_RIGHT)


static func _factories(h, p: Vector2, data: Dictionary) -> void:
	h.box(Rect2(p, Vector2(376,298)), h.INK, h.EDGE, 4)
	h.label("VEHICLE WORKS", p.x+18, p.y+26, 23)
	h.label("%d BUILT" % data.factories, p.x+208, p.y+26, 16, h.MUTED, 150, HORIZONTAL_ALIGNMENT_RIGHT)
	h.line(p+Vector2(18,49), p+Vector2(358,49), h.EDGE)
	h.label("UNLOCKS", p.x+18, p.y+70, 16, h.MUTED)
	h.label("FIELD", p.x+196, p.y+70, 16, h.MUTED, 68, HORIZONTAL_ALIGNMENT_RIGHT)
	h.label("QUEUED", p.x+284, p.y+70, 16, h.MUTED, 74, HORIZONTAL_ALIGNMENT_RIGHT)
	var y := p.y + 107
	for kind in Industry.UNITS:
		var spec: Dictionary = Industry.UNITS[kind]
		var unlocked: bool = data.top_level >= spec.level
		h.box(Rect2(p.x+18,y-14,44,28), Color("17404b") if unlocked else Color("1b2a33"), h.EDGE, 3)
		h.label("LV %d" % spec.level, p.x+18, y, 16, h.CYAN if unlocked else h.MUTED, 44, HORIZONTAL_ALIGNMENT_CENTER)
		h.label(spec.name, p.x+74, y-5, 20, h.WHITE if unlocked else h.MUTED)
		h.label("%s× build speed" % str(Industry.speed(spec.level)), p.x+74, y+14, 15, h.MUTED, 148, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)
		h.label(str(data.deployed.get(kind, 0)), p.x+196, y, 22, h.WHITE, 68, HORIZONTAL_ALIGNMENT_RIGHT)
		h.label(str(data.queued.get(kind, 0)), p.x+284, y, 22, h.CYAN if data.queued.has(kind) else h.MUTED, 74, HORIZONTAL_ALIGNMENT_RIGHT)
		y += 51
	h.line(p+Vector2(18,241), p+Vector2(358,241), h.EDGE)
	h.label("Queued units reserve crew and alloy.", p.x+18, p.y+268, 17, h.MUTED, 340, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)


static func _advice(game, data: Dictionary) -> String:
	var spare: int = data.power - data.used
	if data.blocked:
		return "Clear the exit at Vehicle Works so finished vehicles can leave."
	if data.route_blocked:
		return "A harvester is blocked. Leave open ground around the refinery and a clear path to the ore."
	if data.needs_ore and not Terrain.ORE.is_empty():
		return "Scout for gold ore with Vanguard. Harvesters set out automatically when they find a route."
	if spare < game.catalog.district.power:
		return "Build or upgrade a power plant to make room for more buildings."
	if data.crew <= data.assigned:
		return "Build Housing for six more crew or upgrade an existing block."
	if not data.refinery.count:
		if spare < game.catalog.refinery.power:
			return "Add power for a refinery. Each one needs %d power." % game.catalog.refinery.power
		return "Build a refinery for alloy. Shorter trips to ore let its harvester deliver more often."
	if not data.factories:
		if spare < game.catalog.factory.power:
			return "Add power before building Vehicle Works. Each factory needs %d power." % game.catalog.factory.power
		return "Build Vehicle Works for %d credits to start training scouts." % game.catalog.factory.cost
	if not data.orders and game.army.units.is_empty():
		if game.industry.alloy < Industry.UNITS.scout.alloy or game.credits < Industry.UNITS.scout.cost:
			return "Save %d credits and %d alloy for your first scout. Resume and press F to change speed." % [Industry.UNITS.scout.cost, Industry.UNITS.scout.alloy]
		return "Press B to select Vehicle Works and train your first scout."
	if data.top_level < 3:
		var upgrade := "tanks" if data.top_level == 1 else "siege vehicles"
		return "Upgrade Vehicle Works to level %d for %s and faster production." % [data.top_level + 1, upgrade]
	if not Terrain.ORE.is_empty() and not data.ore.deliveries:
		return "Click a harvester and press I to follow it. You earn credits and alloy when it unloads at the refinery."
	return "Press B to inspect production or G to command your field army."
