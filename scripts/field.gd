extends SceneTree
## Photograph the Skirmish field in situations that take a while to reach in play.
## Like gallery.gd it needs a display, and Xvfb works.
##
##   xvfb-run -a -s "-screen 0 1600x900x24" godot --fixed-fps 30 --path native \
##     --resolution 1600x900 --script "$PWD/scripts/field.gd" -- \
##     --detail=high scene=base out=/tmp/base.png
##
##   scene   one of the functions at the end of this file
##   zoom    a list of views, for example 0.97,0.6,2.6
##   run     seconds to play before the picture       frames  pictures to take, `gap` thirtieths of a second apart
##   yaw     camera turns of 45 degrees               at      x,y offset of the view in map units
##   map     a bundled map id                         stats   1 prints the cost of a frame
const Camera = preload("res://client/input/camera.gd")
const Field = preload("res://client/skirmish/field.gd")
const Marks = preload("res://client/skirmish/marks.gd")
const Stage = preload("res://tests/support/stage.gd")
const Terrain = preload("res://game/terrain.gd")
const STEP := 1.0 / 30.0
## Level ground with room for a whole base and ore beside it.
const OPEN := {"highland-reach": Vector2(2140, 1450)}
var _options := {"scene": "base", "zoom": "0.97", "run": "1.0", "frames": "1", "gap": "6", "yaw": "0", "at": "0,0",
	"map": "highland-reach", "stats": "0", "out": "user://field.png"}
var _stage: Stage
var _view := {}
# Things that happen during the run, as [seconds, what].
var _cues := []
var _played := 0.0


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		var pair := argument.split("=", true, 1)
		if pair.size() == 2 and not pair[0].begins_with("--"):
			_options[pair[0]] = pair[1]
	_shoot.call_deferred()


func _shoot() -> void:
	_stage = Stage.new(_options.map, OPEN.get(_options.map, Vector2.INF))
	_view = Marks.blank()
	call(_options.scene)
	var camera := Camera.new()
	camera.size = root.get_visible_rect().size
	var offset: PackedStringArray = _options.at.split(",")
	camera.center = _stage.middle + Vector2(offset[0].to_float(), offset[1].to_float())
	camera.yaw = _options.yaw.to_float() * PI / 4.0
	var zooms: PackedStringArray = _options.zoom.split(",")
	camera.zoom = zooms[0].to_float()
	var field := Field.new()
	root.add_child(field)
	field.setup(_stage.game, camera)
	for i in roundi(_options.run.to_float() / STEP):
		_step(field)
		if i % 15 == 0:
			await process_frame
	for i in _options.frames.to_int():
		for k in zooms.size():
			camera.zoom = zooms[k].to_float()
			field.present(_view, [], 0.0)
			await process_frame
			await process_frame
			await RenderingServer.frame_post_draw
			var path: String = _options.out.get_basename() + ("-z%d" % k if zooms.size() > 1 else "") + ("-%d" % i if i else "") + ".png"
			root.get_texture().get_image().save_png(path)
			print("Saved ", path)
			if _options.stats == "1":
				_cost(field, zooms[k])
		for k in _options.gap.to_int():
			_step(field)
	field.free()
	await process_frame
	quit()


func _step(field: Node3D) -> void:
	_played += STEP
	while not _cues.is_empty() and _played >= _cues[0][0]:
		_cues.pop_front()[1].call()
	_stage.game.update(STEP)
	var events := _stage.game.events.duplicate()
	_stage.game.events.clear()
	field.present(_view, events, STEP)


func _cost(field: Node3D, zoom: String) -> void:
	var spent := 0
	for i in 30:
		_stage.game.update(STEP)
		var events: Array = _stage.game.events.duplicate()
		_stage.game.events.clear()
		var start := Time.get_ticks_usec()
		field.present(_view, events, STEP)
		spent += Time.get_ticks_usec() - start
	print("zoom %s: %d draw calls, %d triangles, %d nodes, %.2f ms of script a frame" % [zoom,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		field.find_children("*", "", true, false).size(), spent / 30000.0])


# Scenes -----------------------------------------------------------------------

## The outpost every match starts with, and the first few purchases.
func young() -> void:
	_stage.put("player", "hq", 0, 0)
	_stage.put("player", "power", 265, -130)
	_stage.put("player", "refinery", 300, 120)
	_stage.put("player", "cannon", -250, -150)
	_stage.put("player", "tesla", -215, 150)
	_stage.put("player", "district", 30, -245)
	_stage.site("player", "barracks", 20, 250, 0.45)
	_stage.unit("player", "vanguard", -330, 20)
	_stage.unit("player", "rifle", -130, 260)
	_stage.unit("player", "scout", 130, 330)
	_stage.open()


## A working base of twenty buildings with a small garrison.
func base() -> void:
	_city("player")
	for i in 5:
		_stage.unit("player", ["tank", "tank", "scout", "siege", "tank"][i], -600 + i * 12, -160 + i * 95)
	for i in 4:
		_stage.unit("player", ["rifle", "rocket", "engineer", "rifle"][i], -100 + i * 75, 410)
	_stage.open()


func _city(owner: String) -> void:
	_stage.put(owner, "hq", 0, 0, 2)
	_stage.put(owner, "power", 265, -130, 3)
	_stage.put(owner, "power", 420, -110, 3)
	_stage.put(owner, "refinery", 300, 110, 2)
	_stage.put(owner, "factory", -40, 265, 3, {"queue": ["tank", "siege"], "progress": [0.55]})
	_stage.put(owner, "barracks", 190, 285, 2, {"queue": ["rifle"], "progress": [0.4]})
	_stage.put(owner, "district", 30, -230, 3)
	_stage.put(owner, "district", 215, -290, 2)
	_stage.put(owner, "yard", -250, 130, 2)
	_stage.put(owner, "depot", -235, 320, 2)
	_stage.put(owner, "radar", -195, -185, 2)
	_stage.put(owner, "shield", -340, -60, 2)
	_stage.put(owner, "cannon", -470, 60, 2)
	_stage.put(owner, "gatling", -450, -150)
	_stage.put(owner, "missile", -330, -270, 2)
	_stage.put(owner, "barrage", -160, -350, 2)
	_stage.put(owner, "power", 420, 60, 3)
	_stage.put(owner, "tesla", -480, 230, 2)
	_stage.put(owner, "bunker", -420, 380, 2)
	_stage.put(owner, "cannon", 420, 320, 3)


## Union armour and soldiers breaking into the west side of that base.
func siege() -> void:
	base()
	_stage.wall("player", Vector2(-640, -300), Vector2(-640, 330), 2, 6)
	for i in 6:
		_stage.unit("rival", ["tank", "siege", "tank", "scout", "tank", "siege"][i], -900 - (i % 2) * 90, -260 + i * 100)
	for i in 4:
		_stage.unit("rival", ["rifle", "rocket"][i % 2], -830, -210 + i * 120)
	for b: Dictionary in _stage.game.player.buildings:
		var wound: float = {"cannon": 0.5, "gatling": 0.22, "depot": 0.30, "yard": 0.6, "radar": 0.4}.get(b.kind, 1.0)
		if wound < 1.0:
			_stage.hurt(b, wound)
	_stage.open(true)


## Soldiers, tanks and siege vehicles of both sides in the open.
func clash() -> void:
	for i in 14:
		var x := -250.0 + (i % 2) * 80.0
		_stage.unit("player", ["tank", "rifle", "rocket", "tank", "siege", "scout", "rifle"][i % 7], x, -330 + i * 50)
		_stage.unit("rival", ["tank", "rocket", "rifle", "scout", "tank", "siege", "rifle"][i % 7], -x + 60, -330 + i * 50)
	_stage.open(true)


## The plants are gone and the guns are the last thing still lit.
func blackout() -> void:
	base()
	_cues = [[0.5, _bomb_plants]]


func _bomb_plants() -> void:
	for b: Dictionary in _stage.game.player.buildings:
		if b.kind == "power":
			b.hp = 0
			_stage.game.dead.append(b)
	_stage.game.Weapon.resolve(_stage.game)


## A Union base of the same size, with the player's scout at its edge and the far
## side known only from an earlier look.
func union() -> void:
	_city("rival")
	_stage.unit("rival", "vanguard", -60, 420)
	_stage.unit("rival", "tank", -560, -60)
	_stage.unit("rival", "rifle", 60, 430)
	var spy := _stage.unit("player", "scout", 200, 180)
	var eyes: Dictionary = _stage.unit("player", "scout", -330, 60)
	_stage.open()
	_cues = [[0.3, _leave.bind(spy)]]
	_view.hover = eyes.id


func _leave(u: Dictionary) -> void:
	_stage.game.remove(u)
	_stage.game.refresh(_stage.game.player, true)


## A closed yard whose gate slides open for a squad coming home.
func gate() -> void:
	_stage.put("player", "hq", 0, -60)
	_stage.put("player", "power", 260, -150, 3)
	_stage.put("player", "barracks", -230, -150, 2)
	_stage.put("player", "cannon", 250, 60)
	var ring := [Vector2(-420, -330), Vector2(420, -330), Vector2(420, 150), Vector2(-420, 150)]
	for i in 4:
		_stage.wall("player", ring[i], ring[(i + 1) % 4], 1 + i % 3, 8 if i == 2 else -1)
	var squad := _stage.unit("player", "rifle", 10, 420)
	_stage.unit("player", "rocket", -200, 330)
	_stage.open()
	_cues = [[0.2, _march.bind([squad.id], Vector2(-20, 70))]]
	_view.selected = [squad.id]


func _march(ids: Array, to: Vector2) -> void:
	_stage.game.player.move(ids, _stage.middle + to)


## Every kind of mark at once.
func marks() -> void:
	base()
	var g := _stage.game
	var picked := []
	for i in 3:
		picked.append(_stage.unit("player", ["tank", "scout", "rifle"][i], -760, -60 + i * 90))
	var foe := _stage.unit("rival", "tank", -820, 330)
	_stage.hurt(foe, 0.6)
	_stage.open(true)
	g.phase = "prep"
	_cues = [[0.1, _march.bind(picked.map(func(u: Dictionary) -> int: return u.id), Vector2(-520, -420))]]
	for b: Dictionary in g.player.buildings:
		if b.kind == "yard":
			g.player.switch(b.id)
		elif b.kind == "radar":
			b.mending = true
			_stage.hurt(b, 0.5)
	_view.selected = picked.slice(0, 3).map(func(u: Dictionary) -> int: return u.id)
	_view.hover = foe.id
	_view.intent = "attack"
	_view.pointer = foe.pos


func ghost() -> void:
	base()
	_view.merge({"placing": "mortar", "pointer": _stage.middle + Vector2(-60, 480), "valid": true}, true)


func refused() -> void:
	base()
	_view.merge({"placing": "factory", "pointer": _stage.middle + Vector2(480, -230), "valid": false, "issue": "Site occupied"}, true)


func fence() -> void:
	base()
	_view.merge({"placing": "wall", "from": _stage.middle + Vector2(-620, 460), "pointer": _stage.middle + Vector2(-80, 500), "valid": true}, true)


func chosen() -> void:
	base()
	for b: Dictionary in _stage.game.player.buildings:
		if b.kind == "barracks":
			b.rally = _stage.middle + Vector2(480, 470)
			_view.selected = [b.id]


## An airstrike on armour that is attacking the base.
func airstrike() -> void:
	siege()
	_cues = [[1.0, _bomb.bind(Vector2(-900, 0))]]


func _bomb(at: Vector2) -> void:
	_stage.game.player.strike(_stage.middle + at)


## Every stage of construction side by side.
func sites() -> void:
	_stage.put("player", "hq", 0, 0)
	_stage.put("player", "power", 280, -130, 3)
	for i in 6:
		_stage.site("player", ["power", "district", "barracks", "factory", "refinery", "yard"][i], -420 + (i % 3) * 420, -260 + (i / 3) * 520, 0.06 + i * 0.17)
	_stage.open()


## Sixty buildings and a hundred and fifty units to a side, half of them at war.
func large() -> void:
	_stage.battlefield()
	_stage.open(true)


## One of every weapon with something that outlasts it to shoot at.
func gunnery() -> void:
	_stage.put("player", "power", -900, 0, 3)
	_stage.put("player", "power", -900, 200, 3)
	_stage.put("player", "hq", -1000, -300)
	var guns := ["cannon", "gatling", "missile", "tesla", "barrage", "mortar"]
	for i in guns.size():
		_stage.put("player", guns[i], -330, -330 + i * 125, 1 + i % 3)
	var troops := ["rifle", "rocket", "tank", "siege", "scout"]
	for i in troops.size():
		_stage.unit("player", troops[i], -130, -300 + i * 140)
	var foes := ["tank", "power", "rifle", "siege", "cannon", "tank"]
	for i in foes.size():
		var foe: Dictionary = _stage.put("rival", foes[i], 190, -330 + i * 130) if foes[i] in ["power", "cannon"] else _stage.unit("rival", foes[i], 130, -330 + i * 130)
		foe.max_hp *= 60
		foe.hp = foe.max_hp
		foe.damage = 0
	_stage.open(true)


## Close range: arcs, a hose of tracers, and shells caught by a Shield Array.
func storm() -> void:
	_stage.put("player", "power", -700, 0, 3)
	_stage.put("player", "power", -700, 200, 3)
	_stage.put("player", "tesla", -120, -150, 3)
	_stage.put("player", "gatling", -140, 130, 2)
	_stage.put("player", "shield", -330, 20, 3)
	_stage.put("player", "district", -230, 260, 2)
	_stage.put("player", "barracks", -260, -260, 2)
	for i in 5:
		var foe := _stage.unit("rival", ["tank", "rifle", "tank", "rocket", "tank"][i], 60 + (i % 2) * 50, -220 + i * 110)
		foe.max_hp *= 30
		foe.hp = foe.max_hp
	_stage.open(true)


## Twenty siege vehicles shoulder to shoulder, all firing at once and all under
## fire themselves. Nothing on screen gets brighter than this.
func volley() -> void:
	for i in 20:
		var u := _stage.unit("player", "siege", -190 + (i % 2) * 90 + (i / 2) * 14, -300 + (i / 2) * 62)
		u.max_hp *= 60
		u.hp = u.max_hp
	for i in 5:
		var foe: Dictionary = _stage.put("rival", ["factory", "cannon", "gatling", "cannon", "barracks"][i], 250, -330 + i * 165, 2)
		foe.max_hp *= 60
		foe.hp = foe.max_hp
	_stage.put("rival", "power", 640, 0, 3)
	_stage.open(true)
