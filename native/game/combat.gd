extends RefCounted

const Terrain = preload("res://game/terrain.gd")
const MISSILE_FLIGHT := 0.32
const TANK_RANGE := 300.0
const STRIKE_RADIUS := 160.0

var _missiles: Array[Dictionary] = []
var _tank_reload := 0.0


func reset() -> void:
	_missiles.clear()
	_tank_reload = 0.0


func step(dt: float, tank: Dictionary, buildings: Array, enemies: Array, events: Array) -> void:
	# Impacts precede targeting. A rocket survives the sale of its launcher.
	for i in range(_missiles.size() - 1, -1, -1):
		var m := _missiles[i]
		m.flight -= dt
		if m.flight > 0:
			continue
		for unit: Dictionary in enemies:
			if Terrain.distance(unit.pos, m.pos) <= 125.0:
				unit.hp -= m.damage if unit.id == m.target else roundi(m.damage * 0.7)
		_missiles.remove_at(i)

	_tank_reload -= dt
	if _tank_reload <= 0:
		var target := _first(enemies, tank.pos, TANK_RANGE)
		if not target.is_empty():
			target.hp -= 30 + (buildings[0].level - 1) * 15
			_tank_reload = 0.8
			if not tank.moving:
				tank.angle = tank.pos.angle_to_point(target.pos)
			events.append({
				"type": "shot", "site": -1, "kind": "tank", "from": tank.pos, "to": target.pos,
			})

	for site in buildings.size():
		var tower: Dictionary = buildings[site]
		var spec: Dictionary = tower.stats
		if spec.damage <= 0:
			continue
		tower.cooldown = maxf(0.0, tower.cooldown - dt)
		if tower.cooldown > 1e-10:
			continue
		var target := _first(enemies, tower.pos, spec.range)
		if target.is_empty():
			continue
		tower.cooldown = spec.interval
		_shot(events, site, tower, tower.pos, target.pos)
		if tower.sprite == "missile":
			_missiles.append({
				"pos": target.pos, "target": target.id, "damage": spec.damage, "flight": MISSILE_FLIGHT,
			})
		else:
			target.hp -= spec.damage
			if tower.sprite == "tesla":
				target.slow = 0.85
				for fraction in [0.7, 0.5]:
					var chain := _first(enemies, target.pos, 150.0, target.distance)
					if chain.is_empty():
						break
					_shot(events, site, tower, target.pos, chain.pos)
					chain.hp -= roundi(spec.damage * fraction)
					chain.slow = 0.85
					target = chain


# Movement supplies enemies in order of distance remaining to headquarters.
static func _first(enemies: Array, origin: Vector2, reach: float, after := -1.0) -> Dictionary:
	for unit: Dictionary in enemies:
		if unit.hp > 0 and unit.distance > after and Terrain.distance(origin, unit.pos) <= reach:
			return unit
	return {}


static func _shot(events: Array, site: int, building: Dictionary, origin: Vector2, end: Vector2) -> void:
	events.append({
		"type": "shot", "kind": building.sprite, "structure_kind": building.kind,
		"site": site, "from": origin, "to": end,
	})
