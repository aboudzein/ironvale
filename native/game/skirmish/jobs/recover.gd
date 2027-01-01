extends RefCounted
const Produce = preload("produce.gd")


static func step(g, side) -> void:
	if side.vanguard or not side.recovery:
		return
	var home: Dictionary = g.find(side.hq)
	if not home or not home.working:
		return
	side.recovery -= 1
	if not side.recovery and not Produce.rollout(g, side, home, home.stats.replace):
		side.recovery = 15
		g.event(side, "blocked", g.describe(home))
		g.alert("blocked", home)
