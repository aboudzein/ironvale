extends RefCounted
const Rules = preload("res://game/rules.gd")
const TABLE := {
	"mining": {"name": "Deep Mining", "text": "Ore trucks carry 25% more.", "level": 1, "price": 1000, "factor": 1.25},
	"armor": {"name": "Composite Armor", "text": "All vehicles gain 20% health.", "level": 1, "price": 1000, "factor": 1.20},
	"loaders": {"name": "Autoloaders", "text": "All guns reload 15% faster.", "level": 2, "price": 1500, "factor": 0.85},
	"ghost": {"name": "Ghost Protocols", "text": "Hackers are traced 30% slower.", "level": 2, "price": 1500, "factor": 0.70},
	"grid": {"name": "Hardened Grid", "text": "Guns stay on in a power cut.", "level": 3, "price": 2000, "factor": 0.0},
	"barrels": {"name": "Long Barrels", "text": "Siege vehicles and mortars reach 15% farther.", "level": 3, "price": 2000, "factor": 1.15},
}


static func seconds(id: String) -> float:
	return spec(id).get("price", 0) / Rules.RATE


static func ids() -> Array:
	return TABLE.keys()


static func spec(id: String) -> Dictionary:
	return TABLE.get(id, {})
