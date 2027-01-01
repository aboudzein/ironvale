extends RefCounted
## Rule books for tests. They start from the game's own rules files and answer
## the same calls, and they can learn the buildings planned for later releases
## or one nobody has thought of, so the screen can be tried on any roster.
const Buildings = preload("res://game/catalogs/structures.gd")
const Soldiers = preload("res://game/catalogs/units.gd")
const RATE := 30.0
const HEALTH := {"city": 1600, "military": 4000, "defense": 2000}
## Kept for tests which inject extra buildings.
const BUILDINGS := {}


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


## Include any trial buildings as well as the built-in catalog.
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
