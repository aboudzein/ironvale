extends RefCounted
## Parts that every selection panel shares: its heading, how it divides its
## height, a priced command, and a tray that counts things by kind.
const Sidebar = preload("res://client/ui/sidebar.gd")
const Rulebook = preload("res://client/skirmish/console/rulebook.gd")
const Keys = preload("res://client/skirmish/console/keys.gd")
const Cards = preload("res://client/skirmish/console/cards.gd")
const Layers = preload("res://client/skirmish/console/layers.gd")
const Signs = preload("res://client/skirmish/console/signs.gd")
const HEAD := 24.0


## Every selection opens the same way: what it is, its level, and the way out. With
## a `weapon`, the kind that carries it, also the signs of what that can hit. An
## `alarm` is red and takes that place. `clock` keeps room for seconds at the end of the badge,
## and the badge is returned, so that whoever asked can let them run there.
static func heading(c, r: Rect2, title: String, accent: Color, badge := "", tint := Color.TRANSPARENT, look := false, leave := true, weapon := "", alarm := "", clock := 0.0) -> Rect2:
	var h = c.h
	h.plate(r, Color("414b4f"), Color("20262a"))
	var lid := Rect2(r.position + Vector2(1.5, 1.5), Vector2(r.size.x-3, HEAD-1.5))
	h.gradient(lid, Color("515c61"), Color("363f43"))
	h.draw_rect(Rect2(lid.position.x, lid.end.y, lid.size.x, 1), Color("0c1012"))
	h.draw_rect(Rect2(lid.position, Vector2(3, lid.size.y)), accent)
	var y := r.position.y + 12.5
	var x := r.position.x + 11
	var right := r.end.x - (28 if leave else 6)
	if leave:
		h.button("cancel", Rect2(r.end.x-25, r.position.y+3, 21, 19), "×", false, 19)
	if look:
		var eye := Rect2(right-28, r.position.y+3, 26, 19)
		h.button("inspect", eye, "")
		h.draw_arc(eye.get_center() + Vector2(0,4), 9, PI * 1.16, PI * 1.84, 14, h.CYAN if h.camera.inspecting else h.WHITE, 1.4, true)
		h.draw_arc(eye.get_center() - Vector2(0,5), 9, PI * 0.16, PI * 0.84, 14, h.CYAN if h.camera.inspecting else h.WHITE, 1.4, true)
		h.draw_circle(eye.get_center() - Vector2(0,0.5), 2.2, h.CYAN if h.camera.inspecting else h.WHITE, true, -1, true)
		right = eye.position.x - 4
	var tag := Sidebar.span(badge, 13) + 10 + clock if badge != "" else 0.0
	var eyes := Sidebar.span(alarm, 12) + 14 if alarm != "" else sights(weapon)
	var w := Sidebar.title(h, title, x, y, right - x - tag - eyes - (6 if tag > 0 else 0), h.WHITE, 18, 13)
	var held := Rect2(x + w + 7, y-7.5, tag, 15)
	if badge != "":
		var plate := held
		var tone: Color = tint if tint.a > 0 else accent
		h.box(plate, Color("0b0e10d8"), Color(tone, 0.75), 2)
		h.label(badge, plate.position.x, y-0.5, 13, tone, tag - clock, Sidebar.CENTER)
	var plate := Rect2(x + w + tag + (11 if tag > 0 else 7), y-7.5, eyes - 4, 15)
	if alarm != "":
		h.box(plate, Color("0b0e10d8"), Color(h.RED, 0.6), 2)
		h.label(alarm, plate.position.x, y-0.5, 12, h.RED, plate.size.x, Sidebar.CENTER)
	elif eyes > 0:
		var layers := Layers.new()
		Signs.targets(h, layers, plate.grow_individual(0, 1, 0, 1), weapon)
		layers.paint()
		c.zone(plate, "aims/" + weapon)
	return held


## Room in a heading for the signs of what a kind can hit.
static func sights(kind: String) -> float:
	return Rulebook.strikes(kind).size() * 20.0 + 4 if kind != "" and Rulebook.strikes(kind) else 0.0


## A key on a button. A comma and a period are drawn larger than the font has them,
## because at the size of a letter they are a speck in the corner.
static func key(h, r: Rect2, letter: String, lit := false) -> void:
	if letter == "Enter":
		# The arrow on the key itself. The word would read like the order of that name.
		h.keycap(r, "", lit)
		var c := r.get_center()
		var ink: Color = h.INK if lit else h.WHITE
		h.draw_polyline([c + Vector2(4, -3.5), c + Vector2(4, 1.5), c + Vector2(-3.5, 1.5)], ink, 1.5, true)
		h.draw_polyline([c + Vector2(-0.5, -1.5), c + Vector2(-3.8, 1.5), c + Vector2(-0.5, 4.5)], ink, 1.5, true)
		return
	if letter not in Keys.SPOKEN:
		h.keycap(r, letter, lit)
		return
	h.keycap(r, "", lit)
	var at := r.get_center() + Vector2(0, 1)
	var tint: Color = h.INK if lit else h.WHITE
	h.draw_circle(at, 2.1, tint, true, -1, true)
	if letter == ",":
		h.draw_line(at + Vector2(1.2, 0.5), at + Vector2(-0.8, 4), tint, 1.7, true)


## Vertical room, shared out once. Short windows fold the commands into one row,
## and tall ones open a stage for the portrait.
static func measure(r: Rect2) -> Dictionary:
	var spare := r.size.y - 136
	if spare < -8:
		return {"short": true, "row": 18.0, "gauge": 25.0, "stage": 0.0, "gap": 3.0}
	if spare < 0:
		return {"short": false, "row": 20.0, "gauge": 32.0 + spare * 0.5, "stage": 0.0, "gap": 3.0 + spare * 0.2}
	var ease := clampf(spare, 0, 24)
	var stage := spare - ease
	return {"short": false, "row": 20.0 + ease * 0.2, "gauge": 32.0 + ease * 0.5, "stage": stage - 6 if stage >= 56 else 0.0, "gap": 3.0 + ease * 0.03}


## Words and a key on the left, the price on the right. Extra draw turns red
## when the grid can't carry it, because something else would go dark.
static func command(c, key: String, r: Rect2, text: String, letter := "", price := -1, ready := true, disabled := false, demand := 0) -> void:
	var h = c.h
	var tint := Sidebar.face(h, key, r, ready, disabled)
	var y := r.get_center().y - 0.5
	if price < 0:
		h.label(text, r.position.x, y, 14, tint, r.size.x, Sidebar.CENTER)
		return
	h.label(text, r.position.x+8, y, 15, tint)
	var x := r.position.x + 8 + Sidebar.span(text, 15)
	if letter != "":
		h.keycap(Rect2(x+5, y-7, 14, 14), letter)
		x += 19
	var owed: Color = h.WHITE if key == "sell" else (h.GOLD if c.side.credits >= price else h.RED)
	var at := r.end.x - 7 - Sidebar.figure(h, Sidebar.grouped(price), r.end.x-7, y, 15, owed, 52)
	# The change in power says more than a picture of gold, so that gives way first.
	var load := str(demand) if demand > 0 else Sidebar.signed(-demand)
	var wanted := Sidebar.span(load, 14, Sidebar.figures()) + 24 if demand != 0 else 0.0
	if at - x > 20 and (at - x - 16 >= wanted or at - x < wanted):
		h.bullion(Vector2(at-9, y+0.5), 0.36)
		at -= 16
	if demand != 0 and at - x >= wanted:
		var strained: bool = demand > 0 and c.side.demand + demand > c.side.supply
		var need: Color = h.RED if strained else (h.GREEN if demand < 0 else h.CYAN)
		var w := Sidebar.figure(h, load, at-8, y, 14, need, 34)
		h.bolt(Vector2(at-14-w, y+0.5), 5, need)


## Counts by kind, with average health under each when it is known.
static func kinds(c, r: Rect2, tally: Dictionary, health: Dictionary, picture: Callable) -> void:
	var h = c.h
	h.well(r)
	var held := tally.keys()
	var lines := clampi(floori(r.size.y / 30.0), 1, 4)
	var columns := 4
	if held.size() <= 4 or lines == 1:
		lines = 1
		columns = clampi(held.size(), 1, 5)
	elif held.size() <= 2 * 4:
		lines = mini(lines, 2)
	var room := lines * columns
	var cell := Vector2(r.size.x / columns, r.size.y / lines)
	for i in mini(room, held.size()):
		var box := Rect2(r.position + Vector2(i % columns, i / columns) * cell, cell)
		if i % columns > 0:
			h.draw_rect(Rect2(box.position.x, box.position.y+5, 1, cell.y-10), Sidebar.HAIRLINE)
		if i == room - 1 and held.size() > room:
			var rest := 0
			for kind in held.slice(i):
				rest += tally[kind]
			h.label("+%d MORE" % rest, box.position.x, box.get_center().y-0.5, h.fitted("+%d MORE" % rest, cell.x - 6, 14, 10), h.WHITE, cell.x, Sidebar.CENTER)
			break
		var kind: String = held[i]
		var number := "×%d" % tally[kind]
		var w := minf(38, cell.x - Sidebar.span(number, 15) - 12)
		var lift := 2.5 if health.has(kind) else 0.0
		var left := box.get_center().x - (w + 3 + Sidebar.span(number, 15)) * 0.5
		picture.call(h, Rect2(left, box.position.y+2, w, cell.y-5-lift*2), kind)
		h.label(number, left+w+3, box.get_center().y-lift, 15, h.WHITE, -1, Sidebar.LEFT, Sidebar.figures())
		if health.has(kind):
			var ratio: float = health[kind]
			h.meter(Rect2(box.position.x+8, box.end.y-6, cell.x-16, 2), ratio, h.GREEN if ratio > 0.66 else (h.GOLD if ratio > 0.33 else h.RED))
