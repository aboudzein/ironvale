extends SceneTree
## Replay identical input (no further commands). Compare every second of
## simulation, including events, sampled sight, jobs and the saved RNG state.
const Terrain = preload("res://game/terrain.gd")
const Save = preload("res://game/skirmish/save.gd")


func _initialize() -> void:
	var land = load("res://released/terrain.gd")
	var old = load("res://released/skirmish/save.gd")
	for name in ["ceasefire", "jobs", "signals", "late"]:
		var map = load("res://maps/%s.json" % ("twin-lakes" if name == "late" else "highland-reach"))
		land.use_map(land.decode(map.data))
		Terrain.use_map(Terrain.decode(map.data))
		var file := FileAccess.open("res://skirmish-012/%s.iv" % name, FileAccess.READ)
		var data: Dictionary = bytes_to_var(file.get_buffer(file.get_32()))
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
				for owner in ["player", "rival"]:
					a[owner].erase("strike_ticks")
					b[owner].erase("siren_until")
					for key in b[owner].orders.keys():
						if not a[owner].orders.has(key):
							b[owner].orders.erase(key)
					for key in ["levels", "targets"]:
						for kind in b[owner].orders[key].keys():
							if not a[owner].orders[key].has(kind):
								b[owner].orders[key].erase(kind)
			if a != b or before.events != after.events or before.phase != after.phase:
				push_error("%s diverged at %d s in %s" % [name, i + 1, a.keys().filter(func(k): return a[k] != b.get(k))])
				quit(1)
				return
			before.events.clear()
			after.events.clear()
		print("%s matched for 600 seconds, tick %d" % [name, after.tick])
	quit()
