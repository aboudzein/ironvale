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
const Heading = preload("res://client/world/heading.gd")
const Produce = preload("res://game/skirmish/jobs/produce.gd")
## Names worth knowing before the first shot. The map format has no room for them.
const PLACES := {"kestrel-sound": {
	"Kestrel Isle": Vector2(5130, 3790), "The Strand": Vector2(2360, 3800), "High Pass": Vector2(1010, 3960),
	"Tern Sands": Vector2(8990, 1560), "Long Strand": Vector2(8800, 6130),
}}
const NONE := Vector2(-1, -1)
## How wide the column beside the map is, and the least air between its parts.
const WIDTH := 284.0
const LEAST := 8.0
## The headquarters turns in steps of 45 degrees, and toward a pointer this many pixels away.
const TURN := PI / 4.0
const MIDDLE := 14.0
## The rival’s building limit applies throughout the match.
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
## The angle of the headquarters. The older modes have no use for it.
var angle := 0.0:
	get: return _turn if skirmish else 0.0
	set(value): _turn = value
var message := ""
var problem := ""
var count := 0
var index := 0
var _start := -1
var _turn := 0.0
# The point of the screen where the button went down, and the angle before that.
var _held := NONE
var _before := 0.0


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
	if _held != NONE:
		preview = _location(_held)
		_turn = _before
		# A numbered start draws the headquarters to itself, and the front looks from there.
		if camera.field_rect().has_point(pointer) and minf(_held.distance_to(pointer), camera.to_screen(preview).distance_to(pointer)) >= MIDDLE:
			_turn = _eighth(((camera.to_world(pointer) - preview) * Terrain.GROUND).angle() - Produce.FRONT)
	elif camera.field_rect().has_point(pointer):
		preview = _location(pointer)
	problem = Deployment.problem(preview, skirmish)


static func _eighth(way: float) -> float:
	return wrapi(roundi(way / TURN), -3, 5) * TURN


func turn(step: int) -> void:
	if skirmish:
		_turn = _eighth(_turn + step * TURN)


## From here on the front looks at the pointer, until choose() or let_go(). The older modes
## have nothing to turn, and their headquarters goes where the button is let go.
func hold(point: Vector2) -> void:
	if skirmish:
		_held = point
		_before = _turn


func let_go() -> void:
	if _held != NONE:
		_turn = _before
	_held = NONE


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
	if _held != NONE:
		update(camera.size, point)
		point = _held
		_held = NONE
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
		if ready() and skirmish and sin(Produce.FRONT + angle) > 0.3 and home.y > 64:
			# The arrow of the HQ points down. Leave it room.
			tag_y = home.y - 58
		h.box(Rect2(tag_x,tag_y,136,24), h.INK, h.CYAN, 3)
		h.label(tag, tag_x, tag_y+12, 15, h.WHITE, 136, HORIZONTAL_ALIGNMENT_CENTER)
		if not ready():
			h.draw_circle(home, 8, h.INK, true, -1, true)
			h.draw_circle(home, 5, h.CYAN, true, -1, true)
			h.draw_arc(home, 16, 0, TAU, 32, h.CYAN, 2, true)
	if ready():
		Ink.ellipse(h, camera.to_screen(site), 33, Terrain.ASPECT, h.CYAN, 3)
		if preview != site:
			_front(h, site, h.CYAN)
	if Terrain.inside(preview):
		var col: Color = h.GREEN if problem == "" else h.RED
		Ink.ellipse(h, camera.to_screen(preview), 124 * camera.zoom, Terrain.ASPECT, col, 2)
		_front(h, preview, col)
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
	var funds: int = Start.funds() if skirmish else Deployment.funds()
	var offer := "Click any open site or a numbered start for HQ, Vanguard and %d credits. The outpost includes a base and %d credits." % [funds, Rules.CREDITS]
	if skirmish:
		offer = "Click any open site or a numbered start for HQ, Vanguard and %d credits. Hold and drag to turn the HQ, or press [ and ]. The outpost includes a base and %d credits." % [funds, Rules.CREDITS]
	var y: float = h.size.y - 268
	_column(h, Rect2(x, 337, WIDTH, y - 337 - 6), rules, offer)
	var status := message
	if status.is_empty():
		status = ("HQ site selected. [ and ] turn it." if skirmish else "HQ site selected.") if ready() else "Pick a site or start with an outpost."
	_text(h, status, Rect2(x, y, WIDTH, 42), 18, h.GREEN if ready() else (h.MUTED if message == "" else h.RED))
	_text(h, "The outpost includes a working refinery." if h.at_title else "Starting a new game replaces unsaved progress.", Rect2(x, y+45, WIDTH, 42), 16, h.MUTED)
	h.button("deploy", Rect2(x,y+95,284,52), "DEPLOY HQ", true, 23, not ready())
	h.button("outpost", Rect2(x,y+157,284,44), "START WITH OUTPOST", not ready(), 19)
	h.button("back", Rect2(x,y+211,284,40), "CANCEL", false, 19)


## The way the headquarters will look, large enough for a whole map.
func _front(h, pos: Vector2, tint: Color) -> void:
	if not skirmish:
		return
	var outline := Heading.arrow(camera, pos, Deployment.Catalog.CORE.hq.radius + 24.0, Produce.FRONT + angle, 0.34 / camera.zoom)
	h.draw_colored_polygon(outline, tint)
	outline.append(outline[0])
	h.draw_polyline(outline, h.INK, 1.5, true)


static func _tall(h, text: String, px: int) -> float:
	return h.BODY.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, WIDTH, px).y


## A text that stays inside its place, in smaller letters if it has to. A refusal may
## come from a map that somebody else has made.
static func _text(h, text: String, r: Rect2, px: int, tint: Color) -> void:
	while px > 12 and _tall(h, text, px) > r.size.y:
		px -= 1
	h.paragraph(text, r.position.x, r.position.y, r.size.x, maxi(1, floori(r.size.y / h.BODY.get_height(px))), tint, px)


## Everything between the modes above and the status below. Each part is measured, so
## a longer text moves what follows instead of running into it. Parts have a rank, and
## a low window leaves out the last ones first: explanations go before controls.
func _column(h, r: Rect2, rules: String, offer: String) -> void:
	var x := r.position.x
	var parts := [
		[2, _tall(h, rules, 17), func(y: float): h.paragraph(rules, x, y, WIDTH, -1, h.WHITE, 17)],
		[1, 18.0, func(y: float): _legend(h, x, y + 9)],
		[3, _tall(h, offer, 16) + 12, func(y: float):
			h.rule(x, y, WIDTH)
			h.paragraph(offer, x, y + 12, WIDTH, -1, h.WHITE, 16)],
	]
	if skirmish:
		parts.insert(1, [0, 68.0, func(y: float): _rival_size(h, x, y + 8)])
	var spare := r.size.y
	var ranks := range(parts.size())
	ranks.sort_custom(func(a, b): return parts[a][0] < parts[b][0])
	var shown := []
	for i in ranks:
		if parts[i][1] <= spare:
			spare -= parts[i][1] + LEAST
			shown.append(i)
	shown.sort()
	# What is left over opens the gaps, up to a point.
	var gap := LEAST + clampf((spare + LEAST) / maxi(1, shown.size() - 1), 0, 12)
	var y := r.position.y
	for i in shown:
		parts[i][2].call(y)
		y += parts[i][1] + gap


## What the signs on the map mean, in one line as wide as the column.
func _legend(h, x: float, y: float) -> void:
	var items := [["Rival HQ", h.RED], ["Ore", h.GOLD], ["Lookout", h.CYAN]] if skirmish else [["Approach", h.RED], ["Ore", h.GOLD], ["Lookout", h.CYAN]]
	if Terrain.coastal:
		items.append(["Offshore", h.GOLD])
	var px := 16
	# The size is handed over, because a lambda keeps the value it was made with.
	var wide := func(size: int) -> float:
		return items.reduce(func(sum, item): return sum + 16 + h.BODY.get_string_size(item[0], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x, 0.0)
	while px > 12 and wide.call(px) > WIDTH - 8 * (items.size() - 1):
		px -= 1
	var gap: float = minf(24, (WIDTH - wide.call(px)) / (items.size() - 1))
	for item in items:
		if item[0] == "Offshore":
			Radar.deposit(h, Vector2(x + 5, y + 1), 4.5)
		else:
			h.draw_circle(Vector2(x + 5, y), 5, item[1], true, -1, true)
		h.label(item[0], x + 15, y, px, h.WHITE, -1, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)
		x += 16 + h.BODY.get_string_size(item[0], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + gap


func _rival_size(h, x: float, y: float) -> void:
	h.label("RIVAL BASE", x+1, y, 16, h.GOLD)
	h.label("limit for the whole match", x, y+0.5, 14, h.MUTED, 283, HORIZONTAL_ALIGNMENT_RIGHT, h.BODY)
	for i in SIZES.size():
		var size: String = SIZES.keys()[i]
		var r := Rect2(x + i * 96, y+13, 92, 46)
		var chosen := rival_size == size
		h.tab("rival_size/" + size, r, "", chosen)
		h.label(size.to_upper(), r.position.x, r.position.y+15, 16, h.WHITE, r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		h.label("%d buildings" % SIZES[size], r.position.x, r.position.y+32, 13, h.GOLD if chosen else h.MUTED, r.size.x, HORIZONTAL_ALIGNMENT_CENTER, h.BODY)
