extends SceneTree
## Static resource dependencies in the native project. The module loader's
## runtime discovery is exercised separately by extensions_test and the clean build.

const ALLOWED := {
	"contracts": ["contracts"],
	"kernel": ["kernel", "contracts"],
	"game": ["game", "contracts"],
	"client": ["client", "game", "contracts", "assets"],
	"app": ["app", "client", "game", "kernel", "contracts", "assets"],
	"assets": ["assets"],
	"modules": ["contracts"],
}
const SOURCES := ["gd", "tscn", "tres", "gdshader", "gdshaderinc"]
# Match whole strings and comments so examples in the source aren't mistaken for imports.
var _script := RegEx.create_from_string(
	r"""#[^\n]*|\bclass_name\b|(\b(?:preload|load|load_threaded_request)\s*\(\s*|\bextends\s+)?("(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*')""")
var _resource := RegEx.create_from_string(
	r"""(?m)^\s*(?:\[ext_resource\b[^\n]*?\bpath\s*=\s*|#include\s+)("[^"]+")""")
var passed := 0
var failed := 0


func _check(ok: bool, message: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(message)


func _initialize() -> void:
	# Intel's driver rounds a vertex differently in the pass for depth than in the one for
	# color, and then draws neither. Half of the buildings in 0.13 had holes there.
	_check(not ProjectSettings.get_setting("rendering/driver/depth_prepass/enable"), "A depth pre-pass leaves holes in models on Intel graphics")
	_fixtures()
	var files := {}
	for layer in ALLOWED:
		var root := "res://" + str(layer)
		if layer == "modules" and not DirAccess.dir_exists_absolute(root):
			continue
		_collect(root, files)
	var errors := _inspect(files)
	_check(errors.is_empty(), "\n".join(errors))
	print("Architecture (%d sources): %d passed, %d failed" % [files.size(), passed, failed])
	quit(1 if failed else 0)


func _collect(root: String, files: Dictionary) -> void:
	var dir := DirAccess.open(root)
	_check(dir != null, "Cannot inspect " + root)
	if not dir:
		return
	for child in dir.get_directories():
		if not dir.is_link(child):
			_collect(root.path_join(child), files)
	for child in dir.get_files():
		if child.get_extension() in SOURCES:
			var path := root.path_join(child)
			files[path] = FileAccess.get_file_as_string(path)
			_check(FileAccess.get_open_error() == OK, "Cannot read " + path)


func _allowed(source: String, target: String) -> bool:
	var from := source.trim_prefix("res://")
	var to := target.trim_prefix("res://")
	var owner := from.get_slice("/", 0)
	var layer := to.get_slice("/", 0)
	if owner == "modules" and layer == "modules":
		return from.get_slice("/", 1) == to.get_slice("/", 1)
	if layer == "maps" and target.get_extension() == "json":
		return owner in ["contracts", "game", "kernel"]
	return layer in ALLOWED[owner]


func _inspect(files: Dictionary) -> Array[String]:
	var graph := {}
	var errors: Array[String] = []
	for source: String in files:
		graph[source] = []
		var script := source.get_extension() == "gd"
		var pattern := _script if script else _resource
		for hit in pattern.search_all(files[source]):
			if hit.get_string() == "class_name":
				errors.append(source + " declares a global class. Use an explicit preload.")
				continue
			var quoted := hit.get_string(2 if script else 1)
			if quoted.length() < 3:
				continue
			var path := quoted.substr(1, quoted.length() - 2)
			var call := hit.get_string(1) if script else ""
			if path.begins_with("uid://"):
				var id := ResourceUID.text_to_id(path)
				if not ResourceUID.has_id(id):
					errors.append("%s has an unresolved resource %s" % [source, path])
					continue
				path = ResourceUID.get_id_path(id)
			elif call.is_empty() and script and (path.get_extension().is_empty() or
					not (path.begins_with("res://") or path.begins_with("../"))):
				continue
			elif path.is_relative_path():
				# load() uses the project root. preload() and extends use the caller's directory.
				var base := "res://" if call.begins_with("load") else source.get_base_dir()
				path = base.path_join(path)
			path = path.simplify_path()
			# Runtime constructors can request a fresh instance of their own script.
			if path == source and call.begins_with("load"):
				continue
			if not _allowed(source, path):
				errors.append("Forbidden dependency: %s -> %s" % [source, path])
			elif files.has(path):
				graph[source].append(path)
	var done := {}
	for source: String in graph:
		_visit(source, graph, [], done, errors)
	return errors


func _visit(source: String, graph: Dictionary, stack: Array, done: Dictionary, errors: Array[String]) -> void:
	if done.has(source):
		return
	if source in stack:
		errors.append("Dependency cycle: " + " -> ".join(stack.slice(stack.find(source)) + [source]))
		return
	stack.append(source)
	for next: String in graph[source]:
		_visit(next, graph, stack, done, errors)
	stack.pop_back()
	done[source] = true


func _fixtures() -> void:
	for pair in [
		["kernel/maps.gd", 'const Game = preload("res://game/terrain.gd")'],
		["game/orders.gd", "extends '../kernel/manifest.gd'"],
		["game/orders.gd", 'const Kernel = preload("res://kernel/manifest.gd")'],
		["game/orders.gd", 'var map = load("kernel/maps.gd")'],
		["game/orders.gd", 'const PATH = "res://game/../kernel/maps.gd"\nvar map = load(PATH)'],
		["kernel/game.gd", 'const HUD = preload("res://client/ui/hud.gd")'],
		["contracts/info.gd", 'var icon = load(\n "res://client/icon.svg")'],
		["game/model.gd", 'const HUD = preload("../client/ui/hud.gd")'],
		["client/ui/hud.gd", 'const App = preload("res://app/main.gd")'],
		["game/orders.gd", 'const Sound = preload("res://modules/sound/module.gd")'],
		["kernel/manifest.gd", 'const Pack = preload("res://extensions/longbow/manifest.json")'],
		["app/main.tscn", '[ext_resource type="Script" path="res://modules/sound/module.gd"]'],
		["client/view.gdshader", '#include "../modules/one/light.gdshaderinc"'],
		["modules/one/a.gd", 'var b = ResourceLoader.load("res://modules/two/b.gd")'],
		["modules/one/a.gd", 'const Game = preload("res://game/mission.gd")'],
	]:
		var errors := _inspect({"res://" + pair[0]: pair[1]})
		_check(errors.size() == 1 and errors[0].begins_with("Forbidden"), "Accepted " + pair[1])
	var files := {
		"res://game/a.gd": 'extends "b.gd"',
		"res://game/b.gd": 'const A = preload("a.gd")',
	}
	var cycle := _inspect(files)
	_check(cycle.size() == 1 and cycle[0].begins_with("Dependency cycle"), "Missed a script cycle")
	var globals := _inspect({"res://game/a.gd": "class_name SharedMission"})
	_check(globals.size() == 1 and "global class" in globals[0], "Allowed an implicit global dependency")
	files["res://game/b.gd"] = '# load("res://kernel/maps.gd")\nconst C = preload("res://contracts/c.gd")'
	files["res://modules/one/a.gd"] = 'const Helper = preload("sub/helper.gd")'
	files["res://client/view.gd"] = 'var view = load("res://client/view.gd").new()'
	_check(_inspect(files).is_empty(), "Rejected local module helpers, shared contracts or comments")
