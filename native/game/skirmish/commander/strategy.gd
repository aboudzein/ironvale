extends RefCounted
## Commit to the third tier only after paying for the first column.
## The enemy clock is public. Its position is not.
const Terrain = preload("res://game/terrain.gd")
const Buildings = preload("res://game/catalogs/structures.gd")
const SITES := ["reactor", "interceptor", "satellite", "silo", "bastion"]
const DEFENSE := ["radar", "lab", "interceptor"]


static func valid(data: Variant) -> bool:
	return data is Dictionary and data.get("alarm", false) is bool and data.get("full", false) is bool


static func review(s, state: Dictionary) -> bool:
	var data: Dictionary = state.get("strategy", {})
	var changed := false
	if not data.get("alarm"):
		for clock in s.countdowns():
			if clock.side != s.id and (clock.runs or not clock.left):
				data.alarm = true
				changed = true
				break
	if state.limit > 8 and not data.get("full") and s.credits >= 2600 and s.buildings.any(
			func(b): return b.kind == "factory" and b.working and b.level == 3):
		var guns := 0
		for u in s.units:
			if u.kind == "siege" and not u.inside:
				guns += 1
		if guns >= 5 or (state.sortie and guns >= 3) or s.credits >= 15000:
			data.full = true
			changed = true
	if changed:
		state.strategy = data
	return changed


# Plans can change again when the first aircraft or ship comes into view.
# Keep the prerequisites, the troops' housing and any occupied runway.
static func fit(state: Dictionary, kinds: Array) -> void:
	if not state.has("strategy"):
		return
	if state.limit == 8:
		kinds.assign(["hq", "power", "refinery", "factory", "district", "radar", "lab", "interceptor"])
		return
	var additions := ["lab"]
	if state.strategy.get("full"):
		additions.append_array(SITES)
	else:
		additions.append("interceptor")
	for kind in additions:
		if kind not in kinds:
			kinds.append(kind)
	# On fourteen lots, the ninth conventional site is the style's
	# production line. On twenty-two lots keep a second ore road.
	for old in ["freight", "shield", "bunker", "gatling", "cannon", "cannon", "veil", "power", "power",
			"yard", "depot", "flak", "skyguard", "skyguard", "coastal", "offshore", "bureau", "barracks", "shipyard"]:
		if kinds.size() <= state.limit:
			break
		if old == "power" and kinds.count(old) < 2:
			continue
		if old == "bureau" and state.style == "shadow" and not kinds.has("airfield") and not kinds.has("shipyard"):
			kinds.erase("barracks")
		else:
			kinds.erase(old)


static func safe(plan: Dictionary, kind: String, pos: Vector2) -> bool:
	if kind == "interceptor" and Terrain.distance(plan.sites[0].pos, pos) > Buildings.stats(kind).reach:
		return false
	for site in plan.sites:
		if kind == "reactor" or site.kind == "reactor":
			if Terrain.distance(site.pos, pos) <= Buildings.stats("reactor").blast_reach:
				return false
	return true
