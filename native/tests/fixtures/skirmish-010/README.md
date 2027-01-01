# Skirmish 0.10.0 fixtures

Both files came from the released Linux skirmish.pck (Godot 4.8,
application version 0.10.0). They use Twin Lakes. The following script ran
with a temporary XDG_DATA_HOME and an empty output directory as its user
argument. The second save has four deployed enemy vehicles.

```gdscript
extends SceneTree
const Mission = preload("res://game/mission.gd")
const Store = preload("res://app/city_store.gd")
const Terrain = preload("res://game/terrain.gd")


func _initialize() -> void:
	var path := OS.get_cmdline_user_args()[0]
	var g := Mission.new({}, Mission.IDLE, true, true)
	g.build("factory", Vector2(1550, 1440))
	g.train(5, "scout")
	g.upgrade(5)
	g.order(Vector2(1395, 1435))
	g.update(46.25)
	g.order(Terrain.CAMPS[0])
	g.update(25.0)
	Store.new(path.path_join("ceasefire.iv")).save(g)
	g.declare_war()
	g.update(4.25)
	Store.new(path.path_join("war.iv")).save(g)
	quit()
```
