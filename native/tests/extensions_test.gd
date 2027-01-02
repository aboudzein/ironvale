extends SceneTree

const Mission := preload("res://game/mission.gd")
const Extensions := preload("res://kernel/extensions.gd")
const Modules := preload("res://kernel/modules.gd")
const Manifest := preload("res://kernel/manifest.gd")

var _passed := 0
var _failed := 0


func _check(condition: bool, message: String) -> void:
	if condition:
		_passed += 1
	else:
		_failed += 1
		push_error(message)


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	_check(file != null and file.store_string(text), "Could not create fixture " + path)


func _valid_data() -> Dictionary:
	return {
		"id": "meteor", "api": 1, "version": "2.0.1", "name": "Meteor",
		"description": "A slower cannon for defending the lake.",
		"structures": [{
			"id": "heavy", "name": "Hammer", "description": "Slow, heavy shells.",
			"sprite": "cannon", "cost": 200, "damage": 42, "range": 330,
			"interval": 0.7, "color": "ee8844", "power": 14,
		}],
		"tips": ["Build by a narrow pass."],
	}


func _check_schema() -> void:
	var data := _valid_data()
	_check(not Manifest.parse(JSON.stringify(data)).has("error"), "Valid pack failed validation")
	for sprite in ["barrage", "gatling", "mortar"]:
		var pack := _valid_data()
		pack.structures[0].sprite = sprite
		var loaded := Manifest.parse(JSON.stringify(pack))
		_check(not loaded.has("error"), "Could not select " + sprite)
		var mission := Mission.new(loaded.structures)
		_check(mission.catalog["meteor.heavy"].sprite == sprite, "Wrong behavior for " + sprite)
		_check(mission.stats("meteor.heavy", 1).minimum == (220 if sprite == "mortar" else 0), "Wrong dead zone")
	for patch in [
		{"id": "../escape"}, {"id": "has.dot"}, {"id": "ESCAPE"}, {"id": 123},
		{"api": 2}, {"api": true}, {"version": "today"}, {"name": "broken\nheading"},
		{"script": "res://nothing.gd"}, {"structures": {}}, {"tips": [1]}, {"tips": ["[url]"]},
		{"structures": [], "tips": []}, {"structures": [null]},
	]:
		var bad := data.duplicate(true)
		bad.merge(patch, true)
		_check(Manifest.parse(JSON.stringify(bad)).has("error"), "Accepted bad pack " + str(patch))
	for patch in [
		{"sprite": "shield"}, {"sprite": "radar"}, {"sprite": "mortar", "range": 220},
		{"sprite": "../file.webp"}, {"sprite": "unknown"}, {"id": "123"}, {"range": -1},
		{"interval": 0}, {"cost": 1.2}, {"power": "2"}, {"damage": 20000}, {"cost": 0},
		{"color": "#ffeeee"}, {"color": "zzzzzz"}, {"radius": 0}, {"name": ""},
	]:
		var bad := data.duplicate(true)
		bad.structures[0].merge(patch, true)
		_check(Manifest.parse(JSON.stringify(bad)).has("error"), "Accepted bad weapon " + str(patch))
	data.structures.append(data.structures[0].duplicate(true))
	_check(Manifest.parse(JSON.stringify(data)).has("error"), "Duplicate weapon IDs should reject the whole pack")
	data.structures[1].id = "light"
	var parsed := Manifest.parse(JSON.stringify(data))
	_check(parsed.structures.size() == 2 and parsed.structures.has("meteor.light"), "Multiple weapons missing")


func _check_requirements() -> void:
	var pack := Manifest.parse(JSON.stringify(_valid_data()))
	var data := {"packs": {"meteor.heavy": {"name": "Meteor", "version": "2.0.1"}}}
	_check(pack.structures.values()[0].name == "Hammer", "Extensions must list the building")
	_check(Extensions.missing_pack({}, {}).is_empty(), "Old saves have no pack list")
	_check(Extensions.missing_pack(data, pack.structures).is_empty(), "Wrong pack version in the catalog")
	_check(Extensions.missing_pack(data, {}).contains("Install Meteor v2.0.1"), "Missing pack unnamed")
	pack.enabled = false
	_check(Extensions.missing_pack(data, {}, [pack]).contains("Enable Meteor"), "Disabled pack reported missing")
	pack.enabled = true
	_check(Extensions.missing_pack(data, {}, [pack]).contains("meteor.heavy"), "Missing building unnamed")
	data.packs["meteor.heavy"].version = "1.0.0"
	_check(Extensions.missing_pack(data, pack.structures).contains("Meteor v1.0.0. You have v2.0.1. Install v1.0.0 to load this save."), "Wrong version unnamed")
	for bad in [null, [], {"meteor.heavy": null}, {123: {}}, {"meteor.heavy": {"name": [], "version": "1.0.0"}}]:
		_check(Extensions.missing_pack({"packs": bad}, {}).contains("damaged"), "Bad requirements accepted")


func _check_registry(root: String) -> void:
	var shipped := root.path_join("bundled")
	var local := root.path_join("local")
	var settings := root.path_join("settings.json")
	var registry := Extensions.new(shipped, local, settings)
	registry.discover()
	_check(registry.packs.is_empty() and registry.errors.is_empty(), "Empty roots need no extensions")
	_check(registry.folder() == local and DirAccess.dir_exists_absolute(local), "Open Folder must have a destination")
	var sample := _valid_data()
	_write(shipped.path_join("first/extension.json"), JSON.stringify(sample))
	_write(local.path_join("bad/extension.json"), "{")
	_write(local.path_join("duplicate/extension.json"), JSON.stringify(sample))
	sample.id = "harbor"
	_write(local.path_join("different/extension.json"), JSON.stringify(sample))
	_write(local.path_join("oversize/extension.json"), " ".repeat(Manifest.MAX_BYTES + 1))
	var only_tips := _valid_data()
	only_tips.id = "tips"
	only_tips.erase("structures")
	_write(local.path_join("guide/extension.json"), JSON.stringify(only_tips))
	registry.discover()
	_check(registry.packs.size() == 3 and registry.errors.size() == 3, "A bad pack must not block valid neighbors")
	_check(registry.packs[0].id == "meteor" and registry.packs[0].origin == "Bundled", "Duplicate replaced bundled pack")
	_check(registry.tips().size() == 3, "Tips-only packs are supported")
	var snapshot := registry.structures()
	_check(snapshot.has("meteor.heavy") and snapshot.has("harbor.heavy"), "Weapon ids must be namespaced")
	snapshot["meteor.heavy"].damage = 900
	_check(registry.structures()["meteor.heavy"].damage == 42, "One mission modified another mission's catalog")
	registry.set_enabled("meteor", false)
	_check(snapshot.size() == 2 and registry.structures().size() == 1, "Toggle changed another mission's catalog")
	var reloaded := Extensions.new(shipped, local, settings)
	reloaded.discover()
	_check(not reloaded.structures().has("meteor.heavy") and reloaded.tips().size() == 2, "Disabled content returned after reload")
	reloaded.set_enabled("meteor", true)
	reloaded.discover()
	_check(reloaded.structures().size() == 2 and reloaded.tips().size() == 3, "Re-enable failed")
	DirAccess.remove_absolute(local.path_join("different/extension.json"))
	DirAccess.remove_absolute(local.path_join("different"))
	reloaded.discover()
	_check(not reloaded.structures().has("harbor.heavy"), "Removed content returned on rescan")
	_write(settings, "{")
	reloaded.discover()
	_check(reloaded.structures().has("meteor.heavy") and reloaded.errors.size() == 4, "Corrupt preferences must fall back to defaults")
	var unavailable := Extensions.new(shipped, local, root.path_join("missing/prefs.json"))
	unavailable.discover()
	unavailable.set_enabled("meteor", false)
	_check(unavailable.structures().has("meteor.heavy") and unavailable.errors.back().contains("save"), "Failed save changed the live configuration")


func _check_bundled(root: String) -> void:
	var registry := Extensions.new("res://extensions", root.path_join("empty"), root.path_join("fresh.json"))
	registry.discover()
	_check(registry.errors.is_empty(), "A bundled manifest is invalid " + str(registry.errors))
	# The sample is optional even in a source checkout.
	if not FileAccess.file_exists("res://extensions/longbow/extension.json"):
		return
	var mission_script := preload("res://game/mission.gd")
	var mission := mission_script.new(registry.structures())
	_check(mission.catalog.has("longbow.battery"), "Missing bundled weapon")
	_check(mission.build("longbow.battery", Vector2(1750, 1170)) == "", "Longbow should be buildable")
	_check(mission.credits == 460 and mission.used() == 75, "Longbow cost or power changed")
	registry.set_enabled("longbow", false)
	_check(mission.catalog.has("longbow.battery"), "Disabled a weapon mid-mission")
	var core := mission_script.new(registry.structures())
	_check(not core.catalog.has("longbow.battery"), "Disabled weapon carried over")
	mission.start_wave()
	mission.update(45.0)
	var fired := false
	for event in mission.events:
		if event.get("structure_kind", "") == "longbow.battery" and event.type == "shot":
			fired = true
	_check(fired and mission.wave == 2, "Bundled weapon did not fire during the first wave")


func _check_links(root: String) -> void:
	if OS.get_name() != "Linux":
		return
	var files := DirAccess.open(root)
	DirAccess.make_dir_recursive_absolute(root.path_join("links/link_file"))
	_write(root.path_join("outside/extension.json"), JSON.stringify(_valid_data()))
	_check(files.create_link(root.path_join("outside"), root.path_join("links/link_dir")) == OK, "Could not create linked folder")
	_check(files.create_link(root.path_join("outside/extension.json"), root.path_join("links/link_file/extension.json")) == OK, "Could not create linked file")
	var registry := Extensions.new(root.path_join("none"), root.path_join("links"), root.path_join("prefs.json"))
	registry.discover()
	_check(registry.packs.is_empty() and registry.errors.size() == 2, "Linked manifests must be rejected")
	DirAccess.remove_absolute(root.path_join("links/link_dir"))
	DirAccess.remove_absolute(root.path_join("links/link_file/extension.json"))


func _check_modules(root: String) -> void:
	var parent := Node.new()
	var modules := Modules.new()
	modules.setup(parent, "res://missing_modules")
	_check(parent.get_child_count() == 0 and modules.errors.is_empty(), "Core can boot without source modules")
	for path in ["user://extensions", root, "res://modules/../extensions", "res://modules\\bad"]:
		modules.setup(parent, path)
		_check(not modules.errors.is_empty() and parent.get_child_count() == 0, "Unsafe module root accepted")
	# Mount a tiny, known test fixture in an isolated resource namespace.
	var source := root.path_join("fixture.gd")
	var archive := root.path_join("fixtures.pck")
	_write(source, """extends Node
var received: Array = []
func on_event(event: String, payload: Dictionary) -> void:
	received.append([event, payload.data.value])
	payload.data.value = -1
""")
	var packer := PCKPacker.new()
	_check(packer.pck_start(archive) == OK, "Could not create fixture pack")
	for id in ["alpha", "bravo", "nested/child"]:
		_check(packer.add_file("res://test_modules/" + id + "/module.gd", source) == OK, "Could not add module fixture")
	var bad_sources := [
		"extends Node\nfunc _init(_value: int): pass",
		"extends Node\nfunc on_event(_value: int): pass",
		"extends RefCounted",
	]
	for index in bad_sources.size():
		var filename := root.path_join("broken%d.gd" % index)
		_write(filename, bad_sources[index])
		_check(packer.add_file("res://bad_modules/broken%d/module.gd" % index, filename) == OK, "Could not add malformed module")
	_check(packer.flush() == OK and ProjectSettings.load_resource_pack(archive), "Could not mount test pack")
	modules.setup(parent, "res://bad_modules")
	_check(modules.errors.size() == 3 and parent.get_child_count() == 0, "Invalid modules should be skipped")
	modules.setup(parent, "res://test_modules")
	_check(parent.get_child_count() == 2 and modules.errors.is_empty(), "Direct modules did not attach " + str(modules.errors))
	var payload := {"data": {"value": 7}}
	modules.dispatch("start", payload)
	_check(payload.data.value == 7, "A module mutated the source event")
	for child in parent.get_children():
		_check(child.received == [["start", 7]], "Each module must receive a separate snapshot")
	modules.setup(parent, "res://test_modules")
	_check(parent.get_child_count() == 2, "Restart duplicated source modules")
	modules.dispatch("cue", payload)
	for child in parent.get_children():
		_check(child.received == [["cue", 7]], "Restart duplicated an event")
	modules.shutdown()
	modules.shutdown()
	modules.dispatch("cue", payload)
	_check(parent.get_child_count() == 0, "Shutdown left nodes attached")
	parent.free()


func _initialize() -> void:
	var scratch := DirAccess.create_temp("ironvale_extensions")
	if scratch == null:
		push_error("Unable to create a test directory")
		quit(1)
		return
	var root := scratch.get_current_dir()
	_check_schema()
	_check_requirements()
	_check_registry(root)
	_check_bundled(root)
	_check_links(root)
	_check_files(root)
	_check_misplaced(root)
	_check_modules(root)
	print("Extensions: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _check_files(root: String) -> void:
	var local := root.path_join("hostile")
	var safe := JSON.stringify(_valid_data())
	_write(local.path_join("valid/extension.json"), "\ufeff" + safe)
	_write(local.path_join("nested/extension.json"), "[".repeat(10000) + "]".repeat(10000))
	var path := local.path_join("nul/extension.json")
	_write(path, safe)
	var handle := FileAccess.open(path, FileAccess.READ_WRITE)
	handle.seek_end()
	handle.store_8(0)
	handle.store_string("after")
	handle.close()
	for invalid in [[0x80], [0xc0, 0xaf], [0xe0, 0x80, 0x80], [0xed, 0xa0, 0x80],
			[0xf0, 0x80, 0x80, 0x80], [0xf4, 0x90, 0x80, 0x80], [0xff], [0xc2], [0xc2, 0x20]]:
		_check(not Extensions._utf8(PackedByteArray(invalid)), "Invalid UTF-8 sequence " + str(invalid))
	_check(Extensions._utf8("School · مدرسة · 病院 🏥".to_utf8_buffer()), "Valid international text")
	var binary := local.path_join("binary/extension.json")
	_write(binary, "")
	handle = FileAccess.open(binary, FileAccess.WRITE)
	var bytes := PackedByteArray()
	bytes.resize(Manifest.MAX_BYTES)
	bytes.fill(0xff)
	handle.store_buffer(bytes)
	handle.close()
	_write(local.path_join("scripts/module.gd"), "extends Node\n")
	_write(local.path_join("scripts/extension.json"), safe.replace('"cannon"', '"user://module.gd"'))
	var registry := Extensions.new(root.path_join("empty"), local, root.path_join("unused.json"))
	registry.discover()
	_check(registry.packs.size() == 1 and registry.errors.size() == 4 and registry.errors[0].contains("invalid UTF-8"), "Bad files must not hide a good pack " + str(registry.errors))
	_check(registry.structures().has("meteor.heavy"), "A UTF-8 byte order mark hid valid JSON")
	if OS.get_name() == "Linux":
		var linked := root.path_join("linked")
		var files := DirAccess.open(root)
		_check(files.create_link(local, linked) == OK, "Could not link test root")
		var redirected := Extensions.new(root.path_join("empty"), linked, root.path_join("unused.json"))
		redirected.discover()
		_check(redirected.packs.is_empty() and redirected.errors.size() == 1, "Followed linked extension root")
		DirAccess.remove_absolute(linked)


func _check_misplaced(root: String) -> void:
	var local := root.path_join("misplaced")
	var safe := JSON.stringify(_valid_data())
	_write(local.path_join("hidden/extension.json.txt"), safe)
	_write(local.path_join("nested/relief/extension.json"), safe)
	var registry := Extensions.new(root.path_join("empty"), local, root.path_join("unused.json"))
	registry.discover()
	_check(not registry.packs and registry.errors.size() == 2, "Misplaced manifests must stay disabled")
	_check(registry.errors[0].contains("found extension.json.txt, remove .txt"), "Explain hidden suffix")
	_check(registry.errors[1].contains("relief/extension.json, move extension.json up one folder"), "Explain extra directory")
