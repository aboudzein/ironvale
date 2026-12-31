extends "res://client/ui/skin.gd"
## The entire command console occupies one continuous strip at the right.
## All hit regions use the same logical pixels as the viewport and camera.
const CityDeck = preload("res://client/ui/city_deck.gd")
const Terrain = preload("res://game/terrain.gd")
const Portraits = preload("res://client/ui/portraits.gd")
const Screens = preload("res://client/ui/screens.gd")
const SkirmishDeck = preload("res://client/ui/skirmish_deck.gd")
const Survey = preload("res://client/ui/survey.gd")
const Radar = preload("res://client/ui/radar.gd")
const WIDTH := preload("res://client/input/camera.gd").SIDEBAR
const INSIDE := 286
const PER_PAGE := 6
const HINTS := {
	"economy": "City ledger with income, ore deliveries, crew and power    C",
	"army": "Select all trained vehicles    G",
	"city": "Build housing, power, refineries and factories",
	"defense": "Defensive towers and installed weapons",
	"works": "Select the next Vehicle Works or build your first    B",
	"cancel_job": "Cancel the last order and recover its credits and alloy",
	"help": "Field manual    H", "pause": "Pause game    P", "extensions": "Manage extensions    E",
	"in": "Zoom in    +", "out": "Zoom out    −", "home": "Center on HQ and reset the view    Home",
	"speed": "Change game speed    F", "mute": "Toggle sound    M", "prev": "Previous page    [",
	"lookouts": "Scout gold flags with Vanguard to secure permanent vision.",
	"survey": "Start at a new location with HQ and a scout    N",
	"next": "Next page    ]", "cancel": "Cancel selection    Esc"
}
var has_save := false
var slots: Array[Dictionary] = []
var save_error := ""
var chosen_slot := 0
var at_title := false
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
var order_time := 0.0
var _order := ""
var bad_alert := false
var alert_time := 0.0
var map_rect := Rect2()
var fog_texture: Texture2D
var marker_positions := {}
var extension_snapshot := {}
var field_tips: Array = []
var _portraits := Portraits.new()
var _radar_title := ""
var _radar_px := 19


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
	_radar_px = fitted(Terrain.current.name.to_upper(), 86, 19, 15)
	_radar_title = map_title(86, _radar_px)
	kinds = game.catalog.keys()
	kinds.erase("hq")
	if game.no_rush:
		for key in CityDeck.CITY:
			kinds.erase(key)
		kinds = CityDeck.CITY + kinds
	page = 0
	menu = ""
	speed = 1
	alert_time = 0
	order_time = 0
	extension_snapshot = registry.structures()
	field_tips = registry.tips()
	prepare_page()
	queue_redraw()


func per_page() -> int:
	return 4 if game.no_rush else PER_PAGE


func page_count() -> int:
	return maxi(1, ceili(float(kinds.size()) / per_page()))


func switch_page(index: int) -> void:
	if game.no_rush:
		if view.planning:
			view.placing = ""
		else:
			orders.cancel()
	page = posmod(index, page_count())
	prepare_page()


func shortcut(slot: int) -> String:
	if game.no_rush and CityDeck.vehicle(self):
		return ""
	if game.no_rush and CityDeck.factory(self):
		return "train/" + CityDeck.CLASSES[slot] if slot < CityDeck.CLASSES.size() else ""
	var index := page * per_page() + slot
	return "build/" + kinds[index] if slot < per_page() and index < kinds.size() else ""


func prepare_page() -> void:
	_portraits.prepare(kinds.slice(page * per_page(), (page + 1) * per_page()), game.catalog)


func notify(text: String, bad := false) -> void:
	alert = text
	bad_alert = bad
	alert_time = 2.65


func record_order(note: String) -> void:
	_order = note
	order_time = 3.6


func _draw() -> void:
	if not game:
		return
	regions.clear()
	if at_title and menu != "survey":
		Screens.draw(self)
		return
	var x := size.x - WIDTH
	_console(x)
	x += 16
	_header(x)
	if menu == "survey":
		area(Rect2(x-16,0,WIDTH,55), "block")
		survey.draw(self)
		return
	var slot := Rect2(x + 3, 59, INSIDE - 6, 186)
	var fit := slot.size / Terrain.WORLD
	var extent := Terrain.WORLD * minf(fit.x, fit.y)
	map_rect = Rect2(slot.get_center() - extent * 0.5, extent)
	Radar.draw(self, map_rect)
	_map_controls(x)
	_resources(x)
	if game.no_rush:
		CityDeck.draw(self,x)
	else:
		_deck(x)
	_selection(x, size.y - 222)
	_controls(x, size.y - 151)
	if game.factions:
		SkirmishDeck.draw(self, x, size.y - 109)
	else:
		_wave(x, size.y - 109)
	Radar.markers(self)
	if menu != "":
		regions.clear()
		Screens.draw(self)
		return
	if order_time > 0 and alert_time <= 0 and not camera.inspecting and not view.marquee.has_area():
		var w := minf(530, BODY.get_string_size(_order, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 116)
		var receipt := Rect2(18,18,w,35)
		if not receipt.grow(15).has_point(pointer):
			box(receipt, Color("101819e6"), Color("475453"), 3)
			draw_rect(Rect2(18,19,3,33), GREEN)
			label("ORDERS", 34,35,17,GREEN)
			line(Vector2(93,27),Vector2(93,45),EDGE)
			label(_order, 107,35,16,WHITE,w-99,HORIZONTAL_ALIGNMENT_LEFT,BODY)
	_tooltip()
	if alert_time > 0:
		var w := minf(790.0, BODY.get_string_size(alert, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 54)
		var left: float = camera.field_rect().get_center().x - w * 0.5
		box(Rect2(left, 21, w, 44), Color("14181af2"), RED if bad_alert else GREEN, 3, 6)
		label(alert, left, 42, 20, RED if bad_alert else GREEN, w, HORIZONTAL_ALIGNMENT_CENTER, BODY)


func _console(x: float) -> void:
	var frame := Rect2(x, 0, WIDTH, size.y)
	area(frame, "block")
	gradient(frame, Color("343a3d"), Color("1a1e20"))
	brushed(frame, 0.9)
	# A machined bevel separates the console from the battlefield.
	for i in 4:
		draw_rect(Rect2(x-8+i*2, 0, 8-i*2, size.y), Color(0,0,0,0.13))
	draw_rect(Rect2(x, 0, 3, size.y), Color("080a0b"))
	draw_rect(Rect2(x+3, 0, 1, size.y), Color("8a9395"))
	draw_rect(Rect2(x+4, 0, 3, size.y), Color("4a5255"))
	draw_rect(Rect2(x+7, 0, 1, size.y), Color("0d1012"))
	gradient(Rect2(x+8, 0, WIDTH-8, 53), Color("454c4f"), Color("272c2f"))
	brushed(Rect2(x+8, 0, WIDTH-8, 53))
	draw_rect(Rect2(x+8, 52, WIDTH-8, 1), Color("0b0e0f"))
	draw_rect(Rect2(x+8, 53, WIDTH-8, 1), Color(1,1,1,0.12))


func _header(x: float) -> void:
	emblem(Vector2(x+27, 25), 0.76)
	label("IRONVALE", x + 59, 26, 35, WHITE, -1, HORIZONTAL_ALIGNMENT_LEFT, BRAND)
	if menu == "survey":
		return
	button("help", Rect2(x+208, 10, 35, 34), "?", false, 23)
	button("pause", Rect2(x+250, 10, 36, 34), "")
	for offset in [262, 270]:
		draw_rect(Rect2(x+offset, 20, 4, 14), WHITE)


func map_title(width: int, px: int) -> String:
	var title: String = Terrain.current.name.to_upper()
	if DISPLAY.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= width:
		return title
	while not title.is_empty() and DISPLAY.get_string_size(title + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
		title = title.left(-1)
	return title + "…"


func _map_controls(x: float) -> void:
	var c := Vector2(x+11, 265)
	draw_arc(c, 7, 0, TAU, 24, CYAN, 1.5, true)
	for direction in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		line(c + direction*4, c + direction*10, CYAN, 1.8)
	draw_circle(c, 1.7, CYAN)
	label(_radar_title, x + 27, 265, _radar_px)
	var flag := Vector2(x+119, 267)
	line(flag + Vector2(0,4), flag - Vector2(0,9), WHITE, 1.6)
	poly([flag - Vector2(0,9), flag + Vector2(10,-5), flag - Vector2(0,1)], GOLD)
	label("%d/%d" % [game.outposts.size(), Terrain.CAMPS.size()], x+133, 265, 16, MUTED)
	button("out", Rect2(x+166, 252, 31, 27), "−", false, 22)
	button("in", Rect2(x+202, 252, 31, 27), "+", false, 22)
	button("home", Rect2(x+238, 252, 48, 27), "HQ", false, 17)


func _resources(x: float) -> void:
	var hp_tint := GREEN if game.hp > 6 else RED
	var energy: int = game.used()
	var capacity: int = game.capacity()
	var load := float(energy) / maxf(1.0, capacity)
	var power_tint := CYAN if load < 0.85 else (GOLD if energy < capacity else RED)
	var power := "%d / %d" % [energy, capacity]
	var credits := str(game.credits)
	if game.no_rush:
		# Income and stock share one instrument that opens the ledger.
		well(Rect2(x, 287, 193, 124), GOLD if hit(pointer) == "economy" else Color("07090a"))
		bullion(Vector2(x+16, 299), 0.5)
		label("CREDITS", x+30, 298, 14, MUTED)
		label(credits, x+8, 319, fitted(credits, 88, 30), GOLD, 88)
		bolt(Vector2(x+110, 298), 7.5, power_tint)
		label("POWER", x+121, 298, 14, MUTED)
		label(power, x+104, 316, fitted(power, 82, 22), WHITE, 82)
		meter(Rect2(x+104, 330, 80, 4), load, power_tint)
		well(Rect2(x+197, 287, 89, 72))
		shield(Vector2(x+211, 299), 7.5, hp_tint)
		label("BASE HP", x+223, 298, 14, MUTED)
		label("%d / 20" % game.hp, x+197, 321, 22, WHITE, 89, HORIZONTAL_ALIGNMENT_CENTER)
		meter(Rect2(x+206, 341, 71, 5), game.hp / 20.0, hp_tint)
		return
	well(Rect2(x, 287, INSIDE, 73))
	for offset in [94, 192]:
		line(Vector2(x+offset,298), Vector2(x+offset,350), Color("333b3e"))
	bullion(Vector2(x+17, 303), 0.55)
	label("CREDITS", x+32, 302, 15, MUTED)
	bolt(Vector2(x+113, 303), 8.5, power_tint)
	label("POWER", x+126, 302, 15, MUTED)
	shield(Vector2(x+209, 303), 8.2, hp_tint)
	label("BASE HP", x+224, 302, 15, MUTED)
	label(credits, x+6, 325, fitted(credits, 82, 29), GOLD, 82, HORIZONTAL_ALIGNMENT_CENTER)
	label(power, x+98, 326, fitted(power, 90, 24), WHITE, 90, HORIZONTAL_ALIGNMENT_CENTER)
	label("%d / 20" % game.hp, x+195, 326, 24, WHITE, 88, HORIZONTAL_ALIGNMENT_CENTER)
	var rate := "+%d / WAVE" % game.income()
	label(rate, x+2, 347, fitted(rate,90,14), GREEN, 90, HORIZONTAL_ALIGNMENT_CENTER)
	meter(Rect2(x+104, 345, 78, 5), load, power_tint)
	meter(Rect2(x+202, 345, 74, 5), game.hp / 20.0, hp_tint)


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
	var funded: bool = game.credits >= spec.cost
	var powered: bool = game.used() + spec.power <= game.capacity()
	var ready: bool = view.planning or (funded and powered)
	var hover := menu == "" and r.has_point(pointer)
	var p := r.position
	var rim := Color("07090a")
	if selected:
		rim = GOLD
	elif hover:
		rim = Color("b9c0c0")
	box(r, Color("15191b"), rim, 3, 3)
	var stage := Rect2(p + Vector2(2,2), r.size - Vector2(4,27))
	gradient(stage, Color("4d5659") if hover else Color("3d4548"), Color("171b1d"))
	brushed(stage, 0.8)
	var light := Rect2(stage.get_center() - Vector2(58,stage.size.y*0.5), Vector2(116,stage.size.y))
	glow(light, Color(1.0,0.82,0.5,0.34) if selected else Color(0.86,0.92,0.95,0.26 if hover else 0.17))
	var art := Rect2(p + Vector2(14,6), Vector2(r.size.x-28, stage.size.y-5))
	var texture := _portraits.get_icon(kind)
	artwork(texture, Rect2(art.position + Vector2(2,4), art.size), Color(0,0,0,0.5))
	artwork(texture, art, Color.WHITE if ready else Color("8a8f90"))
	# Caption plate: name on the left, grid load on the right.
	var foot := Rect2(p.x+2, r.end.y-25, r.size.x-4, 23)
	gradient(foot, Color("343b3e"), Color("22282a"))
	draw_rect(Rect2(foot.position, Vector2(foot.size.x,1)), Color(1,1,1,0.16))
	var caption := foot.get_center().y - 0.5
	var draw := str(spec.power) if spec.power >= 0 else "+%d" % -spec.power
	var draw_w := DISPLAY.get_string_size(draw, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	var energy := RED if not powered else (GREEN if spec.power < 0 else CYAN)
	label(draw, r.end.x-draw_w-7, caption, 15, energy)
	bolt(Vector2(r.end.x-draw_w-14, caption), 6, energy)
	var room := r.size.x - draw_w - 32
	var title: String = spec.name.to_upper()
	label(title, p.x+7, caption, fitted(title, room, 17), WHITE if ready else MUTED, room)
	var cost := str(spec.cost)
	var cost_w := DISPLAY.get_string_size(cost, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	var tag := Rect2(r.end.x-cost_w-31, p.y+4, cost_w+27, 20)
	box(tag, Color("0b0e10d8"), Color.TRANSPARENT, 2)
	bullion(Vector2(tag.position.x+11, tag.get_center().y+0.5), 0.42)
	label(cost, tag.position.x+22, tag.get_center().y-0.5, 17, GOLD if funded else RED)
	keycap(Rect2(p + Vector2(5,5), Vector2(18,18)), str(index+1), selected)
	if selected:
		draw_rect(r.grow(-1), GOLD, false, 2)
	area(r, "build/" + kind)


func _selection(x: float, y: float) -> void:
	if game.no_rush and CityDeck.vehicle(self):
		return # Vehicle details already include orders and inspection.
	var r := Rect2(x, y, INSIDE, 63)
	var selected: int = view.selected
	if view.planning or view.rallying:
		plate(r, Color("314952"), Color("18292e"), CYAN)
		var text := "RALLY POINT" if view.rallying else "BUILD PLAN    /    %d SITES" % game.directives.dispatch.plans.size()
		label(text, x+12, y+18, 20, CYAN, 224)
		var hint := "Select a card or remove a site"
		if view.rallying:
			hint = "Choose explored ground"
		elif view.placing != "":
			hint = "Mark " + game.catalog[view.placing].name
		label(hint, x+12, y+42, 15, WHITE, 226, HORIZONTAL_ALIGNMENT_LEFT, BODY)
		button("cancel", Rect2(x+243, y+15, 33, 33), "×", false, 24)
	elif view.sites.size() > 1:
		_structure_group(r)
	elif selected >= 0 and selected < game.buildings.size():
		_structure(r, selected)
	elif not view.army.is_empty():
		var count: int = view.army.size() + int(view.tank_selected)
		var lead: Dictionary = game.army.get_unit(view.army[0])
		var title := "%d VEHICLES" % count + ("  •  VANGUARD" if view.tank_selected else "")
		plate(r, Color("3c4b4f"), Color("232c2f"), CYAN)
		artwork(_portraits.get_vehicle(lead.kind, lead.level), Rect2(x+5, y+6, 67, 50))
		label(title, x+75, y+19, fitted(title,161,20), WHITE, 161)
		label("Right-click to attack" if game.factions and game.phase == "combat" else "Right-click to move", x+75, y+43, 15, CYAN, 161, HORIZONTAL_ALIGNMENT_LEFT, BODY)
		button("cancel", Rect2(x+243,y+15,33,33), "×", false, 24)
	elif view.targeting or view.placing != "":
		var striking: bool = view.targeting
		var title: String = "AIRSTRIKE" if striking else game.catalog[view.placing].name.to_upper()
		var hint := ("Strike visible ground" if game.factions else "Click the ground to strike") if striking else "Place on explored ground"
		if view.placing == "refinery":
			hint = "Shorter trips earn more" if game.no_rush else "Ore grants +55 credits per wave"
		if view.placing == "factory":
			hint = "Leave room for vehicles to exit"
		plate(r, Color("4a4537"), Color("2a2822"), GOLD)
		label(title, x+12, y+18, 20, GOLD, 224)
		label(hint, x+12, y+42, 15, WHITE, 226, HORIZONTAL_ALIGNMENT_LEFT, BODY)
		button("cancel", Rect2(x+243, y+15, 33, 33), "×", false, 24)
	else:
		var chosen: bool = view.tank_selected
		var hover := menu == "" and r.has_point(pointer)
		var rim := GOLD if chosen else (Color("b9c0c0") if hover else Color("0a0d0e"))
		plate(r, Color("566064") if hover or chosen else STEEL, STEEL_LOW, rim)
		glow(Rect2(x+2,y+2,96,58), Color(0.86,0.92,0.95,0.2))
		var tier: int = game.buildings[0].level
		var icon := _portraits.get_vehicle("tank", tier)
		artwork(icon, Rect2(x+9,y+8,76,53), Color(0,0,0,0.5))
		artwork(icon, Rect2(x+7,y+5,76,53))
		label("VANGUARD", x+88, y+20, 22, WHITE)
		var state := "MOVING" if game.tank.moving else "HQ"
		label("%s   /   MK %d" % [state,tier], x+88, y+43, 15, CYAN)
		area(r, "tank")
		if chosen:
			inspect_button(Rect2(x+179,y+14,72,35))
			button("cancel", Rect2(x+253, y+14, 28, 35), "×", false, 22)
		else:
			keycap(Rect2(x+248,y+20,22,22), "T")


func inspect_button(r: Rect2) -> void:
	var caption := "FOLLOW  [I]" if view.harvester else "INSPECT  [I]"
	button("inspect", r, "BACK  [I]" if camera.inspecting else caption, false, 15 if r.size.x < 94 else 17)


func _structure_group(r: Rect2) -> void:
	var plan: Dictionary = orders.upgrade_plan()
	var x := r.position.x
	var y := r.position.y
	plate(r, STEEL, STEEL_LOW, GOLD)
	label("%d BUILDINGS" % view.sites.size(), x+9, y+14, 18, GOLD)
	var change := "%+d GRID" % -plan.power
	if not plan.issue.is_empty() and not plan.sites.is_empty():
		change = "LOW CREDITS" if game.credits < plan.credits else "LOW POWER"
	if not plan.sites.is_empty():
		label(change, x+113, y+14, 15, CYAN if plan.issue.is_empty() else RED, 125, HORIZONTAL_ALIGNMENT_RIGHT)
	button("cancel", Rect2(x+250,y+3,31,22), "×", false, 19)
	var caption := "UPGRADE %d   /   %d CREDITS    [U]" % [plan.sites.size(), plan.credits]
	if plan.sites.is_empty():
		caption = "ALL AT MAX LEVEL"
	button("upgrade", Rect2(x+6,y+28,274,30), caption, plan.issue.is_empty(), fitted(caption,260,17), plan.sites.is_empty())


func _structure(r: Rect2, site: int) -> void:
	var b: Dictionary = game.buildings[site]
	var x := r.position.x
	var y := r.position.y
	var title: String = game.catalog[b.kind].name.to_upper() + "    /    LV %d" % b.level
	plate(r)
	label(title, x+8, y+14, fitted(title, 144, 18), GOLD, 144)
	inspect_button(Rect2(x+155,y+3,91,23))
	button("cancel", Rect2(x+250, y+3, 31, 22), "×", false, 19)
	var width := 139 if site > 0 else 274
	var full: bool = b.level >= 3
	var caption := "MAX LEVEL" if full else "UPGRADE   %d   [U]" % game.upgrade_cost(site)
	button("upgrade", Rect2(x+6, y+28, width, 30), caption, true, fitted(caption, width-8, 17), full)
	if site > 0:
		button("sell", Rect2(x+151, y+28, 129, 30), "SELL   %d" % game.refund(site), false, 17)


func _controls(x: float, y: float) -> void:
	if game.no_rush:
		var auto: bool = game.directives.enabled
		var r := Rect2(x, y, 98 if sound_available else 120, 35)
		button("directives", r, "")
		draw_circle(Vector2(x+12,y+18),4.0,GREEN if auto else MUTED,true,-1,true)
		label("ORDERS", x+21, y+17, 17, GREEN if auto else WHITE)
		keycap(Rect2(r.end.x-24,y+8,17,19), "O", auto)
		button("extensions", Rect2(r.end.x+4, y, 52 if sound_available else 79, 35), "PACKS", false, 15)
	else:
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
	var building := CityDeck.settling(game)
	if game.no_rush and prep:
		label("NO RUSH", x, y+10, 22, GREEN)
	else:
		label("WAVE %02d" % game.wave, x, y+10, 23)
		label("/ 12", x+83, y+11, 19, MUTED)
	if prep and (game.wave == 1 or game.no_rush):
		button("survey", Rect2(x+137,y-3,149,26), "NEW GAME" if game.no_rush else "CHOOSE HQ SITE", false, 16)
	else:
		var status := "%d HOSTILES" % game.remaining
		var status_w := DISPLAY.get_string_size(status, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
		draw_circle(Vector2(x+INSIDE-status_w-12,y+11), 3.5, GREEN if prep else RED, true, -1, true)
		label(status, x, y+10, 17, MUTED, INSIDE, HORIZONTAL_ALIGNMENT_RIGHT)
	for i in 12:
		var pip := Rect2(x+i*24, y+29, 22, 4)
		draw_rect(pip.grow(1), Color("07090a"))
		draw_rect(pip, GOLD if i+1 == game.wave else (GREEN if i+1 < game.wave else EDGE))
	var r := Rect2(x, y+43, INSIDE, 53)
	var text := "START WAVE" if prep else ("CANCEL STRIKE" if view.targeting else "AIRSTRIKE")
	if game.no_rush and prep:
		text = "START WAVE %02d" % game.wave
	# Combat only becomes the loudest control once the city can field vehicles.
	if game.no_rush and prep:
		button("primary", r, "", not building)
		label(text, x, y+60, 24, WHITE if building else INK, INSIDE, HORIZONTAL_ALIGNMENT_CENTER)
		var note := "No timer. Build at your pace." if building else "Start when you’re ready"
		label(note, x, y+82, 15, MUTED if building else Color("3a2708"), INSIDE, HORIZONTAL_ALIGNMENT_CENTER, BODY)
	else:
		button("primary", r, "STRIKE USED" if spent else text, true, 25, spent)
	if not spent:
		for dx in [0, 8]:
			var c := Vector2(x+249+dx,y+68)
			draw_polyline([c+Vector2(-3,-7), c+Vector2(3,0), c+Vector2(-3,7)], MUTED if building else INK, 3.5, true)


func _tooltip() -> void:
	var key := hit(pointer)
	var x := size.x - WIDTH - 16
	if Rect2(map_rect.position.x+111, 251, 49, 28).has_point(pointer):
		key = "lookouts"
	if game.factions and SkirmishDeck.tooltip(self, key, x):
		return
	if key == "directives":
		var d: Dictionary = game.directives.report(game)
		var status := "ON" if d.enabled else "OFF"
		card_tip(x, "STANDING ORDERS    /    O", "SPENDING %s    •    %d PLANNED    •    L TO MARK" % [status, d.plans], d.reason if d.enabled else "Mark future sites, set army and upgrade targets, choose a rally point and keep a reserve.")
		return
	if key == "inspect":
		var note := "Return to your previous view." if camera.inspecting else "Zoom in on this selection. Press I again to return."
		if view.harvester and not camera.inspecting:
			note = "Follow this harvester to the ore and back. Press I again to return."
		card_tip(x, "INSPECT    /    I", "Q / R   ROTATE      •      HOME   RESET", note + " Pan or zoom at any time to take control.")
		return
	if key == "upgrade" and view.sites.size() > 1:
		var plan: Dictionary = orders.upgrade_plan()
		var stats := "%d CREDITS    /    %+d GRID CAPACITY" % [plan.credits, -plan.power]
		var note: String = plan.issue if not plan.issue.is_empty() else "Upgrade each eligible building by one level. Buildings at maximum level stay unchanged."
		var title := "UPGRADE 1 BUILDING" if plan.sites.size() == 1 else "UPGRADE %d BUILDINGS" % plan.sites.size()
		card_tip(x, title, stats, note)
		return
	if game.no_rush and CityDeck.tooltip(self, key, x):
		return
	if HINTS.has(key):
		var text: String = HINTS[key]
		var width := BODY.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+30
		var y := clampf(pointer.y, 28, size.y-28)
		box(Rect2(x-width,y-20,width,40), Color("14181af5"), Color("626b6e"), 3, 6)
		label(text, x-width+15, y, 16, WHITE, -1, HORIZONTAL_ALIGNMENT_LEFT, BODY)
		return
	var title := ""
	var stats := ""
	var note := ""
	if key.begins_with("build/"):
		var spec: Dictionary = game.catalog[key.trim_prefix("build/")]
		title = spec.name.to_upper()
		stats = "%d POWER" % spec.power if spec.power > 0 else "+%d POWER" % -spec.power
		if spec.sprite in ["radar", "shield"]:
			stats += "     /     %d RANGE" % spec.range
		if spec.damage > 0:
			stats += "     /     %d DAMAGE     /     %d RANGE" % [spec.damage, spec.range]
		if spec.income > 0:
			stats += "     /     +%d CREDITS PER %s" % [spec.income, "10s" if game.no_rush else "WAVE"]
		note = spec.description
		if game.no_rush and spec.sprite == "refinery":
			var load_value: Dictionary = game.hauling.reward(1)
			note = "Produce 3 alloy per cycle. Your harvester adds %d credits and %d alloy each time it unloads." % [load_value.credits, load_value.alloy]
	elif key == "tank":
		title = "VANGUARD"
		stats = "LEVEL %d     /     %d OF %d LOOKOUTS" % [game.buildings[0].level, game.outposts.size(), Terrain.CAMPS.size()]
		note = "Scout terrain, collect supplies and capture lookouts. Upgrade HQ to improve Vanguard’s gun."
	elif key == "upgrade" or key == "sell":
		var site: int = view.selected
		if site < 0 or site >= game.buildings.size():
			return
		var b: Dictionary = game.buildings[site]
		title = "%s    /    LV %d" % [game.catalog[b.kind].name.to_upper(), b.level]
		stats = "%d DAMAGE     /     %d RANGE     /     %d POWER" % [b.stats.damage, b.stats.range, b.stats.power]
		if b.sprite == "shield":
			stats = "%d / %d CHARGES     /     %d RANGE     /     %d POWER" % [b.charge, b.stats.shield, b.stats.range, b.stats.power]
		elif b.sprite == "radar":
			stats = "%d DETECTION RANGE     /     %d POWER" % [b.stats.range, b.stats.power]
		elif b.stats.damage == 0:
			var income: int = b.stats.income + (game.ore_bonus(b.pos) if not game.no_rush and b.sprite == "refinery" else 0)
			stats = "%+d GRID CAPACITY     /     +%d CREDITS PER %s" % [-b.stats.power, income, "10s" if game.no_rush else "WAVE"]
		note = "Recover %d credits and free the site." % game.refund(site) if key == "sell" else game.catalog[b.kind].description
		if key == "upgrade" and b.sprite in ["shield", "radar"] and b.level < 3:
			var next: Dictionary = game.stats(b.kind, b.level + 1)
			note = "Range %d → %d." % [b.stats.range, next.range]
			if b.sprite == "shield":
				note += " Charges %d → %d." % [b.stats.shield, next.shield]
		if key == "sell" and game.no_rush and b.sprite == "refinery":
			note = "Recover %d credits. This removes the refinery, its harvester and any undelivered ore." % game.refund(site)
	else:
		return
	card_tip(x, title, stats, note)


func card_tip(x: float, title: String, stats: String, note: String) -> void:
	var r := Rect2(x-350, clampf(pointer.y-73, 16, size.y-170), 350, 152)
	box(r, Color("14181af5"), Color("626b6e"), 3, 8)
	gradient(Rect2(r.position + Vector2(1,1), Vector2(348,37)), Color("3a4246"), Color("262c2f"))
	brushed(Rect2(r.position + Vector2(1,1), Vector2(348,37)))
	draw_rect(Rect2(r.position + Vector2(1,38), Vector2(348,1)), Color("07090a"))
	label(title, x-333, r.position.y+20, 21, GOLD)
	label(stats, x-333, r.position.y+57, 16, CYAN, 320)
	paragraph(note, x-333, r.position.y+74, 316, 3, WHITE, 16)
