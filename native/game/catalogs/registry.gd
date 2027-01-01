extends RefCounted
## Sort before loading so ties resolve by id on every filesystem and in a PCK.


static func discover(folder: String, validate: Callable) -> Dictionary:
	var scripts := {}
	var files := ResourceLoader.list_directory(folder)
	files.sort()
	for file in files:
		if file.get_extension() != "gd":
			continue
		var script = load(folder.path_join(file))
		var data: Variant = script.get_script_constant_map().get("SPEC") if script else null
		if not data is Dictionary or not valid(data) or not validate.call(data):
			push_error("Invalid rules in " + folder.path_join(file))
			continue
		scripts[file.get_basename()] = script
	return scripts


static func valid(data: Dictionary) -> bool:
	if data.has("short") and (not data.short is String or data.short.strip_edges().is_empty()):
		return false
	return data.get("name") is String and not data.name.is_empty() and data.get("order") is int \
			and data.get("text") is String and data.get("price") is int and data.price >= 0 \
			and data.get("radius", 0) > 0 and data.get("sight", -1) >= 0


static func ordered(scripts: Dictionary, key: String, value: String) -> Array:
	var result := []
	for id in scripts:
		if value == "" or scripts[id].SPEC[key] == value:
			result.append(id)
	result.sort_custom(func(a, b): return scripts[a].SPEC.order < scripts[b].SPEC.order)
	return result
