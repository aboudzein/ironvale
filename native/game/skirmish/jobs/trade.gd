extends RefCounted
const Research = preload("research.gd")
const Income = preload("income.gd")
const MODES := ["hold", "sell", "buy", "auto"]


static func change(b: Dictionary, mode: String) -> String:
	if not b or not b.jobs.has("trade") or not b.ready:
		return "Choose a finished Freight Terminal"
	if mode not in MODES:
		return "Choose Hold, Sell, Buy or Auto"
	if not b.working and mode != "hold":
		return b.why
	b.trade = mode
	return ""


# The first truck and the second bay come with the building. The terminal
# keeps the ids, while the trucks share the same field index as ore trucks.
static func provision(g, b: Dictionary) -> void:
	var s = g.side(b.owner)
	while b.freight.size() < b.stats.trucks and not b.lost:
		var rig: Dictionary = g.fleet._new_truck(b.pos)
		rig.pos = b.pos
		var t := {"kind": "freight", "home": b.id, "level": b.level, "rig": rig, "hp": 150,
			"max_hp": 150, "radius": 30.0, "armor": "light", "slow": 0.0}
		g.fleet._sync(t)
		Research.vehicle(s, t, 150)
		g.register(s, t, g.trucks, s.trucks)
		b.freight.append(t.id)


# Debit at loading, pay only at the delivery point. The manifest keeps
# the agreed price even if the Terminal upgrades while a truck is away.
static func load_goods(g, t: Dictionary, way: String) -> Dictionary:
	var b: Dictionary = g.find(t.home)
	var s = g.side(t.owner)
	if way == "sell" and s.alloy >= b.stats.lot:
		s.alloy -= b.stats.lot
	elif way == "buy" and s.credits >= b.stats.buy:
		s.credits -= b.stats.buy
		s.flows.bought += b.stats.buy
	else:
		return {}
	return {"id": b.id, "way": way, "amount": b.stats[way], "alloy": b.stats.lot}


static func deliver(g, t: Dictionary, manifest: Dictionary) -> void:
	var s = g.side(t.owner)
	var data := manifest.duplicate()
	data.pos = t.pos
	if data.way == "sell":
		s.flows.sold += data.amount
		Income.deposit(s, data.amount, 0)
	else:
		Income.deposit(s, 0, data.alloy)
	g.event(s, "trade", data)
