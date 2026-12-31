extends RefCounted
## Trusted source modules are compiled with the project. Local JSON packs never enter this loader.

var errors: Array[String] = []
var _instances: Array[Node] = []


func setup(parent: Node, root: String = "res://modules") -> void:
	shutdown()
	errors.clear()
	if not root.begins_with("res://"):
		errors.append("Source modules must live under res://")
		return
	var path := "res://"
	for part in root.trim_prefix("res://").split("/"):
		if part in ["", ".", ".."] or "\\" in part or ":" in part:
			errors.append("Invalid source module directory")
			return
		var folder := DirAccess.open(path)
		if folder == null:
			return
		if folder.is_link(part):
			errors.append("Linked module directories are unsupported")
			return
		path = path.path_join(part)
	var directory := DirAccess.open(root)
	if directory == null:
		return
	# ResourceLoader restores the original names of exported, remapped scripts.
	var children := ResourceLoader.list_directory(root)
	children.sort()
	for child in children:
		if not child.ends_with("/"):
			continue
		var id := child.trim_suffix("/")
		if id in ["", ".", ".."] or "/" in id or "\\" in id or ":" in id or directory.is_link(id):
			continue
		var module_dir := root.path_join(id)
		var source := module_dir.path_join("module.gd")
		var location := DirAccess.open(module_dir)
		if location == null or location.is_link("module.gd") or not ResourceLoader.exists(source):
			continue
		var script := ResourceLoader.load(source) as GDScript
		if script == null or not script.can_instantiate() or not ClassDB.is_parent_class(
				script.get_instance_base_type(), &"Node"):
			errors.append(id + " must provide a Node script")
			continue
		if not _compatible(script):
			errors.append(id + " requires a zero-argument constructor and a two-argument on_event hook")
			continue
		var instance := script.new() as Node
		if instance == null:
			errors.append(id + " could not be initialized")
			continue
		instance.name = "Module_" + id
		parent.add_child(instance)
		_instances.append(instance)


static func _compatible(script: GDScript) -> bool:
	for method in script.get_script_method_list():
		if method.name == &"_init" and method.args.size() > method.default_args.size():
			return false
		if method.name == &"on_event":
			if method.args.size() != 2:
				return false
			if method.args[0].type not in [TYPE_STRING, TYPE_NIL] or method.args[1].type not in [TYPE_DICTIONARY, TYPE_NIL]:
				return false
	return true


func dispatch(event: String, payload: Dictionary = {}) -> void:
	for instance in _instances:
		if is_instance_valid(instance) and instance.has_method("on_event"):
			instance.call(&"on_event", event, payload.duplicate(true))


func shutdown() -> void:
	for instance in _instances:
		if is_instance_valid(instance):
			instance.free()
	_instances.clear()
