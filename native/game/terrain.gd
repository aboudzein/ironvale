extends RefCounted
## Twin Lakes. Keep the original 3840 × 2560 map coordinates for simulation and radar.
## A ground circle projects to an ellipse in this coordinate system.

const WORLD := Vector2(3840, 2560)
const ASPECT := 0.72
const GROUND := Vector2(1.0, 1.0 / ASPECT)
const TANK_START := Vector2(1690, 1320)
const ORE_RANGE := 225.0
const ORE_BONUS := 55
const SUPPLY_VALUE := 100

const START := [
	Vector2(1920, 1280),
	Vector2(1600, 1210),
	Vector2(1800, 1440),
	Vector2(2110, 1160),
	Vector2(2190, 1370),
]

const FRONTS := [
	Vector2(495, 1350),
	Vector2(585, 839),
	Vector2(1760, 460),
	Vector2(3020, 552),
	Vector2(3265, 1280),
	Vector2(3020, 2050),
	Vector2(2260, 2125),
	Vector2(1090, 1755),
]

const ORE := [
	Vector2(2450, 1375),
	Vector2(1190, 1050),
	Vector2(2480, 1800),
	Vector2(1440, 1900),
	Vector2(2920, 842),
	Vector2(1635, 650),
]

const SUPPLIES := [
	Vector2(1395, 1435),
	Vector2(2380, 995),
	Vector2(910, 1180),
	Vector2(2020, 680),
	Vector2(2890, 1560),
	Vector2(1880, 1960),
]

const GROVES := [
	Vector3(1395, 958, 126),
	Vector3(1820, 844, 74),
	Vector3(2180, 865, 102),
	Vector3(2650, 1160, 146),
	Vector3(2580, 1610, 76),
	Vector3(2170, 1660, 118),
	Vector3(1490, 1678, 103),
	Vector3(1120, 1450, 79),
	Vector3(847, 903, 123),
	Vector3(1004, 1514, 85),
	Vector3(1290, 631, 89),
	Vector3(2020, 450, 105),
	Vector3(2690, 698, 113),
	Vector3(3080, 1025, 124),
	Vector3(3160, 1550, 92),
	Vector3(2990, 1830, 137),
	Vector3(2564, 2075, 96),
	Vector3(1640, 2065, 121),
	Vector3(1245, 1875, 67),
	Vector3(726, 1106, 76),
]

const ROCKS := [
	Vector3(1330, 1160, 56),
	Vector3(1635, 918, 48),
	Vector3(2280, 926, 41),
	Vector3(2510, 1145, 46),
	Vector3(1950, 1590, 60),
	Vector3(1550, 1610, 42),
	Vector3(900, 1430, 75),
	Vector3(1490, 730, 69),
	Vector3(2152, 745, 58),
	Vector3(2700, 1460, 73),
	Vector3(2660, 1770, 69),
	Vector3(1840, 1770, 51),
	Vector3(1144, 810, 51),
	Vector3(3250, 900, 49),
	Vector3(2090, 1880, 69),
	Vector3(2780, 930, 48),
]

const CAMPS := [
	Vector2(1188, 1220),
	Vector2(2364, 1560),
	Vector2(2770, 1950),
	Vector2(882, 1035),
	Vector2(2000, 847),
]

const EDGES := [
	Vector4(177.5, 222.5, 670.0, 297.5),
	Vector4(467.5, 342.5, 340.0, 175.0),
	Vector4(835.0, 312.5, 352.5, 125.0),
	Vector4(1082.5, 110.0, 395.0, 215.0),
	Vector4(1417.5, 90.0, 512.5, 197.5),
	Vector4(1910.0, 42.5, 275.0, 125.0),
	Vector4(2305.0, 42.5, 245.0, 97.5),
	Vector4(2762.5, 17.5, 525.0, 150.0),
	Vector4(3050.0, 160.0, 175.0, 180.0),
	Vector4(3635.0, 72.5, 355.0, 220.0),
	Vector4(3755.0, 415.0, 257.5, 235.0),
	Vector4(3357.5, 530.0, 180.0, 82.5),
	Vector4(3610.0, 715.0, 117.5, 87.5),
	Vector4(3330.0, 817.5, 100.0, 55.0),
	Vector4(3510.0, 927.5, 85.0, 60.0),
	Vector4(3760.0, 1255.0, 220.0, 390.0),
	Vector4(3547.5, 1495.0, 300.0, 175.0),
	Vector4(3432.5, 1387.5, 157.5, 90.0),
	Vector4(3247.5, 1127.5, 207.5, 85.0),
	Vector4(3115.0, 1542.5, 82.5, 37.5),
	Vector4(3785.0, 1872.5, 232.5, 357.5),
	Vector4(3357.5, 1842.5, 127.5, 60.0),
	Vector4(3592.5, 2235.0, 407.5, 235.0),
	Vector4(3755.0, 2510.0, 712.5, 210.0),
	Vector4(2925.0, 2247.5, 135.0, 77.5),
	Vector4(2650.0, 2475.0, 445.0, 150.0),
	Vector4(2017.5, 2445.0, 585.0, 240.0),
	Vector4(1975.0, 2090.0, 137.5, 57.5),
	Vector4(1372.5, 2540.0, 550.0, 157.5),
	Vector4(1092.5, 2015.0, 137.5, 112.5),
	Vector4(1050.0, 1892.5, 162.5, 80.0),
	Vector4(1372.5, 2180.0, 97.5, 157.5),
	Vector4(887.5, 2495.0, 550.0, 160.0),
	Vector4(362.5, 2247.5, 830.0, 280.0),
	Vector4(240.0, 2000.0, 612.5, 285.0),
	Vector4(295.0, 1775.0, 317.5, 147.5),
	Vector4(712.5, 2075.0, 260.0, 180.0),
	Vector4(182.5, 2442.5, 352.5, 212.5),
	Vector4(105.0, 1550.0, 150.0, 217.5),
	Vector4(287.5, 1390.0, 110.0, 47.5),
	Vector4(792.5, 1647.5, 155.0, 107.5),
	Vector4(175.0, 1125.0, 230.0, 175.0),
	Vector4(470.0, 1152.5, 162.5, 90.0),
	Vector4(192.5, 875.0, 150.0, 107.5),
	Vector4(47.5, 567.5, 317.5, 367.5),
	Vector4(375.0, 467.5, 285.0, 127.5),
	Vector4(755.0, 687.5, 100.0, 55.0),
	Vector4(967.5, 677.5, 130.0, 92.5),
	Vector4(1012.5, 795.0, 60.0, 35.0),
	Vector4(2302.5, 345.0, 212.5, 80.0),
	Vector4(2575.0, 440.0, 180.0, 90.0),
	Vector4(2455.0, 212.5, 140.0, 77.5),
]

# Point collision queries use a small spatial index. The values in each
# bucket are ellipses (center x/y, horizontal and vertical radii).
const BUCKET := 256
const COLS := 15
const ROWS := 10
static var _buckets: Array = []


static func _prepare() -> void:
	var shapes := EDGES.duplicate()
	for p: Vector3 in GROVES + ROCKS:
		shapes.append(Vector4(p.x, p.y, p.z, p.z * ASPECT))
	for p: Vector2 in ORE:
		shapes.append(Vector4(p.x, p.y, 62, 45))
	for p: Vector2 in CAMPS:
		shapes.append(Vector4(p.x, p.y, 49, 35))
	for y in ROWS:
		for x in COLS:
			var center := Vector2(x + 0.5, y + 0.5) * BUCKET
			var local: Array[Vector4] = []
			for shape: Vector4 in shapes:
				if absf(center.x - shape.x) <= shape.z + 256 and absf(center.y - shape.y) <= shape.w + 256:
					local.append(shape)
			_buckets.append(local)


static func inside(pos: Vector2) -> bool:
	return pos.is_finite() and pos.x >= 0 and pos.y >= 0 and pos.x <= WORLD.x and pos.y <= WORLD.y


static func distance(a: Vector2, b: Vector2) -> float:
	return ((a - b) * GROUND).length()


static func blocked(pos: Vector2, radius: float) -> bool:
	if not inside(pos) or minf(pos.x, WORLD.x - pos.x) < radius + 24.0:
		return true
	if minf(pos.y, WORLD.y - pos.y) < radius * ASPECT + 24.0:
		return true
	if _buckets.is_empty():
		_prepare()
	var index := floori(pos.x / BUCKET) + COLS * floori(pos.y / BUCKET)
	for s: Vector4 in _buckets[index]:
		var dx := (pos.x - s.x) / (s.z + radius)
		var dy := (pos.y - s.y) / (s.w + radius * ASPECT)
		if dx * dx + dy * dy < 1.0:
			return true
	return false


static func ore_bonus(pos: Vector2) -> int:
	for seam: Vector2 in ORE:
		if distance(pos, seam) <= ORE_RANGE:
			return ORE_BONUS
	return 0
