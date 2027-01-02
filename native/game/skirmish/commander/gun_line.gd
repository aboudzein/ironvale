extends RefCounted
## First replace two guns on the approaches. An outpost can later use
## those lots for the strategic tier. A large base keeps both batteries.
const Terrain = preload("res://game/terrain.gd")
const GUNS := ["tesla", "barrage", "missile", "mortar"]
const SPECIALTY := {"armor": ["bunker", "depot"], "air": ["freight"], "shadow": ["shield", "bureau"]}
const OPEN := {"armor": ["barrage", "mortar"], "air": ["missile", "barrage"], "shadow": ["tesla", "missile"]}


static func valid(line: Variant) -> bool:
	if not line is Dictionary:
		return false
	for key in ["wanted", "built"]:
		var kinds: Variant = line.get(key, [])
		if not kinds is Array or kinds.size() > (2 if key == "wanted" else GUNS.size()):
			return false
		for kind in kinds:
			if kind not in GUNS or kinds.count(kind) != 1:
				return false
	if not line.get("proven", []) is Array:
		return false
	for kind in line.get("proven", []):
		if kind not in ["shield", "bunker"]:
			return false
	var watch: Variant = line.get("watch", {})
	if not watch is Dictionary:
		return false
	for id in watch:
		if not id is int or not watch[id] is Vector2 or not watch[id].is_finite():
			return false
	return line.get("evidence", "") in GUNS + [""] and line.get("ready", false) is bool


static func choose(contacts: Array, guns: Array, scouted: Array, watch := {}) -> String:
	var foot := false
	var armor := false
	var vehicles := []
	for c in contacts:
		if c.id and watch.has(c.id) and Terrain.distance(c.pos, watch[c.id]) < 8 and guns \
				and guns.all(func(b): return Terrain.distance(b.pos, c.pos) > b.stats.range) \
				and guns.any(func(b): return Terrain.distance(b.pos, c.pos) <= 760):
			return "mortar"
		if c.kind in ["rifle", "rocket", "engineer", "operator"]:
			foot = true
		elif c.kind in ["tank", "siege", "scout", "flaktrack", "vanguard"]:
			vehicles.append(c)
			if c.kind in ["tank", "siege"]:
				armor = true
			if c.kind == "siege" and guns and guns.all(func(b): return Terrain.distance(b.pos, c.pos) > b.stats.range):
				return "mortar"
	if scouted.any(func(b): return b.jobs.has("garrison") and b.working):
		return "mortar"
	for a in vehicles:
		for b in vehicles:
			if a.id != b.id and (a.kind != b.kind or a.kind in ["scout", "flaktrack"]) and Terrain.distance(a.pos, b.pos) < 240:
				return "missile"
	if armor:
		return "barrage"
	return "tesla" if foot else ""


static func observe(s, state: Dictionary, contacts: Array) -> bool:
	var line: Dictionary = state.get_or_add("line", {})
	line.get_or_add("wanted", [])
	line.get_or_add("built", [])
	if state.limit == 22:
		for b in s.buildings:
			if not b.working or b.kind in line.get("proven", []):
				continue
			if (b.kind == "bunker" and b.garrison) or (b.kind == "shield" and b.charge < b.stats.shield):
				line.get_or_add("proven", []).append(b.kind)
	if line.get("ready") or state.limit == 8:
		return false
	var guns := []
	var ordered := []
	var radar := false
	for b in s.buildings:
		if b.kind == "radar" and b.working:
			radar = true
		if b.kind in GUNS:
			ordered.append(b.kind)
			if b.ready and line.built.size() < 2 and b.kind not in line.built:
				line.built.append(b.kind)
		if b.working and b.jobs.has("weapon") and "ground" in b.stats.aims:
			guns.append(b)
	if line.built.size() >= 2:
		line.ready = true
		line.erase("watch")
		return true
	var evidence := choose(contacts, guns, s.scouted.values(), line.get("watch", {}))
	line.watch = {}
	for c in contacts:
		if c.id and c.kind in ["tank", "scout", "siege", "flaktrack", "rifle", "rocket", "vanguard"]:
			line.watch[c.id] = c.pos
	if evidence:
		line.evidence = evidence
	if not radar:
		return false
	var wanted := []
	for kind in line.built + ordered + [line.get("evidence", "")] + OPEN[state.style]:
		if kind and kind not in wanted:
			wanted.append(kind)
			if wanted.size() == 2:
				break
	if wanted == line.wanted:
		return false
	line.wanted = wanted
	return true


# With twenty-two lots we can retain two ground batteries and a
# specialist. Give a defended bunker or a working shield first refusal
# if another runway, port or radar battery changes the plan again.
static func large(state: Dictionary, kinds: Array) -> void:
	var line: Dictionary = state.get("line", {})
	var plan := ["hq", "power", "refinery", "factory", "barracks", "district", "district", "radar", "lab"]
	var data: Dictionary = state.get("strategy", {})
	if data.get("full"):
		plan.append_array(["reactor", "satellite", "silo", "interceptor", "bastion"])
	elif data.get("alarm"):
		plan.append("interceptor")
	plan.append_array(line.wanted if line.get("wanted") else ["cannon", "gatling"])
	if not state.plan.sites.any(func(b): return b.kind == "reactor" and b.pos in state.started):
		plan.append("power")
	var priority: Array = line.get("proven", []).duplicate()
	if "airfield" in kinds:
		priority.append("airfield")
	priority.append_array(SPECIALTY[state.style])
	for kind in ["shipyard", "coastal", "offshore", "skyguard", "flak", "veil", "bureau"]:
		if kind in kinds:
			priority.append(kind)
	for kind in priority:
		if plan.size() < state.limit and kind not in plan:
			plan.append(kind)
	# The second plant carries the Lab until the Reactor is online.
	for kind in ["district", "refinery", "yard", "factory", "depot", "freight", "bunker", "shield"]:
		if plan.size() < state.limit and (kind in ["power", "district", "refinery", "factory"] or kind not in plan):
			plan.append(kind)
	kinds.assign(plan)


static func fit(state: Dictionary, kinds: Array) -> void:
	var line: Dictionary = state.get("line", {})
	if not line.get("wanted") or (state.limit == 14 and line.get("ready") and state.get("strategy", {}).get("full")):
		return
	for gun in line.wanted:
		for old in ["gatling", "cannon", "bunker", "freight", "shield", "depot", "yard", "veil", "bastion", "silo"]:
			if old in kinds:
				kinds.erase(old)
				kinds.append(gun)
				break
