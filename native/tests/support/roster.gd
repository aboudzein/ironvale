extends RefCounted
## Rule books for tests. They start from the game's own rules files and answer
## the same calls, and they can learn the buildings planned for later releases
## or one nobody has thought of, so the screen can be tried on any roster.
const Buildings = preload("res://game/catalogs/structures.gd")
const Soldiers = preload("res://game/catalogs/units.gd")
const RATE := 30.0
const HEALTH := {"city": 1600, "military": 4000, "defense": 2000}
## Those planned for 0.15.
const BUILDINGS := {
	"reactor": {"name": "Fusion Reactor", "tab": "city", "order": 80, "price": 2000, "power": -400, "radius": 100.0, "sight": 450.0,
		"class": "city", "needs": ["lab"], "text": "Powers a huge base. Deals 1,500 damage around it when it is destroyed.",
		"adds": ["400 power", "550 power", "700 power"], "facts": [["POWER", "power"], ["BLAST", "blast"]],
		"jobs": {"power": {"power": [-400, -550, -700], "blast": 1500}}},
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
	"interceptor": {"name": "Interceptor Battery", "tab": "defense", "order": 150, "price": 1500, "power": 35, "radius": 68.0, "sight": 450.0,
		"class": "defense", "needs": ["lab"], "text": "Shoots down missiles, rockets and bombs.",
		"adds": ["Three rounds", "Four rounds", "Five rounds"], "facts": [["ROUNDS", "rounds"], ["RANGE", "range"]],
		"jobs": {"intercept": {"rounds": [3, 4, 5], "range": 500}}},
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
				result[key] = job[key][i] if job[key] is Array and key not in Buildings.LISTS else job[key]
		return result


class Units extends Book:
	func stats(id: String, level := 1) -> Dictionary:
		var result := spec(id).duplicate()
		result.damage = roundi(result.damage * (1.0 + 0.30 * (level - 1)))
		result.range *= 1.0 + 0.10 * (level - 1)
		return result

	func seconds(id: String) -> float:
		return spec(id).price / RATE


## The rules files know the sea on every map. `complete` adds every building planned
## after 0.14, which makes 32.
static func structures(complete := false) -> Structures:
	var book := Structures.new()
	for id in Buildings.ids():
		book.specs[id] = Buildings.spec(id).duplicate(true)
	if complete:
		book.specs.merge(BUILDINGS.duplicate(true))
	return book


static func units() -> Units:
	var book := Units.new()
	book.field = "from"
	for id in Soldiers.ids():
		book.specs[id] = Soldiers.spec(id).duplicate(true)
	return book
