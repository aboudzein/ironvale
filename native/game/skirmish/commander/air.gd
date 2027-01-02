extends RefCounted
## Buy a runway only after the factory has put its first tank on the road.
## Contact reports give us identities, never the contents of an enemy pad.
const Defense = preload("air_defense.gd")
const Base = preload("base.gd")
const Pads = preload("../jobs/pads.gd")
const Units = preload("res://game/catalogs/units.gd")
const Terrain = preload("res://game/terrain.gd")
const Sorties = preload("sorties.gd")


static func valid(a: Variant) -> bool:
	if not a is Dictionary:
		return false
	for key in ["field", "flak", "skyguard", "tank", "tracks"]:
		if not a.get(key, false) is bool:
			return false
	for key in ["ready", "jet", "seen", "first_pass", "drones_lost", "replace_after"]:
		if not a.get(key, 0) is int:
			return false
	return (not a.has("jet") or a.has("first_pass")) and Defense.valid(a)


static func plan(s, state: Dictionary, contacts: Array, fly := true, cover := true) -> void:
	if not state.has("air"):
		state.air = {}
	var a: Dictionary = state.air
	var lost: int = s.lost.get("drone", 0)
	if lost > a.get("drones_lost", 0):
		a.drones_lost = lost
		if lost >= 2:
			a.replace_after = s.game.tick + mini(300, lost * 45) * 60
	var changed := false
	var field := false
	var battery := false
	for b in s.scouted.values():
		if b.jobs.has("pads"):
			field = true
		if b.jobs.has("weapon") and b.stats.aims == ["air"] and b.working and s.weapon_owner(b) != s.id:
			battery = true
	for c in contacts:
		if c.kind == "flaktrack":
			battery = true
		if not cover or c.kind not in ["drone", "jet", "gunship"]:
			continue
		field = true
		if not a.has("seen"):
			a.seen = s.game.tick
		if c.kind != "drone":
			a.tracks = true
		if c.kind == "jet":
			# A second jet or a second pass warrants guided missiles.
			if not a.has("jet"):
				a.jet = c.id
				a.first_pass = s.game.tick
			elif not a.get("skyguard") and (a.jet != c.id or s.game.tick - a.first_pass >= 1800):
				a.skyguard = true
				changed = true
	if cover and field and not a.get("flak"):
		a.flak = true
		changed = true
	if not a.get("tank") and (s.lost.get("tank", 0) or s.units.any(func(u): return u.kind == "tank")):
		a.tank = true
	var opportunity: bool = s.game.time >= 600 and state.goal and not battery and (state.sortie or s.game.time >= 900)
	if fly and not a.get("field") and a.get("tank") and (state.style == "air" or opportunity):
		a.field = true
		changed = true
	if cover and Defense.observe(s, state, contacts):
		changed = true
	if changed:
		Base.modernize(state, state.offensive)
	if not a.has("ready") and s.buildings.any(func(b): return b.kind == "airfield" and b.ready):
		a.ready = s.game.tick


# One line at a time. Keep money for a replacement gun when fighting
# at home. A full first pair takes priority over filling the last pads.
static func train(s, fields: Array, counts: Dictionary, state: Dictionary) -> int:
	for b in fields:
		if not Pads.operating(b) or b.queue or Pads.available(b) < 0:
			continue
		var kind := "jet"
		var air: Dictionary = state.get("air", {})
		if Sorties._closed(air, b.pos, b.pos) or s.hostile_guns().any(func(gun):
				return Sorties.guided(gun) and Terrain.distance(gun.pos, b.pos) <= gun.stats.range):
			continue
		if not counts.get("drone") and s.game.tick >= air.get("replace_after", 0):
			kind = "drone"
		elif state.limit == 8 and counts.get("jet", 0) >= 1:
			continue
		elif counts.get("jet", 0) >= 2 and not counts.get("gunship") and b.level >= 2:
			kind = "gunship"
		var spec := Units.spec(kind)
		if s.crew_used + spec.crew > s.crew_total or s.alloy < spec.alloy:
			continue
		var support: bool = kind == "gunship" and not s.lost.get("gunship") and counts.get("siege", 0) >= 2
		if state.danger or (not support and (counts.get("jet", 0) >= 2 or air.get("losses"))):
			if s.credits < spec.price + 1000:
				continue
		if s.credits < spec.price + 250:
			return spec.price
		s.train(b.id, kind)
	return 0
