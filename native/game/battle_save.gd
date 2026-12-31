extends RefCounted
## Shared combat checkpoint fields. Each game mode chooses the trusted
## vehicle specification, valid IDs and rules for staging new forces.
const Terrain = preload("res://game/terrain.gd")
const Routes = preload("res://game/navigation.gd")
const Behavior = preload("res://game/behavior.gd")
const Combat = preload("res://game/combat.gd")


static func capture(g) -> Dictionary:
	if g.phase not in ["prep", "combat"]:
		return {}
	var enemies := []
	for e: Dictionary in g.enemies:
		enemies.append({
			"id": e.id, "hp": e.hp, "pos": e.pos, "angle": e.angle, "slow": e.slow,
			"path": e.path.duplicate(), "distance": e.distance,
			"order": Behavior.capture(e),
		})
	var cooldowns := []
	for b: Dictionary in g.buildings:
		cooldowns.append(b.cooldown)
	# Match the mission's tick epsilon so equivalent frame batches have
	# identical checkpoints at a tick boundary.
	var bank: float = 0.0 if absf(g._bank) <= 1e-10 else g._bank
	return {
		"phase": g.phase, "bank": bank, "strike_ready": g.strike_ready,
		"next_id": g._next_id,
		"enemies": enemies, "cooldowns": cooldowns, "tank_reload": g._combat._tank_reload,
		"missiles": g._combat._missiles.duplicate(true),
	}


static func _between(value: Variant, low: float, high: float) -> bool:
	return value is float and is_finite(value) and value >= low and value <= high


static func enemy(row: Dictionary, spec: Dictionary, health: int, hq: Dictionary, planner: Routes) -> Dictionary:
	var unit := spec.duplicate()
	if not row.get("hp") is int or row.hp < 1 or row.hp > health:
		return {}
	if not _between(row.get("angle"), -PI - 1e-6, PI + 1e-6) or not _between(row.get("slow"), 0.0, 0.85):
		return {}
	if not row.get("pos") is Vector2 or not row.get("path") is Array or row.path.is_empty() or row.path.size() > 4096:
		return {}
	if not row.path.back() is Vector2 or row.path.back() != hq.pos or Terrain.distance(row.pos, hq.pos) <= hq.radius:
		return {}
	if not planner.valid_path(row.pos, row.path):
		return {}
	# The marching order uses a double-precision counter. Projected Vector2
	# positions lose some precision over long journeys, so retain the counter.
	var distance := Routes.length_from(row.pos, row.path)
	var drift := (Terrain.WORLD * Terrain.GROUND).length() * 0.001
	if not _between(row.get("distance"), distance - drift, distance + drift):
		return {}
	var path: Array[Vector2] = []
	path.assign(row.path)
	unit.merge({
		"id": row.id, "pos": row.pos, "angle": row.angle, "hp": row.hp, "max_hp": health,
		"slow": row.slow, "distance": row.distance, "path": path,
	})
	if row.has("order"):
		if not Behavior.restore(unit, row.order, hq.pos):
			return {}
	else:
		Behavior.spawn(unit)
	return unit


static func _rockets(g, data: Dictionary, first: int, missiles: Array[Dictionary]) -> bool:
	if data.missiles.is_empty():
		return true
	# A missile survives a sold launcher and a destroyed target. Check damage
	# against all installed launcher tiers and IDs against the deployed column.
	var damage := {}
	for kind in g.catalog:
		var sprite: String = g.catalog[kind].sprite
		if sprite in ["missile", "barrage", "mortar"]:
			if not damage.has(sprite):
				damage[sprite] = []
			for level in range(1, 4):
				damage[sprite].append(g.stats(kind, level).damage)
	for m in data.missiles:
		if not m is Dictionary or not m.get("pos") is Vector2 or not Terrain.inside(m.pos):
			return false
		if not m.get("target") is int or m.target < first or m.target >= data.next_id:
			return false
		var kind: Variant = m.get("kind", "missile")
		if not kind is String or not damage.has(kind) or not m.get("damage") is int or m.damage not in damage[kind]:
			return false
		var duration := Combat.MISSILE_FLIGHT
		if kind == "mortar":
			duration = Combat.MORTAR_FLIGHT
		if kind == "barrage":
			duration += 2.0 * Combat.SALVO_DELAY
		if not _between(m.get("flight"), 0.0, duration) or m.flight == 0.0:
			return false
		missiles.append({"kind": kind, "pos": m.pos, "target": m.target, "damage": m.damage, "flight": m.flight})
	return true


static func valid(g, data: Variant) -> bool:
	if not data is Dictionary or data.get("phase") not in ["prep", "combat"] or not data.get("strike_ready") is bool:
		return false
	if not _between(data.get("bank"), -1.01e-10, g.TICK) or data.bank >= g.TICK:
		return false
	if not data.get("next_id") is int or data.next_id < 1 or not data.get("enemies") is Array:
		return false
	if not _between(data.get("tank_reload"), -INF, 0.8):
		return false
	var prep: bool = data.phase == "prep"
	if not data.get("cooldowns") is Array or data.cooldowns.size() != g.buildings.size():
		return false
	for i in g.buildings.size():
		if not _between(data.cooldowns[i], 0.0, 0.0 if prep else g.buildings[i].stats.interval):
			return false
	if not data.get("missiles") is Array or data.missiles.size() > 4096:
		return false
	return not prep or (not data.strike_ready and data.tank_reload == 0.0 and data.missiles.is_empty())


## Commit only after the final projectile and all vehicles were validated.
static func restore(g, data: Dictionary, enemies: Array, first: int) -> bool:
	var missiles: Array[Dictionary] = []
	if not _rockets(g, data, first, missiles):
		return false

	g.phase = data.phase
	g.strike_ready = data.strike_ready
	g._bank = data.bank
	g._next_id = data.next_id
	g.enemies = enemies
	g._combat._missiles = missiles
	g._combat._tank_reload = data.tank_reload
	for i in g.buildings.size():
		g.buildings[i].cooldown = data.cooldowns[i]
	return true
