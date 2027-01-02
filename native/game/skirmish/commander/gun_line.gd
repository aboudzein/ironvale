extends RefCounted
## First replace two guns on the approaches. An outpost can later use
## those lots for the strategic tier. A large base keeps both batteries.
const Terrain = preload("res://game/terrain.gd")
const GUNS := ["tesla", "barrage", "missile", "mortar"]
const OPEN := {"armor": ["barrage", "mortar"], "air": ["missile", "barrage"], "shadow": ["tesla", "missile"]}


static func valid(line: Variant) -> bool:
	if not line is Dictionary:
		return false
	for key in ["wanted", "built"]:
		var kinds: Variant = line.get(key, [])
		if not kinds is Array or kinds.size() > 2:
			return false
		for kind in kinds:
			if kind not in GUNS or kinds.count(kind) != 1:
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
			if b.ready and b.kind not in line.built:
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
