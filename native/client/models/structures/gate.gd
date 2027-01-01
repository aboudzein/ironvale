extends "res://client/models/defense.gd"
## A gate three wall slots wide, along its own X. Each leaf is a pair of plates
## that nest and slide into the tower beside them, which leaves room for a siege
## vehicle without reaching into the next section. Amber lamps turn on both towers
## while the leaves move.
##
## state.links holds the offsets of the wall sections beside it, measured from the
## gate's middle in its own frame, as Vector2(x, z).

const Wall = preload("res://client/models/structures/wall.gd")
const HEIGHT := [0.43, 0.53, 0.72]
const MAST := []
const CONTACT := 0.0
const PRECAST := Wall.PRECAST
const PLINTH := Wall.PLINTH
const PLATE := Wall.PLATE
const HAZARD := Wall.HAZARD
const AMBER := Color("ffa21f")
const SOOT_BLACK := Color("24272a", 0.93)
## The towers fill the outer end of the first and third slots.
const TOWER := 0.655
const LEAF := 0.285
## Crest of the leaves by level, just under the wall beside them.
const TALL := [0.26, 0.33, 0.46]


static func parts(level: int, team: Color) -> Array:
	var body := new(team, level)
	body._body()
	var list := [{"name": "Body", "mesh": body.finish(), "pos": Vector3.ZERO, "yaw": 0.0}]
	for plate in 2:
		for side in 2:
			# The left leaf is turned around, so its tracks swap to line up again.
			var leaf := new(team, level)
			leaf._leaf(plate, 0.027 if plate == side else -0.027)
			list.append({"name": ["Inner", "Outer"][plate] + "LR"[side], "mesh": leaf.finish(), "pos": Vector3.ZERO, "yaw": PI * (1 - side)})
	var lamp := new(team, level)
	lamp._beacon()
	var glass := lamp.finish()
	for side in 2:
		list.append({"name": "Beacon" + "LR"[side], "mesh": glass,
			"pos": Vector3((side * 2 - 1) * TOWER, HEIGHT[level - 1] - 0.012, 0), "yaw": 0.0})
	list.append_array(Wall.arms(level, team))
	return list


static func animate(model: Node3D, time: float, state: Dictionary) -> void:
	var open := clampf(state.get("open", 0.0), 0.0, 1.0)
	# The inner plate moves first and collects the outer one on its way.
	var inner := 0.146 + open * (TOWER - 0.146)
	var outer := maxf(0.43, inner)
	for side in 2:
		var s := side * 2.0 - 1.0
		model.get_node("Inner" + "LR"[side]).position.x = s * inner
		model.get_node("Outer" + "LR"[side]).position.x = s * outer
		var lamp := model.get_node("Beacon" + "LR"[side]) as Node3D
		lamp.visible = open > 0.0 and open < 1.0
		lamp.rotation.y = fmod(time * 7.0, TAU) * s
	var links: Array = state.get("links", [])
	for i in Wall.ARMS:
		var half := model.get_node("Arm%d" % i) as Node3D
		half.visible = i < links.size()
		if half.visible:
			# The neighbour's own half ends midway to the nearest slot of the gate.
			var end := signf(links[i].x)
			var slot := Vector2(end * Wall.PITCH, 0)
			Wall.reach(half, Vector2(end * TOWER, 0), (slot + links[i]) * 0.5)


static func vents(_level: int) -> Array:
	return []


static func fires(level: int) -> Array[Vector3]:
	return [Vector3(TOWER, HEIGHT[level - 1] - 0.06, 0), Vector3(-TOWER, HEIGHT[level - 1] - 0.06, 0)]


# Modelling --------------------------------------------------------------------

func _body() -> void:
	# A paved threshold with the running rail and worn safety stripes.
	box(Vector3(0, 0.004, 0), Vector3(1.20, 0.022, 0.42), PLINTH, 0.03)
	box(Vector3(0, 0.0165, 0), Vector3(1.14, 0.006, 0.35), PRECAST.darkened(0.12), 0.02)
	for z: float in [-0.027, 0.027]:
		box(Vector3(0, 0.022, z), Vector3(1.10, 0.007, 0.014), STEEL)
	for side: float in [-1.0, 1.0]:
		for i in 9:
			box(Vector3((i - 4) * 0.108, 0.0205, side * 0.135), Vector3(0.05, 0.004, 0.018), HAZARD, 0, Basis(Y, 0.6))
		_tower(side)


func _tower(s: float) -> void:
	var at := X * s * TOWER
	var high: float = HEIGHT[rank - 1]
	var deep := 0.25 + rank * 0.025
	var wide := 0.25
	box(at + Y * 0.02, Vector3(wide + 0.02, 0.11, deep + 0.06), PLINTH, 0.045)
	# Two cheeks and a back leave the slot that swallows the leaves open.
	box(at + Y * (high * 0.5 - 0.03), Vector3(wide, high - 0.09, deep), PRECAST if rank < 3 else PLATE, 0.035, Basis.IDENTITY, 0.01)
	box(at + Vector3(-s * wide * 0.498, TALL[rank - 1] * 0.5 + 0.02, 0), Vector3(0.012, TALL[rank - 1], 0.152), BLACK)
	box(at + Y * (high - 0.065), Vector3(wide + 0.02, 0.036, deep + 0.02), PLATE, 0.045)
	box(at + Y * (high - 0.042), Vector3(wide - 0.04, 0.016, deep - 0.05), paint, 0.032)
	for side: float in [-1.0, 1.0]:
		var face := side * (deep * 0.5 - 0.006)
		box(at + Vector3(0, high * 0.55, face), Vector3(0.15, high * 0.34, 0.022), paint if rank > 1 else PLATE, 0.014)
		# Painted corner blocks warn drivers about the jambs.
		for i in 3:
			box(at + Vector3(-s * 0.098, 0.10 + i * 0.045, face + side * 0.005), Vector3(0.036, 0.022, 0.012), HAZARD if i != 1 else SOOT_BLACK, 0)
		if rank > 1:
			for x: float in [-0.056, 0.056]:
				for y: float in [-0.13, 0.13]:
					box(at + Vector3(x, high * (0.55 + y), face + side * 0.012), Vector3(0.013, 0.013, 0.01), STEEL)
		if rank > 2:
			box(at + Vector3(0, high - 0.11, face + side * 0.010), Vector3(0.13, 0.036, 0.022), DARK, 0.004)
			box(at + Vector3(0, high - 0.111, face + side * 0.022), Vector3(0.11, 0.022, 0.005), lens(WHITE_LIGHT))
			box(at + Vector3(0, high * 0.55, face + side * 0.013), Vector3(0.022, high * 0.28, 0.01), PLATE)
	drum(at + Y * (high - 0.028), 0.036, 0.02, DARK, 12)
	drum(at + Y * (high - 0.012), 0.022, 0.02, Color("6b4a1c", 0.95), 12, 0.017)


## One plate of a leaf, centred on its own middle and facing both ways.
func _leaf(plate: int, z: float) -> void:
	var high: float = TALL[rank - 1] - plate * 0.004
	var thick := 0.042
	var coat := PLATE if plate else PLATE.darkened(0.08)
	box(Vector3(0, high * 0.5 + 0.022, z), Vector3(LEAF + 0.012, high - 0.008, thick), coat, 0.008)
	# Hazard blocks along the top edge show a closed gate from above.
	for i in 5:
		box(Vector3((i - 2) * 0.056, high + 0.021, z), Vector3(0.046, 0.01, thick + 0.006), HAZARD if i % 2 == 0 else SOOT_BLACK)
	for side: float in [-1.0, 1.0]:
		var face := z + side * thick * 0.5
		for y: float in [0.055, high - 0.02]:
			box(Vector3(0, y, face), Vector3(LEAF, 0.03, 0.014), coat.lightened(0.1))
		for i in 3:
			box(Vector3((i - 1) * 0.105, high * 0.5 + 0.018, face), Vector3(0.022, high - 0.09, 0.014), coat.lightened(0.1))
		for i in 2:
			box(Vector3((i - 0.5) * 0.105, high * 0.52, face), Vector3(0.07, high - 0.14, 0.009), paint, 0.008)
	if plate == 0:
		# A lock block closes the seam in the middle. Model +X is the outer end.
		for y: float in [0.3, 0.72]:
			box(Vector3(-0.128, high * y, z), Vector3(0.046, 0.05, thick + 0.034), DARK, 0.006)
			box(Vector3(-0.128, high * y, z), Vector3(0.022, 0.022, thick + 0.042), HAZARD)
	for i in 2:
		drum(Vector3((i - 0.5) * 0.18, 0.024, z), 0.018, 0.02, DECK, 10)


func _beacon() -> void:
	# Modelled around the lamp's axis, with two shallow beams.
	drum(Vector3(0, 0.004, 0), 0.026, 0.028, lens(AMBER), 12, 0.02)
	box(Vector3(0, 0.022, 0), Vector3(0.018, 0.012, 0.046), DARK)
	for s: float in [-1.0, 1.0]:
		box(Vector3(s * 0.05, 0.004, 0), Vector3(0.055, 0.007, 0.012), lens(AMBER))
