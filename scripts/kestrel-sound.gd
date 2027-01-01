extends SceneTree
## Makes native/maps/kestrel-sound.json. The coast, the mountains and everything worth
## fighting for are placed by hand below. Cliffs, woods and loose rock follow from them
## with a fixed seed, so the same script always writes the same file.
##
##   godot --headless --path native --script "$PWD/scripts/kestrel-sound.gd"
##
## All numbers are map units. North is up, and a step north or south covers 1/0.72 as
## much ground as a step east. Saves name a map by its contents, so once a release has
## shipped with this file, a change here needs a new id.
const PATH := "res://maps/kestrel-sound.json"
const WORLD := Vector2(10240, 7680)
const ASPECT := 0.72
## Kinds of coast. Sand lies flat and is open to the water. Rock is a wall of blocked
## ground, so nobody lands there.
const SAND := 0
const ROCK := 1

## The sound, from its mouth in the east along the north shore to the head and back
## along the south shore. Each point says what the coast after it is made of.
const SOUND := [
	[10540, 1700, ROCK], [10120, 1790, ROCK], [9700, 2010, ROCK],
	# Tern Sands, a beach behind the northern base's back.
	[9390, 1980, SAND], [9010, 1720, SAND], [8560, 1740, SAND],
	[8270, 1990, ROCK], [7950, 2390, ROCK], [7650, 2370, ROCK],
	# The northern harbour, between two heads.
	[7450, 2120, SAND], [7130, 1860, SAND], [6700, 1770, SAND], [6250, 1810, SAND], [5990, 1990, SAND],
	[5860, 2320, ROCK], [5650, 2660, ROCK], [5400, 2570, ROCK],
	# The Talon, a deep inlet between walls of rock. It cuts the coast road in two.
	[5270, 2280, ROCK], [5230, 2040, ROCK], [5080, 1860, ROCK], [4880, 1870, ROCK], [4780, 2040, ROCK], [4740, 2280, ROCK],
	# Kestrel Cliffs.
	[4560, 2430, ROCK], [4180, 2310, ROCK], [3800, 2400, ROCK], [3420, 2440, ROCK], [3080, 2730, ROCK],
	# The Strand closes the head of the sound.
	[2830, 3110, SAND], [2690, 3520, SAND], [2690, 3980, SAND], [2830, 4320, SAND],
	[3040, 4590, ROCK], [3260, 4830, ROCK],
	# Selkie Bay, all sand.
	[3330, 5200, SAND], [3540, 5640, SAND], [3960, 5840, SAND], [4360, 5690, SAND],
	[4530, 5330, ROCK], [4690, 5030, ROCK], [4930, 4930, ROCK], [5190, 5080, ROCK],
	# The southern harbour, behind the hook of Heron Point.
	[5330, 5460, SAND], [5640, 5810, SAND], [6120, 5920, SAND], [6560, 5890, SAND], [6900, 5700, SAND],
	[7020, 5400, ROCK], [6930, 5150, ROCK], [6740, 4960, ROCK], [6850, 4780, ROCK], [7200, 4790, ROCK], [7560, 4980, ROCK], [7880, 5330, ROCK],
	# Long Strand, where the south is open.
	[8110, 5710, SAND], [8570, 5960, SAND], [9060, 5950, SAND], [9470, 5730, SAND],
	[9760, 5510, ROCK], [10170, 5560, ROCK], [10540, 5700, ROCK],
]
## Kestrel Isle, with one cove on its south side.
const ISLE := [
	[4420, 3700, ROCK], [4700, 3450, ROCK], [5080, 3400, ROCK], [5400, 3530, ROCK], [5720, 3590, ROCK],
	[5860, 3790, ROCK], [5640, 3980, SAND], [5330, 3960, SAND], [5080, 4060, SAND], [4740, 4130, ROCK], [4480, 3980, ROCK],
]
## The Fledgling splits the mouth.
const FLEDGLING := [
	[8010, 3560, ROCK], [8290, 3440, ROCK], [8560, 3560, ROCK], [8640, 3780, ROCK], [8420, 3950, ROCK], [8130, 3860, ROCK],
]


## Two main starts across the water from each other, two inland before the passes.
##
## The first two are meant to be even. Both lie about 660 ground units from their shore,
## so a Frigate shells them only once it has Long Barrels. Each has an ore field 570 away
## that a truck reaches in 190, two more at about 850 and 890 that take it 900 and 1,350, and supplies within 560.
const STARTS := [[6500, 1302], [6300, 6400], [1800, 2560], [1800, 5090]]
## HQ, Cannon, Tesla Coil, Power Plant, Refinery and Vanguard of the northern outpost.
const OUTPOST := [[6500, 1302], [6190, 1202], [6360, 1482], [6700, 1172], [6780, 1412], [6250, 1362]]
const FRONTS := [[780, 1560], [3350, 560], [7900, 560], [9790, 1420], [9880, 6130], [8050, 7130], [3350, 7120], [620, 6180]]
const ORE := [
	# Two within each base, a third at the edge of it.
	[7040, 1432], [6300, 705], [5640, 1480], [6860, 6510], [5860, 6960], [5480, 6230],
	[2330, 2640], [1330, 2080], [2340, 5010], [1330, 5570],
	# The passes, and the fields behind them.
	[2420, 3370], [2440, 4260], [900, 3200], [960, 4480],
	# East of each main base, where the beaches are open.
	[8930, 1300], [9500, 1060], [8560, 760], [8860, 6380], [9560, 6520], [8480, 6940],
	# Along the coast roads and inland of them.
	[4330, 1790], [3430, 2080], [4330, 720], [2860, 1210], [4840, 5480], [2990, 5270], [4560, 7000], [2860, 6520],
]
const SUPPLIES := [
	[6180, 990], [6930, 1052], [5340, 1340], [8330, 1540], [9330, 1560], [6060, 6620], [6660, 6130], [5090, 5750], [7830, 5840], [9300, 6090],
	[2150, 2240], [1380, 2770], [2150, 5440], [1400, 4870], [2530, 3800], [1060, 3850], [3870, 1610], [3330, 5770], [3560, 6560], [5180, 800],
]
const CAMPS := [
	[7640, 1950], [5610, 2060], [9720, 1660], [8060, 900], [4960, 5700], [7420, 5620], [9700, 5900], [8040, 6760],
	[2960, 2420], [2700, 4940], [2540, 3130], [2560, 4480], [1070, 3500], [1080, 4180],
	[4650, 1390], [3330, 1120], [4980, 6500], [2980, 5980], [900, 2480], [880, 5260],
]
## Under the sea: two off each shore, one of them within reach of the harbour guns and
## one that isn't, and three nobody owns.
const DEPOSITS := [[6650, 2420], [8830, 2450], [6180, 5330], [8760, 5190], [3620, 3820], [6840, 3800], [9500, 3750]]
## Hills and mountains, and the two lakes at the end.
const HEIGHTS := [
	# North.
	[300, 190, 900, 430], [1450, 90, 760, 330], [2420, 120, 640, 300], [3300, 30, 560, 260], [4200, 60, 720, 330], [5150, 20, 560, 270],
	[6050, 30, 600, 250], [7000, 50, 640, 300], [7900, 10, 560, 240], [8800, 60, 640, 300], [9800, 130, 760, 430], [10230, 800, 330, 520], [10200, 1500, 300, 330],
	# West.
	[40, 1050, 400, 600], [20, 2000, 330, 620], [60, 2950, 400, 560], [90, 3850, 700, 420], [60, 4750, 400, 560], [20, 5700, 330, 620], [40, 6650, 420, 600],
	# South.
	[300, 7500, 900, 420], [1450, 7600, 760, 330], [2420, 7560, 640, 300], [3350, 7660, 560, 260], [4200, 7620, 720, 300], [5150, 7670, 560, 270],
	[6050, 7660, 600, 250], [7000, 7620, 640, 300], [7900, 7680, 560, 240], [8800, 7620, 640, 300], [9800, 7560, 760, 430], [10230, 6900, 330, 520], [10220, 6150, 260, 330],
	# Spurs that break the line of the peaks.
	[1620, 480, 330, 190], [5740, 330, 280, 180], [8560, 330, 260, 170], [420, 1620, 250, 260], [2160, 7190, 370, 200], [5560, 7370, 290, 170], [7420, 7350, 260, 150], [430, 5620, 230, 240],
	# The ridge at the head of the sound. High Pass runs west of it, the Strand east.
	[1560, 3840, 260, 300], [1800, 3800, 330, 240], [2030, 3890, 230, 270], [1690, 4020, 240, 180],
	# North: a table mountain between the coast road and the inland road, and a spur
	# that shelters the main base on its eastern side.
	[4250, 1230, 470, 210], [3930, 1130, 330, 190], [4560, 1100, 260, 160], [2900, 1680, 300, 200], [3120, 1830, 210, 150],
	[7880, 1280, 200, 260], [7990, 1480, 190, 200], [5060, 1040, 250, 140], [9060, 900, 220, 120],
	# South: the same idea, turned around.
	[3300, 6070, 290, 190], [3060, 6220, 200, 150], [4960, 6250, 230, 130], [7760, 6300, 210, 270], [7870, 6510, 190, 170], [5160, 6820, 210, 140], [8950, 6760, 200, 110],
	# The heart of Kestrel Isle.
	[5010, 3660, 300, 150],
]
const LAKES := [[4020, 6440, 330, 190], [4310, 6570, 260, 160], [1120, 1480, 230, 150], [3760, 480, 170, 100], [2010, 6330, 250, 150], [9480, 6820, 150, 90]]
## Solid rock in the water, for ships to steer around.
const REEFS := [
	[5980, 2960, 46], [6080, 3060, 34], [5900, 3100, 28], [6520, 4700, 44], [6400, 4620, 30], [6600, 4590, 26],
	[6120, 3690, 48], [6230, 3610, 32], [6260, 3760, 26], [4120, 3560, 42], [4040, 3680, 28], [7720, 3380, 40], [7600, 3470, 28], [8900, 3980, 38],
	[3960, 2990, 36], [3870, 4680, 38], [9780, 2640, 42], [9860, 4880, 40],
]
const ROADS := [
	# Around the sound by the coast.
	[[9790, 1420], [9200, 1480], [8500, 1500], [7900, 1950], [7350, 1700], [6500, 1620], [5900, 1650], [5300, 1500], [4880, 1380], [4500, 1620], [3950, 1960], [3400, 1900], [2850, 2500], [2420, 2960], [2350, 3600], [2380, 4100], [2480, 4650], [2780, 5160], [3220, 5760], [3720, 6080], [4330, 6060], [4760, 5810], [5290, 6060], [6300, 6130], [7100, 6020], [7600, 5760], [8100, 6130], [8700, 6230], [9300, 6250], [9880, 6130]],
	# Through High Pass and inland.
	[[780, 1560], [1000, 1900], [1800, 2260], [1300, 2980], [1050, 3650], [1060, 4100], [1260, 4700], [1800, 5350], [1000, 5800], [620, 6180]],
	[[1800, 2260], [2400, 1650], [2850, 900], [3350, 560]],
	[[3350, 790], [4250, 920], [5000, 960], [5600, 920], [6220, 1120], [6500, 1620]],
	[[1800, 5350], [2400, 6050], [2800, 6750], [3350, 7120]],
	[[3350, 6800], [4200, 6820], [4800, 6560], [5400, 6580], [5900, 6500], [6300, 6130]],
	[[7000, 1200], [7500, 860], [7900, 560]], [[7350, 860], [8100, 1100], [8600, 1180], [9200, 1480]],
	[[6700, 6650], [7300, 6900], [8050, 7130]], [[7300, 6900], [8200, 6560], [8700, 6230]],
]
## Ground units between the middles of two cliffs.
const STEP := 205.0

var _rng := RandomNumberGenerator.new()
var _edges := []
var _seas := []


func _initialize() -> void:
	_rng.seed = 1414
	_edges = HEIGHTS.duplicate()
	for outline: Array in [SOUND, ISLE, FLEDGLING]:
		_seas.append(_coast(outline))
	var lakes := []
	for lake: Array in LAKES:
		lakes.append(_edges.size())
		_edges.append(lake)
	var groves := _scatter(132, _grove)
	var rocks := REEFS + _scatter(46, _rock)
	var map := {
		"api": 2, "id": "kestrel-sound", "name": "Kestrel Sound", "world": [WORLD.x, WORLD.y],
		"starts": STARTS, "start": OUTPOST.slice(0, 5), "tank_start": OUTPOST[5], "fronts": FRONTS,
		"ore": ORE, "supplies": SUPPLIES, "camps": CAMPS, "groves": groves, "rocks": rocks,
		"edges": _edges, "lakes": lakes, "roads": ROADS, "sea": _seas, "deposits": DEPOSITS,
	}
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string(_text(map))
	file.close()
	print("%s: %d cliffs and hills, %d groves, %d rocks, %s points of coast" % [PATH, _edges.size(), groves.size(), rocks.size(),
		_seas.map(func(line: Array) -> int: return line.size())])
	quit()


## Draw a curve through the points and roughen it, then line its rock with cliffs.
func _coast(points: Array) -> Array:
	var count := points.size()
	var line := []
	var walked := 0.0
	var next_cliff := STEP * 0.5
	for i in count:
		var a := _at(points[(i + count - 1) % count])
		var b := _at(points[i])
		var c := _at(points[(i + 1) % count])
		var d := _at(points[(i + 2) % count])
		if b.x > WORLD.x and c.x > WORLD.x:
			line.append([roundi(b.x), roundi(b.y)])
			continue
		var steps := maxi(2, roundi(_far(b, c) / 78.0))
		var rock: int = points[i][2]
		var before: int = points[(i + count - 1) % count][2]
		var after: int = points[(i + 1) % count][2]
		var last := b
		for k in steps:
			var t := float(k) / steps
			var p := b.cubic_interpolate(c, a, d, t)
			var along := (b.cubic_interpolate(c, a, d, t + 0.01) - p) / Vector2(1.0, ASPECT)
			var out := _inland(along)
			walked += _far(last, p)
			last = p
			# Cliffs are ragged and sand is smooth, and one turns into the other slowly.
			var ragged := float(rock)
			if before != rock:
				ragged = lerpf(0.5, ragged, smoothstep(0.0, 0.5, t))
			if after != rock:
				ragged = lerpf(ragged, 0.5, smoothstep(0.5, 1.0, t))
			var wave := 30.0 * sin(walked / 83.0) + 22.0 * sin(walked / 37.0 + 1.3) + 16.0 * sin(walked / 19.0 + 4.0)
			var swash := 13.0 * sin(walked / 210.0 + 0.7)
			var at := p + out * lerpf(swash, wave, ragged) * Vector2(1.0, ASPECT)
			line.append([roundi(at.x), roundi(at.y)])
			if rock and walked >= next_cliff:
				var wide := _rng.randf_range(150.0, 205.0)
				var reach := _rng.randf_range(0.42, 0.60)
				var middle := p + out * wide * reach * Vector2(1.0, ASPECT)
				if Rect2(Vector2.ZERO, WORLD).has_point(middle):
					_edges.append([roundi(middle.x), roundi(middle.y), roundi(wide), roundi(wide * ASPECT * _rng.randf_range(0.9, 1.15))])
				next_cliff = walked + STEP * wide / 178.0
			elif not rock:
				next_cliff = walked + STEP * 0.45
	_close(line, points)
	return line


## Nobody may find a way up between two cliffs. Stand on the shore wherever the land
## is rock, take a step inland, and put more rock there if a soldier could stand.
func _close(line: Array, points: Array) -> void:
	for i in line.size():
		var a := _at(line[i])
		var b := _at(line[(i + 1) % line.size()])
		if maxf(a.x, b.x) > WORLD.x:
			continue
		var p := (a + b) * 0.5
		var nearest := 0
		for k in points.size():
			if _from(p, points, k) < _from(p, points, nearest):
				nearest = k
		if points[nearest][2] == SAND:
			continue
		var along := (b - a) / Vector2(1.0, ASPECT)
		var out := _inland(along) * Vector2(1.0, ASPECT)
		for deep in [35.0, 75.0, 115.0]:
			var foot: Vector2 = p + out * deep
			if not _edges.any(func(edge: Array) -> bool: return ((foot - _at(edge)) / (Vector2(edge[2], edge[3]) * 0.86)).length() < 1.0):
				var middle := p + out * 95.0
				_edges.append([roundi(middle.x), roundi(middle.y), 138, roundi(138 * ASPECT)])
				break


## Every outline is listed with its land on the right.
static func _inland(along: Vector2) -> Vector2:
	return Vector2(-along.y, along.x).normalized()


static func _from(p: Vector2, points: Array, k: int) -> float:
	var near := Geometry2D.get_closest_point_to_segment(p / Vector2(1.0, ASPECT), _at(points[k]) / Vector2(1.0, ASPECT), _at(points[(k + 1) % points.size()]) / Vector2(1.0, ASPECT))
	return near.distance_to(p / Vector2(1.0, ASPECT))


static func _at(row: Array) -> Vector2:
	return Vector2(row[0], row[1])


static func _far(a: Vector2, b: Vector2) -> float:
	return ((a - b) / Vector2(1.0, ASPECT)).length()


func _scatter(count: int, make: Callable) -> Array:
	var list := []
	for attempt in 60000:
		if list.size() >= count:
			break
		var at := Vector2(_rng.randf_range(250, WORLD.x - 250), _rng.randf_range(250, WORLD.y - 250))
		var thing: Array = make.call(at, list)
		if thing:
			list.append(thing)
	return list


## Woods gather in belts and keep out of the way of bases, roads and beaches.
func _grove(at: Vector2, list: Array) -> Array:
	var radius := roundf(lerpf(78.0, 205.0, pow(_rng.randf(), 1.7)))
	var belt := sin(at.x / 610.0 + sin(at.y / 530.0) * 1.9) + sin(at.y / 455.0 - at.x / 890.0)
	if belt < 0.1 and _rng.randf() < 0.86:
		return []
	if not _clear(at, radius * 0.8, 700.0, 110.0 + radius * 0.7):
		return []
	for other: Array in list:
		if _far(at, _at(other)) < (radius + other[2]) * 0.72:
			return []
	return [roundi(at.x), roundi(at.y), int(radius)]


func _rock(at: Vector2, list: Array) -> Array:
	var radius := roundf(lerpf(38.0, 92.0, _rng.randf()))
	if not _clear(at, radius + 90.0, 775.0, 190.0 + radius):
		return []
	for other: Array in list:
		if _far(at, _at(other)) < 420.0:
			return []
	return [roundi(at.x), roundi(at.y), int(radius)]


## Dry, level ground at least `room` from a cliff or the shore, and further from
## anything that people build on or drive along.
func _clear(at: Vector2, room: float, base: float, road: float) -> bool:
	for i in 9:
		var p := at + Vector2.from_angle(i * TAU / 8.0) * (room + 70.0 if i else 0.0) * Vector2(1.0, ASPECT)
		for outline: Array in _seas:
			if outline == _seas[0] and Geometry2D.is_point_in_polygon(p, _ring(outline)):
				return false
	for edge: Array in _edges:
		if ((at - _at(edge)) / (Vector2(edge[2], edge[3]) + Vector2(room, room * ASPECT) * 0.8)).length() < 1.0:
			return false
	for start: Array in STARTS:
		if _far(at, _at(start)) < base:
			return false
	for list: Array in [ORE, SUPPLIES, CAMPS, FRONTS]:
		for point: Array in list:
			if _far(at, _at(point)) < room + 110.0:
				return false
	for path: Array in ROADS:
		for i in path.size() - 1:
			var near := Geometry2D.get_closest_point_to_segment(at / Vector2(1.0, ASPECT), _at(path[i]) / Vector2(1.0, ASPECT), _at(path[i + 1]) / Vector2(1.0, ASPECT))
			if near.distance_to(at / Vector2(1.0, ASPECT)) < road:
				return false
	return true


static func _ring(outline: Array) -> PackedVector2Array:
	var ring := PackedVector2Array()
	for row: Array in outline:
		ring.append(_at(row))
	return ring


## Four landmarks to a line, like the maps written by hand.
static func _text(map: Dictionary) -> String:
	var parts := []
	for key: String in map:
		var value = map[key]
		if value is Array and value[0] is Array:
			var rows: Array = value.map(func(row: Array) -> String: return JSON.stringify(row).replace(",", ", "))
			if value[0][0] is Array:
				parts.append("  %s: [\n    %s\n  ]" % [JSON.stringify(key), ",\n    ".join(rows)])
				continue
			var lines := []
			for i in range(0, rows.size(), 4):
				lines.append(", ".join(rows.slice(i, i + 4)))
			parts.append("  %s: [\n    %s\n  ]" % [JSON.stringify(key), ",\n    ".join(lines)])
		else:
			parts.append("  %s: %s" % [JSON.stringify(key), JSON.stringify(value).replace(",", ", ")])
	return "{\n%s\n}\n" % ",\n".join(parts)
