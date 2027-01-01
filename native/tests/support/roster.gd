extends RefCounted
## Rule books for tests. They start from the game's own rules files and answer
## the same calls, and they can learn the buildings planned for later releases
## or one nobody has thought of, so the screen can be tried on any roster.
const Buildings = preload("res://game/catalogs/structures.gd")
const Soldiers = preload("res://game/catalogs/units.gd")
const RATE := 30.0
const HEALTH := {"city": 1600, "military": 4000, "defense": 2000}
const BUILDINGS := {
	"freight": {"name": "Freight Terminal", "tab": "city", "order": 60, "price": 800, "power": 10, "radius": 92.0, "sight": 450.0,
		"class": "city", "needs": ["radar"], "text": "Trades alloy and credits by road.",
		"adds": ["Trades 10 alloy for 120 credits", "A second truck", "Trades for 140 credits both ways"], "facts": [["TRUCKS", "trucks"], ["PAYS", "pays"]],
		"jobs": {"trade": {"trucks": [1, 2, 2], "pays": [120, 120, 140]}}},
	"rig": {"name": "Offshore Rig", "tab": "city", "order": 70, "price": 1200, "power": 10, "radius": 80.0, "sight": 450.0,
		"class": "city", "needs": ["shipyard"], "text": "Earns from a deposit under the sea without a truck.",
		"adds": ["400 credits a minute", "520 credits a minute", "660 credits a minute"], "facts": [["INCOME", "income"]],
		"jobs": {"income": {"income": [400, 520, 660]}}},
	"reactor": {"name": "Fusion Reactor", "tab": "city", "order": 80, "price": 2000, "power": -400, "radius": 100.0, "sight": 450.0,
		"class": "city", "needs": ["lab"], "text": "Powers a huge base. Deals 1,500 damage around it when it is destroyed.",
		"adds": ["400 power", "550 power", "700 power"], "facts": [["POWER", "power"], ["BLAST", "blast"]],
		"jobs": {"power": {"power": [-400, -550, -700], "blast": 1500}}},
	"bureau": {"name": "Signals Bureau", "tab": "military", "order": 40, "price": 1200, "power": 30, "radius": 84.0, "sight": 450.0,
		"class": "military", "needs": ["radar"], "text": "Sends hackers to investigate, steal, black out and take over.",
		"adds": ["Two seats", "Three seats", "Four seats"], "facts": [["SEATS", "seats"], ["REACH", "reach"]],
		"jobs": {"produce": {"units": ["operator"], "lines": 1}, "hack": {"seats": [2, 3, 4], "reach": 2400}}},
	"lab": {"name": "Research Lab", "tab": "military", "order": 50, "price": 2200, "power": 40, "radius": 96.0, "sight": 450.0,
		"class": "military", "needs": ["radar", "factory"], "text": "Develops upgrades for the whole army and opens the third tier.",
		"adds": ["Deep Mining or Composite Armor", "Autoloaders or Ghost Protocols", "Hardened Grid or Long Barrels"], "facts": [["PROJECTS", "projects"]],
		"jobs": {"research": {"projects": [1, 2, 3]}}},
	"airfield": {"name": "Airfield", "tab": "military", "order": 60, "price": 1400, "power": 35, "radius": 117.0, "sight": 450.0,
		"class": "military", "needs": ["radar", "factory"], "text": "Flies drones, jets and gunships.",
		"adds": ["Two pads", "Four pads and Gunships", "Six pads"], "facts": [["PADS", "pads"]],
		"jobs": {"produce": {"units": ["drone", "jet", "gunship"], "lines": 1}, "pads": {"pads": [2, 4, 6]}}},
	"shipyard": {"name": "Shipyard", "tab": "military", "order": 70, "price": 1400, "power": 30, "radius": 110.0, "sight": 450.0,
		"class": "military", "needs": ["radar", "factory"], "text": "Launches boats, submarines and landing craft.",
		"adds": ["Patrol Boats and Landing Craft", "Submarines", "Missile Frigates"], "facts": [["LINES", "lines"]],
		"jobs": {"produce": {"units": ["patrol", "landing", "submarine", "frigate"], "lines": 1}}},
	"satellite": {"name": "Satellite Station", "tab": "military", "order": 80, "price": 2000, "power": 60, "radius": 90.0, "sight": 450.0,
		"class": "military", "needs": ["lab"], "text": "Looks at any place on the map.",
		"adds": ["Scans every 90 seconds", "Scans every 60 seconds", "Shows the entire map"], "facts": [["WIDTH", "range"], ["WAIT", "delay"]],
		"jobs": {"scan": {"range": 900, "delay": [90, 60, 60]}}},
	"silo": {"name": "Missile Silo", "tab": "military", "order": 90, "price": 5000, "power": 80, "radius": 100.0, "sight": 450.0,
		"class": "military", "needs": ["satellite"], "text": "Hits any place once, after a countdown both sides can see.",
		"adds": ["A missile every 5 minutes", "A missile every 4 minutes", "A missile every 3 minutes"], "facts": [["DAMAGE", "damage"], ["BLAST", "range"]],
		"jobs": {"launch": {"damage": 3000, "range": 350}}},
	"bastion": {"name": "Bastion Projector", "tab": "military", "order": 100, "price": 3000, "power": 70, "radius": 86.0, "sight": 450.0,
		"class": "military", "needs": ["lab"], "text": "Makes everything in a circle untouchable for a moment.",
		"adds": ["12 seconds", "15 seconds", "18 seconds"], "facts": [["SECONDS", "lasts"], ["RANGE", "range"]],
		"jobs": {"bastion": {"lasts": [12, 15, 18], "range": 350}}},
	"veil": {"name": "Veil Tower", "tab": "defense", "order": 110, "price": 800, "power": 25, "radius": 60.0, "sight": 450.0,
		"class": "defense", "needs": ["radar"], "text": "Hides an area from radar, satellites and hackers.",
		"adds": ["450 radius", "550 radius", "650 radius"], "facts": [["RADIUS", "range"]], "jobs": {"veil": {"range": [450, 550, 650]}}},
	"flak": {"name": "Flak Battery", "tab": "defense", "order": 120, "price": 400, "power": 10, "radius": 62.0, "sight": 450.0,
		"class": "defense", "needs": ["barracks"], "text": "Breaks up groups of aircraft nearby.",
		"adds": ["350 range", "Fires a third faster", "420 range"], "facts": [["DAMAGE", "damage"], ["RANGE", "range"]],
		"jobs": {"weapon": {"weapon": "flak", "damage": 25, "range": [350, 350, 420], "interval": [0.5, 0.33, 0.33]}}},
	"skyguard": {"name": "Skyguard Battery", "tab": "defense", "order": 130, "price": 900, "power": 25, "radius": 66.0, "sight": 450.0,
		"class": "defense", "needs": ["radar"], "text": "Reaches single aircraft far away.",
		"adds": ["Four missiles", "Six missiles", "Eight missiles"], "facts": [["DAMAGE", "damage"], ["RANGE", "range"]],
		"jobs": {"weapon": {"weapon": "flak", "damage": 180, "range": 800, "interval": 0.8, "rounds": [4, 6, 8]}}},
	"coastal": {"name": "Coastal Battery", "tab": "defense", "order": 140, "price": 900, "power": 20, "radius": 70.0, "sight": 450.0,
		"class": "defense", "needs": ["radar"], "text": "Hits ships from land and hears submarines.",
		"adds": ["220 damage at 900 range", "Hears submarines", "A second barrel"], "facts": [["DAMAGE", "damage"], ["RANGE", "range"]],
		"jobs": {"weapon": {"weapon": "shell", "damage": 220, "range": 900, "interval": 5.0}}},
	"interceptor": {"name": "Interceptor Battery", "tab": "defense", "order": 150, "price": 1500, "power": 35, "radius": 68.0, "sight": 450.0,
		"class": "defense", "needs": ["lab"], "text": "Shoots down missiles, rockets and bombs.",
		"adds": ["Three rounds", "Four rounds", "Five rounds"], "facts": [["ROUNDS", "rounds"], ["RANGE", "range"]],
		"jobs": {"intercept": {"rounds": [3, 4, 5], "range": 500}}},
}
const UNITS := {
	"flaktrack": ["Flak Track", "factory", 2, 25, 400, 5, 2, 220, 170, 320, 30, 0.6, "light", "flak", [], "Covers a column from the air."],
	"operator": ["Field Operator", "bureau", 1, 10, 400, 0, 1, 80, 95, 700, 0, 0.0, "soldier", "", [], "Hacks far from home."],
	"drone": ["Recon Drone", "airfield", 1, 10, 250, 2, 0, 60, 260, 0, 0, 0.0, "air", "", [], "Watches a place."],
	"jet": ["Strike Jet", "airfield", 1, 20, 900, 8, 1, 240, 620, 60, 600, 12.0, "air", "siege", [], "One heavy pass on a building."],
	"gunship": ["Gunship", "airfield", 2, 30, 1100, 10, 2, 420, 320, 260, 40, 0.6, "air", "rocket", [], "Stays over a fight."],
	"patrol": ["Patrol Boat", "shipyard", 1, 10, 450, 5, 1, 300, 200, 260, 22, 0.5, "ship", "shell", [], "Fast, and finds submarines."],
	"landing": ["Landing Craft", "shipyard", 1, 20, 500, 5, 1, 450, 130, 0, 0, 0.0, "ship", "", [], "Carries four ground units."],
	"submarine": ["Submarine", "shipyard", 2, 30, 900, 10, 2, 350, 110, 300, 160, 4.0, "ship", "torpedo", [], "Attacks ships and rigs unseen."],
	"frigate": ["Missile Frigate", "shipyard", 3, 40, 1400, 16, 3, 700, 90, 700, 140, 4.0, "ship", "siege", [], "Shells the coast from far out."],
}


class Book extends RefCounted:
	var specs := {}
	var field := "tab"

	func ids(value := "") -> Array:
		var found := specs.keys().filter(func(id): return value == "" or specs[id][field] == value)
		found.sort_custom(func(a, b): return specs[a].order < specs[b].order)
		return found

	func spec(id: String) -> Dictionary:
		return specs.get(id, {})


class Structures extends Book:
	func price(id: String, level := 1) -> int:
		var s := spec(id)
		if s.has("prices"):
			return s.prices[level - 1]
		return roundi(s.price * [1.0, 0.8, 1.2][level - 1])

	func seconds(id: String, level := 1) -> float:
		return price(id, level) / RATE

	func stats(id: String, level := 1) -> Dictionary:
		var s := spec(id)
		var i := level - 1
		var result := {
			"health": roundi(s.get("health", HEALTH[s["class"]]) * (1.0 + 0.25 * i)),
			"power": s.power + (5 * i if s.power > 0 else 0), "sight": s.sight,
			"damage": 0, "range": 0, "interval": 0.0, "minimum": 0, "splash": 0.0, "shield": 0,
		}
		for job in s.jobs.values():
			for key in job:
				result[key] = job[key][i] if job[key] is Array and key != "units" else job[key]
		return result


class Units extends Book:
	func stats(id: String, level := 1) -> Dictionary:
		var result := spec(id).duplicate()
		result.damage = roundi(result.damage * (1.0 + 0.30 * (level - 1)))
		result.range *= 1.0 + 0.10 * (level - 1)
		return result

	func seconds(id: String) -> float:
		return spec(id).price / RATE


## `complete` adds every building planned after 0.11, which makes 32.
static func structures(complete := false) -> Structures:
	var book := Structures.new()
	for id in Buildings.ids():
		book.specs[id] = Buildings.spec(id).duplicate(true)
	if complete:
		book.specs.merge(BUILDINGS.duplicate(true))
		book.specs.factory.jobs.produce.units.insert(2, "flaktrack")
	return book


static func units(complete := false) -> Units:
	var book := Units.new()
	book.field = "from"
	for id in Soldiers.ids():
		book.specs[id] = Soldiers.spec(id).duplicate(true)
	for id in UNITS if complete else {}:
		var u: Array = UNITS[id]
		book.specs[id] = {
			"name": u[0], "from": u[1], "level": u[2], "order": u[3], "price": u[4], "alloy": u[5], "crew": u[6],
			"health": u[7], "speed": float(u[8]), "range": float(u[9]), "damage": u[10], "interval": u[11],
			"layer": {"air": "air", "ship": "sea"}.get(u[12], "ground"), "armor": u[12], "weapon": u[13], "can": u[14],
			"text": u[15], "sight": 520.0, "splash": 0.0, "radius": 40.0, "members": 1,
		}
	return book
