extends RefCounted
## Structure blueprints. New ids may use any existing sprite and weapon behavior.

const Defenses = preload("res://game/defenses.gd")
const Industry = preload("res://game/industry.gd")
const STARTING := ["hq", "cannon", "tesla", "power", "refinery"]
const CORE := {
	"hq": {
		"name": "Command Center", "sprite": "hq", "cost": 0, "power": -40,
		"damage": 0, "range": 0, "interval": 0.0, "income": 60, "radius": 117,
		"color": "ffffff", "description": "Upgrade to boost your tank, income and grid.",
	},
	"cannon": {
		"name": "Cannon", "sprite": "cannon", "cost": 150, "power": 10,
		"damage": 18, "range": 300, "interval": 0.39, "income": 0, "radius": 58,
		"color": "ffffff", "description": "Rapid fire against a single target.",
	},
	"missile": {
		"name": "Missiles", "sprite": "missile", "cost": 275, "power": 20,
		"damage": 76, "range": 430, "interval": 1.8, "income": 0, "radius": 59,
		"color": "ffffff", "description": "Long-range rockets with splash damage.",
	},
	"tesla": {
		"name": "Tesla Coil", "sprite": "tesla", "cost": 350, "power": 30,
		"damage": 54, "range": 300, "interval": 1.28, "income": 0, "radius": 53,
		"color": "ffffff", "description": "Slows and shocks up to three vehicles.",
	},
	"power": {
		"name": "Power Plant", "sprite": "power", "cost": 200, "power": -60,
		"damage": 0, "range": 0, "interval": 0.0, "income": 0, "radius": 68,
		"color": "ffffff", "description": "Expands grid capacity for more defenses.",
	},
	"refinery": {
		"name": "Refinery", "sprite": "refinery", "cost": 250, "power": 10,
		"damage": 0, "range": 0, "interval": 0.0, "income": 90, "radius": 77,
		"color": "ffffff", "description": "Earn credits each wave. Build near ore for a bonus.",
	},
}


static func create(extras: Dictionary, no_rush := false) -> Dictionary:
	var catalog := CORE.duplicate(true)
	catalog.merge(Defenses.STRUCTURES.duplicate(true))
	if no_rush:
		catalog.merge(Industry.STRUCTURES.duplicate(true))
		catalog.refinery.description = "Refine alloy and dispatch a harvester. Shorter ore runs pay more often."
	for id in extras:
		if catalog.has(id) or not extras[id] is Dictionary:
			continue
		var spec: Dictionary = extras[id]
		var sprite: String = spec.get("sprite", "")
		var base: Dictionary = CORE.get(sprite, Defenses.STRUCTURES.get(sprite, {}))
		if base.is_empty() or sprite in ["hq", "radar", "shield"]:
			continue
		var derived := base.duplicate(true)
		derived.merge(spec, true)
		catalog[id] = derived
	return catalog


static func stats(spec: Dictionary, level: int) -> Dictionary:
	var steps := clampi(level - 1, 0, 2)
	var result := {
		"damage": spec.damage, "range": spec.range, "interval": spec.interval,
		"power": spec.power, "income": spec.income, "minimum": spec.get("minimum", 0), "shield": 0,
	}
	if Industry.STRUCTURES.has(spec.sprite):
		return Industry.tune(result, spec, level)
	if spec.damage > 0:
		result.damage = roundi(spec.damage * [1.0, 1.7, 2.65][steps])
		result.range += 20 * steps
	match spec.sprite:
		"hq":
			result.power -= 20 * steps
			result.income += 20 * steps
		"power":
			result.power -= 45 * steps
		"radar":
			result.range += 350 * steps
			result.power += 5 * steps
		"shield":
			result.range += 40 * steps
			result.power += 5 * steps
			result.shield = 2 + steps
		_:
			result.power += 5 * steps
			if spec.sprite == "refinery":
				result.income += 65 * steps
	return result


static func structure(spec: Dictionary, id: String, pos: Vector2) -> Dictionary:
	var initial := stats(spec, 1)
	return {
		"kind": id, "pos": pos, "level": 1, "spent": spec.cost, "sprite": spec.sprite,
		"radius": spec.radius, "cooldown": 0.0, "jammed": 0.0, "charge": initial.shield, "stats": initial,
	}
