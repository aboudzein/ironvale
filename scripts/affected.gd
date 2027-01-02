extends SceneTree
## Says which suites a change can affect. test-changed.sh asks it.
##
##   godot --headless --path EMPTY_PROJECT --script "$PWD/scripts/affected.gd" -- \
##     root=$PWD files=LIST suites=LIST changed=LIST out=FILE
##   files    every file of the repository, one a line      suites  the names test-native.sh knows
##   changed  those that changed, also deleted ones         out     gets one suite a line
##   traces   instead of `changed`: a folder with what each suite really opened, as
##            test-native.sh records it with TRACE=1. Fails if a suite opened a file
##            that it isn't known to need.
##
## It follows the text, from a suite to every file it names and on from there. A name
## may have a gap ("res://client/models/units/%s.gd") or be a folder. Both stand for all
## that fits, also for files that come later or are gone. So models, rules, maps and
## packs are found although the game looks for them by name. Comments don't count.
##
## Nothing is guessed in favour of fewer suites. A file in the game that nobody names
## runs them all, and so do the settings of the project and these scripts.

## What a suite gets in another way than by naming it.
const ALSO := {
	# It reads the source of every layer and finds the folders itself.
	"architecture": ["native/app/", "native/assets/", "native/client/", "native/contracts/", "native/game/", "native/kernel/", "native/modules/"],
	# test-native.sh hands these to them.
	"maps": ["examples/maps/"],
	"union_base": ["examples/maps/"],
	"skirmish_match": ["examples/maps/foundry-plains.json"],
}
## The two copies of the game are made from these, and play these suites.
const COPIES := {
	"standalone_simulation": ["native/tests/simulation_test.gd", "native/tests/skirmish_extra_test.gd", "native/game/structures/district.gd"],
	"fresh_copy": ["native/tests/client_test.gd", "native/tests/skirmish_client_test.gd", "native/tests/skirmish_addition_test.gd",
		"native/game/structures/yard.gd", "native/client/models/structures/yard.gd"],
}
## Neither copy has them.
const LEFT_OUT := ["native/modules/", "native/extensions/"]
## A change here can reach anything.
const EVERYTHING := ["native/project.godot", "scripts/test-native.sh", "scripts/test-changed.sh", "scripts/affected.gd"]
## Files of the game that no suite plays. Say why before you add one.
const NOTHING := [
	"native/tests/union_match.gd",  # Plays single matches for union-matches.sh.
	"native/MODULES.md",  # A guide for people.
]
## Mounting a pack makes Godot read the names in all folders. They don't matter to this suite.
const WALKS := ["extensions"]
const TEXT := ["gd", "tscn", "tres", "json", "gdshader", "gdshaderinc", "cfg"]
var _strings := RegEx.create_from_string(r"""#[^\n]*|\"{3}[\s\S]*?\"{3}|"((?:[^"\\\n]|\\.)*)"|'((?:[^'\\\n]|\\.)*)'""")
# A shader and a scene don't begin their comments like that, and #include is none.
var _plain := RegEx.create_from_string(r'"([^"\n]*)"')
var _root := ""
var _files := {}
var _names := {}
var _fits := {}


func _initialize() -> void:
	var given := {}
	for argument in OS.get_cmdline_user_args():
		given[argument.get_slice("=", 0)] = argument.substr(argument.find("=") + 1)
	_root = given.root
	for file in _lines(given.files):
		_files[file] = true
	var suites := _lines(given.suites)
	quit(_check(suites, given.traces) if given.has("traces") else _pick(suites, _lines(given.changed), given.out))


func _lines(path: String) -> PackedStringArray:
	return FileAccess.get_file_as_string(path).split("\n", false)


func _pick(suites: PackedStringArray, changed: PackedStringArray, out: String) -> int:
	# A file and what Godot keeps beside it are one thing.
	var wanted := {}
	for file in changed:
		wanted[_owner(file)] = true
	for file: String in wanted:
		# One that is gone can still be named.
		_files[file] = true
	var reached := {}
	for suite in suites:
		reached[suite] = reach(suite)
	var picked := {}
	for file: String in wanted:
		var by := Array(suites).filter(func(suite): return reached[suite].has(file))
		var why := ""
		if file in EVERYTHING:
			by = Array(suites)
			why = ", because it can change anything"
		elif by.is_empty() and file.begins_with("native/") and file not in NOTHING:
			by = Array(suites)
			why = ", because nothing names this file and that may be a mistake"
			if file.ends_with("_test.gd"):
				why = ", because this suite is not in the list of test-native.sh"
		print("%4d  %s%s" % [by.size(), file, why])
		for suite in by:
			picked[suite] = true
	var file := FileAccess.open(out, FileAccess.WRITE)
	for suite in suites:
		if picked.has(suite):
			file.store_line(suite)
	return 0


func _owner(file: String) -> String:
	return file.trim_suffix(".uid") if file.ends_with(".gd.uid") or file.ends_with(".gdshader.uid") or file.ends_with(".gdshaderinc.uid") else file.trim_suffix(".import")


## Every file that a suite can come to.
func reach(suite: String) -> Dictionary:
	var left: Array = COPIES.get(suite, ["native/tests/%s_test.gd" % suite]).duplicate()
	for also in ALSO.get(suite, []):
		left.append_array(_fitting(also))
	var found := {}
	while left:
		var file: String = left.pop_back()
		if found.has(file) or COPIES.has(suite) and LEFT_OUT.any(func(folder): return file.begins_with(folder)):
			continue
		found[file] = true
		for name in _named(file):
			left.append_array(_fitting(name))
	return found


## Whether a path belongs to a suite, also one that doesn't exist.
func _claims(reached: Dictionary, suite: String, path: String) -> bool:
	if reached.has(path):
		return true
	for file in reached:
		for name in _named(file):
			if _fit(name, path):
				return true
	return ALSO.get(suite, []).any(func(name): return _fit(name, path))


## The paths and patterns that a file names, as seen from the repository.
func _named(file: String) -> Array:
	if _names.has(file):
		return _names[file]
	var found := {}
	if file.get_extension() in TEXT and FileAccess.file_exists(_root.path_join(file)):
		var text := FileAccess.get_file_as_string(_root.path_join(file))
		for hit in (_strings if file.ends_with(".gd") else _plain).search_all(text):
			for i in range(1, hit.get_group_count() + 1):
				_read(hit.get_string(i), file, found)
	_names[file] = found.keys()
	return _names[file]


func _read(text: String, file: String, found: Dictionary) -> void:
	if text.length() < 4 or not ("/" in text or "." in text):
		return
	if text.begins_with("res://"):
		var path := ("native/" + text.trim_prefix("res://")).simplify_path()
		# Only the beginning of every path.
		if path == "native":
			return
		for gap in ["%s", "%d", "{0}"]:
			path = path.replace(gap, "*")
		if text.ends_with("/") or path.get_extension() == "":
			path = path.trim_suffix("/") + "/"
		found[path] = true
	elif "." in text.get_file():
		# A neighbour, or a file beside the project as the tests find it.
		for from in [file.get_base_dir(), "native"]:
			var path: String = from.path_join(text).simplify_path()
			if _files.has(path):
				found[path] = true


func _fitting(name: String) -> Array:
	if not _fits.has(name):
		_fits[name] = [name] if _files.has(name) else _files.keys().filter(func(file): return _fit(name, file))
	return _fits[name]


func _fit(name: String, file: String) -> bool:
	return file.begins_with(name) if name.ends_with("/") else file.match(name) if "*" in name else file == name


## Holds what the suites really opened against what the text says.
func _check(suites: PackedStringArray, folder: String) -> int:
	var unknown := 0
	for suite in suites:
		var trace := folder.path_join(suite)
		if not FileAccess.file_exists(trace):
			continue
		var reached := reach(suite)
		var seen := 0
		for path in _lines(trace):
			path = _owner(path)
			var listing := path.ends_with("/")
			# Whoever looks for a folder opens the one above it, up to the project itself.
			if path == "native/" or listing and suite in WALKS or not listing and not _files.has(path) or path in EVERYTHING:
				continue
			seen += 1
			if not _claims(reached, suite, path):
				unknown += 1
				print("%s opened %s, and nothing in its text says so" % [suite, path])
		print("%4d of %4d  %s" % [seen, reached.size(), suite])
	if unknown:
		print("Name these files or folders where they are opened, or add them to ALSO in scripts/affected.gd")
	return 1 if unknown else 0
