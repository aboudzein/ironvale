extends Logger
## Hears what a suite would otherwise only print. A script error ends the function it
## happens in and nothing else, so without this every check around it still passes.
##
## One line at the beginning of `_initialize()` is enough for any suite:
##
##   Ears.listen(self)
##
## It ends with exit code 1 then if anything broke, whatever it has counted itself.
## What the line returns can also be asked: `heard` has the errors, `report()` says them.
var heard := []
var _lock := Mutex.new()


static func listen(tree: SceneTree) -> RefCounted:
	var ears := new()
	OS.add_logger(ears)
	# The last word on the exit code, after the suite has said its own.
	tree.root.tree_exiting.connect(func():
		if not ears.heard.is_empty():
			printerr(ears.report())
			tree.quit(1))
	return ears


func _log_error(function: String, file: String, line: int, code: String, rationale: String, _notify: bool, type: int, _traces: Array) -> void:
	# What a check pushes by itself is counted there.
	if type != ERROR_TYPE_SCRIPT:
		return
	_lock.lock()
	heard.append("%s:%d in %s: %s" % [file, line, function, rationale if rationale != "" else code])
	_lock.unlock()


func report() -> String:
	return "%d script errors, the first one %s" % [heard.size(), heard[0] if heard else ""]


## Where a double differs from what it stands for: a function that only one of them has,
## or one that takes more or fewer arguments. `own` are those the double may add.
static func differences(double: Script, real: Script, own := []) -> Array:
	var lists := []
	for script: Script in [double, real]:
		var found := {}
		for each in script.get_script_method_list():
			# The list begins with the script itself and ends with what it extends.
			if not found.has(each.name):
				found[each.name] = [each.args.size(), each.default_args.size()]
		lists.append(found)
	var result := []
	for name in lists[1]:
		if lists[0].get(name) != lists[1][name]:
			result.append("%s takes %s there and %s here" % [name, lists[1][name], lists[0].get(name, "nothing")])
	for name in lists[0]:
		if not lists[1].has(name) and name not in own:
			result.append("%s is only in the double" % name)
	return result
