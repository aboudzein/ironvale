extends SceneTree
## Photograph the Skirmish console in any state, over a real match or the
## stand-in the tests use. Like gallery.gd it needs a display, and Xvfb works.
##
##   xvfb-run -a -s "-screen 0 1600x900x24" godot --fixed-fps 30 --path native \
##     --resolution 1600x900 --script "$PWD/scripts/console.gd" -- \
##     --detail=high scene=match select=barracks out=/tmp/barracks.png
##
##   scene    match, a real base under attack in the real battlefield, wires, the
##            same with hackers, a Lab and a Terminal on both sides, wings, the same
##            with an Airfield and anti-air, harbor, a base at Kestrel Sound with
##            ships of every kind, doom, the same with strategic weapons on both
##            sides, or a scene of the stand-in: opening, base, blackout, poor,
##            signals with hackers at work, air, sea, arsenal
##   later    1 gives the base some of every building, stand-in only
##   clock    seconds until the own missile is ready, in doom. Theirs takes 20 longer
##   aim      scan, fire_silo or protect, with `zero` as x,y of a pinned missile
##   fire     1 launches a missile at the base, in doom
##   tab      city, military, defense or one of their groups: train, support, ground,
##            air, sea, protect              page    page of that group
##   select   kind of the building or unit to select, `army` for every unit
##   placing  kind in hand                   menu    directives, economy, help, pause, won, survey
##   hover    key under the pointer, for example build/depot
##   frames   how long a real scene runs before the picture, 30 to a second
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
var _options := {"scene": "match", "later": "0", "tab": "city", "page": "1", "select": "", "placing": "", "menu": "", "hover": "", "frames": "150", "clock": "96", "aim": "", "zero": "", "fire": "0", "out": "user://console.png"}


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
	if _options.scene in ["match", "wires", "wings", "harbor", "doom"]:
		var stage := Stage.new(MAP, Vector2(2140, 1450)) if _options.scene != "harbor" else Stage.new("kestrel-sound", Vector2(5900, 1777))
		_base(stage)
		game = stage.game
		if _options.scene == "wires":
			_wires(stage)
		elif _options.scene == "wings":
			_wings(stage)
		elif _options.scene == "doom":
			_doom(stage)
		elif _options.scene == "harbor":
			_harbor(stage)
		camera.center = stage.middle if _options.scene != "harbor" else Terrain.shore(Vector2(6550, 1777)).pos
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
	for i in int(_options.frames) if field else 20:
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
	orders.view.aim = _options.aim
	if _options.zero != "":
		orders.view.zero = Vector2(_options.zero.get_slice(",", 0).to_float(), _options.zero.get_slice(",", 1).to_float())
	hud.menu = _options.menu
	if hud.menu == "survey":
		hud.survey.reset(hud.size)
		hud.survey.change_mode("skirmish")


## Everybody hacks everybody. The Union's outpost stands within reach.
func _wires(stage: Stage) -> void:
	var game = stage.game
	for row in [["bureau", -60, -420, 3], ["lab", 480, 250, 2], ["freight", -420, 480, 2], ["veil", 120, 130, 1], ["power", 640, -60, 3], ["power", 650, 130, 3], ["district", 400, -330, 2]]:
		stage.put("player", row[0], row[1], row[2], row[3])
	for row in [["factory", 1500, -250, 2], ["power", 1700, -100, 1], ["power", 1700, 90, 2], ["refinery", 1500, 260, 1], ["bureau", 1750, 300, 2], ["cannon", 1200, 0, 1], ["district", 1650, -400, 2]]:
		stage.put("rival", row[0], row[1], row[2], row[3])
	stage.open(true)
	# Trade needs a known way to the edge of the map.
	stage.explore("player")
	for s in game.sides:
		for b in game.enemy(s.id).buildings:
			s.scouted[b.id] = b.duplicate(true)
	var find := func(owner: String, kind: String) -> Dictionary:
		return game.side(owner).buildings.filter(func(b): return b.kind == kind and b.ready).back()
	var order := func(owner: String, op: String, kind: String) -> void:
		var s = game.side(owner)
		game.Hack.create(game, s, find.call(owner, "bureau").id, 0)
		var target: int = find.call(game.enemy(owner).id, kind).id if kind != "" else 0
		var refused: String = s.hack(s.hackers.back().id, op, target)
		if refused != "":
			print(op, ": ", refused)
	find.call("rival", "factory").merge({"queue": ["tank", "siege", "tank"], "progress": [0.2]}, true)
	order.call("player", "investigate", "factory")
	order.call("player", "blackout", "power")
	order.call("rival", "blackout", "power")
	order.call("rival", "takeover", "cannon")
	game.player.researched = ["armor"]
	find.call("player", "lab").finished = ["armor"]
	game.player.research(find.call("player", "lab").id, "ghost")
	game.player.trade(find.call("player", "freight").id, "sell")


## A yard with a hull on its slip and two ships at the quay, a rig, and a fleet.
func _harbor(stage: Stage) -> void:
	var game = stage.game
	var edge: Dictionary = Terrain.shore(Vector2(6550, 1777))
	var yard: Dictionary = game.structure(game.player, "shipyard", edge.pos, edge.normal.angle())
	for level in [2, 3]:
		yard.raising = level
		game.finish_site(yard)
	var deposit: Vector2 = Terrain.DEPOSITS[0]
	for at in Terrain.DEPOSITS:
		if at.distance_to(edge.pos) < deposit.distance_to(edge.pos):
			deposit = at
	game.structure(game.player, "offshore", deposit)
	stage.put("player", "district", 400, -330, 3)
	stage.put("player", "district", 560, -330, 3)
	var out := func(kind: String, far: float, aside: float, more := {}) -> Dictionary:
		var u: Dictionary = game.spawn(game.player, kind, edge.pos + edge.normal * far + edge.normal.orthogonal() * aside, edge.normal.angle())
		u.merge(more, true)
		return u
	out.call("submarine", 420, -260)
	out.call("frigate", 460, 40)
	var craft: Dictionary = out.call("lander", 400, 300)
	for kind in ["rifle", "rocket", "tank"]:
		var u: Dictionary = game.spawn(game.player, kind, craft.pos)
		u.inside = craft.id
		craft.aboard.append(u.id)
	var hurt := range(2).map(func(i): return out.call("boat", 300, 420 + i * 120, {"hp": 120}).id)
	stage.put("player", "power", 560, -120, 3)
	stage.open(true)
	for id in hurt:
		var refused: String = game.player.repair(id)
		if refused != "":
			print("Repair: ", refused)
	yard.merge({"queue": ["submarine", "boat"], "progress": [0.4]}, true)


## Jets on their pads and at work, a Gunship, a drone, and one jet too many.
func _wings(stage: Stage) -> void:
	var game = stage.game
	for row in [["power", 640, -60, 3], ["power", 650, 130, 3], ["skyguard", 120, 130, 2], ["flak", -600, 60, 2], ["district", 400, -330, 3]]:
		stage.put("player", row[0], row[1], row[2], row[3])
	var home := stage.put("player", "airfield", -60, -430, 3)
	for row in [["factory", 1500, -250, 2], ["power", 1700, -100, 1], ["cannon", 1200, 0, 1]]:
		stage.put("rival", row[0], row[1], row[2], row[3])
	stage.based(home, "jet", 0)
	stage.based(home, "jet", 1, Vector2.INF, {"arms": 0.0, "cooldown": 11.0})
	var ship := stage.based(home, "gunship", 2, Vector2(500, -100), {"arms": 0.7})
	var drone := stage.based(home, "drone", 3, Vector2(200, 250))
	var lost := stage.craft("player", "jet", -300, -250)
	stage.open(true)
	for b in game.rival.buildings:
		game.player.scouted[b.id] = b.duplicate(true)
	game.player.attack([ship.id], game.rival.buildings.back().id)
	game.player.patrol([drone.id], stage.middle + Vector2(-300, 250), stage.middle + Vector2(500, 250))
	game.player.train(home.id, "jet")
	game.player.train(home.id, "drone")
	game.Pads.orphan(game, game.player, lost, home.pos)
	game.player.mark(game.rival.buildings[1].id)
	game.player.mark(game.rival.buildings[2].id)


## The third tier on both sides, a clock on each, and if asked for a missile on its way
## to the Housing while the own shield stands over the Command Center.
func _doom(stage: Stage) -> void:
	var game = stage.game
	for row in [["power", 640, -60, 3], ["power", 650, 130, 3], ["lab", 480, 250, 2], ["district", 400, -330, 3], ["reactor", -720, 420, 2], ["satellite", -60, -470, 2],
		["silo", 200, -560, 2], ["bastion", -330, -480, 1], ["interceptor", 60, 130, 2]]:
		stage.put("player", row[0], row[1], row[2], row[3])
	for row in [["lab", 6700, 120, 2], ["power", 7200, 200, 3], ["power", 7200, 20, 3], ["satellite", 6750, 500, 1], ["silo", 6950, 620, 3]]:
		stage.put("rival", row[0], row[1], row[2], row[3])
	stage.open(true)
	var find := func(owner: String, kind: String) -> Dictionary:
		return game.side(owner).buildings.filter(func(b): return b.kind == kind).back()
	find.call("player", "silo").clock = int(_options.clock) * 60
	find.call("rival", "silo").clock = (int(_options.clock) + 20) * 60
	find.call("player", "interceptor").merge({"rounds": 2, "cooldown": 9.0}, true)
	if _options.fire == "1":
		var theirs: Dictionary = find.call("rival", "silo")
		theirs.clock = 0
		for refused in [game.rival.fire_silo(theirs.id, find.call("player", "district").pos), game.player.protect(find.call("player", "bastion").id, game.find(game.player.hq).pos),
				game.player.scan(find.call("player", "satellite").id, game.find(game.rival.hq).pos)]:
			if refused != "":
				print("Doom: ", refused)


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
