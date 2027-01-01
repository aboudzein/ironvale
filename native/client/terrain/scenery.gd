extends RefCounted
## Scenery templates. Each mesh is built once and instanced across the map.
## Foliage meshes tag their surface in UV: sprays in 0..1, bark -1, blades -2.
const Detail = preload("res://client/terrain/detail.gd")
const BARK := Vector2(-1, 0)
const BLADE := Vector2(-2, 0)
var _tool := SurfaceTool.new()
var _rng := RandomNumberGenerator.new()


func _init(seed_value: int) -> void:
	_rng.seed = seed_value
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)


func _face(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	_tool.set_normal((c - a).cross(b - a).normalized())
	_tool.set_color(color)
	_tool.add_vertex(a)
	_tool.add_vertex(b)
	_tool.add_vertex(c)


func _band(bottom: PackedVector3Array, top: PackedVector3Array, color: Color, varied := false) -> void:
	for i in bottom.size():
		var j := (i + 1) % bottom.size()
		var tone := color * _rng.randf_range(0.82, 1.07) if varied else color
		_face(bottom[i], bottom[j], top[j], tone)
		_face(bottom[i], top[j], top[i], tone)


func _cap(ring: PackedVector3Array, center: Vector3, color: Color) -> void:
	for i in ring.size():
		_face(center, ring[i], ring[(i + 1) % ring.size()], color)


func _ring(at: Vector3, radius: float, n: int, yaw := 0.0, jagged := 0.0) -> PackedVector3Array:
	var ring := PackedVector3Array()
	for i in n:
		var phi := yaw + TAU * i / n
		var r := radius * (1.0 - (0.27 if i % 2 else 0.0) * jagged) * (1.0 + _rng.randf_range(-0.17, 0.17) * jagged)
		ring.append(at + Vector3(r * cos(phi), radius * _rng.randf_range(-jagged * 0.4, 0.15 * jagged), r * sin(phi)))
	return ring


func _pole(base: Vector3, r: float, height: float, color: Color, n := 7) -> void:
	var tip := base + Vector3.UP * height
	var top := _ring(tip, r, n)
	_band(_ring(base, r, n), top, color)
	_cap(top, tip, color.lightened(0.08))


func _box(at: Vector3, size: Vector3, tone: Color, chamfer := 0.006) -> void:
	var x := size.x / 2.0
	var z := size.z / 2.0
	var bevel := minf(chamfer, minf(x, z) * 0.7)
	var lower := PackedVector3Array()
	var upper := PackedVector3Array()
	var lid := PackedVector3Array()
	for p in [Vector2(x,-z), Vector2(x,z), Vector2(-x,z), Vector2(-x,-z)]:
		lower.append(at + Vector3(p.x, -size.y / 2.0, p.y))
		upper.append(at + Vector3(p.x, size.y / 2.0 - bevel, p.y))
		lid.append(at + Vector3(p.x - signf(p.x) * bevel, size.y / 2.0, p.y - signf(p.y) * bevel))
	_band(lower, upper, tone)
	_band(upper, lid, tone.lightened(0.22))
	_cap(lid, at + Vector3.UP * size.y / 2.0, tone.lightened(0.09))


func _leaf(p: Vector3, uv: Vector2, normal: Vector3, color: Color) -> void:
	_tool.set_uv(uv)
	_tool.set_normal(normal)
	_tool.set_color(color)
	_tool.add_vertex(p)


func _quad(p: Array[Vector3], uv: Array[Vector2], n: Array[Vector3], c: Array[Color]) -> void:
	for i in [0, 1, 2, 1, 3, 2]:
		_leaf(p[i], uv[i], n[i], c[i])


func _limb(from: Vector3, to: Vector3, r0: float, r1: float, tone: Color, n := 6) -> void:
	var axis := (to - from).normalized()
	var u := axis.cross(Vector3.FORWARD if absf(axis.y) > 0.8 else Vector3.UP).normalized()
	var v := axis.cross(u)
	for i in n:
		var a := u * cos(TAU * i / n) + v * sin(TAU * i / n)
		var b := u * cos(TAU * (i + 1) / n) + v * sin(TAU * (i + 1) / n)
		_quad([from + a * r0, from + b * r0, to + a * r1, to + b * r1],
			[BARK, BARK, BARK, BARK], [a, b, a, b], [tone, tone, tone, tone])


## One needle spray bent over its midpoint. `lift` and `sag` are the heights of
## the middle and the tip, relative to the point where it leaves the trunk.
func _spray(at: Vector3, yaw: float, reach: float, width: float, lift: float, sag: float, tile: Vector2, tone: Color, dark: float) -> void:
	var out := Vector3(cos(yaw), 0, sin(yaw))
	var side := Vector3(-out.z, 0, out.x) * width * 0.5
	var roll := Vector3.UP * width * _rng.randf_range(-0.16, 0.16)
	var points: Array[Vector3] = [at, at + out * reach * 0.52 + Vector3.UP * lift, at + out * reach + Vector3.UP * sag]
	var shades := [dark, lerpf(dark, 1.0, 0.62), 1.0]
	for i in 2:
		var p: Array[Vector3] = []
		var uv: Array[Vector2] = []
		var n: Array[Vector3] = []
		var c: Array[Color] = []
		for j in [i, i + 1]:
			for s in [-1.0, 1.0]:
				# Outer edges hang lower, giving every bough a rounded back.
				p.append(points[j] + (side + roll) * s - Vector3.UP * width * 0.13)
				uv.append(tile + Vector2([0.02, 0.5, 0.98][j], 0.5 + 0.46 * s) * 0.5)
				n.append((out * (0.25 + 0.42 * j) + Vector3.UP * 0.95 + side.normalized() * s * 0.5).normalized())
				var glow: float = shades[j]
				c.append(Color(tone.r * glow, tone.g * glow, tone.b * glow, 1.0 - 0.45 * j * at.y))
		_quad(p, uv, n, c)


func _plant(material: Material) -> ArrayMesh:
	_tool.set_material(material)
	return _tool.commit()


## Five conifers: tall spruce, broad fir, sapling, Scots pine and a dead snag.
func pine(material: Material, form := 0) -> ArrayMesh:
	var bark := Color(1, 1, 1, 1)
	var lean := Vector3(_rng.randf_range(-0.03, 0.03), 0, _rng.randf_range(-0.03, 0.03))
	var top := lean + Vector3.UP * (1.0 if form != 3 else 0.93)
	var girth: float = [0.024, 0.030, 0.020, 0.032, 0.026][form]
	if form == 3:
		bark = Color(1.65, 1.12, 0.78, 1)
	elif form == 4:
		bark = Color(1.9, 1.9, 1.85, 1)
	_limb(Vector3(0, -0.12, 0), top * 0.5, girth * 1.25, girth * 0.72, bark)
	_limb(top * 0.5, top, girth * 0.72, 0.003, bark)
	var whorls: int = [24, 21, 15, 12, 10][form]
	if Detail.light:
		whorls = [10, 9, 7, 7, 6][form]
	var start: float = [0.10, 0.07, 0.04, 0.44, 0.22][form]
	var spread: float = [0.215, 0.285, 0.30, 0.27, 0.16][form]
	var tile: Vector2 = [Vector2(0, 0), Vector2(0.5, 0), Vector2(0, 0), Vector2(0, 0.5), Vector2(0.5, 0.5)][form]
	for i in whorls:
		var t := (i + _rng.randf_range(-0.22, 0.22)) / whorls
		t = clampf(t, 0.0, 1.0)
		var y := lerpf(start, 0.965, t)
		var fullness := pow(1.0 - t, 0.82) * minf(1.0, 0.70 + t * 2.4) + 0.10
		if form == 3:
			fullness = sqrt(maxf(0.0, 1.0 - pow(t * 1.25 - 0.32, 2.0))) * 0.98
		var count := 8 if form < 3 and t < 0.6 else 6
		if Detail.light:
			count -= 2
		if form == 4:
			count = 3
		var phase := _rng.randf() * TAU
		for j in count:
			if form == 3 and _rng.randf() < 0.13 or form == 4 and _rng.randf() < 0.3:
				continue
			var reach := spread * fullness * _rng.randf_range(0.62, 1.22)
			var yaw := phase + TAU * (j + _rng.randf_range(-0.24, 0.24)) / count
			var pitch: float = lerpf([-0.42, -0.24, -0.10, 0.10, -0.2][form], 0.42, t * t)
			pitch += _rng.randf_range(-0.12, 0.12)
			var tone := Color.WHITE * _rng.randf_range(0.72, 1.36)
			tone = tone.lerp(Color(1.42, 1.30, 0.88), t * 0.34)
			var width := reach * (0.92 if form == 3 else 0.74) * (1.35 if Detail.light else 1.0)
			_spray(top * (y / top.y), yaw, reach, width, reach * (pitch * 0.42 + 0.07), reach * pitch, tile, tone, 0.24 + 0.34 * t)
	if form != 4:
		for j in 3:
			_spray(top * 0.93, j * TAU / 3.0, 0.045, 0.07, 0.05, 0.085, tile, Color(1.3, 1.25, 0.9), 0.7)
	return _plant(material)


## Low juniper mats that soften the edge of a grove or an outcrop.
func shrub(material: Material) -> ArrayMesh:
	for i in 21:
		var ring := i % 3
		var tone := Color(0.95, 1.0, 0.72) * _rng.randf_range(0.62, 1.05)
		_spray(Vector3(_rng.randf_range(-0.08, 0.08), 0.03 + ring * 0.05, _rng.randf_range(-0.08, 0.08)), i * 2.4,
			0.42 - ring * 0.09, 0.27, 0.10 + ring * 0.05, 0.02 + ring * 0.09, Vector2(0, 0.5), tone, 0.35)
	return _plant(material)


## A windthrown trunk with its broken limbs.
func deadfall(material: Material) -> ArrayMesh:
	var gray := Color(1.7, 1.62, 1.5, 1)
	var a := Vector3(-0.5, 0.035, 0)
	var b := Vector3(0.5, 0.028, 0.05)
	_limb(a, b, 0.044, 0.022, gray, 8)
	var cut := Color(3.6, 3.0, 2.2, 1)
	_limb(a, a - Vector3(0.002, 0, 0), 0.044, 0.0, cut, 8)
	for i in 6:
		var at := a.lerp(b, _rng.randf_range(0.25, 0.95))
		var way := Vector3(_rng.randf_range(0.2, 0.8), _rng.randf_range(0.1, 0.9), _rng.randf_range(-1, 1)).normalized()
		_limb(at, at + way * _rng.randf_range(0.06, 0.17), 0.010, 0.003, gray, 4)
	return _plant(material)


## Weathered joint blocks. An icosphere is cut by random fracture planes, then
## its beds erode back into shallow shelves. `detail` 1 is a cobble, 3 a landmark.
func rock(material: Material, detail := 2) -> ArrayMesh:
	var points := PackedVector3Array()
	var faces := PackedInt32Array()
	_sphere(detail, points, faces)
	var planes := []
	for i in 13:
		var y := 1.0 - 2.0 * (i + 0.5) / 13.0
		var way := Vector3(sqrt(1.0 - y * y) * cos(i * 2.4), y, sqrt(1.0 - y * y) * sin(i * 2.4))
		way = (way + Vector3(_rng.randf(), _rng.randf(), _rng.randf()) * 0.7 - Vector3.ONE * 0.35).normalized()
		planes.append(Plane(way, _rng.randf_range(0.37, 0.54)))
	var noise := FastNoiseLite.new()
	noise.seed = _rng.randi() % 9999
	noise.frequency = 1.5
	noise.fractal_octaves = 3
	var dip := _rng.randf_range(-0.22, 0.22)
	for i in points.size():
		var way := points[i]
		var r := 0.62
		for plane: Plane in planes:
			var facing := way.dot(plane.normal)
			if facing > 0.1:
				r = minf(r, plane.d / facing)
		var p := way * r * (1.0 + noise.get_noise_3dv(way) * 0.11)
		if detail > 1:
			var bed := (p.y + p.x * dip) * 5.6 + noise.get_noise_2d(way.x, way.z) * 0.9
			var groove := 1.0 - smoothstep(0.0, 0.24, absf(bed - roundf(bed)))
			var inset := 1.0 - groove * 0.10 - 0.075 * float(posmod(roundi(bed + 0.5), 3) == 1)
			p = Vector3(p.x * inset, p.y, p.z * inset)
		points[i] = Vector3(p.x * 1.08, p.y * 0.98 + 0.17, p.z * 1.08)
	var normals := PackedVector3Array()
	normals.resize(points.size())
	for i in range(0, faces.size(), 3):
		var n := (points[faces[i + 2]] - points[faces[i]]).cross(points[faces[i + 1]] - points[faces[i]])
		for j in 3:
			normals[faces[i + j]] += n
	for i in range(0, faces.size(), 3):
		var flat := (points[faces[i + 2]] - points[faces[i]]).cross(points[faces[i + 1]] - points[faces[i]]).normalized()
		for j in 3:
			# Keep broken arrises crisp while the faces themselves stay worn.
			_tool.set_normal((normals[faces[i + j]].normalized() * 0.42 + flat * 0.58).normalized())
			_tool.set_color(Color.WHITE)
			_tool.add_vertex(points[faces[i + j]])
	_tool.index()
	_tool.set_material(material)
	return _tool.commit()


func _sphere(detail: int, points: PackedVector3Array, faces: PackedInt32Array) -> void:
	var g := (1.0 + sqrt(5.0)) / 2.0
	for p in [Vector3(-1, g, 0), Vector3(1, g, 0), Vector3(-1, -g, 0), Vector3(1, -g, 0),
			Vector3(0, -1, g), Vector3(0, 1, g), Vector3(0, -1, -g), Vector3(0, 1, -g),
			Vector3(g, 0, -1), Vector3(g, 0, 1), Vector3(-g, 0, -1), Vector3(-g, 0, 1)]:
		points.append(p.normalized())
	# Clockwise fronts, matching Godot's winding.
	var list := [0, 5, 11, 0, 1, 5, 0, 7, 1, 0, 10, 7, 0, 11, 10, 1, 9, 5, 5, 4, 11, 11, 2, 10, 10, 6, 7, 7, 8, 1,
		3, 4, 9, 3, 2, 4, 3, 6, 2, 3, 8, 6, 3, 9, 8, 4, 5, 9, 2, 11, 4, 6, 10, 2, 8, 7, 6, 9, 1, 8]
	for level in detail:
		var next := []
		var middle := {}
		for i in range(0, list.size(), 3):
			var m := []
			for j in 3:
				var a: int = list[i + j]
				var b: int = list[i + (j + 1) % 3]
				var key := Vector2i(mini(a, b), maxi(a, b))
				if not middle.has(key):
					middle[key] = points.size()
					points.append((points[a] + points[b]).normalized())
				m.append(middle[key])
			next.append_array([list[i], m[0], m[2], m[0], list[i + 1], m[1], m[2], m[1], list[i + 2], m[0], m[1], m[2]])
		list = next
	faces.append_array(PackedInt32Array(list))


## A tussock of curved blades. `kind` 1 adds seed heads, 2 is lakeside sedge.
func tuft(material: Material, kind := 0) -> ArrayMesh:
	var tall: float = [1.0, 1.25, 2.3][kind]
	var blades: int = [15, 13, 17][kind]
	if Detail.light:
		blades = 7
	for i in blades:
		var yaw: float = i * 2.4 + _rng.randf_range(-0.4, 0.4)
		var out := Vector3(cos(yaw), 0, sin(yaw))
		var root := out * _rng.randf_range(0.0, 0.045)
		var h := _rng.randf_range(0.045, 0.105) * tall
		var tip := root + out * h * _rng.randf_range(0.25, 0.85) + Vector3.UP * h
		var bend := root + out * h * 0.13 + Vector3.UP * h * 0.60
		var side := Vector3(-out.z, 0, out.x) * 0.0062
		# Linear albedo. Straw is mixed with fresh growth in every clump.
		var tone := Color(0.115, 0.150, 0.040).lerp(Color(0.31, 0.255, 0.115), _rng.randf() ** 2.2)
		if kind == 2:
			tone = Color(0.12, 0.165, 0.055).lerp(Color(0.30, 0.25, 0.12), _rng.randf())
		var low := Color(tone.r * 0.42, tone.g * 0.42, tone.b * 0.42, 1.0)
		var n := (Vector3.UP + out * 0.35).normalized()
		_quad([root - side, root + side, bend - side * 0.8, bend + side * 0.8],
			[BLADE, BLADE, BLADE, BLADE], [n, n, n, n], [low, low, tone, tone])
		var end := Color(tone.r * 1.25, tone.g * 1.25, tone.b * 1.2, 0.4)
		_leaf(bend - side * 0.8, BLADE, n, tone)
		_leaf(bend + side * 0.8, BLADE, n, tone)
		_leaf(tip, BLADE, n, end)
		if kind == 1 and i % 3 == 0:
			var seed_tone := Color(0.42, 0.33, 0.17, 0.4)
			_leaf(tip - side * 1.3, BLADE, n, seed_tone)
			_leaf(tip + side * 1.3, BLADE, n, seed_tone)
			_leaf(tip + (tip - bend).normalized() * 0.03, BLADE, n, seed_tone)
	return _plant(material)


## A lookout post with the pennant that shows who holds it. outpost.gdshader gives
## the pennant its colour for each post on its own.
func outpost(material: Material) -> ArrayMesh:
	_tool.set_uv(Vector2.ZERO)
	_station()
	_tool.set_uv(Vector2.RIGHT)
	_pennant(Color.BLACK)
	_tool.set_material(material)
	return _tool.commit()


func _station() -> void:
	var olive := Color("727759")
	var stone := Color("aa9b7e")
	var dark := Color("373f42")
	var metal := Color("747f7f")
	_box(Vector3(0,0.022,0), Vector3(0.74,0.048,0.61), dark, 0.016)
	for x in [-0.29, 0.29]:
		for z in [-0.22, 0.22]:
			_box(Vector3(x,0.2,z), Vector3(0.066,0.36,0.064), stone)
	_box(Vector3(0,0.285,0), Vector3(0.63,0.35,0.46), olive)
	_box(Vector3(0,0.43,0), Vector3(0.715,0.07,0.55), dark)
	_box(Vector3(0,0.488,0), Vector3(0.745,0.076,0.61), stone, 0.022)
	for i in 8:
		_box(Vector3(-0.28 + i * 0.079,0.53,0.0), Vector3(0.017,0.015,0.545), olive)
	for side in [-1, 1]:
		_box(Vector3(0,0.343,0.236 * side), Vector3(0.64,0.09,0.017), dark)
		_box(Vector3(0,0.361,0.246 * side), Vector3(0.55,0.024,0.009), Color("76b6c4"))
		_box(Vector3(0.321 * side,0.343,0), Vector3(0.018,0.09,0.45), dark)
		for x in [-0.14,0.14]:
			_box(Vector3(x,0.343,0.252 * side), Vector3(0.023,0.092,0.024), metal)
		for row in 2:
			for i in 4 - row:
				var xx := -0.282 + row * 0.09 + i * 0.184
				_box(Vector3(xx,0.045 + row * 0.079,side * 0.31),Vector3(0.186,0.089,0.138),stone,0.027)
	_pole(Vector3(-0.222,0.499,0.045), 0.017, 0.682, metal)
	_pole(Vector3(-0.222,0.509,0.045), 0.065, 0.098, dark)
	_pole(Vector3(0.19,0.523,0.06), 0.083, 0.067, dark)
	_pole(Vector3(0.19,0.534,0.06), 0.063, 0.063, metal)


func _pennant(tone: Color) -> void:
	var base := Vector3(-0.222,1.124,0.045)
	for i in 5:
		var p := base + Vector3(0.072 * i, -0.011 * i, 0.041 * sin(1.4 * i))
		var q := base + Vector3(0.072 * (i + 1), -0.011 * (i + 1), 0.041 * sin(1.4 * (i + 1)))
		var drop := Vector3.DOWN * 0.157
		_face(p, q, p + drop, tone)
		_face(p + drop, q, q + drop, tone)
	_pole(Vector3(-0.222,1.15,0.045), 0.039, 0.06, tone)
	_pole(Vector3(0.19,0.575,0.06), 0.057, 0.092, tone)


## Two wings and a body, seven triangles. gull.gdshader does the flying.
func gull(shader: Shader) -> ArrayMesh:
	var points := PackedVector3Array()
	var marks := PackedVector2Array()
	for side: float in [-1.0, 1.0]:
		var root := [Vector3(0.022, 0, side * 0.008), Vector3(-0.016, 0, side * 0.008)]
		var elbow := [Vector3(0.030, 0.004, side * 0.048), Vector3(-0.006, 0.004, side * 0.050)]
		var tip := Vector3(-0.006, 0, side * 0.108)
		for corner: Vector3 in [root[0], elbow[0], elbow[1], root[0], elbow[1], root[1], elbow[0], tip, elbow[1]]:
			points.append(corner)
			marks.append(Vector2(corner.z / 0.108, 1.0 if corner == tip else 0.0))
	for corner: Vector3 in [Vector3(0.044, 0.002, 0), Vector3(-0.046, 0, 0.013), Vector3(-0.046, 0, -0.013)]:
		points.append(corner)
		marks.append(Vector2.ZERO)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = marks
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var feathers := ShaderMaterial.new()
	feathers.shader = shader
	mesh.surface_set_material(0, feathers)
	return mesh
