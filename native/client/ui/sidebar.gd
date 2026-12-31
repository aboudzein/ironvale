extends RefCounted
## Fixed modules of the command console, from the masthead down to the mission dock.
## The deck between them is the only part that grows with the window.
const Terrain = preload("res://game/terrain.gd")
const Industry = preload("res://game/industry.gd")
const Roster = preload("res://game/factions/roster.gd")
const Radar = preload("res://client/ui/radar.gd")
const DISPLAY = preload("res://assets/fonts/BarlowCondensed-Bold.ttf")
const WIDTH := preload("res://client/input/camera.gd").SIDEBAR
const INSIDE := 286.0
const ALLOY := Color("aacbff")
const QUIET := Color("7c8485")
const GROOVE := Color("07090a")
const HAIRLINE := Color("2c3437")
const FRONT := {"prep": "CEASEFIRE", "combat": "AT WAR", "won": "VICTORY", "lost": "DEFEAT"}
const LEFT := HORIZONTAL_ALIGNMENT_LEFT
const RIGHT := HORIZONTAL_ALIGNMENT_RIGHT
const CENTER := HORIZONTAL_ALIGNMENT_CENTER
static var _figures: FontVariation
static var _capitals: FontVariation


## Module bounds, measured from both ends so the dock keeps the lower edge.
static func layout(size: Vector2, no_rush: bool) -> Dictionary:
	var x := size.x - WIDTH + 16
	var stock := 92.0 if no_rush else 60.0
	var tabs := 288.0 + stock + 10
	var dock := size.y - 100
	var panel := dock - (158 if no_rush else 114)
	var deck := tabs + 33
	return {
		"map": Rect2(x+3, 58, 280, 186),
		"nav": Rect2(x, 254, INSIDE, 24),
		"stock": Rect2(x, 288, INSIDE, stock),
		"tabs": Rect2(x, tabs, INSIDE, 28),
		"deck": Rect2(x, deck, INSIDE, panel - 8 - deck),
		"panel": Rect2(x, panel, INSIDE, 104),
		"orders": Rect2(x, dock - 46, INSIDE, 36),
		"dock": Rect2(x, dock, INSIDE, 92),
	}


# --- Type and glyphs -----------------------------------------------------------

## Equal-width digits, so columns line up and counters hold still.
static func figures() -> Font:
	if not _figures:
		_figures = FontVariation.new()
		_figures.base_font = DISPLAY
		_figures.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("tnum"): 1}
	return _figures


static func _spaced() -> Font:
	if not _capitals:
		_capitals = FontVariation.new()
		_capitals.base_font = DISPLAY
		_capitals.spacing_glyph = 1
	return _capitals


static func span(text: String, px: int, font: Font = DISPLAY) -> float:
	return font.get_string_size(text, LEFT, -1, px).x


static func grouped(value: int) -> String:
	var digits := str(absi(value))
	var text := ""
	while digits.length() > 3:
		text = "," + digits.right(3) + text
		digits = digits.left(-3)
	return ("−" if value < 0 else "") + digits + text


## Small letterspaced heading. Every reading in the console is named with one.
static func caption(h, text: String, x: float, y: float, color: Color, w := -1.0, align := LEFT, px := 13) -> void:
	h.label(text, x, y, px, color, w, align, _spaced())


## Numbers finish on a shared right edge. Long ones shrink to stay inside `room`.
static func figure(h, text: String, right: float, y: float, px: int, color: Color, room := 90.0) -> float:
	while px > 11 and span(text, px, figures()) > room:
		px -= 1
	var w := span(text, px, figures())
	h.label(text, right - w, y, px, color, -1, LEFT, figures())
	return w


static func signed(value: int) -> String:
	return ("+" if value > 0 else "") + grouped(value)


## One line of prose. A long note keeps its first sentence before any word is cut.
static func sentence(h, text: String, x: float, y: float, w: float, color: Color, px := 13, align := LEFT) -> void:
	var whole := text
	if span(whole, px, h.BODY) > w and ". " in whole:
		whole = whole.get_slice(". ", 0) + "."
	if span(whole, px, h.BODY) > w:
		px -= 1
	h.label(cut(whole, w, px, h.BODY), x, y, px, color, w, align, h.BODY)


static func cut(text: String, w: float, px: int, font: Font = DISPLAY) -> String:
	if span(text, px, font) <= w:
		return text
	while text.length() > 1 and span(text + "…", px, font) > w:
		text = text.left(-1).strip_edges(false, true)
	return text + "…"


## A name at its largest fitting size. Extensions may bring longer ones than ours.
static func title(h, text: String, x: float, y: float, w: float, color: Color, px: int, least: int) -> float:
	px = h.fitted(text, w, px, least)
	text = cut(text, w, px)
	h.label(text, x, y, px, color)
	return span(text, px)


static func ingots(h, c: Vector2, k := 1.0, tint := ALLOY) -> void:
	for i in 3:
		var a := c + Vector2(-9, -5.5 + i*4.6) * k
		h.poly([a + Vector2(3,0)*k, a + Vector2(18,0)*k, a + Vector2(15,3.4)*k, a + Vector2(0,3.4)*k], tint)


static func person(h, c: Vector2, k: float, tint: Color) -> void:
	h.draw_circle(c + Vector2(0,-4)*k, 3.1*k, tint, true, -1, true)
	h.poly([c+Vector2(-6,7)*k, c+Vector2(-5.4,2.4)*k, c+Vector2(-2.6,0.4)*k, c+Vector2(2.6,0.4)*k, c+Vector2(5.4,2.4)*k, c+Vector2(6,7)*k], tint)


static func clock(h, c: Vector2, tint: Color) -> void:
	h.draw_arc(c, 5.6, 0, TAU, 20, tint, 1.5, true)
	h.draw_polyline([c + Vector2(0,-3.4), c, c + Vector2(2.6,1.3)], tint, 1.4, true)


static func truck(h, c: Vector2, tint: Color) -> void:
	h.poly([c+Vector2(-10,-5), c+Vector2(3,-5), c+Vector2(1,3), c+Vector2(-8,3)], tint)
	h.poly([c+Vector2(4,-3), c+Vector2(8,-3), c+Vector2(10,0.4), c+Vector2(10,3), c+Vector2(4,3)], tint)
	for at in [-5.5, 6.0]:
		h.draw_circle(c + Vector2(at,4.6), 2.3, tint, true, -1, true)


static func _crate(h, c: Vector2, tint: Color) -> void:
	h.poly([c+Vector2(0,-9), c+Vector2(8,-4.7), c+Vector2(0,-0.4), c+Vector2(-8,-4.7)], tint)
	h.poly([c+Vector2(-8,-3), c+Vector2(-0.8,1), c+Vector2(-0.8,9), c+Vector2(-8,5)], Color(tint, 0.72))
	h.poly([c+Vector2(8,-3), c+Vector2(0.8,1), c+Vector2(0.8,9), c+Vector2(8,5)], Color(tint, 0.5))


static func _speaker(h, c: Vector2, muted: bool) -> void:
	var tint: Color = QUIET if muted else h.WHITE
	h.poly([c+Vector2(-9,-3.4),c+Vector2(-5,-3.4),c+Vector2(0.6,-8),c+Vector2(0.6,8),c+Vector2(-5,3.4),c+Vector2(-9,3.4)], tint)
	if muted:
		h.line(c+Vector2(4,-3.4), c+Vector2(10.5,3.4), h.RED, 2)
		h.line(c+Vector2(10.5,-3.4), c+Vector2(4,3.4), h.RED, 2)
		return
	for radius in [5.0, 9.0]:
		h.draw_arc(c + Vector2(1,0), radius, -0.8, 0.8, 12, tint, 1.8, true)


static func lamp(h, c: Vector2, tint: Color, lit := true) -> void:
	h.draw_circle(c, 5.6, GROOVE, true, -1, true)
	h.draw_circle(c, 3.8, tint if lit else Color("4d5659"), true, -1, true)
	if lit:
		h.glow(Rect2(c - Vector2(14,14), Vector2(28,28)), Color(tint, 0.55))
		h.draw_circle(c - Vector2(1.1,1.2), 1.2, Color(1,1,1,0.7), true, -1, true)


# --- Surfaces ------------------------------------------------------------------

static func _notched(r: Rect2, cut: float) -> PackedVector2Array:
	return PackedVector2Array([
		r.position + Vector2(cut,0), Vector2(r.end.x, r.position.y), Vector2(r.end.x, r.end.y - cut),
		r.end - Vector2(cut,0), Vector2(r.position.x, r.end.y), r.position + Vector2(0,cut),
	])


## A plate with two sheared corners. Reserved for the console's largest commands.
static func sheared(h, r: Rect2, cut: float, top: Color, bottom: Color, rim := Color("0a0d0e")) -> void:
	h.draw_colored_polygon(_notched(Rect2(r.position + Vector2(0,2.5), r.size), cut), Color(0,0,0,0.45))
	var edge := _notched(r, cut)
	h.draw_colored_polygon(edge, rim)
	edge.append(edge[0])
	h.draw_polyline(edge, rim, 1.0, true)
	var face := _notched(r.grow(-1.5), cut - 0.6)
	var tones := PackedColorArray()
	var grain := PackedVector2Array()
	for p in face:
		tones.append(top.lerp(bottom, (p.y - r.position.y) / r.size.y))
		grain.append((p - r.position) / Vector2(h.GRAIN))
	h.draw_polygon(face, tones)
	if h._grain:
		h.draw_colored_polygon(face, Color(1,1,1,0.65), grain, h._grain)
	h.line(face[0] + Vector2(0,0.5), face[1] + Vector2(0,0.5), Color(1,1,1,0.34))
	h.line(face[5] + Vector2(0.5,0), face[0] + Vector2(0.5,0), Color(1,1,1,0.24))
	h.line(face[4] - Vector2(0,0.5), face[3] - Vector2(0,0.5), Color(0,0,0,0.4))


## Up to three readings behind one window. Green shows what the next level adds.
static func gauges(h, r: Rect2, items: Array) -> void:
	h.well(r)
	var w := r.size.x / items.size()
	var middle := r.get_center().y
	for i in items.size():
		var item: Dictionary = items[i]
		var x := r.position.x + i * w
		if i > 0:
			h.line(Vector2(x, r.position.y+6), Vector2(x, r.end.y-6), HAIRLINE)
		caption(h, item.name, x, middle-11, h.MUTED, w, CENTER, 12)
		var value := str(item.value)
		var gain := str(item.get("gain", ""))
		var px := 20
		var small := 15
		while px > 13 and span(value, px, figures()) + (span(gain, small, figures()) + 5 if gain != "" else 0.0) > w - 10:
			px -= 1
			small = mini(small, px - 2)
		var value_w := span(value, px, figures())
		var gain_w := span(gain, small, figures()) + 5 if gain != "" else 0.0
		var at := x + (w - value_w - gain_w) * 0.5
		h.label(value, at, middle+6.5, px, item.get("tint", h.WHITE), -1, LEFT, figures())
		if gain != "":
			h.label(gain, at + value_w + 5, middle+7, small, item.get("gain_tint", h.GREEN), -1, LEFT, figures())


## Content stops growing at `most`. A very tall window vents the rest.
static func vented(h, r: Rect2, most: float) -> Rect2:
	var spare := r.size.y - most - 6
	if spare < 30:
		return r
	var vent := Rect2(r.position.x, r.end.y - spare, r.size.x, spare)
	h.well(vent)
	var slats := floori((spare - 14) / 8.0)
	var y := vent.position.y + (spare - slats * 8 + 4) * 0.5
	for i in slats:
		h.draw_rect(Rect2(r.position.x+12, y+i*8, r.size.x-24, 3), Color(0,0,0,0.5))
		h.draw_rect(Rect2(r.position.x+12, y+i*8+3, r.size.x-24, 1), Color(1,1,1,0.1))
	return Rect2(r.position, Vector2(r.size.x, most))


## A command and its key, centred as one phrase.
static func keyed(h, r: Rect2, text: String, letter: String, px: int, tint: Color, lit := false) -> void:
	var w := span(text, px) + 22
	var x := r.get_center().x - w * 0.5
	var y := r.get_center().y - 0.5
	h.label(text, x, y, px, tint)
	h.keycap(Rect2(x + w - 16, y - 8, 16, 16), letter, lit)


## A bronze face marks what a selection can do. Solid gold belongs to the dock.
static func face(h, key: String, r: Rect2, ready := true, disabled := false) -> Color:
	var hover: bool = r.has_point(h.pointer) and not disabled
	h.area(r, "block" if disabled else key)
	if disabled:
		h.box(r, Color("1b2022"), Color("343b3e"), 3)
		return QUIET
	if ready:
		h.plate(r, Color("806731") if hover else Color("665329"), Color("4f3e1c") if hover else Color("3a2e17"), Color("e0a944") if hover else Color("a47b31"))
		return Color("ffe3a8")
	h.plate(r, Color("566064") if hover else h.STEEL as Color, Color("363e41") if hover else h.STEEL_LOW as Color)
	return h.WHITE


## What it does and its key on the left, what it costs on the right.
## `demand` is extra power. `strained` means power is what stops it.
static func command(h, key: String, r: Rect2, text: String, letter: String, price: int, ready := true, disabled := false, demand := 0, strained := false) -> void:
	var tint := face(h, key, r, ready, disabled)
	var y := r.get_center().y - 0.5
	if price < 0:
		h.label(text, r.position.x, y, 16, tint, r.size.x, CENTER)
		return
	h.label(text, r.position.x+10, y, 16, tint)
	var x := r.position.x + 10 + span(text, 16)
	if letter != "":
		h.keycap(Rect2(x+6, y-8, 16, 16), letter)
		x += 22
	if strained and demand == 0:
		h.label("LOW POWER", r.position.x, y, 14, h.RED, r.size.x-9, RIGHT)
		return
	var owed: Color = h.WHITE if key == "sell" else (h.GOLD if h.game.credits >= price else h.RED)
	var at := r.end.x - 9 - figure(h, grouped(price), r.end.x-9, y, 17, owed, 58)
	# The number matters more than its icon when a button gets crowded.
	if at - x > 22:
		h.bullion(Vector2(at-10, y+0.5), 0.4)
		at -= 17
	if demand != 0:
		var need: Color = h.RED if strained else (h.GREEN if demand < 0 else h.CYAN)
		var w := figure(h, str(demand) if demand > 0 else signed(-demand), at-10, y, 16, need, 40)
		h.bolt(Vector2(at-18-w, y+0.5), 6, need)


static func seam(h, x: float, y: float) -> void:
	h.draw_rect(Rect2(x-8, y, INSIDE+16, 1), GROOVE)
	h.draw_rect(Rect2(x-8, y+1, INSIDE+16, 1), Color(1,1,1,0.1))
	for side in [x-12.0, x+INSIDE+11.0]:
		h.draw_circle(Vector2(side, y+0.5), 1.9, GROOVE, true, -1, true)
		h.draw_circle(Vector2(side, y+0.1), 1.1, Color("8a9395"), true, -1, true)


# --- Modules -------------------------------------------------------------------

static func frame(h, places: Dictionary) -> void:
	var x: float = h.size.x - WIDTH
	var height: float = h.size.y
	var body := Rect2(x, 0, WIDTH, height)
	h.area(body, "block")
	h.gradient(body, Color("2d3336"), Color("171b1d"))
	h.brushed(body, 0.9)
	# A machined bevel separates the console from the battlefield.
	for i in 4:
		h.draw_rect(Rect2(x-8+i*2, 0, 8-i*2, height), Color(0,0,0,0.13))
	h.draw_rect(Rect2(x, 0, 3, height), Color("080a0b"))
	h.draw_rect(Rect2(x+3, 0, 1, height), Color("8a9395"))
	h.draw_rect(Rect2(x+4, 0, 3, height), Color("4a5255"))
	h.draw_rect(Rect2(x+7, 0, 1, height), Color("0d1012"))
	h.draw_rect(Rect2(x+WIDTH-6, 0, 1, height), Color("0d1012"))
	h.draw_rect(Rect2(x+WIDTH-5, 0, 4, height), Color("434b4e"))
	h.draw_rect(Rect2(x+WIDTH-1, 0, 1, height), Color("0d1012"))
	var top := Rect2(x+8, 0, WIDTH-14, 51)
	h.gradient(top, Color("4a5255"), Color("282e31"))
	h.brushed(top)
	h.draw_rect(Rect2(top.position.x, 50, top.size.x, 1), GROOVE)
	h.draw_rect(Rect2(top.position.x, 51, top.size.x, 1), Color(1,1,1,0.12))
	if h.menu == "survey":
		return
	x += 16
	seam(h, x, places.nav.end.y + 4)
	seam(h, x, places.stock.end.y + 4)
	# Cards sit in a recessed tray, and the tabs stand on its front edge.
	var tray := Rect2(x-8, places.tabs.end.y - 5, INSIDE+16, places.dock.position.y - places.tabs.end.y - 1)
	h.draw_rect(tray, Color(0,0,0,0.24))
	h.gradient(Rect2(tray.position, Vector2(tray.size.x, 12)), Color(0,0,0,0.42), Color(0,0,0,0))
	# The dock stands on a darker plinth, so it always anchors the console.
	var plinth := Rect2(x-8, places.dock.position.y-6, INSIDE+16, height - places.dock.position.y + 6)
	h.gradient(plinth, Color("1b2022"), Color("0e1112"))
	h.brushed(plinth, 0.6)
	seam(h, x, plinth.position.y)


static func masthead(h, x: float) -> void:
	h.emblem(Vector2(x+20, 24), 0.62)
	h.label("IRONVALE", x+45, 25, 29, h.WHITE, -1, LEFT, h.BRAND)
	if h.menu == "survey":
		return
	var keys := ["extensions", "mute", "help", "pause"]
	if not h.sound_available:
		keys.erase("mute")
	for i in keys.size():
		var r := Rect2(x + INSIDE - (keys.size()-i)*33 + 3, 10, 30, 30)
		var c := r.get_center()
		h.button(keys[i], r, "?" if keys[i] == "help" else "", false, 20)
		match keys[i]:
			"extensions": _crate(h, c, h.WHITE)
			"mute": _speaker(h, c, h.muted)
			"pause":
				for dx in [-5.0, 2.0]:
					h.draw_rect(Rect2(c + Vector2(dx,-6), Vector2(3.4,12)), h.WHITE)


static func lookouts(nav: Rect2) -> Rect2:
	return Rect2(nav.position.x+118, nav.position.y, 56, nav.size.y)


static func navigation(h, r: Rect2, title: String, px: int) -> void:
	var y := r.get_center().y
	h.label(title, r.position.x+3, y-0.5, px, h.WHITE)
	var flag := Vector2(r.position.x+123, y+2)
	h.line(flag + Vector2(0,5), flag - Vector2(0,8), h.WHITE, 1.6)
	h.poly([flag - Vector2(0,8), flag + Vector2(9,-4.5), flag - Vector2(0,1)], h.GOLD)
	var held := "%d/%d" % [h.game.outposts.size(), Terrain.CAMPS.size()]
	h.label(held, r.position.x+135, y-0.5, 15, h.MUTED, -1, LEFT, figures())
	h.button("out", Rect2(r.position.x+178, r.position.y, 30, r.size.y), "−", false, 21)
	h.button("in", Rect2(r.position.x+211, r.position.y, 30, r.size.y), "+", false, 21)
	h.button("home", Rect2(r.position.x+244, r.position.y, 42, r.size.y), "HQ", false, 16)


static func _capacities(h) -> Array:
	var g = h.game
	var used: int = g.used()
	var capacity: int = g.capacity()
	var strain := used / maxf(1.0, capacity)
	var rows := [["POWER", used, capacity, h.CYAN if strain < 0.85 else (h.GOLD if used < capacity else h.RED)]]
	if g.no_rush:
		var crew: int = g.industry.used(g.army)
		var beds: int = g.industry.capacity(g.buildings)
		rows.append(["CREW", crew, beds, Color("cfd6d3") if crew < beds else h.RED])
	rows.append(["BASE", g.hp, g.MAX_HP, h.GREEN if g.hp > 6 else h.RED])
	return rows


## Names the capacity row under the pointer, for its hint.
static func capacity_at(h, r: Rect2, at: Vector2) -> String:
	var side := Rect2(r.position.x+156, r.position.y, 130, r.size.y)
	if not side.has_point(at):
		return ""
	var rows := ["grid", "crew", "base"] if h.game.no_rush else ["grid", "base"]
	return rows[mini(rows.size()-1, int((at.y - side.position.y) / side.size.y * rows.size()))]


## Stock on the left, limits on the right. Every number ends on its own column edge.
static func stock(h, r: Rect2) -> void:
	var g = h.game
	var left := Rect2(r.position, Vector2(150, r.size.y))
	var x := r.position.x
	var y := r.position.y
	var ledger: bool = g.no_rush and left.has_point(h.pointer)
	h.well(left, h.GOLD if ledger else GROOVE)
	var middle := y + 16
	var rate := signed(g.income())
	h.bullion(Vector2(x+15, middle), 0.56)
	caption(h, "CREDITS", x+29, middle-6 if g.no_rush else middle, h.MUTED)
	figure(h, grouped(g.credits), x+143, middle, 27, h.GOLD, 62)
	if not g.no_rush:
		h.line(Vector2(x+7, y+33), Vector2(x+143, y+33), HAIRLINE)
		caption(h, "EACH WAVE", x+29, y+46, h.MUTED)
		figure(h, rate, x+143, y+46, 18, h.GREEN, 50)
	else:
		h.label(rate, x+29, middle+8, 14, h.GREEN, -1, LEFT, figures())
		var plant = g.industry
		h.line(Vector2(x+7, y+32), Vector2(x+143, y+32), HAIRLINE)
		ingots(h, Vector2(x+15, y+48), 0.78)
		caption(h, "ALLOY", x+29, y+42, h.MUTED)
		h.label(signed(plant.output(g.buildings)), x+29, y+56, 14, h.GREEN, -1, LEFT, figures())
		figure(h, grouped(plant.alloy), x+143, y+49, 27, ALLOY, 62)
		var strip := Rect2(x+3, y+65, 144, 24)
		h.plate(strip, Color("566064") if ledger else h.STEEL, Color("363e41") if ledger else h.STEEL_LOW, Color("0a0d0e"), 2)
		h.label("LEDGER", x+11, y+75.5, 15, h.GOLD if ledger else h.WHITE)
		h.keycap(Rect2(x+16+span("LEDGER", 15), y+68, 16, 15), "C")
		var wait := ceili((1.0 - plant.cycle_progress()) * Industry.CYCLE_SECONDS)
		h.label("Pays in %ds" % wait, x+74, y+75.5, 13, h.MUTED, 68, RIGHT, h.BODY)
		h.meter(Rect2(x+5, y+86, 140, 2), plant.cycle_progress(), h.GREEN)
		h.area(left, "economy")
	var right := Rect2(x+156, y, 130, r.size.y)
	h.well(right)
	var rows := _capacities(h)
	var step := right.size.y / rows.size()
	for i in rows.size():
		var top := y + i*step
		var at := Vector2(x+168, top + step*0.5 - 1)
		var tint: Color = rows[i][3]
		if i > 0:
			h.line(Vector2(x+162, top), Vector2(x+280, top), HAIRLINE)
		match rows[i][0]:
			"POWER": h.bolt(at, 9, tint)
			"CREW": person(h, at, 0.98, tint)
			"BASE": h.shield(at, 7.6, tint)
		caption(h, rows[i][0], x+180, top+12, h.MUTED)
		# The slash is the shared edge: usage ends there and capacity starts there.
		figure(h, str(rows[i][1]), x+248, top+12, 18, h.RED if tint == h.RED else h.WHITE, 64 - span(rows[i][0], 13, _spaced()))
		var limit := "/%d" % rows[i][2]
		h.label(limit, x+249, top+12.5, 14 if limit.length() < 5 else 12, h.MUTED, -1, LEFT, figures())
		h.meter(Rect2(x+180, top + step - 8, 100, 3), rows[i][1] / maxf(1.0, rows[i][2]), tint)


## Automation reports what it will do next, not just whether it is on.
static func orders(h, r: Rect2, brief: Dictionary) -> void:
	var on: bool = h.game.directives.enabled
	var hover: bool = r.has_point(h.pointer)
	var top := Color("2f4f43") if on else h.STEEL as Color
	var low := Color("1d302b") if on else h.STEEL_LOW as Color
	h.plate(r, top.lightened(0.1) if hover else top, low.lightened(0.07) if hover else low, Color("6fa581") if on else Color("0a0d0e"))
	var y := r.position.y + 10.5
	var x := r.position.x
	lamp(h, Vector2(x+15, y+0.5), h.GREEN, on)
	h.label("STANDING ORDERS", x+28, y, 16, h.WHITE)
	h.keycap(Rect2(r.end.x-23, y-8, 16, 16), "O", on)
	h.label("ON" if on else "OFF", r.end.x-62, y, 16, h.GREEN if on else h.MUTED, 33, RIGHT)
	if brief.plans > 0:
		h.label("%d PLANNED" % brief.plans, r.end.x-140, y, 14, h.CYAN, 72, RIGHT)
	var note := "Automate building, training and upgrades"
	if on:
		note = str(brief.reason) if str(brief.reason) != "" else "Watching your targets"
	sentence(h, note, x+28, r.position.y+25, r.size.x-36, Color("d5ded8") if on else h.MUTED)
	h.area(r, "directives")


## True until the city can field vehicles. Only softens the dock's command.
static func settling(g) -> bool:
	if not g.no_rush or g.phase != "prep" or g.wave > 1 or not g.army.units.is_empty():
		return false
	return not g.buildings.any(func(b: Dictionary) -> bool: return b.sprite == "factory")


## The command and the game speed never move. Only the lines above them depend
## on the kind of mission.
static func dock(h, r: Rect2) -> void:
	if h.game.factions:
		_front(h, r)
	else:
		_waves(h, r)
	_primary(h, Rect2(r.position + Vector2(0,37), Vector2(222,55)))
	_pace(h, Rect2(r.position + Vector2(228,37), Vector2(58,55)))


static func _waves(h, r: Rect2) -> void:
	var g = h.game
	var x := r.position.x
	var y := r.position.y
	var prep: bool = g.phase == "prep"
	h.label("WAVE", x+1, y+11, 24)
	var at := x + 7 + span("WAVE", 24)
	h.label("%02d" % g.wave, at, y+11, 24, h.GOLD if prep else h.WHITE, -1, LEFT, figures())
	h.label("/ 12", at + 5 + span("00", 24, figures()), y+12.5, 16, h.MUTED, -1, LEFT, figures())
	var right := r.end.x
	if prep and (g.wave == 1 or g.no_rush):
		right = _restart(h, right, y) - 12
	var hostiles := "%d HOSTILES" % g.remaining
	var hostiles_w := span(hostiles, 15)
	h.label(hostiles, right - hostiles_w, y+11, 15, h.MUTED if prep else h.WHITE)
	lamp(h, Vector2(right - hostiles_w - 11, y+11.5), h.RED, not prep)
	for i in 12:
		var pip := _pip(h, x + i*24, y+27)
		if i+1 < g.wave:
			h.draw_rect(pip, h.GREEN)
		elif i+1 == g.wave:
			h.draw_rect(pip, h.GOLD if prep else h.RED)
			if not prep:
				pip.size.x *= 1.0 - g.remaining / maxf(1.0, g.total)
				h.draw_rect(pip, h.GREEN)


## A skirmish has no waves to count. Its bar sets the two headquarters against
## each other, and the rival half stays empty while nobody can see it.
static func _front(h, r: Rect2) -> void:
	var g = h.game
	var x := r.position.x
	var y := r.position.y
	var war: bool = g.phase == "combat"
	var hq: Dictionary = g.factions.rival.sites[0]
	var seen: bool = g.intel.visible(hq.pos)
	h.label(FRONT[g.phase], x+1, y+11, 24, h.GREEN if g.phase in ["prep", "won"] else h.RED)

	var text := "RIVAL HQ"
	if war and seen:
		text += " %d%%" % clampi(floori(100.0 * hq.hp / hq.max_hp), int(hq.hp > 0), 100)
	var w := span(text, 14) + 38
	var locate := Rect2(r.end.x - w, y, w, 22)
	h.button("rival", locate, "")
	Radar.rival(h, locate.position + Vector2(14,10.5), 5.5)
	h.label(text, locate.position.x+26, y+10.5, 14)
	if g.phase == "prep":
		_restart(h, locate.position.x - 6, y)
	elif war:
		var near: int = g.enemies.filter(func(e: Dictionary) -> bool: return g.detected(e.pos)).size()
		lamp(h, Vector2(x+80, y+11.5), h.RED, near > 0)
		h.label("%s CONTACT%s" % [near if near > 0 else "NO", "" if near == 1 else "S"], x+90, y+11, 15, h.WHITE if near > 0 else h.MUTED)

	var ours: float = 6.0 * g.hp / g.MAX_HP
	var theirs: float = 6.0 * hq.hp / hq.max_hp
	for i in 6:
		var left := _pip(h, x + i*24, y+27)
		h.draw_rect(Rect2(left.position, Vector2(left.size.x * clampf(ours - i, 0, 1), left.size.y)), Radar.UNIT)
		var right := _pip(h, x + (11-i)*24, y+27)
		if seen:
			var fill := right.size.x * clampf(theirs - i, 0, 1)
			h.draw_rect(Rect2(right.end.x - fill, right.position.y, fill, right.size.y), Radar.HOSTILE)
		else:
			h.draw_rect(right, GROOVE)
			h.draw_rect(right.grow(-0.5), Color(Radar.HOSTILE, 0.5), false, 1.0)


## One empty cell of the twelve across the dock.
static func _pip(h, x: float, y: float) -> Rect2:
	var r := Rect2(x, y, 22, 4)
	h.draw_rect(r.grow(1), Color("050708"))
	h.draw_rect(r, Color("3a4245"))
	return r


## Starting over only makes sense before a battle, so the link stays quiet.
static func _restart(h, right: float, y: float) -> float:
	var r := Rect2(right - 72, y, 72, 22)
	var hover: bool = r.has_point(h.pointer)
	h.box(r, Color("30383b") if hover else Color("1f2527"), Color("4b5458"), 2)
	h.label("NEW GAME", r.position.x, r.get_center().y-0.5, 14, h.WHITE if hover else h.MUTED, r.size.x, CENTER)
	h.area(r, "survey")
	return r.position.x


## What the dock's command does next, and a line on when to use it.
static func _errand(h) -> Array:
	var g = h.game
	var skirmish: bool = g.factions != null
	if g.phase == "prep":
		var title := "DECLARE WAR" if skirmish else "START WAVE %02d" % g.wave
		if settling(g):
			return [title, "No timer. Build at your pace."]
		return [title, "Build until you’re ready" if skirmish else "Start when you’re ready"]
	if not g.strike_ready:
		return ["AIRSTRIKE", "Recharging"] if skirmish else ["STRIKE USED", "Ready again next wave"]
	if h.view.targeting:
		return ["CANCEL STRIKE", "Keep it for later"]
	return ["AIRSTRIKE", "Reaches any ground in sight" if skirmish else "One per wave. Hits a wide area."]


static func _primary(h, r: Rect2) -> void:
	var g = h.game
	var calm := settling(g)
	var spent: bool = g.phase != "prep" and not g.strike_ready
	var hover: bool = r.has_point(h.pointer) and not spent
	var text := _errand(h)
	var x := r.position.x + 16
	var y := r.position.y + 19.5
	var ink: Color = h.INK
	if spent:
		sheared(h, r, 9, Color("1f2527"), Color("171b1d"), Color("343b3e"))
		ink = QUIET
	elif calm:
		sheared(h, r, 9, Color("566064") if hover else h.STEEL, Color("363e41") if hover else h.STEEL_LOW)
		ink = h.WHITE
	else:
		h.glow(r.grow(16), Color(1.0, 0.72, 0.25, 0.2 if hover else 0.12))
		sheared(h, r, 9, Color("ffdc86") if hover else Color("f8cb69"), Color("e0a43c") if hover else Color("c78722"), Color("3a2708"))
	h.label(text[0], x, y, 25, ink)
	h.label(text[1], x, y+20.5, 13, h.MUTED if calm else (ink if spent else Color("4a330c")), r.size.x-24, LEFT, h.BODY)
	if spent and g.factions:
		var ticks: int = g.factions.strike_ticks
		var from := x + 10 + span(text[1], 13, h.BODY)
		figure(h, "%d s" % ceili(ticks / 60.0), r.end.x-16, y, 25, h.WHITE)
		h.meter(Rect2(from, y+20, r.end.x-16-from, 3), 1.0 - float(ticks) / Roster.STRIKE_DELAY, h.GOLD)
	elif not spent:
		for dx in [0, 9]:
			var c := Vector2(r.end.x-32+dx, y)
			h.draw_polyline([c+Vector2(-3.5,-8), c+Vector2(3.5,0), c+Vector2(-3.5,8)], h.MUTED if calm else ink, 3.5, true)
	h.area(r, "block" if spent else "primary")


static func _pace(h, r: Rect2) -> void:
	h.button("speed", r, "")
	for dx in [9, 17]:
		var at := r.position + Vector2(dx,13)
		h.poly([at, at + Vector2(7.5,6.5), at + Vector2(0,13)], h.GOLD)
	h.label("%d×" % h.speed, r.position.x+30, r.position.y+19, 22)
	caption(h, "SPEED", r.position.x+7, r.position.y+41, h.MUTED, -1, LEFT, 11)
	h.keycap(Rect2(r.end.x-19, r.position.y+34, 14, 14), "F")
