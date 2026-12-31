extends RefCounted
## Enemy decisions run on the mission clock before navigation. An order keeps
## only its current action, target, timer and ammunition on the vehicle. The
## rules and timing table are shared by every convoy and never come from saves.
const Terrain = preload("res://game/terrain.gd")
const NONE := Vector2(-1, -1)
const SCAN := 0.20
const Weapons = preload("res://contracts/weapon_schema.gd")
const ROLES := {
	"scout": {"objective": "breach", "rounds": 0},
	"tank": {"objective": "suppress", "rounds": 1, "reach": 275.0,
		"aim": 1.10, "fire": 0.18, "recover": 0.35},
	"siege": {"objective": "bombard", "rounds": 2, "reach": 360.0,
		"deploy": 1.60, "aim": 1.55, "fire": 0.28, "recover": 1.10},
}


static func spawn(unit: Dictionary) -> void:
	unit.action = "advance"
	unit.target = NONE
	unit.action_left = 0.0
	unit.shots = 0


static func progress(unit: Dictionary) -> float:
	if unit.get("action", "advance") == "advance":
		return 0.0
	return clampf(1.0 - unit.action_left / ROLES[unit.kind][unit.action], 0.0, 1.0)


static func _change(unit: Dictionary, role: Dictionary, action: String) -> void:
	unit.action = action
	if action == "advance":
		unit.target = NONE
		unit.action_left = 0.0
	else:
		unit.action_left = role[action]


# A position survives the sale of an unrelated site. Build the reservation
# table once on a scan tick and share it across the column.
static func _claims(enemies: Array) -> Dictionary:
	var claimed := {}
	for other: Dictionary in enemies:
		if other.get("action") == "aim" and other.hp > 0:
			claimed[other.target] = true
	return claimed


static func _operational(b: Dictionary) -> bool:
	if b.sprite == "shield" and b.get("charge", 1) <= 0:
		return false
	return (b.sprite in Weapons.SPRITES or b.sprite in ["radar", "shield"]) and b.get("jammed", 0.0) <= 0


static func _nearest(g, unit: Dictionary, reach: float, claimed: Dictionary) -> Vector2:
	var best := NONE
	for b: Dictionary in g.buildings:
		if not _operational(b) or claimed.has(b.pos):
			continue
		var distance := Terrain.distance(unit.pos, b.pos)
		if distance <= reach:
			best = b.pos
			reach = distance
	return best


static func _online(buildings: Array, target: Vector2) -> bool:
	for b: Dictionary in buildings:
		if b.pos == target:
			return _operational(b)
	return false


static func _acquire(g, unit: Dictionary, role: Dictionary, claimed: Variant) -> void:
	match role.objective:
		"suppress":
			var point := _nearest(g, unit, role.reach, claimed)
			if point == NONE:
				# Recheck periodically. A moving tank can still notice a new tower.
				unit.action_left = SCAN
				return
			claimed[point] = true
			unit.target = point
			_change(unit, role, "aim")
		"bombard":
			var hq: Vector2 = g.buildings[0].pos
			if Terrain.distance(unit.pos, hq) <= role.reach:
				unit.target = hq
				_change(unit, role, "deploy")


static func step(g, dt: float) -> void:
	if dt <= 0.0 or not is_finite(dt):
		return
	var claimed: Variant = null
	for unit: Dictionary in g.enemies:
		if unit.hp <= 0:
			continue
		if not unit.has("action"):
			spawn(unit)
		var role: Dictionary = ROLES[unit.kind]
		if unit.action == "advance" and unit.shots >= role.rounds:
			continue
		unit.action_left = maxf(0.0, unit.action_left - dt)
		if unit.action_left > 1e-10:
			continue
		match unit.action:
			"advance":
				if role.objective == "suppress" and claimed == null:
					claimed = _claims(g.enemies)
				_acquire(g, unit, role, claimed)
			"deploy": _change(unit, role, "aim")
			"aim":
				# A sold, replaced or disabled structure may no longer be a target.
				if role.objective == "suppress" and not _online(g.buildings, unit.target):
					_change(unit, role, "advance")
					continue
				unit.shots += 1
				_change(unit, role, "fire")
				g.incoming(unit, unit.target, 1 if role.objective == "bombard" else 0)
			"fire": _change(unit, role, "recover")
			"recover": _change(unit, role, "aim" if unit.shots < role.rounds else "advance")


static func capture(unit: Dictionary) -> Dictionary:
	if not unit.has("action"):
		return {"action": "advance", "target": NONE, "left": 0.0, "shots": 0}
	return {"action": unit.action, "target": unit.target, "left": unit.action_left, "shots": unit.shots}


static func restore(unit: Dictionary, order: Variant, hq: Vector2) -> bool:
	if not order is Dictionary or not order.get("action") is String or not order.get("target") is Vector2:
		return false
	var role: Dictionary = ROLES[unit.kind]
	if not order.get("shots") is int or order.shots < 0 or order.shots > role.rounds:
		return false
	if not order.get("left") is float or not is_finite(order.left) or order.left < 0.0:
		return false
	if order.action == "advance":
		if order.target != NONE or order.shots not in [0, role.rounds]:
			return false
		var scanning: bool = role.objective == "suppress" and order.shots == 0
		if order.left > (SCAN if scanning else 0.0):
			return false
	else:
		if order.action not in ["deploy", "aim", "fire", "recover"] or not role.has(order.action):
			return false
		if order.left <= 0.0 or order.left > role[order.action] or not Terrain.inside(order.target):
			return false
		# A tower might have been sold between aiming and this checkpoint. Keep
		# that last known point and recheck the actual structure before firing.
		if Terrain.distance(unit.pos, order.target) > role.reach:
			return false
		if (role.objective == "bombard") != (order.target == hq):
			return false
		if order.action == "deploy" and order.shots != 0:
			return false
		if order.action == "aim" and order.shots >= role.rounds:
			return false
		if order.action in ["fire", "recover"] and order.shots == 0:
			return false
	unit.action = order.action
	unit.target = order.target
	unit.action_left = order.left
	unit.shots = order.shots
	return true
