extends RefCounted
## Rows the cards don't need yet show the tab at work. City follows the trucks
## and Military the production lines. As later buildings fill the page, the board
## makes way for them.
const Sidebar = preload("res://client/ui/sidebar.gd")
const Rulebook = preload("res://client/skirmish/console/rulebook.gd")
const Cards = preload("res://client/skirmish/console/cards.gd")
const Freight = preload("res://client/skirmish/console/freight.gd")
const ROW := 28.0
const THIN := 20.0
const LID := 20.0


## How tall a tab's board would like to be. Zero when the tab has none.
static func wants(c, tab: String) -> float:
	match tab:
		"city": return LID + 4 + maxi(1, c.game.trucks.filter(func(t): return t.owner == c.side.id).size()) * 32
		"military": return LID + 4 + maxi(1, _producing(c).size()) * 38
	return 0.0


static func _producing(c) -> Array:
	var list := []
	for kind in Rulebook.producers():
		list.append_array(c.owned.get(kind, []).filter(func(b): return b.ready))
	return list


static func face(c, tab: String) -> Array:
	if tab == "city":
		return c.game.trucks.filter(func(t): return t.owner == c.side.id).map(func(t):
			var home: Dictionary = c.game.find(t.home)
			var stats: Dictionary = home.get("stats", {})
			return [t.home, c.truck_state(t), t.cargo, home.get("trade", ""), stats.get("load", 0), stats.get("alloy", 0)])
	if tab == "military":
		return _producing(c).map(func(b): return [b.id, b.level, b.why, b.working, b.queue.hash(), b.progress.hash()])
	return []


static func draw(c, r: Rect2, tab: String) -> void:
	var h = c.h
	h.well(r)
	if tab == "city":
		_trucks(c, r)
	else:
		_lines(c, r)


static func _lid(h, r: Rect2, title: String, note: String, tint: Color) -> Rect2:
	h.gradient(Rect2(r.position + Vector2(1,1), Vector2(r.size.x-2, LID-2)), Color("2b3336"), Color("1c2225"))
	h.draw_rect(Rect2(r.position.x+1, r.position.y+LID-1, r.size.x-2, 1), Color("0a0d0e"))
	Sidebar.caption(h, title, r.position.x+9, r.position.y+LID*0.5, h.MUTED, -1, Sidebar.LEFT, 12)
	h.label(note, r.position.x, r.position.y+LID*0.5, 13, tint, r.size.x-9, Sidebar.RIGHT)
	return Rect2(r.position + Vector2(3, LID+1), r.size - Vector2(6, LID+3))


## One row for each thing, with the last row counting whatever didn't fit.
static func _rows(h, body: Rect2, least: float, count: int, paint: Callable, rest: String) -> void:
	var room := maxi(1, floori(body.size.y / least))
	var shown := mini(room, count)
	var step := minf(body.size.y / shown, 38)
	for i in shown:
		var row := Rect2(body.position + Vector2(0, i * step), Vector2(body.size.x, step))
		if i > 0:
			h.draw_rect(Rect2(row.position.x+5, row.position.y, row.size.x-10, 1), Sidebar.HAIRLINE)
		if i == room - 1 and count > room:
			h.label(rest % (count - i), row.position.x, row.get_center().y, 13, h.MUTED, row.size.x, Sidebar.CENTER, h.BODY)
			return
		paint.call(row, i)


## When only one row is left, everything stands side by side: a picture, a word
## below it, and the last place counts the rest.
static func _tiles(h, body: Rect2, count: int, paint: Callable) -> void:
	var shown := mini(6, count)
	var w := body.size.x / shown
	for i in shown:
		var cell := Rect2(body.position + Vector2(i * w, 0), Vector2(w, body.size.y))
		if i > 0:
			h.draw_rect(Rect2(cell.position.x, cell.position.y+4, 1, cell.size.y-8), Sidebar.HAIRLINE)
		if i == shown - 1 and count > shown:
			h.label("+%d" % (count - i), cell.position.x, cell.get_center().y, 15, h.MUTED, w, Sidebar.CENTER)
			return
		paint.call(cell, i)


static func _hover(h, r: Rect2, key: String) -> void:
	if r.has_point(h.pointer):
		h.box(r.grow(-1), Color("2b3437"), Color.TRANSPARENT, 2)
	h.area(r, key)


static func _empty(h, body: Rect2, title: String, note: String) -> void:
	h.label(title, body.position.x, body.get_center().y-9, 15, Color("c4caca"), body.size.x, Sidebar.CENTER)
	h.label(Sidebar.cut(note, body.size.x-12, 13, h.BODY), body.position.x, body.get_center().y+10, 13, h.MUTED, body.size.x, Sidebar.CENTER, h.BODY)


static func _named(job: String) -> String:
	var kinds := Rulebook.structures.ids().filter(func(kind): return Rulebook.spec(kind).jobs.has(job) and Rulebook.spec(kind).price > 0)
	return " or ".join(kinds.slice(0, 2).map(func(kind): return Rulebook.name(kind)))


static func _trucks(c, r: Rect2) -> void:
	var h = c.h
	var words: Dictionary = preload("res://client/ui/city_deck.gd").HARVESTER_STATES
	var trucks: Array = c.game.trucks.filter(func(t): return t.owner == c.side.id)
	var stuck: int = trucks.filter(func(t): return c.truck_state(t) in ["idle", "blocked", "paused"]).size()
	var note := "%d WAITING" % stuck if stuck > 0 else ("%d AT WORK" % trucks.size() if not trucks.is_empty() else "")
	var body := _lid(h, r, "TRUCKS", note, h.RED if stuck > 0 else h.GREEN)
	if trucks.is_empty():
		_empty(h, body, "NO TRUCKS", "A %s sends one to the ore" % _named("truck"))
		return
	if body.size.y < THIN * 3 and trucks.size() > 2:
		_tiles(h, body, trucks.size(), func(cell: Rect2, i: int) -> void:
			var t: Dictionary = trucks[i]
			var state: String = c.truck_state(t)
			var halted := state in ["idle", "blocked", "paused"]
			_hover(h, cell, "site/%d" % t.home)
			Sidebar.truck(h, Vector2(cell.get_center().x, cell.position.y+12), h.RED if halted else h.WHITE)
			h.meter(Rect2(cell.get_center().x-16, cell.position.y+22, 32, 3), t.cargo, Sidebar.ALLOY if Freight.drives(t) else h.GOLD)
			var word: String = Freight.WORDS.get(state, "") if Freight.drives(t) else words.get(state, state.to_upper())
			h.label(word, cell.position.x, cell.end.y-8, h.fitted(word, cell.size.x-4, 12, 9), h.RED if halted else h.CYAN, cell.size.x, Sidebar.CENTER))
		return
	_rows(h, body, THIN, trucks.size(), func(row: Rect2, i: int) -> void:
		var t: Dictionary = trucks[i]
		var home: Dictionary = c.game.find(t.home)
		var state: String = c.truck_state(t)
		var halted := state in ["idle", "blocked", "paused"]
		var y := row.get_center().y - 0.5
		_hover(h, row, "site/%d" % t.home)
		Sidebar.truck(h, Vector2(row.position.x+18, y), h.RED if halted else h.WHITE)
		var freight: bool = Freight.drives(t)
		h.label(Freight.WORDS.get(state, "") if freight else words.get(state, state.to_upper()), row.position.x+36, y, 14, h.RED if halted else h.CYAN)
		h.meter(Rect2(row.position.x+106, y-1.5, 76, 4), t.cargo, Sidebar.ALLOY if freight else h.GOLD)
		if freight:
			h.label("TRADE: %s" % str(home.get("trade", "")).to_upper(), row.position.x, y, 12, h.MUTED, row.size.x-7, Sidebar.RIGHT)
		elif home.has("stats"):
			var at := row.end.x - 7 - Sidebar.figure(h, "+%d" % home.stats.get("alloy", 0), row.end.x-7, y, 14, Sidebar.ALLOY)
			Sidebar.figure(h, "+%d" % home.stats.get("load", 0), at-9, y, 14, h.GOLD), "%d more trucks")


static func _lines(c, r: Rect2) -> void:
	var h = c.h
	var list := _producing(c)
	var busy := list.filter(func(b): return not b.queue.is_empty()).size()
	var note := "%d OF %d BUSY" % [busy, list.size()] if not list.is_empty() else ""
	var body := _lid(h, r, "PRODUCTION", note, h.CYAN if busy > 0 else h.GOLD)
	if list.is_empty():
		_empty(h, body, "NOTHING TRAINS UNITS YET", "Build a %s" % _named("produce"))
		return
	if body.size.y < ROW * 2 and list.size() > 1:
		_tiles(h, body, list.size(), func(cell: Rect2, i: int) -> void:
			var b: Dictionary = list[i]
			_hover(h, cell, "site/%d" % b.id)
			Cards.structure(h, Rect2(cell.position.x+3, cell.position.y+1, cell.size.x-6, cell.size.y-15), b.kind, Color.WHITE, b.level)
			var word := "IDLE"
			if not b.working:
				word = "DARK" if b.on else "OFF"
			elif not b.queue.is_empty():
				word = "%d%%" % floori(100 * (b.progress[0] if not b.progress.is_empty() else 0.0))
			h.label(word, cell.position.x, cell.end.y-8, 13, h.RED if not b.working else (h.GOLD if b.queue.is_empty() else h.CYAN), cell.size.x, Sidebar.CENTER))
		return
	_rows(h, body, ROW, list.size(), func(row: Rect2, i: int) -> void:
		var b: Dictionary = list[i]
		var y := row.get_center().y - 0.5
		_hover(h, row, "site/%d" % b.id)
		Cards.structure(h, Rect2(row.position.x+4, row.position.y+2, 36, row.size.y-4), b.kind, Color.WHITE, b.level)
		h.label("LV %d" % b.level, row.position.x+43, y, 13, h.GOLD)
		if not b.working:
			h.label(Sidebar.cut(b.why, 170, 13, h.BODY), row.position.x+74, y, 13, h.RED, -1, Sidebar.LEFT, h.BODY)
			return
		if b.queue.is_empty():
			h.label("IDLE", row.position.x+74, y, 14, h.GOLD)
			h.label("Pick a unit", row.position.x, y, 13, h.MUTED, row.size.x-7, Sidebar.RIGHT, h.BODY)
			return
		for j in mini(5, b.queue.size()):
			var cell := Rect2(row.position.x + 74 + j * 34, row.position.y+3, 32, row.size.y-6)
			var at_work: bool = j < b.progress.size()
			h.box(cell, Color("2f383b"), h.CYAN if at_work else Color("3a4447"), 2)
			Cards.portrait(h, cell.grow(-1.5), b.queue[j])
			if at_work:
				Cards.sweep(h, cell.grow(-1), b.progress[j])
		if b.queue.size() > 5:
			h.label("+%d" % (b.queue.size() - 5), row.position.x, y, 13, h.MUTED, row.size.x-5, Sidebar.RIGHT), "%d more lines")
