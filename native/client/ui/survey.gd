extends RefCounted
## Full-map deployment preview. Choosing a site is reversible until Deploy.
const Terrain = preload("res://game/terrain.gd")
const Deployment = preload("res://game/deployment.gd")
const Camera = preload("res://client/input/camera.gd")
const Ink = preload("res://client/world/ink.gd")
const NONE := Vector2(-1, -1)
var camera := Camera.new()
var site := NONE
var preview := NONE
var message := ""
var problem := ""


func reset(size: Vector2) -> void:
	site = NONE
	message = ""
	update(size, NONE)


func update(size: Vector2, pointer: Vector2) -> void:
	camera.size = size
	camera.zoom = camera.scale_min()
	camera.center = Terrain.WORLD / 2.0
	preview = site
	if camera.field_rect().has_point(pointer):
		preview = camera.to_world(pointer)
	problem = Deployment.problem(preview)


func choose(point: Vector2) -> void:
	var location := camera.to_world(point)
	message = Deployment.problem(location)
	if message.is_empty():
		site = location
	else:
		site = NONE


func ready() -> bool:
	return site != NONE and message.is_empty()


func draw(h) -> void:
	var field := camera.field_rect()
	h.area(field, "site")
	# Label terrain on the actual 3D map rather than displaying a second static map.
	for approach in Terrain.FRONTS:
		var p := camera.to_screen(approach)
		Ink.ellipse(h, p, Deployment.FRONT_BUFFER * camera.zoom, Terrain.ASPECT, Color("df493422"))
		Ink.ellipse(h, p, Deployment.FRONT_BUFFER * camera.zoom, Terrain.ASPECT, Color("ff8b6388"), 1.2)
		h.poly([p + Vector2(0,-10), p + Vector2(10,8), p + Vector2(-10,8)], h.RED)
	for point in Terrain.ORE:
		var p := camera.to_screen(point)
		h.poly([p + Vector2(0,-7), p + Vector2(7,0), p + Vector2(0,7), p + Vector2(-7,0)], h.GOLD)
	for point in Terrain.CAMPS:
		var p := camera.to_screen(point)
		h.line(p + Vector2(0,4), p - Vector2(0,14), h.WHITE, 2)
		h.poly([p - Vector2(0,14), p + Vector2(13,-10), p - Vector2(0,5)], h.CYAN)
	if ready():
		Ink.ellipse(h, camera.to_screen(site), 59, Terrain.ASPECT, h.CYAN, 3)
	if Terrain.inside(preview):
		var col: Color = h.GREEN if problem == "" else h.RED
		Ink.ellipse(h, camera.to_screen(preview), 124 * camera.zoom, Terrain.ASPECT, col, 2)
	var x := field.end.x + 16
	h.label("NEW SKIRMISH", x, 96, 32)
	h.label("TWIN LAKES     /     DEPLOYMENT", x, 132, 17, h.GOLD)
	h.paragraph("Click clear ground on the map to choose your headquarters. All eight attack routes will adapt to your base.", x, 166, 275, 6, h.WHITE, 19)
	h.rule(x, 318, 275)
	for i in 3:
		var y := 351 + i * 39
		h.draw_circle(Vector2(x+9,y), 5, [h.RED,h.GOLD,h.CYAN][i], true, -1, true)
		h.label(["Enemy approach", "Ore deposit", "Lookout post"][i], x+28, y, 19, h.WHITE, -1, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)
	h.rule(x, 467, 275)
	h.label("STARTING FORCES", x, 499, 18, h.GOLD)
	h.paragraph("HQ, Vanguard and %d credits. Build your defenses before launching the first wave." % Deployment.funds(), x, 525, 273, 5, h.WHITE, 18)
	var y: float = h.size.y - 268
	var status := message
	if status.is_empty():
		status = "HQ site selected." if ready() else "Choose a site to continue."
	h.paragraph(status, x, y, 276, 2, h.GREEN if ready() else (h.MUTED if message == "" else h.RED), 18)
	h.paragraph("Deploying replaces your current skirmish.", x, y+57, 275, 2, h.MUTED, 17)
	h.button("deploy", Rect2(x,y+122,284,58), "DEPLOY HQ", true, 24, not ready())
	h.button("back", Rect2(x,y+192,284,49), "CANCEL", false, 21)
