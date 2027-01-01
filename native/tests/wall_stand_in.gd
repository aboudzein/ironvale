extends RefCounted
## A plain wall section for suites and pictures that need one before, or without,
## the real model file. Same contract: a post, and a half-wall toward each link.
const Forge = preload("res://client/models/forge.gd")
const HEIGHT := [0.34, 0.40, 0.46]


## Use this as the "wall" of a model library that has none.
static func lend(library: GDScript) -> void:
	var path: String = library.STRUCTURES % "wall"
	if not ResourceLoader.exists(path):
		library._files[path] = load("res://tests/wall_stand_in.gd")


static func parts(level: int, team: Color) -> Array:
	var tall: float = HEIGHT[level - 1]
	var post := Forge.new(team, level)
	post.box(Vector3(0, tall * 0.5, 0), Vector3(0.17, tall, 0.17), Forge.STONE, 0.02)
	post.box(Vector3(0, tall + 0.012, 0), Vector3(0.19, 0.03, 0.19), post.paint, 0.02)
	post.box(Vector3(0, tall + 0.035, 0), Vector3(0.05, 0.02, 0.05), post.lens(Forge.WHITE_LIGHT))
	var side := Forge.new(team, level)
	side.box(Vector3(0.17, tall * 0.42, 0), Vector3(0.19, tall * 0.84, 0.10), Forge.STONE, 0.012)
	side.box(Vector3(0.17, tall * 0.86, 0), Vector3(0.19, 0.035, 0.13), side.paint, 0.01)
	side.box(Vector3(0.17, 0.03, 0), Vector3(0.19, 0.06, 0.16), Forge.STONE.darkened(0.3), 0.01)
	var mesh := side.finish()
	return [{"name": "Body", "mesh": post.finish(), "pos": Vector3.ZERO, "yaw": 0.0},
		{"name": "Arm0", "mesh": mesh, "pos": Vector3.ZERO, "yaw": 0.0}, {"name": "Arm1", "mesh": mesh, "pos": Vector3.ZERO, "yaw": PI}]


static func animate(model: Node3D, _time: float, state: Dictionary) -> void:
	var links: Array = state.get("links", [Vector2(0.52, 0), Vector2(-0.52, 0)])
	for i in 2:
		var arm: Node3D = model.get_node("Arm%d" % i)
		arm.visible = i < links.size()
		if arm.visible:
			arm.rotation.y = -links[i].angle()
