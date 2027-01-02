extends "res://game/navigation.gd"
## The land as the commander draws it on a plan, with buildings that may never be built. It
## finds the same roads as its parent and also knows which ground hangs together, so that a
## plan expects units at the door they will really use.
const Regions = preload("../regions.gd")
var _regions: Regions


func land(p: Vector2) -> int:
	if _regions == null:
		if _grid == null:
			_prepare_grid()
		_regions = Regions.new(_grid)
	var cell := _anchor(p)
	return _regions.component(_grid, cell) if cell != INVALID else -1


func room(which: int) -> int:
	return _regions.room(_grid, which)


func legs(p: Vector2, enough: int) -> Array[Vector2]:
	var which := land(p)
	return _regions.way_out(_grid, p, _anchor(p), enough, _visible) if which >= 0 and room(which) < enough else [] as Array[Vector2]
