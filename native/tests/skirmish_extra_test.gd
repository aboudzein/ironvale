extends SceneTree
## The clean simulation test adds a file before importing the temporary project.
const Game = preload("res://game/skirmish/skirmish.gd")
const Buildings = preload("res://game/catalogs/structures.gd")
const Terrain = preload("res://game/terrain.gd")


func _initialize() -> void:
	var g := Game.new()
	var p := g.player
	if "annex" not in Buildings.ids("city") or p.place("annex", Terrain.START[0] - Vector2(0, 245)) != "":
		quit(1)
		return
	g.update(10)
	var ok: bool = p.buildings.back().working and p.crew_total == 10 and p.tax == 360
	print("Extra building: %d passed, %d failed" % [int(ok), int(not ok)])
	quit(0 if ok else 1)
