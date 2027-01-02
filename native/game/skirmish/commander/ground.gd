extends "res://game/navigation.gd"
## The land as the commander draws it on a plan, with buildings that may never be built. It
## finds the same roads as its parent and also knows which ground hangs together, so that a
## plan expects units at the door they will really use.
const Regions = preload("../regions.gd")
var _regions: Regions


# A plan is drawn for one question and thrown away. To divide up the whole land takes as long
# as everything else in it, so look around from here first. Mostly that is enough.
func far(p: Vector2) -> int:
	if _grid == null:
		_prepare_grid()
	var cell := _anchor(p)
	if cell == INVALID:
		return 0
	if _regions == null:
		if _around(cell) >= Regions.GAP:
			return Regions.GAP
		_regions = Regions.new(_grid)
	return _regions.far(_grid, _regions.component(_grid, cell), _visible)


# The cells that hang together with this one, counted up to GAP.
func _around(cell: Vector2i) -> int:
	var seen := {cell: true}
	var queue: Array[Vector2i] = [cell]
	while queue and seen.size() < Regions.GAP:
		cell = queue.pop_back()
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next := cell + step
			if not seen.has(next) and _grid.is_in_boundsv(next) and not _grid.is_point_solid(next):
				seen[next] = true
				queue.append(next)
	return seen.size()
