extends RefCounted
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
		g.register(s, t, g.trucks, s.trucks)
		b.freight.append(t.id)
