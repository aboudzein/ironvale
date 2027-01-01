extends RefCounted
## The desk of a Freight Terminal: four ways to trade with today's prices, where
## each truck is on its round, and what the last trips brought.
const Sidebar = preload("res://client/ui/sidebar.gd")
const Rulebook = preload("res://client/skirmish/console/rulebook.gd")
const MODES := ["hold", "sell", "buy", "auto"]
## The round of a truck, in the order it drives.
const ROUND := ["loading", "outbound", "trading", "returning", "unloading"]
const WORDS := {
	"idle": "WAITING", "loading": "LOADING", "outbound": "OUTBOUND", "trading": "TRADING", "returning": "RETURNING", "unloading": "UNLOADING",
	"blocked": "BLOCKED", "paused": "PAUSED",
}
const KEPT := 6


static func keys() -> Array:
	return MODES.map(func(mode): return "trade/" + mode)


static func drives(t: Dictionary) -> bool:
	return t.get("kind", "") == "freight"


static func trucks(c, b: Dictionary) -> Array:
	return c.game.trucks.filter(func(t): return drives(t) and t.home == b.id)


## Trips are only counted while the screen is watching, and so start over in a
## loaded game.
static func hear(c, event: Dictionary) -> void:
	var list: Array = c.trips.get(event.id, [])
	list.push_front({"way": event.way, "amount": event.amount, "alloy": event.alloy, "at": c.game.time})
	c.trips[event.id] = list.slice(0, KEPT)


static func face(c, b: Dictionary) -> Array:
	var list := [b.id, b.level, b.trade, b.working, b.get("wait", ""), c.brief().stock.hash(), c.trips.get(b.id, []).hash(), c.side.alloy >= b.stats.lot, c.side.credits >= b.stats.buy]
	for t: Dictionary in trucks(c, b):
		list.append([t.id, c.truck_state(t), t.progress, t.cargo > 0, t.hp])
	for trip: Dictionary in c.trips.get(b.id, []):
		list.append(floori((c.game.time - trip.at) / 60.0))
	return list


static func draw(c, r: Rect2, b: Dictionary) -> void:
	var h = c.h
	var low := r.size.y < 180
	var gap := 4.0
	var modes := 46.0 if low else clampf(r.size.y * 0.3, 60, 92)
	var w := (r.size.x + gap) / MODES.size() - gap
	for i in MODES.size():
		_mode(c, Rect2(r.position + Vector2(i * (w + gap), 0), Vector2(w, modes)), b, MODES[i], i)
	var y := r.position.y + modes + (3 if low else 6)
	var fleet := trucks(c, b)
	var row := 26.0 if low else 32.0
	for i in b.stats.trucks:
		var line := Rect2(r.position.x, y, r.size.x, row)
		if i < fleet.size():
			_truck(c, line, fleet[i], b.get("wait", ""))
		else:
			h.box(line, Color("161b1d"), Color("2b3437"), 3)
			var wait: String = b.get("wait", "")
			h.label(wait if wait != "" else "A new truck is on its way", line.position.x+34, line.get_center().y-0.5, 12, h.MUTED if wait == "" else h.GOLD, -1, Sidebar.LEFT, h.BODY)
		y += row + 3
	_trips(c, Rect2(r.position.x, y + (0 if low else 2), r.size.x, r.end.y - y - (0 if low else 2)), b)


static func _mode(c, r: Rect2, b: Dictionary, mode: String, slot: int) -> void:
	var h = c.h
	var on: bool = b.trade == mode
	var hover: bool = r.has_point(h.pointer)
	h.plate(r, Color("806731") if on else (Color("566064") if hover else h.STEEL), Color("3a2e17") if on else (Color("363e41") if hover else h.STEEL_LOW), Color("e0a944") if on else Color("0a0d0e"))
	h.area(r, "trade/" + mode)
	var low := r.size.y < 58
	var top := r.position.y + (10.0 if low else 13.0)
	h.keycap(Rect2(r.position.x+4, top-6.5, 13, 13), str(slot+1), on)
	h.label(mode.to_upper(), r.position.x+17, top, 15, Color("ffe3a8") if on else h.WHITE, r.size.x-20, Sidebar.CENTER)
	var a := r.end.y - (24.0 if low else 31.0)
	var z := r.end.y - (10.0 if low else 13.0)
	match mode:
		"hold":
			h.label("Trucks", r.position.x, a, 12, h.MUTED, r.size.x, Sidebar.CENTER, h.BODY)
			h.label("stay home", r.position.x, z, 12, h.MUTED, r.size.x, Sidebar.CENTER, h.BODY)
		"auto":
			var stock: Array = c.brief().stock
			h.label("Buy < %d" % stock[0], r.position.x, a, 12, h.WHITE, r.size.x, Sidebar.CENTER, h.BODY)
			h.label("Sell > %d" % stock[1], r.position.x, z, 12, h.WHITE, r.size.x, Sidebar.CENTER, h.BODY)
		_:
			# What leaves the bank on the upper line, what comes back on the lower one.
			var price: int = b.stats[mode]
			var short: bool = c.side.alloy < b.stats.lot if mode == "sell" else c.side.credits < price
			_goods(h, r, a, mode == "sell", "−%d" % (b.stats.lot if mode == "sell" else price), h.RED if short else h.WHITE)
			_goods(h, r, z, mode == "buy", "+%d" % (b.stats.lot if mode == "buy" else price), h.GREEN)


static func _goods(h, r: Rect2, y: float, metal: bool, text: String, tint: Color) -> void:
	var w := Sidebar.span(text, 14, Sidebar.figures()) + 20
	var x := r.get_center().x - w * 0.5
	if metal:
		Sidebar.ingots(h, Vector2(x+7, y+0.5), 0.6, Sidebar.ALLOY)
	else:
		h.bullion(Vector2(x+7, y+0.5), 0.34)
	h.label(text, x+20, y, 14, tint, -1, Sidebar.LEFT, Sidebar.figures())


## Five lamps for the round, from the gate to the edge of the map and back. One
## that stands still says what it needs instead.
static func _truck(c, r: Rect2, t: Dictionary, wait: String) -> void:
	var h = c.h
	var state: String = c.truck_state(t)
	var stuck := state in ["blocked", "paused"]
	h.box(r, Color("1b2124"), Color("343d40"), 3)
	var y := r.get_center().y - 0.5
	Sidebar.truck(h, Vector2(r.position.x+17, y), h.RED if stuck else h.WHITE)
	h.label(WORDS.get(state, state.to_upper()), r.position.x+35, y, 14, h.RED if stuck else (h.MUTED if state == "idle" else h.CYAN))
	if state in ["idle", "blocked"] and wait != "":
		h.label(Sidebar.cut(wait, r.size.x-108, 12, h.BODY), r.position.x, y, 12, h.GOLD, r.size.x-8, Sidebar.RIGHT, h.BODY)
		return
	var at := ROUND.find(state)
	var from := r.position.x + 110
	var step := 22.0
	h.draw_rect(Rect2(from, y, step * 4, 1), Color("3b464a"))
	for i in ROUND.size():
		var p := Vector2(from + i * step, y + 0.5)
		h.draw_circle(p, 4.5 if i == at else 3.0, h.CYAN if i == at else (Color("5f7f88") if i < at else Color("3b464a")), true, -1, true)
		if i == at and t.progress > 0:
			h.draw_arc(p, 7.0, -PI * 0.5, -PI * 0.5 + TAU * t.progress, 20, h.WHITE, 1.5, true)
	var goods := "EMPTY"
	if t.cargo > 0:
		goods = "+%d" % ceili(t.cargo * c.game.find(t.home).stats.lot)
		Sidebar.ingots(h, Vector2(r.end.x - 18 - Sidebar.span(goods, 13), y+0.5), 0.6, Sidebar.ALLOY)
		goods = goods.trim_prefix("+")
	h.label(goods, r.position.x, y, 13, h.WHITE if t.cargo > 0 else Sidebar.QUIET, r.size.x-8, Sidebar.RIGHT)


static func _trips(c, r: Rect2, b: Dictionary) -> void:
	var h = c.h
	if r.size.y < 15:
		return
	h.well(r)
	var list: Array = c.trips.get(b.id, [])
	var room := floori((r.size.y - 2) / 17.0)
	if list.is_empty() or room < 1:
		var note := "No trips yet. Goods are lost if the truck is." if b.trade != "hold" else "Pick SELL, BUY or AUTO to send trucks out."
		h.label(Sidebar.cut(note, r.size.x-12, 12, h.BODY), r.position.x, r.position.y + minf(r.size.y * 0.5, 16) - 0.5, 12, h.MUTED, r.size.x, Sidebar.CENTER, h.BODY)
		return
	for i in mini(room, list.size()):
		var trip: Dictionary = list[i]
		var y := r.position.y + 10 + i * 17
		var sold: bool = trip.way == "sell"
		var x := r.position.x + 8
		h.label("SOLD" if sold else "BOUGHT", x, y, 12, h.MUTED)
		x += 46
		Sidebar.ingots(h, Vector2(x+6, y), 0.55, Sidebar.ALLOY)
		h.label(("−%d" if sold else "+%d") % trip.alloy, x+17, y, 13, h.WHITE if sold else h.GREEN, -1, Sidebar.LEFT, Sidebar.figures())
		x += 52
		h.bullion(Vector2(x+6, y+0.5), 0.32)
		h.label(("+%d" if sold else "−%d") % trip.amount, x+17, y, 13, h.GREEN if sold else h.WHITE, -1, Sidebar.LEFT, Sidebar.figures())
		var ago := floori((c.game.time - trip.at) / 60.0)
		h.label("Just now" if ago < 1 else "%d min ago" % ago, r.position.x, y, 12, h.MUTED, r.size.x-8, Sidebar.RIGHT, h.BODY)


## The same in one line, on the building's own panel.
static func gauge(c, r: Rect2, b: Dictionary) -> void:
	var h = c.h
	h.well(r)
	var y := r.get_center().y - 0.5
	var fleet := trucks(c, b)
	var x := r.position.x + 9
	h.label({"hold": "HOLDING", "sell": "SELLING", "buy": "BUYING", "auto": "AUTO"}.get(b.trade, ""), x, y, 15, h.MUTED if b.trade == "hold" else h.GOLD)
	for i in mini(2, fleet.size()):
		var state: String = c.truck_state(fleet[i])
		var right := r.end.x - 8 - (fleet.size() - 1 - i) * 98
		h.label(WORDS.get(state, state.to_upper()), right-72, y, 13, h.RED if state in ["blocked", "paused"] else h.CYAN, 72, Sidebar.RIGHT)
		Sidebar.truck(h, Vector2(right - 82, y), h.WHITE)
