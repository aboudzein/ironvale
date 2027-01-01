extends SceneTree
## Run in a scratch project containing the previous terrain and map contract.
const New = preload("res://game/terrain.gd")
const Old = preload("res://previous/terrain.gd")


func _initialize() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1471
	for path in OS.get_cmdline_user_args():
		var source := FileAccess.get_file_as_string(path)
		var old := Old.parse(source)
		var current := New.parse(source)
		if old.has("error") or current.has("error") or current != old:
			push_error("Map changed: " + path)
			quit(1)
			return
		Old.use_map(old)
		New.use_map(current)
		var points := PackedVector2Array()
		for i in 40000:
			var p := Vector2(rng.randf(), rng.randf()) * New.WORLD
			points.append(p)
			if Old.blocked(p, 40) != New.blocked(p, 40):
				push_error("Changed collision at %s" % p)
				quit(1)
				return
		var samples := [[], []]
		for trial in 17:
			for offset in 2:
				var index := (trial + offset) % 2
				var start := Time.get_ticks_usec()
				if index:
					for p in points:
						New.blocked(p, 40)
				else:
					for p in points:
						Old.blocked(p, 40)
				if trial:
					samples[index].append(Time.get_ticks_usec() - start)
		for row in samples:
			row.sort()
		print("%s %s 40,000 queries, median before %.3f ms, after %.3f ms" % [
			current.id, current.digest, samples[0][8] / 1000.0, samples[1][8] / 1000.0])
	quit()
