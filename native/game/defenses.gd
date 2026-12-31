extends RefCounted
## Support stations share the same placement, power and upgrade rules as guns.
## Radar tracks hostile contacts without turning their ground into building land.
const Weapons = preload("res://contracts/weapon_schema.gd")
const Terrain = preload("res://game/terrain.gd")
const JAM_TIME := 2.0
const STRUCTURES := {
	"barrage": {
		"name": "Rocket Rack", "sprite": "barrage", "cost": 325, "power": 25,
		"damage": 48, "range": 510, "interval": 2.65, "income": 0, "radius": 65,
		"color": "ffffff", "description": "Three rockets per salvo. Prioritizes siege vehicles, then tanks. Long reload.",
	},
	"gatling": {
		"name": "Rotary Gun", "sprite": "gatling", "cost": 125, "power": 10,
		"damage": 7, "range": 225, "interval": 0.13, "income": 0, "radius": 58,
		"color": "ffffff", "description": "Rapid fire at close range. Prioritizes scouts and deals double damage to them.",
	},
	"mortar": {
		"name": "Heavy Mortar", "sprite": "mortar", "cost": 425, "power": 30,
		"damage": 128, "range": 760, "interval": 3.3, "income": 0, "radius": 66,
		"minimum": Weapons.MORTAR_MINIMUM, "color": "ffffff", "description": "Shells groups beyond 220. Needs a scout or radar to spot distant columns.",
	},
	"shield": {
		"name": "Shield Array", "sprite": "shield", "cost": 325, "power": 25,
		"damage": 0, "range": 380, "interval": 0.0, "income": 0, "radius": 66,
		"color": "ffffff", "description": "Absorbs 2 hits on nearby defenses or HQ per wave. Recharges between waves.",
	},
	"radar": {
		"name": "Radar Station", "sprite": "radar", "cost": 225, "power": 15,
		"damage": 0, "range": 2100, "interval": 0.0, "income": 0, "radius": 65,
		"color": "ffffff", "description": "Marks distant enemies in fog for mortar fire. Send scouts to survey the terrain.",
	},
}

var _stations: Array[Dictionary] = []
var _shields: Array[Dictionary] = []


func index(buildings: Array) -> void:
	_stations.clear()
	_shields.clear()
	for b: Dictionary in buildings:
		if b.sprite == "radar":
			_stations.append(b)
		elif b.sprite == "shield":
			_shields.append(b)


func detected(pos: Vector2) -> bool:
	for station in _stations:
		if station.jammed <= 0 and Terrain.distance(station.pos, pos) <= station.stats.range:
			return true
	return false


# Spend each point once. Multiple generators can cover a site but never
# consume two charges to stop the same hit. A jam costs one point to absorb.
func absorb(pos: Vector2, hits: int, events: Array) -> int:
	for shield in _shields:
		if shield.charge == 0 or shield.jammed > 0 or Terrain.distance(shield.pos, pos) > shield.stats.range:
			continue
		var spent := mini(shield.charge, hits)
		shield.charge -= spent
		hits -= spent
		events.append({"type": "shield", "pos": pos, "from": shield.pos, "amount": spent})
		if hits == 0:
			break
	return hits


func snapshot(buildings: Array) -> Dictionary:
	var states := {}
	for b: Dictionary in buildings:
		if b.jammed > 0 or b.sprite == "shield":
			states[b.pos] = [b.jammed, b.charge]
	return states


func restore(states: Variant, buildings: Array, phase: String) -> bool:
	if not states is Dictionary or states.size() > buildings.size():
		return false
	index(buildings)
	var read := 0
	for b: Dictionary in buildings:
		if not states.has(b.pos):
			if b.sprite == "shield":
				return false
			continue
		var row: Variant = states[b.pos]
		if not row is Array or row.size() != 2 or not row[0] is float or not row[1] is int:
			return false
		if not is_finite(row[0]) or row[0] < 0 or row[0] > JAM_TIME or row[1] < 0 or row[1] > b.stats.shield:
			return false
		if phase == "prep" and (row[0] > 0 or row[1] != b.stats.shield):
			return false
		if row[0] > 0 and b.stats.damage == 0 and b.sprite not in ["shield", "radar"]:
			return false
		b.jammed = row[0]
		b.charge = row[1]
		read += 1
	return read == states.size()
