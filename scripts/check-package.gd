extends SceneTree
## Opens a packaged game. Buildings, units and their models are found by listing
## folders, and a packed folder lists differently from one on disk.
##
##   godot --headless --main-pack <package> --script "$PWD/scripts/check-package.gd" -- <structures> <units> <models>
const Buildings = preload("res://game/catalogs/structures.gd")
const Units = preload("res://game/catalogs/units.gd")
const Library = preload("res://client/models/library.gd")
const Skirmish = preload("res://game/skirmish/skirmish.gd")
const Save = preload("res://game/skirmish/save.gd")
const Terrain = preload("res://game/terrain.gd")


func _initialize() -> void:
	var counts := OS.get_cmdline_user_args()
	var problems := []
	if Buildings.ids().size() != counts[0].to_int():
		problems.append("%d of %s buildings" % [Buildings.ids().size(), counts[0]])
	if Units.ids().size() != counts[1].to_int():
		problems.append("%d of %s units" % [Units.ids().size(), counts[1]])
	var models := 0
	for id in Buildings.ids() + Units.ids():
		for path: String in [Library.STRUCTURES, Library.UNITS]:
			models += int(ResourceLoader.exists(path % id))
	if models != counts[2].to_int():
		problems.append("%d of %s model files" % [models, counts[2]])
	for id in Buildings.ids():
		if not Library.knows(id):
			problems.append("no model for " + id)
	if ResourceLoader.exists("res://modules/music/module.gd"):
		for piece in load("res://modules/music/tracks.json").data.pieces:
			if not ResourceLoader.exists("res://modules/music/tracks/%s.ogg" % piece.file):
				problems.append("no music called " + piece.title)
	Terrain.use_map(Terrain.decode(load("res://maps/highland-reach.json").data))
	var game := Skirmish.new()
	game.player.declare_war()
	game.update(20.0)
	if game.time < 19.9 or game.rival.buildings.size() < 8:
		problems.append("a match that does not run")
	var copy := Save.restore(Save.capture(game), func(_g, _s): return Skirmish.Start.Commander.new())
	if copy == null or copy.tick != game.tick:
		problems.append("a save that does not open")
	for problem in problems:
		printerr("Package has " + problem)
	print("Package: %d buildings, %d units, %d model files" % [Buildings.ids().size(), Units.ids().size(), models])
	quit(1 if problems else 0)
