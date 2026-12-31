extends Node
## Composition root. A new battle takes a snapshot of each enabled pack.
const Extensions = preload("res://kernel/extensions.gd")
const Modules = preload("res://kernel/modules.gd")
const Mission = preload("res://game/mission.gd")
const Terrain = preload("res://game/terrain.gd")
const Battlefield = preload("res://client/world/battlefield.gd")
const Camera = preload("res://client/input/camera.gd")
const Orders = preload("res://client/input/orders.gd")
const Controls = preload("res://client/input/controls.gd")
const Hud = preload("res://client/ui/hud.gd")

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


func _start(site := Mission.IDLE) -> void:
	var next := Mission.new(extensions.structures(), site)
	if next.deployment_error != "":
		hud.survey.message = next.deployment_error
		return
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
		controls.reset()
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready():
		hud.pointer = Mission.IDLE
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
	var sim_dt := elapsed * (hud.speed if game.phase == "combat" else 1)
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
			"capture": _notify("Lookout secured    •    Permanent radar coverage")
			"pickup": _notify("Supply cache recovered    +%d credits" % event.amount)
			"breach": _notify("Headquarters hit    −%d HP" % event.amount, true)
			"clear":
				orders.cancel()
				_notify("Wave %02d cleared    +%d credits" % [event.wave, event.amount])
			"victory", "defeat":
				orders.cancel()
				_pages.clear()
				hud.menu = game.phase


func _open(page: String) -> void:
	controls.reset()
	_pages.append(hud.menu)
	hud.menu = page
	if page == "survey":
		hud.survey.reset(hud.size)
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
		"deploy":
			if hud.survey.ready():
				_start(hud.survey.site)
		"back":
			if not _pages.is_empty():
				hud.menu = _pages.pop_back()
		"new": _start()
		"quit": get_tree().quit()
		"speed": hud.speed = hud.speed % 3 + 1
		"mute":
			hud.muted = not hud.muted
			modules.dispatch("mute", {"muted": hud.muted})
		"home": camera.home()
		"in", "out": camera.zoom_by(1.22 if key == "in" else 1 / 1.22, camera.anchor())
		"prev", "next":
			var pages := maxi(1, ceili(float(hud.kinds.size()) / Hud.PER_PAGE))
			hud.page = posmod(hud.page + (1 if key == "next" else -1), pages)
			hud.prepare_page()
		"primary": orders.primary()
		"tank": orders.tank()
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
			if key.begins_with("build/"):
				orders.choose(key.trim_prefix("build/"))
			elif hud.marker_positions.has(key):
				camera.focus(hud.marker_positions[key])
			elif key.begins_with("toggle/"):
				for pack in extensions.packs:
					if pack.id == key.trim_prefix("toggle/"):
						extensions.set_enabled(pack.id, not pack.enabled)
						break
