extends SceneTree
## Replay exactly the saved orders without new commander input. Compare
## state and every emitted event once per simulated second for ten minutes.
const Terrain = preload("res://game/terrain.gd")
const Save = preload("res://game/skirmish/save.gd")


func _initialize() -> void:
	var land = load("res://released/terrain.gd")
	var old = load("res://released/skirmish/save.gd")
	for release in OS.get_cmdline_user_args():
		var folder := "res://skirmish-" + release
		for name in DirAccess.get_files_at(folder):
			if not name.ends_with(".iv"):
				continue
			var file := FileAccess.open(folder.path_join(name), FileAccess.READ)
			var data: Dictionary = bytes_to_var(file.get_buffer(file.get_32()))
			var map = load("res://maps/%s.json" % data.map_id)
			land.use_map(land.decode(map.data))
			Terrain.use_map(Terrain.decode(map.data))
			for owner in ["player", "rival"]:
				data[owner].erase("commander")
			var before = old.restore(data)
			var after := Save.restore(data)
			if not before or not after:
				push_error("Failed to load " + name)
				quit(1)
				return
			for i in 600:
				before.update(1)
				after.update(1)
				var a: Dictionary = old.capture(before)
				var b := Save.capture(after)
				if a and b:
					a.version = b.version
					for ruin in a.ruins:
						ruin.burn = 0
				if a != b or before.events != after.events or before.phase != after.phase:
					push_error("%s/%s diverged at %d s in %s" % [release, name, i + 1, a.keys().filter(func(k): return a[k] != b.get(k))])
					quit(1)
					return
				before.events.clear()
				after.events.clear()
			print("%s/%s matched for 600 seconds, tick %d" % [release, name, after.tick])
	quit()
