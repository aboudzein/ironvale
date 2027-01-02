extends RefCounted
## The simulation and the manifest reader share the same rules. No resource
## lookup here. A model, prerequisite or unit is always a known identifier.
const TABS := ["city", "military", "defense"]
const GROUPS := ["research", "hackers", "trade", "production", "radar", "shields", "guns"]
const MODELS := ["airfield", "barracks", "barrage", "bastion", "bunker", "bureau", "cannon",
	"coastal", "depot", "district", "factory", "flak", "freight", "gatling", "interceptor", "lab", "missile",
	"mortar", "offshore", "power", "radar", "reactor", "refinery", "satellite", "shield",
	"shipyard", "silo", "skyguard", "tesla", "veil", "yard"]
const LAND := ["rifle", "rocket", "engineer", "operator", "scout", "tank", "flaktrack", "siege"]
const AIR := ["drone", "jet", "gunship"]
const SEA := ["boat", "lander", "submarine", "frigate"]
const PROJECTS := [["mining", "armor"], ["loaders", "ghost"], ["grid", "barrels"]]
const LISTS := ["units", "aims", "spots"]
const LOOKS := {"cannon": "shell", "gatling": "bullet", "missile": "rocket", "barrage": "rocket",
	"tesla": "tesla", "mortar": "siege", "flak": "flak", "skyguard": "flak"}
const FIELDS := ["name", "short", "tab", "class", "needs", "group", "text", "adds", "facts",
	"jobs", "site", "hull"]
# Each pair is an inclusive range. A decimal endpoint allows fractions.
# A question mark denotes an optional parameter. See EXTENSIONS.md.
const LIMITS := {
	"building": {"order": [0, 9999], "price": [1, 9999], "power": [-1000, 500],
		"radius": [30, 135], "sight": [0, 2000], "health?": [1, 10000], "prices?": [1, 9999]},
	"power": {"power": [-1000, -1], "blast?": [1, 5000], "blast_reach?": [1, 900]},
	"income": {"income": [1, 2000]},
	"crew": {"crew": [1, 50]},
	"truck": {"load": [1, 1000], "alloy": [1, 50]},
	"produce": {"units": "units", "lines": [1, 5]},
	"builders": {"builders": [1, 3], "rate?": [1.0, 3.0]},
	"mend": {"bays": [1, 12], "reach": [0, 1000]},
	"garrison": {"slots": [1, 8], "bonus": [0, 300]},
	"weapon": {"weapon": "weapon", "look": "look", "damage": [1, 3000], "range": [50, 1200],
		"interval": [0.1, 30.0], "aims?": "aims", "splash?": [0, 500], "minimum?": [0, 1199],
		"spot?": "bool", "flight?": [0.05, 1.5], "salvo?": [1, 3], "priority?": "priority",
		"sonar?": [0, 1500], "barrels?": [1, 2], "rounds?": [1, 8], "reload?": [1, 120]},
	"shield": {"shield": [1, 10], "range": [1, 1000]},
	"radar": {"range": [1, 4000]},
	"recover": {"reach?": [1, 1000], "replace?": "vanguard", "delay?": [1, 300]},
	"wall": {"health": [1, 10000]}, "gate": {"health": [1, 10000]},
	"hack": {"seats": [1, 12], "reach": [1, 4000]},
	"research": {"projects": "projects"},
	"veil": {"cover": [1, 1200]},
	"trade": {"trucks": [1, 4], "buy": [1, 1000], "sell": [1, 1000], "lot": [1, 50]},
	"pads": {"pads": [1, 6], "arm": [1, 120], "mend": [1, 120], "spots": "spots"},
	"dock": {"repair": [1, 200]},
	"rig": {"burn": [1, 60]},
	"scan": {"width": [1, 2000], "lasts": [1, 120], "wait": [1, 600], "all": "bool"},
	"silo": {"build": [1, 600], "damage": [1, 5000], "edge": [0, 5000], "reach": [1, 900],
		"price": [1, 9999], "alloy": [0, 100]},
	"bastion": {"reach": [1, 900], "away": [1, 4000], "lasts": [1, 120], "wait": [1, 600]},
	"intercept": {"rounds": [1, 5], "reload": [1, 120], "reach": [1, 1500]},
}
# The hangar door is 52 units from center. Taxiing aircraft need to
# stay inside the footprint, including after rotation and rounding.
const PAD_RADIUS := [53, 135]
const COORDINATE := [-135, 135]
const CAPACITY := ["lines", "slots", "seats", "shield", "trucks", "pads", "rounds", "barrels", "health"]


static func label(value: Variant, limit: int) -> bool:
	if not value is String or value.is_empty() or value.length() > limit or value != value.strip_edges():
		return false
	for character in value:
		if character.unicode_at(0) < 32 or character in "[]":
			return false
	return true


static func number(value: Variant, bounds: Array) -> bool:
	return (value is int or value is float) and is_finite(value) and value >= bounds[0] \
			and value <= bounds[1] and (bounds[0] is float or floor(value) == value)


static func _unique(items: Variant, allowed: Array, maximum: int) -> bool:
	if not items is Array or items.size() > maximum:
		return false
	var seen := {}
	for item in items:
		if not item is String or item not in allowed or seen.has(item):
			return false
		seen[item] = true
	return true


static func _spots(items: Variant) -> bool:
	if not items is Array or items.size() != 6:
		return false
	var seen := []
	for pair in items:
		if not pair is Array or pair.size() != 2 or not number(pair[0], COORDINATE) or not number(pair[1], COORDINATE):
			return false
		var point := Vector2(pair[0], pair[1])
		if point in seen:
			return false
		seen.append(point)
	return true


# Put the bad word first. The Extensions panel has two lines per error.
static func choice_error(field: String, value: Variant, options: Array) -> String:
	var word: String = "'%s'" % value.left(24) if value is String else "(expected text)"
	var choices := ""
	for option: String in options:
		if choices.length() + option.length() > 94:
			choices += " … (see guide)"
			break
		choices += (" " if choices else "") + option
	return "unknown %s %s. Try %s" % [field, word, choices]


static func _special(key: String, value: Variant) -> bool:
	match key:
		"projects": return value is Array and value == PROJECTS
		"spots": return _spots(value)
		"units": return _unique(value, LAND + AIR + SEA, 4) and not value.is_empty()
		"aims": return value is Array and value in [["hull"], ["ground"], ["air"], ["ground", "air"], ["air", "ground"]]
		"weapon": return value is String and value in LOOKS.values()
		"look": return value is String and value in LOOKS
		"priority": return value is String and value in ["heavy", "scout"]
		"vanguard": return value is String and value == "vanguard"
	return false


static func _parameters(job: String, params: Dictionary, headquarters: bool) -> String:
	var fields: Dictionary = LIMITS[job]
	for key in params:
		if job == "building" and key in FIELDS:
			continue
		if not key is String or (key not in fields and key + "?" not in fields) or key.ends_with("?"):
			return "unknown %s field '%s'" % [job, str(key).left(40)]
	for field: String in fields:
		var key := field.trim_suffix("?")
		if not params.has(key):
			if field != key:
				continue
			return "%s needs %s" % [job, key]
		var value: Variant = params[key]
		var bounds: Variant = fields[field]
		if bounds is String and bounds != "bool":
			if not _special(bounds, value):
				if key == "weapon":
					var weapons := []
					for weapon in LOOKS.values():
						if weapon not in weapons:
							weapons.append(weapon)
					return choice_error(key, value, weapons)
				if key == "look":
					return choice_error(key, value, LOOKS.keys())
				return "invalid %s.%s" % [job, key]
			continue
		if key == "prices" and (not value is Array or value.size() != 3):
			return "prices needs three costs"
		var levels := (job != "building" or key == "prices") and key != "lot"
		var values: Array = value if levels and value is Array else [value]
		if values.size() != (3 if value is Array else 1):
			return "%s.%s needs one value or three levels" % [job, key]
		for i in values.size():
			var n: Variant = values[i]
			if bounds is String:
				if not n is bool:
					return "%s.%s needs true or false" % [job, key]
			elif headquarters and job == "building" and key in ["price", "prices"] and i == 0 and n is int and n == 0:
				continue
			elif not number(n, bounds):
				return "%s.%s must be %s to %s%s" % [job, key, bounds[0], bounds[1], " (whole)" if bounds[0] is int else ""]
			elif key == "prices" and i == 0 and n != params.price:
				return "prices must start at price"
			elif i and (key in CAPACITY or (job == "hack" and key == "reach")) and n < values[i - 1]:
				return "%s.%s cannot decrease on upgrade" % [job, key]
	return ""


static func _at(value: Variant, i: int) -> Variant:
	return value[i] if value is Array else value


static func _weapon(w: Dictionary) -> String:
	if LOOKS[w.look] != w.weapon:
		return "look '%s' needs weapon '%s', got '%s'" % [w.look, LOOKS[w.look], w.weapon]
	var air: bool = w.weapon == "flak"
	if air and w.get("aims") != ["air"]:
		return "flak and skyguard must aim at air"
	if w.has("rounds") != (w.look == "skyguard") or w.has("reload") != w.has("rounds"):
		return "only skyguard takes rounds and reload, and needs both"
	if w.has("flight") != (w.look in ["missile", "barrage", "mortar"]) or (w.has("salvo") and not w.has("flight")):
		return "missile, barrage and mortar need flight. Only flying shots take salvo"
	if (w.has("flight") or w.look == "flak") and not w.has("splash"):
		return "give this weapon a splash radius"
	if w.has("barrels") and (w.look != "cannon" or w.get("aims") != ["hull"]):
		return "barrels need a cannon aimed at hulls"
	for i in 3:
		if _at(w.get("minimum", 0), i) >= _at(w.range, i):
			return "minimum must be below range"
		if w.has("reload") and _at(w.reload, i) < _at(w.interval, i):
			return "reload cannot be shorter than interval"
	return ""


static func _jobs(s: Dictionary, packed: bool) -> String:
	var jobs: Dictionary = s.jobs
	if packed and (jobs.has("wall") or jobs.has("gate")):
		return "Walls and gates use special placement and cannot come from packs."
	var stats := ["health", "power", "sight"]
	var keys := {}
	for job in jobs:
		if not job is String or job == "building" or job not in LIMITS:
			return choice_error("job", job, LIMITS.keys().filter(func(k): return k not in ["building", "wall", "gate"]))
		if not jobs[job] is Dictionary:
			return "job '%s' needs an object of parameters" % job
		var issue := _parameters(job, jobs[job], false)
		if issue:
			return issue
		for key in jobs[job]:
			if keys.has(key):
				return "%s and %s both set %s" % [job, keys[key], key]
			keys[key] = job
			if key not in LISTS + ["projects", "weapon", "look", "priority", "spot", "all", "replace"]:
				stats.append(key)
	for fact in s.facts:
		if not fact is Array or fact.size() != 2 or not label(fact[0], 16) or fact[1] not in stats:
			return "facts need a label and a numeric statistic from this building"
	if jobs.has("weapon"):
		var issue := _weapon(jobs.weapon)
		if issue:
			return issue
	if jobs.has("power") != (s.power < 0) or (jobs.has("power") and (jobs.power.has("blast") != jobs.power.has("blast_reach") or _at(jobs.power.power, 0) != s.power)):
		return "match power to the first level of the power job and pair blast with blast_reach"
	if jobs.has("recover") and not (jobs.recover.keys() == ["reach"] or (not packed and jobs.recover.size() == 2 and jobs.recover.has_all(["replace", "delay"]))):
		return "recover needs reach. Only headquarters can replace the Vanguard"
	if jobs.has("trade") and (not jobs.trade.buy is Array or not jobs.trade.sell is Array):
		return "trade needs three buy and sell prices"
	if jobs.has_all(["intercept", "weapon"]) or (jobs.has("pads") and (jobs.has("intercept") or jobs.has("weapon"))):
		return "pads, interception and weapons need separate buildings"
	if jobs.has_all(["dock", "weapon"]) and jobs.weapon.has("barrels"):
		return "dock and twin barrels need separate buildings"
	if jobs.has_all(["truck", "trade"]) or (s.get("site") in ["shore", "deposit"] and (jobs.has("truck") or jobs.has("trade"))):
		return "ore and freight trucks need separate buildings on land"
	if jobs.has("dock") != (s.get("site") == "shore") or jobs.has("rig") != (s.get("site") == "deposit") or jobs.has("rig") != s.has("hull"):
		return "dock needs shore. A rig needs deposit and a ship hull"
	if jobs.has("pads"):
		if not number(s.radius, PAD_RADIUS):
			return "pads need a radius of %d to %d" % PAD_RADIUS
		for pair in jobs.pads.spots:
			if Vector2(pair[0], pair[1]).length() > s.radius:
				return "keep pad spots within the building radius"
	if jobs.has("pads") or jobs.has("dock"):
		if not jobs.has("produce") or jobs.has_all(["pads", "dock"]):
			return "pads or dock needs its own production menu"
	if jobs.has("produce"):
		var allowed := AIR if jobs.has("pads") else (SEA if jobs.has("dock") else LAND)
		if not _unique(jobs.produce.units, allowed, 4) or jobs.has("rig"):
			return "production must match land, pads or dock"
	for i in 3:
		if jobs.has("silo") and _at(jobs.silo.edge, i) > _at(jobs.silo.damage, i):
			return "edge damage exceeds missile damage"
		if jobs.has("scan") and _at(jobs.scan.wait, i) < _at(jobs.scan.lasts, i):
			return "a scan must finish before the next begins"
	return ""


static func error(s: Dictionary, packed := false) -> String:
	const LABELS := {"name": 20, "short": 16, "text": 160}
	for key in LABELS:
		if (key != "short" or s.has(key)) and not label(s.get(key), LABELS[key]):
			return "building %s needs 1–%d characters on one line, no brackets or outer spaces" % [key, LABELS[key]]
	if s.get("tab") not in TABS or s.get("class") not in TABS or s.get("group", "production") not in GROUPS:
		return "invalid tab, class or power group"
	if s.get("site", "coast") not in ["shore", "deposit", "coast"] or s.get("hull", "ship") not in ["ship"]:
		return "invalid site or hull"
	if not _unique(s.get("needs"), MODELS + ["hq", "wall", "gate"], 8):
		return "needs must list up to eight different built-in buildings"
	if not s.get("adds") is Array or s.adds.size() != 3 or not s.adds.all(func(line): return label(line, 80)):
		return "give one line of adds for each of three levels"
	if not s.get("facts") is Array or s.facts.size() > 3 or not s.get("jobs") is Dictionary or s.jobs.is_empty():
		return "give up to three facts and at least one job"
	var problem := _parameters("building", s, not packed and s.jobs.get("recover") is Dictionary and s.jobs.recover.has("replace"))
	return problem if problem else _jobs(s, packed)
