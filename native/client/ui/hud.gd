extends "res://client/ui/skin.gd"
## The entire command console occupies one continuous strip at the right.
## All hit regions use the same logical pixels as the viewport and camera.
const Sidebar = preload("res://client/ui/sidebar.gd")
const CityDeck = preload("res://client/ui/city_deck.gd")
const Terrain = preload("res://game/terrain.gd")
const Portraits = preload("res://client/ui/portraits.gd")
const Screens = preload("res://client/ui/screens.gd")
const Survey = preload("res://client/ui/survey.gd")
const Radar = preload("res://client/ui/radar.gd")
const Console = preload("res://client/skirmish/console/console.gd")
const WIDTH := preload("res://client/input/camera.gd").SIDEBAR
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
	"next": "Next page    ]", "cancel": "Cancel selection    Esc",
	"keys": "Move the number keys to these cards",
	"start": "Send the next wave    Space", "strike": "Bomb a wide area once per wave    Space"
}
## Whether the left button is held. A test has no mouse and answers for itself.
var down := func() -> bool: return Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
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
## Draws everything for a Skirmish. Null in the wave modes.
var console: Console
## What its parts are drawn on. A test or a benchmark may bring its own.
var canvas: GDScript = preload("res://client/skirmish/console/sheet.gd")
var speed := 1
var muted := false
var smooth := false
var camera_shake := true
var display_saved := true
var sound_available := false
var music_available := false
var volumes := {}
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
var _radar_px := 18
var _shown: Array = []
var _brief := {}
var _briefed := 0


func _ready() -> void:
	add_child(_portraits)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func setup(mission, controller, viewport, registry) -> void:
	# A second click can arrive before the first drawing of the new map.
	regions.clear()
	marker_positions.clear()
	area(Rect2(Vector2.ZERO, size), "block")
	game = mission
	orders = controller
	camera = viewport
	view = orders.view
	extensions = registry
	page = 0
	menu = ""
	speed = 1
	alert_time = 0
	order_time = 0
	extension_snapshot = registry.structures()
	field_tips = registry.tips()
	if console:
		console.close()
	console = Console.new(self) if game.get("mode") == "skirmish" else null
	if console:
		queue_redraw()
		return
	_radar_px = fitted(Terrain.current.name.to_upper(), 112, 18, 14)
	_radar_title = map_title(112, _radar_px)
	_brief = {}
	kinds = game.catalog.keys()
	kinds.erase("hq")
	if game.no_rush:
		for key in CityDeck.CITY:
			kinds.erase(key)
		kinds = CityDeck.CITY + kinds
	prepare_page()
	queue_redraw()


## No Rush keeps its four city buildings on a page of their own.
func _catalog() -> Array:
	return kinds.slice(CityDeck.CITY.size()) if game.no_rush else kinds


## Taller displays show more rows instead of stretching the same six cards.
func rows() -> int:
	var deck: Rect2 = Sidebar.layout(size, game.no_rush).deck
	return clampi(floori((deck.size.y + 6) / 96.0), 2, clampi(ceili(_catalog().size() / 3.0), 2, 4))


## A catalog that overflows gives up its last slot to the page buttons.
func per_page() -> int:
	var room := rows() * 3
	return room if _catalog().size() <= room else room - 1


## Only six number keys exist, so a page moves on by six cards at most.
func _step() -> int:
	return mini(6, per_page())


func page_count() -> int:
	return maxi(1, int(game.no_rush) + ceili(float(_catalog().size()) / _step()))


## The last page repeats a few cards rather than leaving empty slots.
func first() -> int:
	return clampi((page - int(game.no_rush)) * _step(), 0, maxi(0, _catalog().size() - per_page()))


## The card on show that answers to key 1. Tall displays show more cards than keys.
func keyed() -> int:
	return maxi(0, (page - int(game.no_rush)) * 6 - first()) if per_page() > 6 else 0


func cards() -> Array:
	if game.no_rush and page == 0:
		return kinds.slice(0, CityDeck.CITY.size())
	return _catalog().slice(first(), first() + per_page())


func remaining() -> int:
	return maxi(0, _catalog().size() - first() - per_page())


func switch_page(index: int) -> void:
	if console:
		console.turn(signi(index - page))
		return
	if game.no_rush:
		if view.planning:
			view.placing = ""
		else:
			orders.cancel()
	page = posmod(index, page_count())
	prepare_page()


func shortcut(slot: int) -> String:
	if console:
		return console.card(slot)
	if game.no_rush and CityDeck.vehicle(self):
		return ""
	if game.no_rush and CityDeck.factory(self):
		return "train/" + CityDeck.CLASSES[slot] if slot < CityDeck.CLASSES.size() else ""
	var shown := cards()
	slot += keyed()
	return "build/" + shown[slot] if slot < shown.size() else ""


## Cards on show, plus every kind in a group selection.
func _pictured() -> Array:
	var list := cards()
	if view.sites.size() > 1:
		for site: int in view.sites:
			var kind: String = game.buildings[site].kind
			if kind not in list:
				list.append(kind)
	return list


func prepare_page() -> void:
	_shown = _pictured()
	_portraits.prepare(_shown, game.catalog)


func notify(text: String, bad := false) -> void:
	alert = text
	bad_alert = bad
	alert_time = 2.65


func record_order(note: String) -> void:
	_order = note
	order_time = 3.6


## A part of the console can be a few frames old, so ask whether what the pointer
## is on still exists.
func hit(at: Vector2) -> String:
	var key := super(at)
	return console.still(key) if console and menu == "" else key


func _draw() -> void:
	if not game:
		return
	regions.clear()
	if at_title and menu != "survey":
		Screens.draw(self)
		return
	if console and menu != "survey":
		console.draw()
		return
	if console:
		console.hide()
	var places := Sidebar.layout(size, console != null or game.no_rush)
	# Controls behind an open menu stay dark under the pointer.
	var aim := pointer
	if menu != "":
		pointer = Vector2(-1,-1)
	Sidebar.frame(self, places)
	Sidebar.masthead(self, places.nav.position.x)
	if menu == "survey":
		pointer = aim
		area(Rect2(size.x-WIDTH,0,WIDTH,55), "block")
		survey.draw(self)
		if console:
			Console.Doom.paused(console)
		return
	var slot: Rect2 = places.map
	var fit := slot.size / Terrain.WORLD
	var extent := Terrain.WORLD * minf(fit.x, fit.y)
	map_rect = Rect2(slot.get_center() - extent * 0.5, extent)
	Radar.draw(self, slot, map_rect)
	Sidebar.navigation(self, places.nav, _radar_title, _radar_px)
	Sidebar.stock(self, places.stock)
	# A resized window can hold a different number of cards.
	page = mini(page, page_count() - 1)
	if _pictured() != _shown:
		prepare_page()
	CityDeck.draw(self, places)
	if game.no_rush:
		Sidebar.orders(self, places.orders, _briefing())
	Sidebar.dock(self, places.dock)
	pointer = aim
	Radar.markers(self)
	if menu != "":
		regions.clear()
		Screens.draw(self)
		return
	_receipt()
	_tooltip(places)
	_toast()


## Everything the two messages at the top depend on.
func notices() -> Array:
	return [alert_time > 0, alert, bad_alert, _noting(), _order, menu, size]


func _noting() -> bool:
	return order_time > 0 and alert_time <= 0 and not camera.inspecting and not view.marquee.has_area() \
			and not _slip().grow(15).has_point(pointer)


func _slip() -> Rect2:
	return Rect2(18, 18, minf(530, BODY.get_string_size(_order, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 116), 35)


func _receipt(on = self) -> void:
	if _noting():
		var receipt := _slip()
		on.box(receipt, Color("101819e6"), Color("475453"), 3)
		on.draw_rect(Rect2(18,19,3,33), GREEN)
		on.label("ORDERS", 34,35,17,GREEN)
		on.line(Vector2(93,27),Vector2(93,45),EDGE)
		on.label(_order, 107,35,16,WHITE,receipt.size.x-99,HORIZONTAL_ALIGNMENT_LEFT,BODY)


func _toast(on = self) -> void:
	if alert_time > 0:
		var w := minf(790.0, BODY.get_string_size(alert, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 54)
		var left: float = camera.field_rect().get_center().x - w * 0.5
		on.box(Rect2(left, 21, w, 44), Color("14181af2"), RED if bad_alert else GREEN, 3, 6)
		on.label(alert, left, 42, 20, RED if bad_alert else GREEN, w, HORIZONTAL_ALIGNMENT_CENTER, BODY)


## The report rehearses every order, so twice a second is often enough.
func _briefing() -> Dictionary:
	var d = game.directives
	var now := Time.get_ticks_msec()
	if _brief.is_empty() or _brief.enabled != d.enabled or _brief.plans != d.dispatch.plans.size() or now - _briefed > 500:
		_brief = d.report(game) if d.enabled else {"enabled": false, "plans": d.dispatch.plans.size(), "reason": ""}
		_briefed = now
	return _brief


func map_title(width: int, px: int) -> String:
	var title: String = Terrain.current.name.to_upper()
	if DISPLAY.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= width:
		return title
	while not title.is_empty() and DISPLAY.get_string_size(title + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
		title = title.left(-1)
	return title + "…"


func inspect_button(r: Rect2) -> void:
	var text := "FOLLOW" if view.harvester else "INSPECT"
	button("inspect", r, "")
	label("BACK" if camera.inspecting else text, r.position.x+8, r.get_center().y-0.5, 14, CYAN if camera.inspecting else WHITE)
	keycap(Rect2(r.end.x-20, r.position.y+4, 15, 15), "I", camera.inspecting)


func _tooltip(places: Dictionary) -> void:
	var key := hit(pointer)
	var x := size.x - WIDTH - 16
	if Sidebar.lookouts(places.nav).has_point(pointer):
		key = "lookouts"
	elif key == "primary":
		key = "start" if game.phase == "prep" else ("cancel" if view.targeting else "strike")
	elif (key == "next" and remaining() == 0) or (key == "prev" and first() == 0):
		key = "keys"
	if _capacity_tip(Sidebar.capacity_at(self, places.stock, pointer), x):
		return
	if key == "directives":
		var d := _briefing()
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
		var stats := "%s CREDITS     /     %s POWER" % [Sidebar.grouped(plan.credits), Sidebar.signed(-plan.power)]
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
			note = "Range rises from %d to %d." % [b.stats.range, next.range]
			if b.sprite == "shield":
				note += " Charges rise from %d to %d." % [b.stats.shield, next.shield]
		if key == "sell" and game.no_rush and b.sprite == "refinery":
			note = "Recover %d credits. This removes the refinery, its harvester and any undelivered ore." % game.refund(site)
	else:
		return
	card_tip(x, title, stats, note)


func _capacity_tip(row: String, x: float) -> bool:
	match row:
		"grid":
			var left: int = game.capacity() - game.used()
			card_tip(x, "POWER GRID", "%d OF %d IN USE     /     %d FREE" % [game.used(), game.capacity(), left], "Every structure draws power. Build or upgrade a Power Plant to make room for more.")
		"crew":
			var plant = game.industry
			var free: int = plant.capacity(game.buildings) - plant.used(game.army)
			card_tip(x, "CREW", "%d OF %d ASSIGNED     /     %d FREE" % [plant.used(game.army), plant.capacity(game.buildings), free], "Each vehicle needs crew, and so does every order in a factory queue. HQ and Housing raise the limit.")
		"base":
			card_tip(x, "BASE HP", "%d OF %d LEFT" % [game.hp, game.MAX_HP], "Vehicles that break through to HQ take HP away. The mission is lost at zero.")
		_:
			return false
	return true


func card_tip(x: float, title: String, stats: String, note: String) -> void:
	var r := Rect2(x-350, clampf(pointer.y-73, 16, size.y-170), 350, 152)
	box(r, Color("14181af5"), Color("626b6e"), 3, 8)
	gradient(Rect2(r.position + Vector2(1,1), Vector2(348,37)), Color("3a4246"), Color("262c2f"))
	brushed(Rect2(r.position + Vector2(1,1), Vector2(348,37)))
	draw_rect(Rect2(r.position + Vector2(1,38), Vector2(348,1)), Color("07090a"))
	Sidebar.title(self, title, x-333, r.position.y+20, 316, GOLD, 21, 15)
	label(stats, x-333, r.position.y+57, 16, CYAN, 320)
	# An extension may describe its weapon in 160 characters. That takes a fourth line.
	var long := BODY.get_multiline_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, 316, 16).y > 62
	paragraph(note, x-333, r.position.y+74, 316, 4 if long else 3, WHITE, 14 if long else 16)
