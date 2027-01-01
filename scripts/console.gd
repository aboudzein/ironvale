extends SceneTree
## Photograph the Skirmish console in any state, over a real match or the
## stand-in the tests use. Like gallery.gd it needs a display, and Xvfb works.
##
##   xvfb-run -a -s "-screen 0 1600x900x24" godot --fixed-fps 30 --path native \
##     --resolution 1600x900 --script "$PWD/scripts/console.gd" -- \
##     --detail=high scene=match select=barracks out=/tmp/barracks.png
##
##   scene    match, a real base under attack in the real battlefield, or a scene
##            of the stand-in: opening, base, blackout, poor, signals with hackers
##            on both sides, a Lab and a Terminal
##   later    1 adds the buildings and units planned after 0.12, stand-in only
##   tab      city, military or defense      page    page of that tab
##   select   kind of the building or unit to select, `army` for every unit
##   placing  kind in hand                   menu    directives, economy, help, pause, won, survey
##   hover    key under the pointer, for example build/depot
const Hud = preload("res://client/ui/hud.gd")
const Camera = preload("res://client/input/camera.gd")
const Commands = preload("res://client/skirmish/commands.gd")
const Field = preload("res://client/skirmish/field.gd")
const Rulebook = preload("res://client/skirmish/console/rulebook.gd")
const Stage = preload("res://tests/support/stage.gd")
const StandIn = preload("res://tests/support/skirmish_stand_in.gd")
const Terrain = preload("res://game/terrain.gd")
const STEP := 1.0 / 30.0
const MAP := "highland-reach"
var _options := {"scene": "match", "later": "0", "tab": "city", "page": "1", "select": "", "placing": "", "menu": "", "hover": "", "out": "user://console.png"}


class Packs extends RefCounted:
	var packs := []
	var errors := []
	func structures() -> Dictionary: return {}
	func tips() -> Array: return []


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		var pair := argument.split("=", true, 1)
		if pair.size() == 2 and not pair[0].begins_with("--"):
			_options[pair[0]] = pair[1]
	_shoot.call_deferred()


func _shoot() -> void:
	var game
	var field: Field
	var camera := Camera.new()
	camera.size = root.get_visible_rect().size
	if _options.scene == "match":
		var stage := Stage.new(MAP, Vector2(2140, 1450))
		_base(stage)
		game = stage.game
		camera.center = stage.middle
		field = Field.new()
		root.add_child(field)
		field.setup(game, camera)
	else:
		Terrain.use_map(Terrain.decode(load("res://maps/%s.json" % MAP).data))
		camera.center = Terrain.START[0]
		RenderingServer.set_default_clear_color(Color("30351e"))
		game = StandIn.new(_options.scene, _options.later == "1")
		Rulebook.structures = game.book
		Rulebook.units = game.roster
	var orders := Commands.new(game, camera)
	var hud := Hud.new()
	root.add_child(hud)
	hud.sound_available = true
	hud.size = camera.size
	hud.setup(game, orders, camera, Packs.new())
	hud.console.hear(game.events)
	# The land is slow to draw in software, and only the last frames are seen.
	root.disable_3d = true
	for i in 150 if field else 20:
		game.update(STEP)
		hud.console.hear(game.events)
		if field:
			field.present(orders.view, game.events.duplicate(), STEP)
			hud.fog_texture = field.shroud.texture
		game.events.clear()
		hud.queue_redraw()
		if i % 6 == 0:
			await process_frame
	_arrange(hud, orders, game)
	# Portraits arrive a few at a time, and a hint needs the frame before it.
	for i in 40:
		if i == 36:
			root.disable_3d = false
			for region in hud.regions:
				if region[1] == _options.hover:
					hud.pointer = region[0].get_center()
		if field:
			field.present(orders.view, [], 0.0)
		hud.queue_redraw()
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_options.out)
	print("Saved ", _options.out)
	hud.free()
	if field:
		field.free()
	await process_frame
	quit()


func _arrange(hud: Hud, orders: Commands, game) -> void:
	hud.console.open(_options.tab, _options.page.to_int() - 1)
	orders.view.placing = _options.placing
	var units: Array = game.units.filter(func(u): return u.owner == "player" and not u.inside)
	if _options.select == "army":
		orders.view.army = units.map(func(u): return u.id)
	elif _options.select != "":
		for b in game.structures:
			if b.owner == "player" and b.kind == _options.select:
				orders.view.sites = [b.id]
		for u in units:
			if u.kind == _options.select:
				orders.view.army = [u.id]
	orders.view.selected = orders.view.sites + orders.view.army
	hud.menu = _options.menu
	if hud.menu == "survey":
		hud.survey.reset(hud.size)
		hud.survey.change_mode("skirmish")


## A base in the middle of a war, with something of everything going on.
func _base(stage: Stage) -> void:
	for row in [["hq", 0, 0, 2], ["power", 265, -130, 2], ["power", 430, -110, 2], ["refinery", 300, 110, 2], ["district", 30, -230, 2],
		["district", 215, -290, 1], ["yard", -250, 130, 1], ["depot", -235, 320, 1], ["radar", -195, -185, 1], ["shield", -340, -60, 1],
		["cannon", -470, 130, 1], ["gatling", -480, -70, 1], ["bunker", -450, -220, 2], ["tesla", -430, 290, 1]]:
		stage.put("player", row[0], row[1], row[2], row[3])
	stage.put("player", "factory", -40, 275, 2, {"queue": ["tank", "tank", "scout"], "progress": [0.35]})
	stage.put("player", "barracks", 190, 295, 3, {"queue": ["rifle", "engineer", "rocket", "rifle"], "progress": [0.1, 0.5]})
	stage.site("player", "missile", -330, -330, 0.3)
	stage.site("player", "power", 480, 60, 0.55)
	stage.hurt(stage.game.player.buildings[10], 0.4)
	for i in 9:
		stage.unit("player", ["vanguard", "tank", "tank", "rifle", "rocket", "engineer", "scout", "tank", "rifle"][i], -600 + (i % 3) * 62, -120 + i / 3 * 85)
	stage.put("rival", "hq", 6900, 250)
	stage.put("rival", "power", 7150, 420)
	for i in 5:
		stage.unit("rival", ["tank", "tank", "rifle", "scout", "tank"][i], -960 - i * 20, -170 + i * 90)
	stage.game.player.credits = 4820
	stage.game.player.alloy = 64
	stage.open(true)
