extends RefCounted

const Terrain = preload("res://game/terrain.gd")
const Targets = preload("res://game/spatial/targets.gd")
const MISSILE_FLIGHT := 0.32
const MORTAR_FLIGHT := 0.83
const SALVO_DELAY := 0.11
const TANK_RANGE := 300.0
const STRIKE_RADIUS := 160.0

var _missiles: Array[Dictionary] = []
var _tank_reload := 0.0


func reset() -> void:
	_missiles.clear()
	_tank_reload = 0.0


func step(dt: float, tank: Dictionary, buildings: Array, enemies: Array, events: Array, detected := Callable(), priority := {}) -> void:
	# Enemies have moved and reinforcements may have joined since Army.step.
	var targets := Targets.new(enemies)
	# Impacts precede targeting. A rocket survives the sale of its launcher.
	for i in range(_missiles.size() - 1, -1, -1):
		var m := _missiles[i]
		m.flight -= dt
		if m.flight > 0:
			continue
		var splash := 125.0
		match m.get("kind", "missile"):
			"barrage": splash = 82.0
			"mortar": splash = 168.0
		for unit: Dictionary in targets.candidates(m.pos, splash):
			if Terrain.distance(unit.pos, m.pos) <= splash:
				unit.hp -= m.damage if unit.id == m.target else roundi(m.damage * 0.7)
		_missiles.remove_at(i)

	_tank_reload -= dt
	if _tank_reload <= 0 and (priority.is_empty() or Terrain.distance(tank.pos, priority.pos) > TANK_RANGE):
		var target := targets.first(tank.pos, TANK_RANGE, -1.0)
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
		if tower.get("jammed", 0.0) > 0:
			tower.jammed = maxf(0.0, tower.jammed - dt)
			continue
		if spec.damage <= 0:
			continue
		tower.cooldown = maxf(0.0, tower.cooldown - dt)
		if tower.cooldown > 1e-10:
			continue
		var target := _choose(targets, tower, detected)
		if target.is_empty():
			continue
		tower.cooldown = spec.interval
		if tower.sprite in ["missile", "barrage", "mortar"]:
			for i in (3 if tower.sprite == "barrage" else 1):
				var flight := MORTAR_FLIGHT if tower.sprite == "mortar" else MISSILE_FLIGHT + i * SALVO_DELAY
				_shot(events, site, tower, tower.pos, target.pos, flight)
				_missiles.append({
					"kind": tower.sprite, "pos": target.pos, "target": target.id,
					"damage": spec.damage, "flight": flight,
				})
		else:
			_shot(events, site, tower, tower.pos, target.pos)
			target.hp -= spec.damage * (2 if tower.sprite == "gatling" and target.kind == "scout" else 1)
			if tower.sprite == "tesla":
				target.slow = 0.85
				for fraction in [0.7, 0.5]:
					var chain := targets.first(target.pos, 150.0, target.distance)
					if chain.is_empty():
						break
					_shot(events, site, tower, target.pos, chain.pos)
					chain.hp -= roundi(spec.damage * fraction)
					chain.slow = 0.85
					target = chain


# Use the same column order to break ties. Indirect fire needs a spotter.
static func _choose(targets: Targets, tower: Dictionary, detected: Callable) -> Dictionary:
	if tower.sprite not in ["mortar", "gatling", "barrage"]:
		return targets.first(tower.pos, tower.stats.range, -1.0)
	var best := {}
	var rank := -1
	for unit: Dictionary in targets.candidates(tower.pos, tower.stats.range):
		if unit.hp <= 0:
			continue
		var distance := Terrain.distance(unit.pos, tower.pos)
		if distance > tower.stats.range or distance < tower.stats.minimum:
			continue
		if tower.sprite == "mortar":
			if detected.is_valid() and detected.call(unit.pos):
				return unit
			continue
		var score := 0
		if tower.sprite == "gatling":
			score = 2 if unit.kind == "scout" else 0
		else:
			score = 2 if unit.kind == "siege" else (1 if unit.kind == "tank" else 0)
		if score > rank:
			best = unit
			rank = score
			if score == 2:
				break
	return best


static func _shot(events: Array, site: int, building: Dictionary, origin: Vector2, end: Vector2, flight := 0.0) -> void:
	events.append({
		"type": "shot", "kind": building.sprite, "structure_kind": building.kind,
		"site": site, "from": origin, "to": end, "flight": flight,
	})
