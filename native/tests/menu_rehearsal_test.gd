extends "res://tests/skirmish_client_test.gd"
## Count real rehearsal steps in the app, including the handover to a match.
const Rehearsal = preload("res://client/skirmish/rehearsal.gd")
const Shelf = preload("res://client/skirmish/shelf.gd")
const Structures = preload("res://game/catalogs/structures.gd")


func _run() -> void:
	var scratch := DirAccess.create_temp("ironvale_menu_rehearsal")
	var path := scratch.get_current_dir()
	Rehearsal.done = 0
	app = Main.instantiate()
	app.maps = Maps.new("res://maps", path.path_join("maps"))
	app.cities = Store.new(path.path_join("slots.iv"))
	app.extensions = Extensions.new(path.path_join("empty"), path.path_join("packs"), path.path_join("prefs.json"))
	root.add_child(app)
	app.set_process(false)
	await _drawn()
	_check(not Rehearsal.done and not app._preparation, "Draw the title first")
	_rest(8)
	var title := Rehearsal.done
	_check(title > 0 and title <= 2, "Take spaced steps on the title")
	var preview: WeakRef = weakref(app._preparation)
	for i in 8:
		_key(KEY_A)
		app._process(0.1)
	for i in 8:
		_click(Vector2.ZERO, MOUSE_BUTTON_WHEEL_DOWN)
		app._process(0.1)
	var drag := InputEventMouseButton.new()
	drag.button_index = MOUSE_BUTTON_LEFT
	drag.pressed = true
	app._input(drag)
	_rest(8)
	drag.pressed = false
	app._input(drag)
	_check(Rehearsal.done == title, "No steps during typing, scrolling or a drag")
	await _press("survey")
	_rest(14)
	var survey := Rehearsal.done
	_check(survey > title and survey < Rehearsal.EARLY.size() and preview.get_ref() == app._preparation,
		"Carry on in New Game with the same viewport")
	app.action("map_import")
	var entry: LineEdit = app._picker.get_line_edit()
	entry.text = "north-bay.json"
	entry.grab_focus()
	_rest(10)
	_check(Rehearsal.done == survey and entry.text == "north-bay.json", "Wait while the commander types a map name")
	app._picker.hide()
	var deploy := _control("outpost").get_center()
	_check(app.hud.hit(deploy) == "outpost", "The survey is ready to deploy")
	app.action("outpost")
	_check(app.hud.hit(deploy) == "block", "A second click before the new map draws cannot start another match")
	_check(not preview.get_ref() and not app._preparation, "Release the menu viewport on deployment")
	var fog: Texture2D = app.hud.fog_texture
	_check(fog != null and fog == app.world.shroud.texture, "Fog the radar before the first curtain frame")
	# Exercise the handover after the curtain's time budget runs out,
	# regardless of how quickly this machine can draw the early steps.
	var patience := Rehearsal.patience
	Rehearsal.patience = 0.0
	app._warming = true
	var frames := 0
	var steps := 0
	while app._warming and frames < 100:
		var before := Rehearsal.done
		app._process(0.0)
		steps += int(Rehearsal.done != before)
		frames += 1
	Rehearsal.patience = patience
	_check(app.world._rehearsed == survey and Rehearsal.done == Rehearsal.EARLY.size()
		and not app._warming and steps == Rehearsal.EARLY.size() - survey, "The curtain only rehearses missing steps")
	app._main_menu()
	_check(app.hud.fog_texture != fog, "Release the previous match's fog when returning to the title")
	await _drawn()
	_rest(4 * Rehearsal.LATE.size() + 12)
	_check(not Rehearsal.needed() and not app._preparation, "Free the last preview after the final step")
	_stock()
	await _press("survey")
	_rest(12)
	_check(not app._preparation, "Do not rehearse again")
	app.action("outpost")
	_check(app.hud.fog_texture != fog and app.hud.fog_texture == app.world.shroud.texture,
		"Replace the previous match's sight before the new curtain opens")
	app.free()
	print("Menu rehearsal: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


## After the steps, the quiet moments of the menus go into the building models. Here all
## but three are made already, or this would take as long as it does for a player.
func _stock() -> void:
	var all := Shelf.new()
	Shelf._done.clear()
	all.fill(Structures.ids(), true)
	for job: Array in all._jobs.slice(6):
		Shelf._done[Shelf._key(job)] = true
	Rehearsal.blind = false
	for i in 8:
		app.hud.pointer = Vector2(i, 0)
		app._process(0.1)
	_check(Shelf._done.size() == all.left() - 6, "Models are made while the pointer moves")
	_rest(12)
	var kit: Array = all._jobs[0]
	_check(Shelf._done.size() == all.left() and Shelf._done.has(Shelf._key(kit)), "%d models are left after a quiet second" % (all.left() - Shelf._done.size()))
	_check(not Rehearsal.wanted() and not app._preparation, "The preview stays after the last model")
	var match_ := Shelf.new()
	match_.fill(Structures.ids(), true)
	_check(match_.left() == 0, "A match makes %d of them again" % match_.left())
	Rehearsal.blind = true


func _rest(frames: int) -> void:
	for i in frames:
		app._process(0.1)
