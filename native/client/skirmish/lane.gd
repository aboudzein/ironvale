extends "res://game/navigation.gd"
## Plans one service road. A road never strays far from the line between its two
## ends, so this searches that corridor instead of the whole map.
const ROOM := 64.0
var _corridor: Rect2


func _init(buildings: Array, radius: float, corridor: Rect2) -> void:
	super(buildings, radius)
	_corridor = corridor.grow(ROOM)


func _prepare_grid() -> void:
	var low := Vector2i((_corridor.position / CELL).floor()).max(Vector2i.ZERO)
	var high := Vector2i((_corridor.end / CELL).ceil()).min(_bounds.size)
	_bounds = Rect2i(low, high - low)
	_grid = AStarGrid2D.new()
	_grid.region = _bounds
	_grid.cell_size = CELL
	_grid.offset = CELL * 0.5
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.update()
	for y in range(low.y, high.y):
		for x in range(low.x, high.x):
			var id := Vector2i(x, y)
			var at := _grid.get_point_position(id)
			if Terrain.blocked(at, _radius + 5.0):
				_grid.set_point_solid(id)
				continue
			for b in _obstacles:
				if Terrain.distance(at, Vector2(b.x, b.y)) < b.z + 5.0:
					_grid.set_point_solid(id)
					break
