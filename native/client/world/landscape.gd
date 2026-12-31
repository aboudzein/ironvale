extends Node2D
## Static drawing commands are recorded once. Panning never regenerates the meadow.

const Ground = preload("res://game/terrain.gd")
const Ink = preload("res://client/world/ink.gd")
const Sprites = preload("res://client/world/sprites.gd")
const PLATE = preload("res://assets/frontier.webp")
const GRASS = preload("res://client/world/meadow.gdshader")

var _rng := RandomNumberGenerator.new()
var _props: Array[Dictionary] = []


func _ready() -> void:
	show_behind_parent = true
	var plate := Sprite2D.new()
	plate.name = "Meadow"
	plate.texture = PLATE
	plate.centered = false
	plate.scale = Ground.WORLD / PLATE.get_size()
	plate.show_behind_parent = true
	var mat := ShaderMaterial.new()
	mat.shader = GRASS
	plate.material = mat
	add_child(plate)
	_rng.seed = 479
	for patch in Ground.GROVES:
		_grove(Vector2(patch.x, patch.y), patch.z)
	for patch in Ground.ROCKS:
		var pos := Vector2(patch.x, patch.y)
		_add("rock", pos, patch.z * 1.83)
		for i in 10:
			var v := Vector2.from_angle(i * 2.4) * Vector2(1.0, 0.65)
			_add("rock", pos + v * patch.z * _rng.randf_range(0.72, 1.27), patch.z * _rng.randf_range(0.16, 0.48))
	for pos in Ground.ORE:
		_add("ore", pos + Vector2(-13, -7), 93)
		_add("ore", pos + Vector2(27, 5), 69)
		_add("ore", pos + Vector2(-35, 19), 52)
		for i in 20:
			var v := Vector2.from_angle(i * 2.4) * Vector2(1.0, 0.52)
			_add("ore", pos + v * _rng.randf_range(36, 80), _rng.randf_range(8, 25))
	for pos in Ground.CAMPS:
		_add("camp", pos, 111)
	_props.sort_custom(func(a, b): return a.pos.y < b.pos.y)


func _add(kind: String, pos: Vector2, width: float) -> void:
	_props.append({"texture": Sprites.prop(kind), "pos": pos, "width": width, "flip": _rng.randf() < 0.5})


func _grove(pos: Vector2, radius: float) -> void:
	var count := ceili(radius / 12.0)
	for i in count:
		var f := float(i) / count
		var angle := i * 2.4 + _rng.randf() * 0.35
		var p := pos + Vector2(sin(angle), 0.64 * cos(angle)) * radius * sqrt(f) * 0.93
		var w := _rng.randf_range(65, 110) * (1.0 - 0.30 * f)
		_add("pine" if i % 3 == 0 else "grove", p, w)
		if i % 3 == 0:
			_add("rock", p + Vector2(18, 5), _rng.randf_range(29, 53))
	for i in 14:
		var edge := Vector2.from_angle(i * 0.55) * Vector2(radius + 8, radius * 0.7)
		_add("rock", pos + edge, _rng.randf_range(9, 22))


func _draw() -> void:
	for patch in Ground.GROVES:
		Ink.haze(self, Vector2(patch.x, patch.y), Vector2(1.5, 1) * patch.z, Color("2c2816e0"))
	for pos in Ground.ORE:
		Ink.haze(self, pos, Vector2(114, 61), Color("c78218"))
	# Render all down-sun silhouettes before their sources so trees never
	# project their ground shadows onto the canopies of neighboring trees.
	for obj in _props:
		if obj.width > 22:
			Ink.shade(self, obj.texture, obj.pos, obj.width, obj.flip, 0.88)
	for obj in _props:
		Ink.stamp(self, obj.texture, obj.pos, obj.width, Color.WHITE, obj.flip, 0, 0.88)
