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
##   level   of every building in `held`, `hurt` and `taken`        owner   whose they are
##   hackers how many of them have somebody inside, in `held`
##   air     how many aircraft fly in `swarm`, and army=0 leaves out the ground forces
##   water   1 shows nothing but water, until the sea of a map is drawn
##   ships   how many of them sail in `regatta`
##   left    how many seconds a missile has left in `flight` when the scene begins
##   kind    missile or reactor in `strike` and `burnt`, which explains its other options.
##           The building in `twins` and `row`
##   turn    how many steps of 45 degrees it is turned, clockwise
##   map     a bundled map id                         stats   1 prints the cost of a frame
const Builders = preload("res://game/skirmish/jobs/builders.gd")
const Camera = preload("res://client/input/camera.gd")
const Field = preload("res://client/skirmish/field.gd")
const Fog = preload("res://game/skirmish/fog.gd")
const Marks = preload("res://client/skirmish/marks.gd")
const Stage = preload("res://tests/support/stage.gd")
const Terrain = preload("res://game/terrain.gd")
const STEP := 1.0 / 30.0
## Level ground with room for a whole base and ore beside it.
const OPEN := {"highland-reach": Vector2(2140, 1450), "kestrel-sound": Vector2(9300, 3800)}
var _options := {"scene": "base", "zoom": "0.97", "run": "1.0", "frames": "1", "gap": "6", "yaw": "0", "at": "0,0",
	"map": "highland-reach", "stats": "0", "level": "2", "owner": "player", "hackers": "99", "air": "60", "army": "1", "water": "0", "launch": "0.6", "mark": "shipyard", "ships": "40", "kind": "missile", "strike": "0,0", "shield": "", "learn": "0", "scars": "", "aboard": "tank,rifle,engineer", "left": "12", "turn": "0", "out": "user://field.png"}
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
	if _options.water == "1":
		for layer: Node3D in field._terrain.get_children():
			layer.visible = layer.name == "Water"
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


## A strategic missile between that base and a place far away: one of the player's own that
## leaves, or with owner=rival one that comes in. `left` is where in its flight it begins.
func flight() -> void:
	base()
	_stage.put("rival", "hq", -1900, 900)
	_stage.put("player", "power", 560, -20, 3)
	_stage.put("player", "power", 560, 130, 3)
	var silo := _stage.put("player", "silo", 760, -250, 1, {"started": true})
	_stage.open(true)
	var left := roundi(_options.left.to_float() * 60.0)
	if _options.owner == "player":
		silo.clock = left
		_cues = [[_options.left.to_float() + 0.4, func() -> void: print("fired ", _stage.game.player.fire_silo(silo.id, _stage.middle + Vector2(3200, -900)))]]
	else:
		_stage.launch("rival", Vector2.ZERO, _stage.middle + Vector2(60, 90), false, left)


## A missile, rockets and mortar shells that are met on their way into the base.
func intercept() -> void:
	base()
	var g := _stage.game
	_stage.put("player", "interceptor", 120, 420, 3, {"rounds": 5, "manual": true, "ration": false})
	_stage.put("player", "power", 560, -20, 3)
	_stage.put("player", "power", 560, 130, 3)
	_stage.put("rival", "hq", -1900, 900)
	for i in 2:
		_stage.put("rival", ["barrage", "mortar"][i], -900, -60 + i * 200, 3)
		_stage.put("rival", "power", -1900, i * 250, 3)
	_stage.explore("player")
	_stage.open(true)
	for b: Dictionary in g.rival.buildings:
		b.stats = b.stats.duplicate()
		b.stats.range = 1200.0
	_stage.launch("rival", Vector2.ZERO, _stage.middle + Vector2(60, 90), false, 150)


## A scan of a Union base in the fog. With army=0 it is one of level 3, which shows the
## whole map.
func scan() -> void:
	_city("rival")
	_stage.put("player", "hq", 2600, 1500)
	_stage.unit("player", "scout", 900, 300)
	_stage.open()
	var g := _stage.game
	var all: bool = _options.army == "0"
	var pos := _stage.middle
	_cues = [[0.3, func() -> void:
		_stage.scan(pos, 20.0, 0.0 if all else 450.0)
		# Somebody who stands there sees as much as a satellite.
		_stage.unit("player", "scout", 0, 0, {"sight": 12000.0 if all else 450.0, "pos": pos})
		g.player.intel.reset(g.player)
		g.index_field(g.player)]]


## A shield of the Union that lies half in the fog. With army=0 its middle does too.
func foggy() -> void:
	_stage.put("player", "hq", 1300, 0)
	_stage.put("rival", "hq", -1900, 900)
	var far := 200.0 if _options.army == "1" else 560.0
	_stage.unit("player", "scout", far, 0, {"sight": 420.0})
	for i in 4:
		_stage.unit("rival", "tank", -60 + (i % 2) * 260, -120 + (i / 2) * 220)
	_stage.open(true)
	_cues = [[0.2, func() -> void: _stage.shield("rival", _stage.middle, 12.0)]]


## The same attack against a shield over the west side of the base. With army=1 another
## one goes along with the attackers.
func bastion() -> void:
	siege()
	_cues = [[0.3, func() -> void: _stage.shield("player", _stage.middle + Vector2(-420, 20), 4.0)]]
	if _options.army == "1":
		var ids: Array = _stage.game.rival.units.map(func(u: Dictionary) -> int: return u.id)
		_cues.append([0.5, func() -> void: _stage.shield("rival", _stage.middle, 3.0, ids)])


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
	var home := _stage.put("player", "airfield", 560, 330, 1)
	_stage.put("rival", "hq", -1900, 900)
	for i in 2:
		_stage.based(home, "jet", i)
	siege()
	_cues = [[0.5, _bomb.bind(Vector2(-900, 0))]]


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


# Hackers ----------------------------------------------------------------------

## A Signals Bureau at the edge of its base, and a Union outpost in its reach.
func _front() -> Dictionary:
	_stage.put("player", "hq", -560, 40, 2)
	_stage.put("player", "power", -760, -150, 3)
	_stage.put("player", "power", -760, 150, 3)
	_stage.put("player", "district", -590, -230, 2)
	_stage.put("player", "barracks", -560, 300, 2)
	var found := {"bureau": _stage.put("player", "bureau", -330, -70, 3)}
	found.power = _stage.put("rival", "power", 130, -270, 3)
	# One plant less doesn't darken them.
	for i in 3:
		_stage.put("rival", "power", 1500 + i * 230, -300, 3)
	found.factory = _stage.put("rival", "factory", 420, 40, 2, {"queue": ["tank"], "progress": [0.5]})
	found.refinery = _stage.put("rival", "refinery", 400, -230, 2)
	found.cannon = _stage.put("rival", "cannon", 60, 60, 2)
	found.barracks = _stage.put("rival", "barracks", 130, 310, 2)
	_stage.put("rival", "hq", 900, 100, 2)
	_stage.unit("player", "scout", -40, -130)
	_stage.unit("player", "scout", 260, 180)
	return found


## Four hackers on their way in, each a little further than the last.
func breaking() -> void:
	var at := _front()
	_stage.hacker(at.bureau, "blackout", at.power, "breaking", 0.15)
	_stage.hacker(at.bureau, "siphon", at.refinery, "breaking", 0.45)
	_stage.hacker(at.bureau, "takeover", at.cannon, "breaking", 0.70)
	_stage.hacker(at.bureau, "lock", at.barracks, "breaking", 0.88)
	_stage.open(true)
	_hush()


## The same four connected, with traces from fresh to nearly full.
func connected() -> void:
	var at := _front()
	_stage.hacker(at.bureau, "blackout", at.power, "connected", 1.0, 0.45)
	_stage.hacker(at.bureau, "siphon", at.refinery, "connected", 1.0, 0.10)
	_stage.hacker(at.bureau, "takeover", at.cannon, "connected", 1.0, 0.72)
	_stage.hacker(at.bureau, "lock", at.barracks, "connected", 1.0, 0.25)
	_stage.hacker(at.bureau, "investigate", at.factory, "connected", 1.0, 0.05)
	_stage.open(true)
	_hush()


## One line goes live, one is given up and one is cut off, half a second apart.
func severed() -> void:
	var at := _front()
	_stage.hacker(at.bureau, "blackout", at.power, "breaking", 0.95)
	var bored := _stage.hacker(at.bureau, "siphon", at.refinery, "connected", 1.0, 0.2)
	_stage.hacker(at.bureau, "takeover", at.cannon, "connected", 1.0, 0.955)
	_stage.open(true)
	_hush()
	_cues = [[0.55, func() -> void: _stage.game.player.unhack(bored.id)]]


# Nobody shoots in these pictures.
func _hush() -> void:
	for u: Dictionary in _stage.game.units + _stage.game.structures:
		u.cooldown = 1000.0


## Somebody is in the player's own base: on the way into three buildings, and at
## work in six more. The gate belongs to a wall in front of it.
func breached() -> void:
	_city("player")
	_stage.wall("player", Vector2(-640, -300), Vector2(-640, 330), 2, 6)
	var far := _stage.put("rival", "bureau", 2100, -900, 3)
	_stage.put("rival", "power", 2400, -900, 3)
	var ops := {"district": ["investigate", 0.35], "tesla": ["takeover", 0.65], "depot": ["investigate", 0.9]}
	var held := {"power": ["blackout", 0.2], "factory": ["lock", 0.4], "refinery": ["siphon", 0.75], "cannon": ["takeover", 0.5],
		"gate": ["open", 0.3], "radar": ["investigate", 0.1]}
	for b: Dictionary in _stage.game.player.buildings:
		if ops.has(b.kind):
			_stage.hacker(far, ops[b.kind][0], b, "breaking", ops[b.kind][1])
			ops.erase(b.kind)
		elif held.has(b.kind):
			_stage.hacker(far, held[b.kind][0], b, "connected", 1.0, held[b.kind][1])
			held.erase(b.kind)
	_stage.open(true)


## One of every building, as [record], with power for all of them out of view.
func _every(owner: String) -> Array:
	var all := []
	var kinds: Array = _stage.Structures.ids().filter(func(id: String) -> bool: return id not in ["hq", "wall"])
	for i in kinds.size():
		all.append(_stage.put(owner, kinds[i], -520 + (i % 6) * 208, -340 + (i / 6) * 226, _options.level.to_int()))
	for side: String in ["player", "rival"]:
		_stage.put(side, "hq", -1400 if side == "player" else 1500, 1500)
		for i in 8:
			_stage.put(side, "power", (-1400 if side == "player" else 1500) + (i % 4) * 230, 1800 + (i / 4) * 230, 3)
	return all


## Somebody is at work in every kind of building at once. With owner=rival it is the
## player.
func held() -> void:
	var all := _every(_options.owner)
	var foe := "rival" if _options.owner == "player" else "player"
	var sights := [Vector2(-420, -230), Vector2(0, -230), Vector2(420, -230), Vector2(-420, 230), Vector2(0, 230), Vector2(420, 230)]
	if foe == "player":
		for at: Vector2 in sights:
			_stage.unit("player", "scout", at.x, at.y)
	var desk := _stage.put(foe, "bureau", 900, 1200, 3)
	for b: Dictionary in all.slice(0, _options.hackers.to_int()):
		var ops: Array = _stage.game.Hack.Operations.ids().filter(func(op: String) -> bool:
			return op not in ["investigate", "defend"] and _stage.game.Hack.accepts(b, op))
		_stage.hacker(desk, "investigate" if ops.is_empty() else ops[0], b, "connected", 1.0, 0.3)
	_stage.open(true)
	_hush()


## All of them burning, without power or on the way to the next level.
func hurt() -> void:
	var all := _every(_options.owner)
	if _options.owner == "rival":
		for i in 6:
			_stage.unit("player", "scout", -420 + (i % 3) * 420, -230 + (i / 3) * 460)
	for i in all.size():
		_stage.hurt(all[i], [0.9, 0.55, 0.25][i % 3])
		if i % 4 == 1:
			all[i].on = false
		elif i % 4 == 2 and all[i].level < 3:
			all[i].raising = all[i].level + 1
			all[i].work = 0.55
			_stage.side(all[i].owner).projects.append([all[i].id])
	_stage.open()


## The Union's buildings after the player's engineers were in them.
func taken() -> void:
	var all := _every("rival")
	for i in 6:
		_stage.unit("player", "scout", -420 + (i % 3) * 420, -230 + (i / 3) * 460)
	_stage.open(true)
	_hush()
	_cues = [[0.3, _hand_over.bind(all)]]


func _hand_over(all: Array) -> void:
	for b: Dictionary in all:
		var crew := _stage.unit("player", "engineer", 0, 0)
		crew.pos = b.pos
		crew.order = {"type": "capture", "target": b.id, "pos": b.pos}
		b.hp = b.max_hp / 5
		_stage.game.Capture.arrive(_stage.game, crew)
		b.hp = b.max_hp


## Choosing what to black out.
func finder() -> void:
	var at := _front()
	_stage.put("rival", "power", 430, 330, 2)
	_stage.unit("player", "scout", 420, 250)
	var hand := _stage.unit("player", "operator", -230, 130)
	var hacker := _stage.hacker(hand)
	_stage.open(true)
	_hush()
	_view.merge({"aim": "hack", "hack": {"hacker": hacker.id, "op": "takeover"}, "hover": at.cannon.id}, true)
	_view.hack.op = "blackout"
	_view.hover = at.power.id


## Two veils over one base, and a third in hand.
func veil() -> void:
	base()
	_stage.put("player", "veil", 60, 130, 1)
	_stage.put("player", "power", 560, -110, 3)
	_stage.open()


func veiled() -> void:
	veil()
	_view.merge({"placing": "veil", "pointer": _stage.middle + Vector2(-330, 420), "valid": true}, true)


## Freight on the road, full and empty, and one truck that leaves the map.
func freight() -> void:
	var home := _stage.put("player", "freight", 0, 0, 2, {"trade": "sell"})
	_stage.put("player", "freight", -40, 260, 1, {"trade": "buy"})
	_stage.put("player", "hq", 330, 60)
	_stage.put("player", "power", 260, -160, 2)
	_stage.open()
	_stage.explore("player")
	_stage.freight(home, 0, -240, -60, "outbound", "sell", PI)
	_stage.freight(home, 1, -260, 60, "returning", "sell")


## Labs through a match, one level a column: fresh, with finished projects, and with
## another running beside them. The Union's stand below.
func labs() -> void:
	const DONE := [["mining"], ["armor", "ghost"], ["mining", "loaders", "barrels"]]
	for s in 2:
		var owner: String = ["player", "rival"][s]
		_stage.put(owner, "hq", -560, -130 + s * 560)
		for plant in 2:
			_stage.put(owner, "power", -640 + plant * 190, -320 + s * 560, 3)
			_stage.put(owner, "power", -640 + plant * 190, 70 + s * 330, 3)
		for level in [1, 2, 3]:
			for row in 3 if s == 0 else 1:
				var lab := _stage.put(owner, "lab", -300 + level * 235, -290 + (row + s * 3) * 190, level)
				if row + s:
					lab.finished.assign(DONE[level - 1])
				if row == 2:
					# The last of them is still at work.
					lab.project = lab.finished.pop_back()
					lab.research = 0.55
	_stage.open()
	_stage.explore("player")


## The foot of the map, where one truck drives off and another comes home.
func edge() -> void:
	var rim := _stage.middle
	_stage.middle = Vector2(3040, 7680)
	var home := _stage.put("player", "freight", 0, -560, 2)
	_stage.put("player", "hq", 330, -700)
	_stage.open()
	_stage.explore("player")
	_stage.freight(home, 0, 0, -130, "outbound", "sell", PI * 0.5)
	_stage.freight(home, 1, 70, -260, "returning", "buy", -PI * 0.5)
	_stage.middle = rim


## Two Field Operators at work in the open, one walking, beside an Engineer Squad.
func operators() -> void:
	var at := _front()
	var near := _stage.unit("player", "operator", -90, -40)
	var south := _stage.unit("player", "operator", -60, 190)
	_stage.unit("player", "operator", -150, 90)
	_stage.unit("player", "engineer", -210, 210)
	_stage.hacker(near, "blackout", at.power, "connected", 1.0, 0.3)
	_stage.hacker(south, "lock", at.barracks, "breaking", 0.6)
	_stage.open(true)
	_hush()


## The scouts have gone. The player's hackers stay in buildings that are only known
## from the last look at them.
func blind() -> void:
	connected()
	for u: Dictionary in _stage.game.player.units.duplicate():
		_stage.game.remove(u)
	_stage.game.remove(_stage.game.find(_stage.game.player.buildings[4].id))
	_stage.open(true)


## The siege again, with hackers of both sides in the middle of it.
func storming() -> void:
	siege()
	var bureau := _stage.put("player", "bureau", 120, 430, 3)
	var gun := _stage.put("rival", "cannon", -1040, 40, 2)
	for i in 3:
		_stage.put("rival", "power", -1120 - i * 230, -180, 3)
	var far := _stage.put("rival", "bureau", -2000, 0, 3)
	_stage.hacker(bureau, "takeover", gun, "connected", 1.0, 0.4)
	for b: Dictionary in _stage.game.player.buildings:
		if b.kind == "missile":
			_stage.hacker(far, "takeover", b, "connected", 1.0, 0.3)
		elif b.kind == "shield":
			_stage.hacker(far, "investigate", b, "breaking", 0.6)
	_stage.open(true)


## An Airfield of the third level at work: aircraft arming and ready on their pads,
## one that takes off, one that comes home and a drone on its rounds.
func airfield() -> void:
	_capitals()
	_stage.put("player", "power", 420, -130, 3)
	_stage.put("player", "power", 420, 60, 3)
	_stage.put("player", "radar", -330, -40, 2)
	_stage.put("player", "flak", -260, 210, 2)
	_stage.put("player", "skyguard", 260, 250, 2)
	var home := _stage.put("player", "airfield", 0, 0, 3)
	_stage.based(home, "drone", 0)
	_stage.based(home, "jet", 1, Vector2.INF, {"arms": 0.0, "cooldown": 7.0})
	var starts := _stage.based(home, "jet", 2)
	_stage.based(home, "gunship", 3, Vector2.INF, {"arms": 0.5})
	var comes := _stage.based(home, "jet", 4, Vector2(-620, 260), {"arms": 0.0, "angle": -0.3})
	var rounds := _stage.based(home, "drone", 5, Vector2(120, -230))
	_stage.open()
	for u: Dictionary in _stage.game.player.aircraft:
		u.order = {"type": "hold", "target": 0, "pos": u.pos}
	_stage.game.player.patrol([rounds.id], _stage.middle + Vector2(240, -210), _stage.middle + Vector2(-220, -190))
	_stage.game.player.home([comes.id])
	_cues = [[0.8, func() -> void: _stage.game.player.move([starts.id], _stage.middle + Vector2(380, 330))]]


## Both headquarters, out of the picture. Without them the first loss ends the match.
func _capitals() -> void:
	_stage.put("player", "hq", -1900, 1000)
	_stage.put("rival", "hq", 2300, 1000)


## Aircraft without a pad: the clock runs, and two of them run dry.
func circling() -> void:
	_capitals()
	var post := _stage.put("player", "cannon", 0, 0, 2)
	_stage.put("player", "power", 200, 40, 2)
	for i in 6:
		var at := Vector2.from_angle(i * TAU / 6.0) * (260.0 if i % 3 == 0 else 110.0) / Terrain.GROUND
		var u := _stage.craft("player", ["jet", "gunship", "drone"][i % 3], at.x, at.y, {"angle": i * TAU / 6.0 + PI * 0.5})
		u.merge({"flight": "circling", "post": post.pos, "retreating": true, "left": [1500, 2400, 110, 700, 300, 70][i]}, true)
	_stage.open()


## Jets and Gunships of both sides through each other's Flak and Skyguards.
func dogfight() -> void:
	_capitals()
	var sent := []
	for s in 2:
		var owner: String = ["player", "rival"][s]
		var way := -1.0 if s == 0 else 1.0
		for i in 2:
			_stage.put(owner, "power", way * 720, -140 + i * 200, 3)
		for i in 3:
			_stage.put(owner, "flak", way * (430 - i * 60), -230 + i * 210, 2)
		_stage.put(owner, "skyguard", way * 560, 330, 2)
		var home := _stage.put(owner, "airfield", way * 1100, 0, 3)
		for i in 6:
			var kind: String = ["jet", "gunship", "jet", "drone", "jet", "gunship"][i]
			var u := _stage.based(home, kind, i, Vector2(way * (600 + i * 50), -300 + i * 120), {"angle": PI if s else 0.0})
			sent.append([owner, u.id, Vector2(-way * 430, -200 + i * 80), Vector2(way * 300, 300 - i * 90)])
	_stage.explore("player")
	_stage.open(true)
	for row: Array in sent:
		_stage.side(row[0]).patrol([row[1]], _stage.middle + row[2], _stage.middle + row[3])


## Four Union jets on their pass over a base, and Gunships behind them.
func raid() -> void:
	_city("player")
	for i in 3:
		_stage.put("player", "flak", -330 + i * 330, 430 - i * 120, 2)
	_stage.put("player", "skyguard", 60, -430, 2)
	var home := _stage.put("rival", "airfield", -1700, -300, 3)
	_stage.put("rival", "power", -1900, 0, 3)
	_stage.put("rival", "hq", -1900, 500)
	var aims := [Vector2(265, -130), Vector2(-40, 265), Vector2(-250, 130), Vector2(300, 110)]
	for i in 4:
		var way := Vector2.from_angle(0.25 - i * 0.1)
		var goal: Vector2 = aims[i]
		var from: Vector2 = goal - way * 500.0 / Terrain.GROUND
		var at: Vector2 = from - way * (120.0 + i * 130.0) / Terrain.GROUND
		var u := _stage.based(home, "jet", i, at, {"angle": way.angle(), "run": {"from": _stage.middle + from, "to": _stage.middle + goal, "dropped": 0}})
		u.order = {"type": "strike", "target": 0, "pos": _stage.middle + goal}
	var ships := []
	for i in 2:
		ships.append(_stage.based(home, "gunship", 4 + i, Vector2(-760, -60 + i * 190)).id)
	_stage.explore("rival")
	_stage.open(true)
	_stage.game.rival.scouted = {}
	for b: Dictionary in _stage.game.player.buildings:
		Fog.remember(_stage.game.rival, b)
	_stage.game.rival.attack(ships, _stage.game.player.buildings[12].id)


## As many aircraft as a match can have over two armies, with twenty guns on them.
func swarm() -> void:
	if _options.army != "0":
		_stage.battlefield()
	if _options.air != "0":
		_stage.scramble(_options.air.to_int())
	_stage.explore("player")
	_stage.open(true)


## What the player sees of their own flight: a patrol, a jet on its pass, a drone that is
## hurt, and a strike on its way. Buildings in the west are marked for jets.
func sortie() -> void:
	_capitals()
	for i in 2:
		_stage.put("player", "power", 560, -160 + i * 200, 3)
	var home := _stage.put("player", "airfield", 330, 60, 3)
	var depot := _stage.put("rival", "yard", -420, -130, 2)
	var plant := _stage.put("rival", "power", -420, 120, 2)
	var patrol := _stage.based(home, "gunship", 0, Vector2(60, -210), {"arms": 0.6})
	var eyes := _stage.based(home, "drone", 1, Vector2(-120, 260))
	_stage.hurt(eyes, 0.5)
	var goal := _stage.middle + Vector2(-420, -130)
	var jet := _stage.based(home, "jet", 2, Vector2(-120, -130), {"angle": PI, "run": {"from": goal + Vector2(500, 0), "to": goal, "dropped": 0}})
	jet.order = {"type": "attack", "target": depot.id, "pos": goal}
	_stage.based(home, "jet", 3)
	_stage.based(home, "gunship", 4, Vector2.INF, {"arms": 0.3})
	_stage.explore("player")
	_stage.open(true)
	for b: Dictionary in [depot, plant]:
		Fog.remember(_stage.game.player, b)
		_stage.game.player.mark(b.id)
	_stage.game.player.patrol([patrol.id], _stage.middle + Vector2(150, -230), _stage.middle + Vector2(-250, 330))
	_stage.game.player.guard([eyes.id], _stage.middle + Vector2(-120, 260))
	_stage.game.player.watch_over(_stage.middle + Vector2(-150, -360))
	_view.selected = [patrol.id, eyes.id, jet.id]


## A Skyguard in hand: its range, and that it only hits aircraft.
func umbrella() -> void:
	airfield()
	_view.merge({"placing": "skyguard", "pointer": _stage.middle + Vector2(-90, 330), "valid": true}, true)


## Ships of both sides on open water: under way, turning, firing, going down, and a
## submarine of the player's under water. Use map=kestrel-sound.
func navy() -> void:
	_stage.put("player", "hq", -5600, -2400)
	_stage.put("rival", "hq", -5600, 2400)
	var fleet := []
	for s in 2:
		var owner: String = ["player", "rival"][s]
		var way := -1.0 if s == 0 else 1.0
		for i in 4:
			var ship := _stage.unit(owner, ["boat", "lander", "submarine", "frigate"][i], way * (330 - (i % 2) * 120), -270 + i * 170)
			if owner == "rival" and ship.has("hidden"):
				ship.merge({"hidden": false, "shown": 3000}, true)
			fleet.append(ship)
	for kind: String in ["rifle", "tank", "rifle"]:
		fleet[1].aboard.append(_stage.unit("player", kind, 0, 0, {"inside": fleet[1].id}).id)
	_stage.hurt(fleet[7], 0.5)
	_stage.explore("player")
	_stage.open(true)
	for i in 8:
		var owner: String = fleet[i].owner
		_stage.side(owner).move([fleet[i].id], _stage.middle + Vector2((-120 if owner == "player" else 160) + (i % 2) * 90, -200 + (i % 4) * 130))
	_cues = [[2.6, func() -> void: _stage.game.Weapon.hit(_stage.game, fleet[5], 9999, 0)]]


## Both harbours of Kestrel Sound with everything that stands at the water: shipyards on
## a straight and a slanting beach and next to a cliff, batteries behind them, and a rig
## over the deposit. at=0,0 is the northern one.
func shores() -> void:
	_stage.middle = Vector2(6700, 2050)
	var game = _stage.game
	_stage.put("player", "hq", -200, -710)
	_stage.put("player", "power", 200, -760, 3)
	_stage.put("player", "power", 420, -700, 3)
	_stage.put("rival", "hq", -5600, 3900)
	for spot: Array in [[Vector2(-60, -290), 1, {}], [Vector2(-700, -60), 2, {"queue": ["frigate"], "progress": [0.6]}], [Vector2(660, -30), 3, {}]]:
		var shore := Terrain.shore(_stage.middle + spot[0])
		var at: Vector2 = shore.pos - _stage.middle
		print("Shipyard at %s: %s" % [shore.pos, game.player.problem("shipyard", shore.pos)])
		_stage.put("player", "shipyard", at.x, at.y, spot[1], {"angle": shore.normal.angle()}.merged(spot[2]))
	for spot: Array in [[Vector2(-380, -330), 2], [Vector2(330, -350), 3]]:
		print("Battery at %s: %s" % [_stage.middle + spot[0], game.player.problem("coastal", _stage.middle + spot[0])])
		_stage.put("player", "coastal", spot[0].x, spot[0].y, spot[1])
	var well: Vector2 = Terrain.DEPOSITS[0] - _stage.middle
	_stage.put("player", "offshore", well.x, well.y, 2)
	_stage.unit("player", "boat", 300, 330)
	_stage.unit("player", "lander", -250, 420)
	_stage.explore("player")
	_stage.open()


## A harbour: a Shipyard with a Frigate on its slip, one that is being built, one that was
## just lost, a battery with ships in front of it and two rigs. Use map=kestrel-sound.
## `owner` says whose it is, and `launch` how far the ship on the slip has come.
func harbor() -> void:
	var owner: String = _options.owner
	var foe := "rival" if owner == "player" else "player"
	var coast := Terrain.shore(Terrain.START[0])
	_stage.middle = coast.pos
	var out: Vector2 = coast.normal
	var along := out.orthogonal()
	for side: String in ["player", "rival"]:
		_stage.put(side, "hq", -3000, -3000 if side == owner else 3000)
	for i in 3:
		var at: Vector2 = (-out * 420 + along * (i * 210 - 210)) / Terrain.GROUND
		_stage.put(owner, "power", at.x, at.y, 3)
	var yards := []
	for i in 3:
		var shore := Terrain.shore(_stage.middle + along * (i - 1) * 300 / Terrain.GROUND)
		var at: Vector2 = shore.pos - _stage.middle
		if i == 1:
			yards.append(_stage.game.structure(_stage.side(owner), "shipyard", shore.pos, shore.normal.angle(), false))
			yards[-1].work = 0.5
			_stage.side(owner).projects.append([yards[-1].id])
		else:
			yards.append(_stage.put(owner, "shipyard", at.x, at.y, 3, {"angle": shore.normal.angle()}))
	yards[0].merge({"queue": ["frigate"], "progress": [_options.launch.to_float()]}, true)
	var gun: Vector2 = (-out * 110 + along * 520) / Terrain.GROUND
	_stage.put(owner, "coastal", gun.x, gun.y, 3)
	for i in 2:
		var rig: Vector2 = (out * 620 + along * (i * 330 - 160)) / Terrain.GROUND
		if i == 0:
			_stage.put(owner, "offshore", rig.x, rig.y, 2)
		else:
			_stage.site(owner, "offshore", rig.x, rig.y, 0.6)
	var ships := []
	for i in 2:
		var at: Vector2 = (out * 430 + along * (420 + i * 160)) / Terrain.GROUND
		ships.append(_stage.unit(foe, ["boat", "lander"][i], at.x, at.y))
	var eyes := (out * 200 + along * 200) / Terrain.GROUND as Vector2
	_stage.unit("player", "boat", eyes.x, eyes.y, {"sight": 1500.0})
	_stage.explore("player")
	_stage.open(true)
	_cues = [[0.5, func() -> void: _stage.game.Weapon.hit(_stage.game, yards[2], 99999, 0)]]


## Troops go over the ramp: one craft that fills up at the beach, and one whose soldiers
## walk ashore. Use map=kestrel-sound. `aboard` lists who is on the second one.
func landing() -> void:
	_capitals()
	var coast := Terrain.shore(Terrain.START[0])
	_stage.middle = coast.pos
	var out: Vector2 = coast.normal
	var along := out.orthogonal()
	var craft := []
	for i in 2:
		var shore := Terrain.shore(_stage.middle + along * (i * 320 - 160) / Terrain.GROUND)
		var at: Vector2 = shore.pos + shore.normal * 54 / Terrain.GROUND - _stage.middle
		craft.append(_stage.unit("player", "lander", at.x, at.y, {"angle": (-shore.normal / Terrain.GROUND as Vector2).angle()}))
	var walkers := []
	for i in 3:
		var at: Vector2 = (-out * (160 + i * 40) + along * (-230 + i * 60)) / Terrain.GROUND
		walkers.append(_stage.unit("player", ["rifle", "tank", "rocket"][i], at.x, at.y).id)
	for kind: String in _options.aboard.split(","):
		craft[1].aboard.append(_stage.unit("player", kind, 0, 0, {"inside": craft[1].id, "pos": craft[1].pos}).id)
	_stage.explore("player")
	_stage.open()
	var game = _stage.game
	_cues = [[0.3, func() -> void: print("load ", game.player.load(craft[0].id, walkers))],
		[0.6, func() -> void: print("unload ", game.player.unload(craft[1].id, craft[1].pos))]]


## A fleet under way, for the cost of wakes. Use map=kestrel-sound, and ships=0 for the
## same sea without them.
func regatta() -> void:
	_stage.put("player", "hq", -5600, -2400)
	_stage.put("rival", "hq", -5600, 2400)
	var sail := _stage.flotilla(_options.ships.to_int())
	_stage.explore("player")
	_stage.open()
	sail.call()


## Strategic weapons being aimed, and a missile on its way to the base. `mark` is scan,
## protect, fire_silo, or pinned for a missile that waits to be confirmed, or the kind of
## a building in hand: reactor, interceptor, bastion.
func omens() -> void:
	base()
	_stage.put("rival", "hq", -1900, 900)
	for i in 4:
		_stage.put("player", "power", 560 + (i / 2) * 160, -20 + (i % 2) * 150, 3)
	var made := {"scan": _stage.put("player", "satellite", 250, 470), "protect": _stage.put("player", "bastion", 60, 480), "fire_silo": _stage.put("player", "silo", 620, 480, 1, {"clock": 0, "started": true})}
	_stage.put("player", "interceptor", -130, 560)
	_stage.explore("player")
	_stage.open(true)
	var wanted: String = _options.mark
	var aim := "fire_silo" if wanted == "pinned" else wanted
	var at := _stage.middle + Vector2(-380, 0)
	if made.has(aim):
		_view.merge({"aim": aim, "selected": [made[aim].id], "pointer": at, "valid": true}, true)
		if wanted == "pinned":
			_view.merge({"zero": at, "pointer": _stage.middle + Vector2(-700, 250)}, true)
	elif wanted == "fall":
		_stage.launch("rival", Vector2.ZERO, _stage.middle + Vector2(60, 90), false, 420)
		_stage.shield("player", at, 12.0)
	else:
		_view.merge({"placing": wanted, "pointer": _stage.middle + Vector2(80, 460) if wanted != "reactor" else _stage.middle + Vector2(-60, 430), "valid": true}, true)


## Marks at the water. `mark` is the building in hand, or "unload" for a craft that is
## told where to put its units ashore, or "fleet" for ships with orders and one that was
## found. Use map=kestrel-sound.
func chart() -> void:
	_capitals()
	var coast := Terrain.shore(Terrain.START[0])
	_stage.middle = coast.pos
	var out: Vector2 = coast.normal
	var along := out.orthogonal()
	var at := func(x: float, y: float) -> Vector2: return _stage.middle + (along * x + out * y) / Terrain.GROUND
	var put := func(kind: String, x: float, y: float, more := {}) -> Dictionary:
		var pos: Vector2 = at.call(x, y) - _stage.middle
		return _stage.unit("player", kind, pos.x, pos.y, more.merged({"angle": (along / Terrain.GROUND as Vector2).angle()}))
	var craft: Dictionary = put.call("lander", -260, 330)
	for kind: String in ["tank", "rifle", "engineer"]:
		craft.aboard.append(_stage.unit("player", kind, 0, 0, {"inside": craft.id, "pos": craft.pos}).id)
	var boat: Dictionary = put.call("boat", 60, 380)
	put.call("submarine", 230, 300, {"hidden": false, "shown": 300})
	var frigate: Dictionary = put.call("frigate", 300, 470)
	_stage.hurt(frigate, 0.6)
	var gun: Vector2 = at.call(330, -130) - _stage.middle
	var battery := _stage.put("player", "coastal", gun.x, gun.y, 2)
	_stage.explore("player")
	_stage.open()
	var wanted: String = _options.mark
	match wanted:
		"unload":
			_view.merge({"selected": [craft.id], "intent": "unload", "pointer": at.call(-120, -160), "valid": true}, true)
		"fleet":
			_view.merge({"selected": [craft.id, boat.id, frigate.id]}, true)
			_cues = [[0.1, func() -> void: _stage.game.player.patrol([boat.id], at.call(0, 420), at.call(-320, 640))],
				[0.1, func() -> void: _stage.game.player.unload(craft.id, at.call(-200, -80))]]
		"hearing":
			_view.selected = [battery.id]
		_:
			var pointer: Vector2 = Terrain.DEPOSITS[0] if wanted == "offshore" else at.call(-60, 0 if wanted == "shipyard" else -150)
			var shore := Terrain.shore(pointer)
			_view.merge({"placing": wanted, "pointer": shore.pos if wanted == "shipyard" else pointer, "angle": shore.normal.angle(), "valid": true}, true)
			if wanted == "offshore":
				_stage.middle = pointer


## A submarine of the player's on two targets: torpedoes on their way, a hit and a miss.
func torpedoes() -> void:
	_stage.put("player", "hq", -5600, -2400)
	_stage.put("rival", "hq", -5600, 2400)
	_stage.unit("player", "submarine", -230, 40)
	_stage.unit("player", "submarine", -200, 190)
	_stage.unit("rival", "frigate", 50, 0, {"hp": 9000, "max_hp": 9000})
	_stage.unit("rival", "boat", 40, 230, {"hp": 9000, "max_hp": 9000})
	_stage.explore("player")
	_stage.open(true)


## What a strategic missile leaves of a base. `kind` is missile or reactor, `strike` the
## place of the hit as x,y from the middle, `shield` the place of a shield that holds,
## and `scars` are older ones, as x,y;x,y. It hits after `launch` seconds. With `learn`
## the player finds out about the shield only so many seconds later.
func strike() -> void:
	_city("player")
	_stage.open(true)
	_blasts([])


## The same in woods, on a beach and over water: give `at` and `strike` a place.
func burnt() -> void:
	var spot := _place(_options.strike) - _stage.middle
	for i in 8:
		var eye := spot + Vector2.from_angle(i * TAU / 8.0) * 520.0
		_stage.unit("player", "drone", eye.x, eye.y)
	_stage.explore("player")
	_stage.open(true)
	_blasts([])


func _place(text: String) -> Vector2:
	var pair := text.split(",")
	return _stage.middle + Vector2(pair[0].to_float(), pair[1].to_float())


func _blasts(list: Array) -> void:
	for spot in _options.scars.split(";", false):
		list.append({"id": 900 + list.size(), "kind": "missile", "pos": _place(spot), "reach": 350.0, "at": _stage.game.time - 300.0, "domes": [], "seen": ["player", "rival"]})
	_stage.game.strategic.scars.append_array(list)
	_cues = [[_options.launch.to_float(), _hit]]


func _hit() -> void:
	var g := _stage.game
	var reactor: bool = _options.kind == "reactor"
	if _options.shield != "":
		_stage.shield("player", _place(_options.shield), 12.0)
	g.strategic._blast(g, 1000, "rival", _options.kind, _place(_options.strike), 300.0 if reactor else 350.0, 1500.0 if reactor else 3000.0, 750.0 if reactor else 600.0)
	g.Weapon.resolve(g)
	if _options.learn.to_float() > 0.0:
		var scar: Dictionary = g.strategic.scars[-1]
		var held: Array = scar.domes
		scar.domes = []
		_cues.append([_played + _options.learn.to_float(), func() -> void: scar.domes = held])


# Turned buildings --------------------------------------------------------------

## A Vehicle Works for each of the eight ways one can stand, and the tank it has just made.
func turned() -> void:
	_stage.put("player", "hq", 2400, 0)
	for i in 8:
		var hall := _stage.put("player", "factory", -720 + (i % 4) * 480, -300 + (i / 4) * 640, 2, {"angle": i * PI / 4.0, "queue": ["tank"], "progress": [0.97]})
		_stage.put("player", "power", 2400 + i * 160, 500, 3)
		_view.selected.append(hall.id)
	_stage.open()


## An Airfield in four of them, with a jet, a Gunship and a drone on its pads.
func airfields() -> void:
	_stage.put("player", "hq", 2400, 0)
	for i in 4:
		var home := _stage.put("player", "airfield", -360 + (i % 2) * 720, -420 + (i / 2) * 860, 2, {"angle": [0, 1, 2, -3][i] * PI / 4.0})
		_stage.put("player", "power", 2400 + i * 160, 500, 3)
		for k in 3:
			_stage.based(home, ["jet", "gunship", "drone"][k], k)
	_stage.open()


## A finished building and the same one in hand beside it.
func twins() -> void:
	_stage.put("player", "hq", 2400, 0)
	_stage.put("player", "power", 2400, 500, 3)
	var angle: float = _options.turn.to_float() * PI / 4.0
	_stage.put("player", _options.kind, -100, 0, 1, {"angle": angle})
	_stage.open()
	_view.merge({"placing": _options.kind, "pointer": _stage.middle + Vector2(100, 0), "angle": angle, "valid": true}, true)


## Five of them in a line beside a young base.
func row() -> void:
	young()
	var spots: Array = Builders.line(_options.kind, _stage.middle + Vector2(-330, 420), _stage.middle + Vector2(300, 460))
	_view.merge({"placing": _options.kind, "laying": "line", "pointer": spots[-1], "angle": _options.turn.to_float() * PI / 4.0, "valid": true,
		"row": spots, "row_cost": spots.size() * Builders.Buildings.price(_options.kind)}, true)
