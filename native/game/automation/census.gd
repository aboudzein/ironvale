extends RefCounted
## Count paid jobs alongside fielded units. Leave every busy line alone.
const Policy = preload("res://game/automation/policy.gd")
var active := {"scout": 0, "tank": 0, "siege": 0}
var queued := {"scout": 0, "tank": 0, "siege": 0}
var sites := {}
var upgrades := {}
var idle: Array[int] = []
var blocked := false
var top := 0
var producing := false


static func department(sprite: String) -> String:
	return sprite if sprite in Policy.DEPARTMENTS else "defense"


func _init(g, levels: Dictionary) -> void:
	var lines := [[], [], []]
	for key in Policy.DEPARTMENTS:
		sites[key] = {"count": 0, "ready": 0}
		upgrades[key] = []
	for i in range(1, g.buildings.size()):
		var b: Dictionary = g.buildings[i]
		var key := department(b.sprite)
		sites[key].count += 1
		if b.level >= levels[key]:
			sites[key].ready += 1
		else:
			upgrades[key].append(i)
		if key == "factory":
			top = maxi(top, b.level)
			var line: Array = g.industry.queue_for(b.pos)
			if line.is_empty():
				lines[b.level - 1].append(i)
			else:
				producing = true
				blocked = blocked or g.industry.blocked(b.pos)
				for kind: String in line:
					queued[kind] += 1
	# Assign simple vehicles to low-tier factories first so more capable
	# factories can work on heavy vehicles in the same decision.
	for tier in lines:
		idle.append_array(tier)
	for unit: Dictionary in g.army.units:
		active[unit.kind] += 1


func needs(kind: String, targets: Dictionary) -> bool:
	return active[kind] + queued[kind] < targets[kind]
