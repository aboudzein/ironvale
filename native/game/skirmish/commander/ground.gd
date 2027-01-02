extends "res://game/navigation.gd"
## The land as the commander draws it on a plan, with buildings that may never be built. It
## finds the same roads as its parent and also knows which ground hangs together, so that a
## plan expects units at the door they will really use.
const Regions = preload("../regions.gd")
var _regions: Regions


func far(p: Vector2) -> int:
	if _regions == null:
		if _grid == null:
			_prepare_grid()
		_regions = Regions.new(_grid)
	var cell := _anchor(p)
	return _regions.far(_grid, _regions.component(_grid, cell), _visible) if cell != INVALID else 0
