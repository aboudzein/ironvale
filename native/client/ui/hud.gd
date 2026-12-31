extends "res://client/ui/skin.gd"
## The entire command console occupies one continuous strip at the right.
## All hit regions use the same logical pixels as the viewport and camera.
const Terrain = preload("res://game/terrain.gd")
const Portraits = preload("res://client/ui/portraits.gd")
const Screens = preload("res://client/ui/screens.gd")
const Survey = preload("res://client/ui/survey.gd")
const Radar = preload("res://client/ui/radar.gd")
const WIDTH := preload("res://client/input/camera.gd").SIDEBAR
const INSIDE := 286
const PER_PAGE := 6
const HINTS := {
	"help": "Field manual    H", "pause": "Pause game    P", "extensions": "Manage extensions    E",
	"in": "Zoom in    +", "out": "Zoom out    −", "home": "Center on HQ and reset the view    Home",
	"speed": "Cycle combat speed    F", "mute": "Toggle sound    M", "prev": "Previous page    [",
	"lookouts": "Scout gold flags with Vanguard to secure permanent vision.",
	"survey": "Start at a new location with HQ and a scout    N",
	"next": "Next page    ]", "cancel": "Cancel selection    Esc"
}
var game
var orders
var camera
var extensions
var view: Dictionary
var menu := ""
var survey := Survey.new()
var speed := 1
var muted := false
var sound_available := false
var page := 0
var pack_page := 0
var kinds: Array = []
var alert := ""
var bad_alert := false
var alert_time := 0.0
var map_rect := Rect2()
var fog_texture: Texture2D
var marker_positions := {}
var extension_snapshot := {}
var field_tips: Array = []
var _portraits := Portraits.new()


func _ready() -> void:
	add_child(_portraits)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func setup(mission, controller, viewport, registry) -> void:
	game = mission
	orders = controller
	camera = viewport
	view = orders.view
	extensions = registry
	kinds = game.catalog.keys()
	kinds.erase("hq")
	page = 0
	menu = ""
	speed = 1
	alert_time = 0
	extension_snapshot = registry.structures()
	field_tips = registry.tips()
	prepare_page()
	queue_redraw()


func prepare_page() -> void:
	_portraits.prepare(kinds.slice(page * PER_PAGE, (page + 1) * PER_PAGE), game.catalog)


func notify(text: String, bad := false) -> void:
	alert = text
	bad_alert = bad
	alert_time = 2.65


func _draw() -> void:
	if not game:
		return
	regions.clear()
	var x := size.x - WIDTH
	_console(x)
	x += 16
	_header(x)
	if menu == "survey":
		area(Rect2(x-16,0,WIDTH,55), "block")
		survey.draw(self)
		return
	map_rect = Rect2(x + 3, 59, INSIDE - 6, 186)
	Radar.draw(self, map_rect)
	_map_controls(x)
	_resources(x)
	_deck(x)
	_selection(x, size.y - 222)
	_controls(x, size.y - 151)
	_wave(x, size.y - 109)
	Radar.markers(self)
	if menu != "":
		regions.clear()
		Screens.draw(self)
		return
	_tooltip()
	if alert_time > 0:
		var w := minf(790.0, BODY.get_string_size(alert, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 54)
		var left: float = camera.field_rect().get_center().x - w * 0.5
		box(Rect2(left, 21, w, 44), INK, RED if bad_alert else GREEN, 4, 5)
		label(alert, left, 42, 20, RED if bad_alert else GREEN, w, HORIZONTAL_ALIGNMENT_CENTER, BODY)


func _console(x: float) -> void:
	var frame := Rect2(x, 0, WIDTH, size.y)
	area(frame, "block")
	gradient(frame, Color("24333e"), Color("101920"))
	draw_rect(Rect2(x, 0, 4, size.y), Color("080f15"))
	draw_rect(Rect2(x+4, 0, 2, size.y), Color("72838a"))
	draw_rect(Rect2(x+6, 0, 2, size.y), Color("344755"))
	draw_rect(Rect2(x+4, 0, 3, 53), GOLD)
	draw_rect(Rect2(x+4, size.y-72, 3, 72), GOLD)


func _header(x: float) -> void:
	emblem(Vector2(x+27, 25), 0.76)
	label("IRONVALE", x + 59, 26, 35, WHITE, -1, HORIZONTAL_ALIGNMENT_LEFT, BRAND)
	if menu == "survey":
		return
	button("help", Rect2(x+208, 10, 35, 34), "?", false, 23)
	button("pause", Rect2(x+250, 10, 36, 34), "")
	for offset in [262, 270]:
		draw_rect(Rect2(x+offset, 20, 4, 14), WHITE)


func _map_controls(x: float) -> void:
	var c := Vector2(x+11, 265)
	draw_arc(c, 7, 0, TAU, 24, CYAN, 1.5, true)
	for direction in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		line(c + direction*4, c + direction*10, CYAN, 1.8)
	draw_circle(c, 1.7, CYAN)
	label("TWIN LAKES", x + 27, 265, 19)
	var flag := Vector2(x+119, 267)
	line(flag + Vector2(0,4), flag - Vector2(0,9), WHITE, 1.6)
	poly([flag - Vector2(0,9), flag + Vector2(10,-5), flag - Vector2(0,1)], GOLD)
	label("%d/%d" % [game.outposts.size(), Terrain.CAMPS.size()], x+133, 265, 16, MUTED)
	button("out", Rect2(x+166, 252, 31, 27), "−", false, 22)
	button("in", Rect2(x+202, 252, 31, 27), "+", false, 22)
	button("home", Rect2(x+238, 252, 48, 27), "HQ", false, 17)


func _resources(x: float) -> void:
	box(Rect2(x, 287, INSIDE, 73), INK, Color("41515c"), 3)
	var hp_tint := GREEN if game.hp > 6 else RED
	var energy: int = game.used()
	var capacity: int = game.capacity()
	var credits := str(game.credits)
	var power := "%d / %d" % [energy, capacity]
	var power_tint := CYAN if energy < capacity else GOLD
	for offset in [94, 192]:
		line(Vector2(x+offset,298), Vector2(x+offset,350), Color("344652"))
	bullion(Vector2(x+17, 303), 0.59)
	label("CREDITS", x+32, 302, 15, MUTED)
	bolt(Vector2(x+113, 303), 8.5)
	label("POWER", x+126, 302, 15, MUTED)
	shield(Vector2(x+209, 303), 8.2, hp_tint)
	label("BASE HP", x+224, 302, 15, MUTED)
	label(credits, x+6, 325, fitted(credits, 82, 29), GOLD, 82, HORIZONTAL_ALIGNMENT_CENTER)
	label(power, x+98, 326, fitted(power, 90, 24), WHITE, 90, HORIZONTAL_ALIGNMENT_CENTER)
	label("%d / 20" % game.hp, x+195, 326, 24, WHITE, 88, HORIZONTAL_ALIGNMENT_CENTER)
	label("+%d / WAVE" % game.income(), x+2, 347, 14, GREEN, 90, HORIZONTAL_ALIGNMENT_CENTER)
	_gauge(x+105, 344, float(energy) / maxf(1.0, capacity), power_tint)
	_gauge(x+203, 344, game.hp / 20.0, hp_tint)


func _gauge(x: float, y: float, ratio: float, color: Color) -> void:
	for i in 10:
		var segment := Rect2(x + i*7.4, y, 5.7, 5)
		draw_rect(segment, Color("354651"))
		segment.size.x *= clampf(ratio * 10.0 - i, 0, 1)
		if segment.size.x > 0:
			draw_rect(segment, color)


func _deck(x: float) -> void:
	var count := mini(PER_PAGE, kinds.size() - page * PER_PAGE)
	label("CONSTRUCTION", x + 2, 377, 19)
	if kinds.size() > PER_PAGE:
		button("prev", Rect2(x+177, 365, 29, 25), "<")
		label("%d / %d" % [page+1, ceili(kinds.size()/float(PER_PAGE))], x+206, 377, 16, MUTED, 51, HORIZONTAL_ALIGNMENT_CENTER)
		button("next", Rect2(x+257, 365, 29, 25), ">")
	else:
		rule(x+128, 378, 155)
	# Reserve the lower controls, letting the production portraits grow on tall displays.
	var step := (size.y - 223 - 395) / 3.0
	for i in count:
		var a := Vector2(x + (i % 2)*146, 395 + floori(i/2.0)*step)
		_card(Rect2(a, Vector2(140, step-6)), i, kinds[page*PER_PAGE+i])


func _card(r: Rect2, index: int, kind: String) -> void:
	var spec: Dictionary = game.catalog[kind]
	var selected: bool = view.placing == kind
	var affordable: bool = game.credits >= spec.cost and game.used() + spec.power <= game.capacity()
	var hover := menu == "" and r.has_point(pointer)
	var rim := GOLD if selected else (WHITE if hover else Color("586c77"))
	var p := r.position
	var face := Color("425d70") if hover else Color("364c5b")
	if selected:
		face = Color("685430")
	box(r, INK, rim, 3, 2)
	gradient(Rect2(p+Vector2(2,2), r.size-Vector2(4,25)), face, Color("192731"))
	var art := Rect2(p+Vector2(20,3), Vector2(100, r.size.y-27))
	var texture := _portraits.get_icon(kind)
	artwork(texture, Rect2(art.position+Vector2(1,3), art.size), Color("02091190"))
	artwork(texture, art, Color.WHITE if affordable else Color("9199a0"))
	box(Rect2(p+Vector2(5,5), Vector2(18,19)), GOLD if selected else Color("0b1823c8"), Color.TRANSPARENT, 2)
	label(str(index+1), p.x + 5, p.y + 14, 15, INK if selected else MUTED, 18, HORIZONTAL_ALIGNMENT_CENTER)
	var title: String = spec.name.to_upper()
	var cost := str(spec.cost)
	var cost_w := DISPLAY.get_string_size(cost, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	var caption := r.end.y - 12
	var room := r.size.x - cost_w - 30
	label(title, p.x+7, caption, fitted(title, room, 16), WHITE if affordable else MUTED, room)
	bullion(Vector2(r.end.x-cost_w-16, caption+0.4), 0.46)
	label(cost, r.end.x-cost_w-6, caption, 17, GOLD if affordable else RED)
	if selected:
		draw_rect(r.grow(-1), GOLD, false, 2)
	area(r, "build/" + kind)


func _selection(x: float, y: float) -> void:
	var r := Rect2(x, y, INSIDE, 63)
	var selected: int = view.selected
	if selected >= 0 and selected < game.buildings.size():
		_structure(r, selected)
	elif view.targeting or view.placing != "":
		var striking: bool = view.targeting
		var title: String = "AIRSTRIKE" if striking else game.catalog[view.placing].name.to_upper()
		var hint := "Click the ground to strike" if striking else "Place on explored ground"
		if view.placing == "refinery":
			hint = "Ore grants +55 credits per wave"
		box(r, Color("2a2b28"), GOLD, 3)
		label(title, x+12, y+18, 20, GOLD, 224)
		label(hint, x+12, y+42, 15, WHITE, 226, HORIZONTAL_ALIGNMENT_LEFT, BODY)
		button("cancel", Rect2(x+243, y+15, 33, 33), "×", false, 24)
	else:
		var chosen: bool = view.tank_selected
		var hover := menu == "" and r.has_point(pointer)
		var border := GOLD if chosen else (WHITE if hover else Color("42718a"))
		box(r, Color("233f50") if hover or chosen else Color("173242"), border, 3, 2)
		artwork(_portraits.get_icon("vanguard"), Rect2(x+7,y+5,76,53))
		label("VANGUARD", x+91, y+20, 22, WHITE)
		label("MOVING" if game.tank.moving else "SCOUT TANK", x+91, y+43, 15, CYAN)
		box(Rect2(x+246,y+18,26,26), INK, EDGE, 3)
		label("T", x+246, y+30, 17, WHITE, 26, HORIZONTAL_ALIGNMENT_CENTER)
		area(r, "tank")
		if chosen:
			button("cancel", Rect2(x+243, y+15, 33, 33), "×", false, 24)


func _structure(r: Rect2, site: int) -> void:
	var b: Dictionary = game.buildings[site]
	var x := r.position.x
	var y := r.position.y
	var title: String = game.catalog[b.kind].name.to_upper() + "    /    LV %d" % b.level
	box(r, INK, EDGE, 3)
	label(title, x+8, y+14, fitted(title, 224, 18), GOLD, 224)
	button("cancel", Rect2(x+250, y+3, 31, 22), "×", false, 19)
	var width := 139 if site > 0 else 274
	var full: bool = b.level >= 3
	var caption := "MAX LEVEL" if full else "UPGRADE   %d" % game.upgrade_cost(site)
	button("upgrade", Rect2(x+6, y+28, width, 30), caption, true, 17, full)
	if site > 0:
		button("sell", Rect2(x+151, y+28, 129, 30), "SELL   %d" % game.refund(site), false, 17)


func _controls(x: float, y: float) -> void:
	button("extensions", Rect2(x, y, 154 if sound_available else 203, 35), "EXTENSIONS", false, 18)
	var left := x + (160 if sound_available else 209)
	button("speed", Rect2(left, y, 77, 35), "")
	for dx in [13,22]:
		poly([Vector2(left+dx,y+11),Vector2(left+dx+8,y+17.5),Vector2(left+dx,y+24)], GOLD)
	label(str(speed)+"×", left+42, y+17, 21)
	if sound_available:
		button("mute", Rect2(x+243, y, 43, 35), "")
		var c := Vector2(x+262,y+17.5)
		poly([c+Vector2(-10,-4),c+Vector2(-5,-4),c+Vector2(2,-10),c+Vector2(2,10),c+Vector2(-5,4),c+Vector2(-10,4)], MUTED if muted else WHITE)
		if muted:
			line(c+Vector2(6,-4), c+Vector2(14,4), RED, 2)
			line(c+Vector2(14,-4), c+Vector2(6,4), RED, 2)
		else:
			for rad in [8,13]:
				draw_arc(c, rad, -0.78, 0.78, 12, WHITE, 2, true)


func _wave(x: float, y: float) -> void:
	var prep: bool = game.phase == "prep"
	var spent: bool = not prep and not game.strike_ready
	label("WAVE %02d" % game.wave, x, y+10, 23)
	label("/ 12", x+83, y+11, 19, MUTED)
	if prep and game.wave == 1:
		button("survey", Rect2(x+137,y-3,149,26), "CHOOSE HQ SITE", false, 16)
	else:
		var status := "%d HOSTILES" % game.remaining
		var status_w := DISPLAY.get_string_size(status, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
		draw_circle(Vector2(x+INSIDE-status_w-12,y+11), 3.5, GREEN if prep else RED, true, -1, true)
		label(status, x, y+10, 17, MUTED, INSIDE, HORIZONTAL_ALIGNMENT_RIGHT)
	for i in 12:
		draw_rect(Rect2(x+i*24, y+28, 22, 5), GOLD if i+1 == game.wave else (GREEN if i+1 < game.wave else EDGE))
	var text := "START WAVE" if prep else ("CANCEL STRIKE" if view.targeting else "AIRSTRIKE")
	button("primary", Rect2(x, y+43, INSIDE, 53), "STRIKE USED" if spent else text, true, 25, spent)
	if not spent:
		for dx in [0, 8]:
			var c := Vector2(x+249+dx,y+68)
			draw_polyline([c+Vector2(-3,-7), c+Vector2(3,0), c+Vector2(-3,7)], INK, 3.5, true)


func _tooltip() -> void:
	var key := hit(pointer)
	var x := size.x - WIDTH - 16
	if Rect2(map_rect.position.x+111, 251, 49, 28).has_point(pointer):
		key = "lookouts"
	if HINTS.has(key):
		var text: String = HINTS[key]
		var width := BODY.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+30
		var y := clampf(pointer.y, 28, size.y-28)
		box(Rect2(x-width,y-20,width,40), INK, EDGE, 3, 4)
		label(text, x-width+15, y, 16, WHITE, -1, HORIZONTAL_ALIGNMENT_LEFT, BODY)
		return
	var title := ""
	var stats := ""
	var note := ""
	if key.begins_with("build/"):
		var spec: Dictionary = game.catalog[key.trim_prefix("build/")]
		title = spec.name.to_upper()
		stats = "%d POWER" % spec.power if spec.power > 0 else "+%d POWER" % -spec.power
		if spec.damage > 0:
			stats += "     /     %d DAMAGE     /     %d RANGE" % [spec.damage, spec.range]
		if spec.income > 0:
			stats += "     /     +%d CREDITS PER WAVE" % spec.income
		note = spec.description
	elif key == "tank":
		title = "VANGUARD"
		stats = "LEVEL %d     /     %d OF %d LOOKOUTS" % [game.buildings[0].level, game.outposts.size(), Terrain.CAMPS.size()]
		note = "Scout dark terrain, collect supply crates and capture lookouts. Vanguard fires automatically."
	elif key == "upgrade" or key == "sell":
		var site: int = view.selected
		var b: Dictionary = game.buildings[site]
		title = "%s    /    LV %d" % [game.catalog[b.kind].name.to_upper(), b.level]
		stats = "%d DAMAGE     /     %d RANGE     /     %d POWER" % [b.stats.damage, b.stats.range, b.stats.power]
		if b.stats.damage == 0:
			var income: int = b.stats.income + (game.ore_bonus(b.pos) if b.kind == "refinery" else 0)
			stats = "%+d GRID CAPACITY     /     +%d CREDITS PER WAVE" % [-b.stats.power, income]
		note = "Recover %d credits and free the site." % game.refund(site) if key == "sell" else game.catalog[b.kind].description
	else:
		return
	var y := clampf(pointer.y-73, 16, size.y-170)
	box(Rect2(x-350, y, 350, 152), INK, EDGE, 4, 6)
	label(title, x-333, y+22, 21, GOLD)
	label(stats, x-333, y+50, 16, CYAN, 320)
	paragraph(note, x-333, y+70, 316, 4, WHITE, 16)
