extends Node
## Composition root. A new battle takes a snapshot of each enabled pack.
const CityStore = preload("res://app/city_store.gd")
const Extensions = preload("res://kernel/extensions.gd")
const Modules = preload("res://kernel/modules.gd")
const Mission = preload("res://game/mission.gd")
const Terrain = preload("res://game/terrain.gd")
const Battlefield = preload("res://client/world/battlefield.gd")
const Camera = preload("res://client/input/camera.gd")
const Orders = preload("res://client/input/orders.gd")
const Controls = preload("res://client/input/controls.gd")
const Hud = preload("res://client/ui/hud.gd")

var cities := CityStore.new()
var extensions := Extensions.new()
var modules := Modules.new()
var hud := Hud.new()
var controls := Controls.new()
var camera: Camera
var orders: Orders
var game: Mission
var world: Battlefield
var _pages: Array[String] = []


func _ready() -> void:
	modules.setup(self)
	for error in modules.errors:
		push_warning(error)
	add_child(hud)
	hud.sound_available = get_tree().has_group("ironvale_audio")
	extensions.discover()
	_start()


func _start(site := Mission.IDLE, no_rush := true) -> void:
	var next := Mission.new(extensions.structures(), site, no_rush)
	if next.deployment_error != "":
		hud.survey.message = next.deployment_error
		return
	_activate(next)


func _activate(next: Mission) -> void:
	if world:
		world.free()
	game = next
	camera = Camera.new()
	camera.headquarters = game.buildings[0].pos
	camera.center = camera.headquarters
	camera.advance(0, get_viewport().get_visible_rect().size, Vector2.ZERO)
	orders = Orders.new(game, camera)
	orders.message.connect(_notify)
	world = Battlefield.new()
	add_child(world)
	move_child(world, 0)
	world.setup(game, camera)
	hud.size = camera.size
	hud.setup(game, orders, camera, extensions)
	hud.has_save = cities.exists()
	controls.reset()
	_pages.clear()
	modules.dispatch("start", {"wave": game.wave})


func _exit_tree() -> void:
	modules.shutdown()


func _notify(text: String, bad := false) -> void:
	hud.notify(text, bad)
	if bad:
		modules.dispatch("cue", {"name": "error"})


func _input(event: InputEvent) -> void:
	controls.handle(event, self)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_EXIT and is_node_ready():
		hud.pointer = Mission.IDLE
		orders.view.marquee = Rect2()
		controls.reset()
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready():
		hud.pointer = Mission.IDLE
		orders.view.marquee = Rect2()
		controls.reset()
		if hud.menu == "" and game.phase == "combat":
			_open("pause")


func _process(dt: float) -> void:
	var size := get_viewport().get_visible_rect().size
	var active := hud.menu.is_empty()
	var elapsed := minf(dt, 0.1) if active else 0.0
	camera.advance(elapsed, size, controls.direction(hud.pointer, camera) if active else Vector2.ZERO)
	hud.size = size
	hud.alert_time = maxf(0, hud.alert_time - elapsed)
	var field := active and hud.hit(hud.pointer).is_empty()
	orders.track(camera.to_world(hud.pointer) if field else Mission.IDLE)
	var sim_dt := elapsed * (hud.speed if game.phase == "combat" or game.no_rush else 1)
	if active:
		game.update(sim_dt)
	var events := game.events.duplicate()
	game.events.clear()
	if not events.is_empty():
		_report(events)
		modules.dispatch("combat", {"events": events})
	if hud.menu == "survey":
		hud.survey.update(size, hud.pointer)
		world.survey(hud.survey)
	else:
		world.present(orders.view, events, sim_dt)
	hud.fog_texture = world.shroud.texture
	hud.queue_redraw()


func _report(events: Array) -> void:
	for event in events:
		match event.type:
			"blocked": _notify("Factory exit blocked    •    Move vehicles away from the doors", true)
			"capture": _notify("Lookout secured    •    Permanent radar coverage")
			"pickup": _notify("Supply cache recovered    +%d credits" % event.amount)
			"breach": _notify("Headquarters hit    −%d HP" % event.amount, true)
			"clear":
				orders.cancel()
				if game.no_rush:
					_notify("Wave %02d cleared    •    Build until you’re ready" % event.wave)
				else:
					_notify("Wave %02d cleared    +%d credits" % [event.wave, event.amount])
			"victory", "defeat":
				orders.cancel()
				_pages.clear()
				hud.menu = game.phase


func _open(page: String) -> void:
	controls.reset()
	orders.view.marquee = Rect2()
	_pages.append(hud.menu)
	hud.menu = page
	if page == "survey":
		hud.survey.reset(hud.size)
		hud.survey.no_rush = game.no_rush
	if page == "extensions":
		hud.pack_page = 0
		extensions.discover()


func map_point(at: Vector2) -> Vector2:
	var fraction := (at - hud.map_rect.position) / hud.map_rect.size
	return fraction.clamp(Vector2.ZERO, Vector2.ONE) * Terrain.WORLD


func action(key: String) -> void:
	if key == "" or key == "block":
		return
	modules.dispatch("cue", {"name": "select"})
	match key:
		"pause", "restart", "help", "extensions", "survey": _open(key)
		"site": hud.survey.choose(hud.pointer)
		"no_rush", "classic": hud.survey.no_rush = key == "no_rush"
		"outpost": _start(Mission.IDLE, hud.survey.no_rush)
		"deploy":
			if hud.survey.ready():
				_start(hud.survey.site, hud.survey.no_rush)
		"back":
			if not _pages.is_empty():
				hud.menu = _pages.pop_back()
		"new": _start(Mission.IDLE, game.no_rush)
		"save":
			if cities.exists():
				_open("overwrite")
			else:
				_save_city()
		"overwrite_ok": _save_city()
		"load": _open("restore")
		"restore_ok":
			var restored: Mission = cities.resume(extensions.structures())
			if restored:
				_activate(restored)
				_notify("City restored    •    Wave %02d" % game.wave)
			else:
				_resume_play()
				_notify("Could not load this city. Check enabled extensions and save version.", true)
		"quit": get_tree().quit()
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
			if key.begins_with("train/"):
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


func _save_city() -> void:
	var saved := cities.save(game)
	hud.has_save = cities.exists()
	_resume_play()
	_notify("City saved    •    Wave %02d" % game.wave if saved else "Could not save city", not saved)
