extends SceneTree
## Every Skirmish save that a released version wrote has to open, keep what was
## in it and play on. The files are in fixtures/skirmish-<version>.
const Commander = preload("res://game/skirmish/commander/commander.gd")
const Maps = preload("res://kernel/maps.gd")
const Save = preload("res://game/skirmish/save.gd")
const Store = preload("res://app/city_store.gd")
const FIXTURES := "res://tests/fixtures/"
## What each release left behind, so that none of it can go missing unnoticed.
const KEPT := {
	"010": ["ceasefire", "war"],
	"011": ["ceasefire", "jobs", "late"],
	"012": ["ceasefire", "jobs", "late", "signals"],
	"013": ["ceasefire", "jobs", "late", "signals", "wings"],
	"014": ["ceasefire", "fleet", "jobs", "late", "signals", "wings"],
	"015": ["arms", "ceasefire", "fleet", "jobs", "late", "signals", "wings"],
}
var _passed := 0
var _failed := 0


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error(label)


func _initialize() -> void:
	var scratch := DirAccess.create_temp("ironvale_releases")
	var folder := scratch.get_current_dir()
	for release in DirAccess.get_directories_at(FIXTURES):
		if release.begins_with("skirmish-"):
			_check(KEPT.has(release.trim_prefix("skirmish-")), release + " is not in the list")
	for release: String in KEPT:
		var files := Array(DirAccess.get_files_at(FIXTURES + "skirmish-" + release)).filter(func(f): return f.ends_with(".iv"))
		_check(files == KEPT[release].map(func(f): return f + ".iv"), "skirmish-%s has other saves than the list" % release)
		for file in files:
			_open("skirmish-%s/%s" % [release, file], folder)
	print("Released saves: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed else 0)


func _open(name: String, folder: String) -> void:
	var copy := folder.path_join(name.replace("/", "-"))
	_check(DirAccess.copy_absolute(FIXTURES + name, copy) == OK, "Copy " + name)
	var store := Store.new(copy)
	var data: Dictionary = store._read(copy)
	var entry: Dictionary = store.list_slots()[0]
	_check(entry.valid and entry.mode == "Skirmish", name + " is not listed")
	var maps := Maps.new("res://maps", folder.path_join("maps"))
	var game = store.resume_match({}, maps, 0, func(_g, _s): return Commander.new())
	_check(game != null, "%s does not open: %s" % [name, store.message])
	if game == null:
		return
	_check(game.phase == data.phase, name + " changed between ceasefire and war")
	# 0.10 kept another set of records. Its own suite follows the conversion.
	if data.version > 1:
		_same(name, game, data)
	for second in 20:
		game.update(1.0)
	_check(game.finished() or store.save(game), name + " cannot be saved again")
	if not game.finished():
		var again = store.resume_match({}, maps, 0, func(_g, _s): return Commander.new())
		_check(again != null and Save.capture(again) == Save.capture(game), name + " does not open a second time")


func _same(name: String, game, data: Dictionary) -> void:
	_check(game.tick == data.tick and game.rng.state == data.random, name + " lost its clock")
	for side in game.sides:
		for key in ["credits", "alloy", "earned", "lost"]:
			_check(side.get(key) == data[side.id][key], "%s: %s's %s" % [name, side.id, key])
		_check(side.scouted.keys() == data[side.id].scouted.keys(), "%s: what %s has scouted" % [name, side.id])
	for list in ["structures", "units", "trucks"]:
		var now: Array = game.get(list)
		_check(now.map(func(r): return [r.id, r.kind if list != "trucks" else "", r.owner, r.hp]) \
				== data[list].map(func(r): return [r.id, r.kind if list != "trucks" else "", r.owner, r.hp]), "%s: %s" % [name, list])
