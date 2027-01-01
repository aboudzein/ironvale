extends RefCounted
## Full-map deployment preview. Choosing a site is reversible until Deploy.
const Terrain = preload("res://game/terrain.gd")
const Skirmish = preload("res://game/skirmish/skirmish.gd")
const Start = preload("res://game/skirmish/start.gd")
const Rules = preload("res://game/rules.gd")
const Deployment = preload("res://game/deployment.gd")
const Camera = preload("res://client/input/camera.gd")
const Radar = preload("res://client/ui/radar.gd")
const Ink = preload("res://client/world/ink.gd")
## Names worth knowing before the first shot. The map format has no room for them.
const PLACES := {"kestrel-sound": {
	"Kestrel Isle": Vector2(5130, 3790), "The Strand": Vector2(2360, 3800), "High Pass": Vector2(1010, 3960),
	"Tern Sands": Vector2(8990, 1560), "Long Strand": Vector2(8800, 6130),
}}
const NONE := Vector2(-1, -1)
## How far the rival may grow before war is declared, in buildings.
const SIZES := Rules.LIMITS
var seed := 1
var camera := Camera.new()
var no_rush := true
var skirmish := false
## Goes into the config of a new Skirmish under the same name.
var rival_size := "medium"
var rival_hq := NONE
var site := NONE
var preview := NONE
var message := ""
var problem := ""
var count := 0
var index := 0
var _start := -1


func reset(size: Vector2) -> void:
	site = NONE
	_start = -1
	message = ""
	update(size, NONE)
	preview_rival()


func update(size: Vector2, pointer: Vector2) -> void:
	camera.size = size
	camera.zoom = camera.scale_min()
	camera.center = Terrain.WORLD / 2.0
	preview = site
	if camera.field_rect().has_point(pointer):
		preview = _location(pointer)
	problem = Deployment.problem(preview, skirmish)


func _location(point: Vector2) -> Vector2:
	for start: Vector2 in Terrain.current.starts:
		if camera.to_screen(start).distance_to(point) <= 15:
			return start
	return camera.to_world(point)


func next_site() -> void:
	if not Terrain.current.starts.is_empty():
		_start = (_start + 1) % Terrain.current.starts.size()
		choose(camera.to_screen(Terrain.current.starts[_start]))


func choose(point: Vector2) -> void:
	var location := _location(point)
	message = Deployment.problem(location, skirmish)
	if message.is_empty():
		site = location
	else:
		site = NONE
	preview_rival()


func change_mode(mode: String) -> void:
	skirmish = mode == "skirmish"
	no_rush = mode != "classic"
	message = "" if site == NONE else Deployment.problem(site, skirmish)
	preview_rival()


func change_size(size: String) -> void:
	if SIZES.has(size):
		rival_size = size


# Resolve the base only on a committed choice. Hovering over the map should
# never trigger pathfinding. With no selection this previews the outpost.
func preview_rival() -> void:
	rival_hq = NONE
	if not skirmish:
		return
	# Use the same seeded opening without constructing route caches or
	# advancing either side. An outpost can have several equally good rivals.
	var preview_game := Skirmish.new({"seed": seed, "commander": false}, NONE, true)
	var issue := Start.setup(preview_game, site)
	if issue == "":
		rival_hq = preview_game.find(preview_game.rival.hq).pos
	elif message.is_empty():
		message = issue


func ready() -> bool:
	return site != NONE and message.is_empty()


func draw(h) -> void:
	var field := camera.field_rect()
	h.area(field, "site")
	# Label terrain on the actual 3D map rather than displaying a second static map.
	if not skirmish:
		for approach in Terrain.FRONTS:
			var p := camera.to_screen(approach)
			Ink.ellipse(h, p, Deployment.FRONT_BUFFER * camera.zoom, Terrain.ASPECT, Color("df493422"))
			Ink.ellipse(h, p, Deployment.FRONT_BUFFER * camera.zoom, Terrain.ASPECT, Color("ff8b6388"), 1.2)
			h.poly([p + Vector2(0,-10), p + Vector2(10,8), p + Vector2(-10,8)], h.RED)
	var places: Dictionary = PLACES.get(Terrain.current.id, {})
	for place: String in places:
		var p := camera.to_screen(places[place])
		for shade: Array in [[Vector2(1, 1.5), Color("0a1418c0")], [Vector2.ZERO, Color("f3ead2")]]:
			h.label(place, p.x - 70 + shade[0].x, p.y + shade[0].y, 15, shade[1], 140, HORIZONTAL_ALIGNMENT_CENTER, h.BODY)
	for point in Terrain.ORE:
		var p := camera.to_screen(point)
		h.poly([p + Vector2(0,-7), p + Vector2(7,0), p + Vector2(0,7), p + Vector2(-7,0)], h.GOLD)
	for point: Vector2 in Terrain.DEPOSITS:
		Radar.deposit(h, camera.to_screen(point), 6.5)
	for point in Terrain.CAMPS:
		var p := camera.to_screen(point)
		h.line(p + Vector2(0,4), p - Vector2(0,14), h.WHITE, 2)
		h.poly([p - Vector2(0,14), p + Vector2(13,-10), p - Vector2(0,5)], h.CYAN)
	for i in Terrain.current.starts.size():
		var p := camera.to_screen(Terrain.current.starts[i])
		h.draw_circle(p, 14, h.INK, true, -1, true)
		h.draw_arc(p, 14, 0, TAU, 32, h.GREEN if site == Terrain.current.starts[i] else h.WHITE, 2, true)
		h.label(str(i + 1), p.x-14, p.y, 17, h.WHITE, 28, HORIZONTAL_ALIGNMENT_CENTER)
	if rival_hq != NONE:
		var center := camera.to_screen(rival_hq)
		var diamond := PackedVector2Array([center+Vector2.UP*24, center+Vector2.RIGHT*24,
			center+Vector2.DOWN*24, center+Vector2.LEFT*24, center+Vector2.UP*24])
		h.draw_polyline(diamond, h.INK, 5.5, true)
		h.draw_polyline(diamond, h.RED, 3, true)
		var left := clampf(center.x-68, 6, field.end.x-142)
		var top := center.y-57 if center.y > 62 else center.y+32
		h.box(Rect2(left, top, 136, 24), h.INK, h.RED, 3)
		h.label("CINDER UNION HQ", left, top+12, 15, h.WHITE, 136, HORIZONTAL_ALIGNMENT_CENTER)
		var home := camera.to_screen(site if ready() else Terrain.START[0])
		var tag := "VALE COMMAND" if ready() else "YOUR OUTPOST"
		var tag_x := clampf(home.x - 68, 6, field.end.x - 142)
		var tag_y := home.y + 34 if home.y + 66 < field.end.y else home.y - 58
		h.box(Rect2(tag_x,tag_y,136,24), h.INK, h.CYAN, 3)
		h.label(tag, tag_x, tag_y+12, 15, h.WHITE, 136, HORIZONTAL_ALIGNMENT_CENTER)
		if not ready():
			h.draw_circle(home, 8, h.INK, true, -1, true)
			h.draw_circle(home, 5, h.CYAN, true, -1, true)
			h.draw_arc(home, 16, 0, TAU, 32, h.CYAN, 2, true)
	if ready():
		Ink.ellipse(h, camera.to_screen(site), 33, Terrain.ASPECT, h.CYAN, 3)
	if Terrain.inside(preview):
		var col: Color = h.GREEN if problem == "" else h.RED
		Ink.ellipse(h, camera.to_screen(preview), 124 * camera.zoom, Terrain.ASPECT, col, 2)
	var x := field.end.x + 16
	h.label("NEW GAME", x, 86, 29)
	h.label("%d / %d" % [index + 1, count] if index >= 0 else "LIVE", x + 198, 87, 18, h.MUTED, 84, HORIZONTAL_ALIGNMENT_RIGHT)
	h.button("map_prev", Rect2(x, 117, 38, 43), "<", false, 23, count < 2)
	h.button("map_next", Rect2(x+246, 117, 38, 43), ">", false, 23, count < 2)
	var font_size := 21 if Terrain.current.name.length() <= 15 else 17
	h.label(h.map_title(200, font_size), x+40, 138, font_size, h.GOLD, 204, HORIZONTAL_ALIGNMENT_CENTER)
	var starts: int = Terrain.current.starts.size()
	h.label("%d × %d    /    %d %s" % [Terrain.WORLD.x, Terrain.WORLD.y, starts, "START" if starts == 1 else "STARTS"], x, 182, 17, h.MUTED, 284, HORIZONTAL_ALIGNMENT_CENTER)
	h.button("map_import", Rect2(x, 204, 139, 39), "IMPORT MAP", false, 17)
	h.button("map_start", Rect2(x+145, 204, 139, 39), "NEXT START", false, 17, Terrain.current.starts.is_empty())
	h.rule(x, 263, 284)
	h.tab("skirmish", Rect2(x, 282, 98, 41), "SKIRMISH", skirmish)
	h.tab("no_rush", Rect2(x+102, 282, 92, 41), "NO RUSH", no_rush and not skirmish)
	h.tab("classic", Rect2(x+198, 282, 86, 41), "CLASSIC", not no_rush)
	var rules := "Build a city, train an army and start each of 12 waves when ready. Earn income every 10 seconds." if no_rush else "Build towers and defend HQ with Vanguard. Collect income after each wave."
	if skirmish:
		rules = "Lead Vale Command against the Cinder Union. Build in peace, declare war and destroy their HQ."
		if Terrain.coastal:
			rules = "Destroy the Cinder Union HQ. This map has a sea: launch ships, earn from offshore rigs and land troops behind their base."
	h.paragraph(rules, x, 337, 282, 4, h.WHITE, 17)
	var below := 528.0
	if skirmish:
		_rival_size(h, x, 419)
		# The legend folds into one line to make room for the choice above it.
		for i in 3:
			var at: float = x + ([0, 79, 133] if Terrain.coastal else [0, 88, 154])[i]
			h.draw_circle(Vector2(at+6, 497), 5, [h.RED,h.GOLD,h.CYAN][i], true, -1, true)
			h.label(["Rival HQ", "Ore", "Lookout"][i], at+17, 497, 16, h.WHITE, -1, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)
		if Terrain.coastal:
			Radar.deposit(h, Vector2(x + 218, 498), 4.5)
			h.label("Offshore", x + 228, 497, 16, h.WHITE, -1, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)
		below = 516.0
	else:
		for i in 3:
			var row := 437 + i * 31
			h.draw_circle(Vector2(x+9,row), 5, [h.RED,h.GOLD,h.CYAN][i], true, -1, true)
			h.label(["Enemy approach", "Ore deposit", "Lookout post"][i], x+28, row, 17, h.WHITE, -1, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)
	h.rule(x, below, 284)
	var funds: int = Start.funds() if skirmish else Deployment.funds()
	h.paragraph("Click any open site or a numbered start for HQ, Vanguard and %d credits. The outpost includes a base and %d credits." % [funds, Rules.CREDITS], x, below+14, 281, 4, h.WHITE, 16)
	var y: float = h.size.y - 268
	var status := message
	if status.is_empty():
		status = "HQ site selected." if ready() else "Pick a site or start with an outpost."
	h.paragraph(status, x, y, 276, 2, h.GREEN if ready() else (h.MUTED if message == "" else h.RED), 18)
	h.paragraph("The outpost includes a working refinery." if h.at_title else "Starting a new game replaces unsaved progress.", x, y+43, 282, 2, h.MUTED, 16)
	h.button("deploy", Rect2(x,y+95,284,52), "DEPLOY HQ", true, 23, not ready())
	h.button("outpost", Rect2(x,y+157,284,44), "START WITH OUTPOST", not ready(), 19)
	h.button("back", Rect2(x,y+211,284,40), "CANCEL", false, 19)


## The rival builds during the ceasefire too. This is where it stops and waits.
func _rival_size(h, x: float, y: float) -> void:
	h.label("RIVAL BASE", x+1, y, 16, h.GOLD)
	h.label("before you declare war", x, y+0.5, 14, h.MUTED, 283, HORIZONTAL_ALIGNMENT_RIGHT, h.BODY)
	for i in SIZES.size():
		var size: String = SIZES.keys()[i]
		var r := Rect2(x + i * 96, y+13, 92, 46)
		var chosen := rival_size == size
		h.tab("rival_size/" + size, r, "", chosen)
		h.label(size.to_upper(), r.position.x, r.position.y+15, 16, h.WHITE, r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		h.label("%d buildings" % SIZES[size], r.position.x, r.position.y+32, 13, h.GOLD if chosen else h.MUTED, r.size.x, HORIZONTAL_ALIGNMENT_CENTER, h.BODY)
