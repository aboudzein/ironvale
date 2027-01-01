extends RefCounted
const Units = preload("res://game/catalogs/units.gd")


static func count(side) -> void:
	side.crew_total = 0
	side.crew_used = 0
	for h in side.hackers:
		if h.seat:
			side.crew_used += 1
	for b in side.buildings:
		if b.working:
			side.crew_total += b.stats.get("crew", 0)
		for kind in b.queue:
			side.crew_used += Units.spec(kind).crew
	for u in side.units:
		side.crew_used += u.crew
