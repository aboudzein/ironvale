extends Node
## Composition root. A new battle takes a snapshot of each enabled pack.
const CityStore = preload("res://app/city_store.gd")
const Loudness = preload("res://app/loudness.gd")
const Extensions = preload("res://kernel/extensions.gd")
const Maps = preload("res://kernel/maps.gd")
const Modules = preload("res://kernel/modules.gd")
const Skirmish = preload("res://game/skirmish/skirmish.gd")
const Commander = preload("res://game/skirmish/commander/commander.gd")
const Buildings = preload("res://game/catalogs/structures.gd")
const Commands = preload("res://client/skirmish/commands.gd")
const Field = preload("res://client/skirmish/field.gd")
const Eyes = preload("res://client/skirmish/eyes.gd")
const Rehearsal = preload("res://client/skirmish/rehearsal.gd")
const Mission = preload("res://game/mission.gd")
const Terrain = preload("res://game/terrain.gd")
const Battlefield = preload("res://client/world/battlefield.gd")
const Camera = preload("res://client/input/camera.gd")
const Orders = preload("res://client/input/orders.gd")
const Controls = preload("res://client/input/controls.gd")
const Wear = preload("res://client/world/wear/wear.gd")
const Hud = preload("res://client/ui/hud.gd")

## Pictures a second in menus and behind other windows. Without display sync nothing
## else holds the graphics chip back, and it would get as hot there as in a battle.
const RESTING := 30
## A ceasefire goes on in the background, and a step is a tenth of a second at most.
const AWAY := 15

@export var opening_map: String
var cities := CityStore.new()
var loudness := Loudness.new()
var extensions := Extensions.new()
var maps := Maps.new()
var _live_map: Dictionary
var _picker: FileDialog
var modules := Modules.new()
var hud := Hud.new()
var controls := Controls.new()
var camera: Camera
var orders
var game
var world
var _warming := false
var _preparation: Rehearsal
var _menu_pause := 0.0
var _pages: Array[String] = []
var _away := false
# While playing: what the project says, or the player with Godot's own --max-fps.
var _playing := Engine.max_fps
var display_path := "user://display.json"
var _refresh := 60
var _check_screen_at := 0
var _told: Array = []


func _ready() -> void:
	_read_display()
	modules.setup(self)
	for error in modules.errors:
		push_warning(error)
	add_child(hud)
	hud.sound_available = get_tree().has_group("ironvale_audio")
	hud.music_available = get_tree().has_group("ironvale_music")
	loudness.restore()
	hud.volumes = loudness.volumes
	modules.dispatch("volume", hud.volumes)
	_main_menu()


func _main_menu() -> void:
	extensions.discover()
	maps.discover()
	var opening := maps.find(opening_map)
	Terrain.use_map(opening if opening and not opening.has("sea") else Maps.default_map())
	_start()
	hud.at_title = true
	hud.menu = "title"
	_menu_pause = 0.1  # Draw the title before creating the preview viewport.
	_refresh_slots()
	# This outpost is an animated backdrop. New Game always starts fresh.
	game.update(3.35)


func _start(site := Mission.IDLE, no_rush := true, skirmish := false, turn := 0.0) -> void:
	var next
	if skirmish:
		var previous := Buildings.use_packs(extensions.structures())
		var style: String = Commander.STYLES[posmod(hud.survey.seed, Commander.STYLES.size())]
		var options := {"seed": hud.survey.seed, "rival_size": hud.survey.rival_size, "style": style}
		if turn:
			options.turn = turn
		next = Skirmish.new(options, site)
		if next.deployment_error != "":
			Buildings.use_packs(previous)
	else:
		next = Mission.new(extensions.structures(), site, no_rush)
	if next.deployment_error != "":
		hud.survey.message = next.deployment_error
		return
	_activate(next)
	if skirmish:
		# What comes next stands the same way until the player turns it.
		orders.view.turn = turn


func _activate(next) -> void:
	_end_preparation()
	if world:
		world.free()
	_live_map = Terrain.current
	game = next
	camera = Camera.new()
	_warming = game is Skirmish and DisplayServer.get_name() != "headless"
	camera.headquarters = game.find(game.player.hq).pos if game is Skirmish else game.buildings[0].pos
	camera.center = camera.headquarters
	camera.advance(0, get_viewport().get_visible_rect().size, Vector2.ZERO)
	orders = Commands.new(game, camera) if game is Skirmish else Orders.new(game, camera)
	orders.message.connect(_notify)
	world = Field.new() if game is Skirmish else Battlefield.new()
	add_child(world)
	move_child(world, 0)
	world.setup(game, camera)
	if game is Mission:
		orders.model_for_pick = world.model_for_pick
	else:
		orders.wing = world.wing
	# A menu or curtain can delay the first field update. Never keep
	# the previous map's fog on the radar in the meantime.
	world.shroud.present(game.intel, camera)
	hud.fog_texture = world.shroud.texture
	hud.size = camera.size
	hud.setup(game, orders, camera, extensions)
	hud.at_title = false
	hud.save_error = ""
	controls.reset()
	_pages.clear()
	modules.dispatch("start", {"mode": game.mode, "wave": 1 if game is Skirmish else game.wave, "phase": game.phase})


func _exit_tree() -> void:
	if not _live_map.is_empty() and hud.menu == "survey":
		Terrain.use_map(_live_map)
	modules.shutdown()


func _notify(text: String, bad := false) -> void:
	hud.notify(text, bad)
	if bad:
		modules.dispatch("cue", {"name": "error"})


func _input(event: InputEvent) -> void:
	if _warming or (_picker and _picker.visible):
		return
	if hud.at_title and (event is InputEventMouseButton or event is InputEventKey or event is InputEventGesture):
		_menu_pause = Rehearsal.RESTS
	controls.handle(event, self)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_away = what == NOTIFICATION_APPLICATION_FOCUS_OUT
	if what == NOTIFICATION_WM_MOUSE_EXIT and is_node_ready():
		hud.pointer = Mission.IDLE
		orders.view.marquee = Rect2()
		controls.reset()
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready():
		hud.pointer = Mission.IDLE
		orders.view.marquee = Rect2()
		controls.reset()
		if orders is Commands and orders.view.aim == "fire_silo":
			orders.disarm()
		if hud.menu == "" and game.phase == "combat":
			_open("pause")


# A module can't see the screen. The title and a pause are all it may want to know of it.
func _tell_menu() -> void:
	var now := [hud.menu, hud.at_title]
	if now != _told:
		_told = now
		modules.dispatch("menu", {"page": hud.menu, "title": hud.at_title})


# The title owns a single preview viewport across all its menus. The field
# inherits the completed steps when it takes over at deployment.
func _prepare(dt: float) -> void:
	if not Rehearsal.wanted():
		_end_preparation()
		return
	if controls._button or Input.get_mouse_button_mask() or (_picker and _picker.visible):
		_menu_pause = Rehearsal.RESTS
		return
	if _menu_pause > 0.0:
		_menu_pause -= minf(dt, 0.1)
		return
	if not _preparation:
		_preparation = Rehearsal.new()
		add_child(_preparation)
	_preparation.idle(dt, hud.pointer)


func _end_preparation() -> void:
	if _preparation:
		_preparation.free()
		_preparation = null


# A partial settings file must never turn off a limit or prevent startup.
func _read_display() -> void:
	hud.smooth = false
	hud.camera_shake = true
	var file := FileAccess.open(display_path, FileAccess.READ)
	if file and file.get_length() <= 512:
		var json := JSON.new()
		if json.parse(file.get_buffer(file.get_length()).get_string_from_ascii()) == OK and json.data is Dictionary:
			if json.data.get("smooth") is bool and json.data.get("camera_shake") is bool:
				hud.smooth = json.data.smooth
				hud.camera_shake = json.data.camera_shake
	Wear.still = not hud.camera_shake
	_check_screen_at = 0


func _save_display() -> bool:
	var pending := display_path + ".new"
	var folder := DirAccess.open(display_path.get_base_dir())
	if not folder or folder.is_link(pending.get_file()):
		return false
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if not file:
		return false
	var ok := file.store_string(JSON.stringify({"smooth": hud.smooth, "camera_shake": hud.camera_shake}))
	file.close()
	if ok and DirAccess.rename_absolute(pending, display_path) == OK:
		return true
	DirAccess.remove_absolute(pending)
	return false


func _screen_rate() -> int:
	# Moving the window can change monitors. Avoid a display query every frame.
	var now := Time.get_ticks_msec()
	if now >= _check_screen_at:
		_check_screen_at = now + 1000
		var hz := DisplayServer.screen_get_refresh_rate(DisplayServer.window_get_current_screen())
		_refresh = roundi(hz) if is_finite(hz) and hz >= 1 else 60
	return _refresh


# The curtain takes one step a picture, so nothing holds it back.
func _pace() -> int:
	if _warming:
		return 0
	if _away:
		return AWAY
	if hud.menu not in ["", "title", "survey"]:
		return RESTING
	# Preserve an explicit --max-fps, including zero for headless runs.
	return _screen_rate() if hud.smooth and _playing == 60 else _playing


func _process(dt: float) -> void:
	Engine.max_fps = _pace()
	var size := get_viewport().get_visible_rect().size
	hud.size = size
	_tell_menu()
	if hud.at_title:
		_prepare(dt)
	# Preview owns the terrain binding while the current mission is suspended.
	# Never tick the live camera, intelligence, orders or event queue on another map.
	if hud.menu == "survey":
		hud.survey.update(size, hud.pointer)
		world.survey(hud.survey)
		hud.queue_redraw()
		return
	if hud.at_title:
		var demo_dt := minf(dt, 0.1) if hud.menu == "title" else 0.0
		camera.frame_title(size, Terrain.START[4])
		game.update(demo_dt)
		game.events.clear()
		world.present(orders.view, [], demo_dt)
		world.backdrop()
		hud.queue_redraw()
		return
	if _warming:
		_warming = world.warm()
		if _warming:
			# Draw the first position behind the curtain. Leave the clock
			# and pending events untouched until the field is visible.
			# The survey button can land over a disabled sidebar shortcut.
			hud.pointer = Mission.IDLE
			camera.size = size
			world.present(orders.view, [], 0.0)
			hud.queue_redraw()
			return
	var active := hud.menu.is_empty()
	var elapsed := minf(dt, 0.1) if active else 0.0
	camera.advance(elapsed, size, controls.direction(hud.pointer, camera) if active else Vector2.ZERO)
	hud.order_time = maxf(0, hud.order_time - elapsed)
	hud.alert_time = maxf(0, hud.alert_time - elapsed)
	var region := hud.hit(hud.pointer) if active and Rect2(Vector2.ZERO, size).has_point(hud.pointer) else "block"
	var sim_dt := elapsed * (hud.speed if game is Skirmish or game.phase == "combat" or game.no_rush else 1)
	if active:
		game.update(sim_dt)
	if region == "minimap" and orders is Commands and orders.map_target():
		orders.track(map_point(hud.pointer), hud.map_rect.size)
	else:
		orders.track(camera.to_world(hud.pointer) if region == "" else Mission.IDLE)
	var events: Array = game.events.duplicate()
	game.events.clear()
	if hud.console:
		hud.console.hear(events)
	if not events.is_empty():
		_report(events)
		modules.dispatch("combat", {"events": events.filter(_in_sight) if game is Skirmish else events})
	world.present(orders.view, events, sim_dt)
	hud.fog_texture = world.shroud.texture
	hud.queue_redraw()


# A gun turned on its own side can fight well outside our sight. Even a shot
# credited to the player must not announce a hidden battle through sound.
func _in_sight(event: Dictionary) -> bool:
	match event.type:
		# Each witness gets a separate record, even for a public impact.
		"alert", "silo", "fired", "impact", "meltdown", "intercepted", "dome", "scan":
			return event.side == game.player.id
		"trained", "launched", "surfaced", "boarded", "ashore", "landed":
			if event.side == game.player.id:
				return true
			# A submerged launch is private even in water we can see.
			var unit: Dictionary = game.find(event.get("craft", event.get("id", 0)))
			return not unit.is_empty() and game.shows(unit)
		"shot", "hit", "held", "collapse", "destroy", "strike": return Eyes.combat(game, event)
	return true


func _report(events: Array) -> void:
	for event in events:
		if event.get("side") == "rival" and event.type != "war":
			continue
		match event.type:
			"rally_blocked": _notify("Rally blocked    •    " + event.text, true)
			"automatic": hud.record_order(event.text)
			"blocked": _notify("Route blocked    •    Clear the exit or move the rally point" if game is Skirmish else "Factory exit blocked    •    Move vehicles away from the doors", true)
			"capture": _notify("Lookout secured    •    Permanent radar coverage")
			"pickup": _notify("Supply cache recovered    +%d credits" % event.amount)
			"breach": _notify("Headquarters hit    −%d HP" % event.amount, true)
			"war": _notify("War declared    •    Destroy the %s HQ" % game.rival.name)
			"clear":
				orders.cancel()
				if game.no_rush:
					_notify("Wave %02d cleared    •    Build until you’re ready" % event.wave)
				else:
					_notify("Wave %02d cleared    +%d credits" % [event.wave, event.amount])
			"victory", "defeat":
				if game is Skirmish:
					controls.reset()
				orders.cancel()
				_pages.clear()
				hud.menu = game.phase


func _open(page: String) -> void:
	controls.reset()
	if orders is Commands and orders.view.aim == "fire_silo":
		orders.disarm()
	orders.view.marquee = Rect2()
	_pages.append(hud.menu)
	hud.menu = page
	if page in ["save", "load"]:
		_refresh_slots()
	if page == "survey":
		maps.discover()
		hud.survey.seed = randi()
		hud.survey.angle = 0.0
		hud.survey.skirmish = hud.at_title or game is Skirmish
		if game is Skirmish:
			hud.survey.change_size(game.config.rival_size)
		hud.survey.no_rush = hud.survey.skirmish or game.no_rush
		_preview_map(_live_map)
	if page == "extensions":
		hud.pack_page = 0
		extensions.discover()


# Keep the complete catalog for Skirmish and saved games. Both wave modes
# browse only the land maps, including after a local map is imported.
func _survey_maps() -> Array[Dictionary]:
	if hud.survey.skirmish:
		return maps.items
	return maps.items.filter(func(item): return not item.has("sea"))


func _map_number() -> void:
	var choices := _survey_maps()
	hud.survey.count = choices.size()
	hud.survey.index = choices.find_custom(func(entry): return entry.digest == Terrain.current.digest)


func _preview_map(item: Dictionary) -> void:
	Terrain.use_map(item)
	hud.survey.reset(hud.size)
	_map_number()


func _change_mode(mode: String) -> void:
	hud.survey.change_mode(mode)
	if Terrain.coastal and not hud.survey.skirmish:
		var choices := _survey_maps()
		_preview_map(choices.front() if choices else Maps.default_map())
	else:
		_map_number()


func _pick_map() -> void:
	if not _picker:
		_picker = FileDialog.new()
		_picker.title = "Import Ironvale map"
		_picker.access = FileDialog.ACCESS_FILESYSTEM
		_picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_picker.filters = PackedStringArray(["*.json ; Ironvale maps"])
		_picker.exclusive = true
		_picker.file_selected.connect(_import_map)
		add_child(_picker)
	_picker.popup_centered_ratio(0.75)


func _import_map(path: String) -> void:
	if hud.menu != "survey":
		return
	var result := maps.install(path)
	if not result.is_empty():
		hud.survey.message = result
		return
	var item := maps.find(maps.installed_id)
	if hud.survey.skirmish or not item.has("sea"):
		_preview_map(item)


func map_point(at: Vector2) -> Vector2:
	var fraction := (at - hud.map_rect.position) / hud.map_rect.size
	return fraction.clamp(Vector2.ZERO, Vector2.ONE) * Terrain.WORLD


func action(key: String) -> void:
	if _warming or key == "" or key == "block":
		return
	modules.dispatch("cue", {"name": "select"})
	if key.begins_with("rival_size/") and hud.menu == "survey":
		hud.survey.change_size(key.get_slice("/", 1))
		return
	if hud.console and hud.menu == "help" and key.begins_with("manual/"):
		hud.console.act(key)
		return
	if hud.console and hud.menu in ["", "directives"]:
		if key in ["auto/plan", "auto/rally", "auto/watch_at"] and hud.menu == "directives":
			_resume_play()
		if orders.action(key, hud.console):
			return
	match key:
		"directives":
			if (hud.console or game.no_rush) and hud.menu == "":
				if orders.view.planning or orders.view.rallying:
					orders.cancel()
				_open("directives")
		"auto/plan", "auto/rally":
			if game.no_rush and hud.menu in ["", "directives"]:
				if hud.menu == "directives":
					_resume_play()
				if key == "auto/plan":
					orders.plan_mode()
				else:
					orders.rally_mode()
		"pause", "restart", "help", "extensions", "survey", "audio", "credits": _open(key)
		"map_prev", "map_next":
			var choices := _survey_maps()
			if not choices.is_empty():
				var step := 1 if key == "map_next" else -1
				_preview_map(choices[posmod(hud.survey.index + step, choices.size())])
		"map_import": _pick_map()
		"map_start": hud.survey.next_site()
		"site": hud.survey.choose(hud.pointer)
		"skirmish", "no_rush", "classic": _change_mode(key)
		"outpost": _start(Mission.IDLE, hud.survey.no_rush, hud.survey.skirmish)
		"deploy":
			if hud.survey.ready():
				_start(hud.survey.site, hud.survey.no_rush, hud.survey.skirmish, hud.survey.angle)
		"back":
			if hud.menu == "survey":
				Terrain.use_map(_live_map)
			if not _pages.is_empty():
				hud.menu = _pages.pop_back()
		"new":
			if game is Skirmish:
				hud.survey.seed = randi()
				hud.survey.change_size(game.config.rival_size)
				_start(Mission.IDLE if game.config.outpost else camera.headquarters, true, true, game.config.get("turn", 0.0))
			else:
				_start(Mission.IDLE, game.no_rush)
		"save", "load": _open(key)
		"continue":
			_open("load")
			var latest := -1
			for item: Dictionary in hud.slots:
				if item.valid and item.saved_usec > latest:
					hud.chosen_slot = item.slot
					latest = item.saved_usec
			if latest >= 0:
				_load_game()
		"overwrite_ok": _save_game()
		"restore_ok": _load_game()
		"title": _open("leave")
		"leave_ok": _main_menu()
		"quit":
			if hud.at_title:
				get_tree().quit()
			else:
				_open("exit")
		"exit_ok": get_tree().quit()
		"frame_rate", "camera_shake":
			if key == "frame_rate":
				hud.smooth = not hud.smooth
			else:
				hud.camera_shake = not hud.camera_shake
				Wear.still = not hud.camera_shake
			hud.display_saved = _save_display()
		"speed": hud.speed = hud.speed % 3 + 1
		"mute":
			hud.muted = not hud.muted
			modules.dispatch("mute", {"muted": hud.muted})
		"home": camera.home()
		"in", "out": camera.zoom_by(1.22 if key == "in" else 1 / 1.22, camera.anchor())
		"prev", "next":
			hud.switch_page(hud.page + (1 if key == "next" else -1))
		"primary": orders.primary()
		"tank": orders.tank()
		"army": orders.select_army()
		"city", "defense": hud.switch_page(0 if key == "city" else 1)
		"works": orders.factory()
		"inspect": orders.inspect()
		"refit": orders.refit()
		"cancel_job": orders.produce("")
		"economy": _open("economy")
		"upgrade", "sell": orders.alter(key == "sell")
		"cancel": orders.cancel()
		"folder":
			var folder := extensions.folder()
			if not folder.is_empty() and OS.shell_open(folder) != OK:
				extensions.errors.append("Open the extensions folder manually at " + folder)
		"rescan":
			extensions.discover()
			hud.pack_page = 0
		"pack_prev": hud.pack_page -= 1
		"pack_next": hud.pack_page += 1
		_:
			if key.begins_with("slot/") and hud.menu in ["save", "load"]:
				_choose_slot(key.trim_prefix("slot/").to_int())
			elif key.begins_with("auto/") and hud.menu == "directives" and game.no_rush:
				var issue: String = game.directives.change(key)
				if not issue.is_empty():
					_notify(issue, true)
			elif key.begins_with("volume/") and hud.menu == "audio":
				loudness.set_step(key.get_slice("/", 1), key.get_slice("/", 2).to_int())
				modules.dispatch("volume", hud.volumes)
			elif key.begins_with("train/"):
				orders.produce(key.trim_prefix("train/"))
			elif key.begins_with("build/"):
				orders.choose(key.trim_prefix("build/"))
			elif hud.marker_positions.has(key):
				camera.focus(hud.marker_positions[key])
			elif key.begins_with("toggle/"):
				for pack in extensions.packs:
					if pack.id == key.trim_prefix("toggle/"):
						extensions.set_enabled(pack.id, not pack.enabled)
						break



func _resume_play() -> void:
	_pages.clear()
	hud.menu = ""


func _refresh_slots() -> void:
	hud.slots = cities.list_slots(extensions.structures(), extensions.packs)
	hud.has_save = hud.slots.any(func(item): return item.valid)
	hud.save_error = ""


func _choose_slot(index: int) -> void:
	if index < 0 or index >= hud.slots.size():
		return
	hud.chosen_slot = index
	var item := hud.slots[index]
	if hud.menu == "save":
		if item.occupied or cities.exists(index):
			_open("overwrite")
		else:
			_save_game()
	elif item.valid:
		if hud.at_title:
			_load_game()
		else:
			_open("restore")


func _progress() -> String:
	if game is Skirmish:
		return "Skirmish · Ceasefire" if game.phase == "prep" else "Skirmish · At war"
	return "Wave %02d" % game.wave


func _save_game() -> void:
	var panel: Dictionary = orders.panel(hud.console) if game is Skirmish else {}
	if game is Skirmish:
		panel.witnessed = hud.console.tolls(game.rival.id)
	if cities.save(game, hud.chosen_slot, panel):
		_resume_play()
		_notify("Game saved    •    Slot %d    •    %s" % [hud.chosen_slot + 1, _progress()])
	else:
		_slot_error()


func _commander(_match, _side) -> Commander:
	return Commander.new()


func _load_game() -> void:
	var restored := cities.resume_match(extensions.structures(), maps, hud.chosen_slot, _commander, extensions.packs)
	if restored:
		_activate(restored)
		if restored is Skirmish:
			hud.console.restore_tolls(cities.resumed_panel)
			orders.restore_panel(cities.resumed_panel, hud.console)
		_notify("Game loaded    •    Slot %d    •    %s" % [hud.chosen_slot + 1, _progress()])
	else:
		_slot_error()


func _slot_error() -> void:
	if hud.menu in ["restore", "overwrite"]:
		hud.menu = _pages.pop_back()
	_refresh_slots()
	hud.save_error = cities.message
