extends "res://tests/skirmish_sea_test.gd"
const Commander = preload("res://game/skirmish/commander/commander.gd")
const Sound = preload("res://maps/kestrel-sound.json")


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(Sound.data))
	_starts()
	print("Union sea: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _starts() -> void:
	var first := Vector2.ZERO
	for value in [1, 2, 1]:
		var g := Game.new({"seed": value})
		var home: Vector2 = g.find(g.rival.hq).pos
		check(Terrain.shore(home).distance <= 900, "Break near ties in favour of a shore")
		if value == 1:
			check(first == Vector2.ZERO or home == first, "Repeat the same deployment")
			first = home
