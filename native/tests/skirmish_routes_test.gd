extends SceneTree
const Game = preload("res://game/skirmish/skirmish.gd")
const Routes = preload("res://game/skirmish/routes.gd")
const Regions = preload("res://game/skirmish/regions.gd")
const Terrain = preload("res://game/terrain.gd")
var passed := 0
var failed := 0


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(label)


func _initialize() -> void:
	_connections()
	_masks()
	print("Skirmish route cache: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _connections() -> void:
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(0, 0, 10, 8)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	var regions := Regions.new(grid)
	for x in [4, 5]:
		for y in 8:
			grid.set_point_solid(Vector2i(x, y))
			regions.changed(y)
	for gap in [Vector2i(4, 4), Vector2i(5, 3), Vector2i(5, 4), Vector2i(4, 4)]:
		grid.set_point_solid(gap, not grid.is_point_solid(gap))
		regions.changed(gap.y)
		for y in 8:
			for x in 10:
				var cell := Vector2i(x, y)
				if not grid.is_point_solid(cell):
					_check(regions.connected(grid, Vector2i.ZERO, cell) == \
							not grid.get_id_path(Vector2i.ZERO, cell).is_empty(), "Reachability at " + str(cell))


func _masks() -> void:
	var g := Game.new({"commander": false})
	var gate := g.structure(g.player, "gate", Terrain.TANK_START)
	var wall := g.structure(g.rival, "wall", gate.pos + Vector2(75, 0))
	g.refresh(g.player, true)
	for ignored in [0, wall.id, gate.id, 0]:
		for s in g.sides:
			var cache := g.planner(s.id, 40, ignored)
			var fresh := Routes.new(Routes.obstacles(g, s.id, ignored), 40)
			fresh._prepare_grid()
			_check(cache._obstacles == fresh._obstacles, "Owner and focus filter")
			for y in cache._bounds.size.y:
				for x in cache._bounds.size.x:
					var cell := Vector2i(x, y)
					if cache._grid.is_point_solid(cell) != fresh._grid.is_point_solid(cell):
						_check(false, "Overlapping footprints at " + str(cell))
						return
		if ignored == gate.id:
			g.remove(wall)
			g.remove(gate)
			g.refresh(g.player, true)
