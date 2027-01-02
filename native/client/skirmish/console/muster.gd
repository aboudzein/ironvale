extends RefCounted
## One row that selects things: Vanguard, the army, and every kind of building
## that trains units. A kind the base doesn't own yet stays dark and leads to
## its card instead.
const Sidebar = preload("res://client/ui/sidebar.gd")
const Rulebook = preload("res://client/skirmish/console/rulebook.gd")
const Cards = preload("res://client/skirmish/console/cards.gd")

const ASLEEP := Color(0.34, 0.39, 0.42)


static func face(c) -> Array:
	var scout: Dictionary = c.vanguard
	var shown: Dictionary = c.building()
	var list := [scout.get("hp", -1), scout.get("max_hp", 0), c.chosen.has(scout.get("id", 0)), c.army.size(), c.h.view.army.size() > 1,
		c.upcoming(), shown.get("kind", ""), shown.get("owner", "")]
	for kind in Rulebook.producers():
		for b: Dictionary in c.owned.get(kind, []):
			list.append([kind, b.ready, b.working, b.queue.size()])
		list.append(_busiest(c.owned.get(kind, [])))
	return list


static func draw(c, r: Rect2) -> void:
	var h = c.h
	var scout: Dictionary = c.vanguard
	var first := Rect2(r.position, Vector2(50, r.size.y))
	var lit: bool = not scout.is_empty() and c.chosen.has(scout.id)
	_plate(h, first, "tank", lit, h.CYAN)
	Cards.portrait(h, Rect2(first.position + Vector2(3,2), Vector2(36, r.size.y-7)), "vanguard", Color.WHITE if not scout.is_empty() else ASLEEP)
	h.keycap(Rect2(first.end.x-16, first.position.y+2, 14, 14), "T", lit)
	if not scout.is_empty():
		h.meter(Rect2(first.position.x+4, first.end.y-5, first.size.x-8, 2), float(scout.hp) / scout.max_hp, h.GREEN if scout.hp * 2 > scout.max_hp else h.RED)

	var army := Rect2(first.end.x+4, r.position.y, 76, r.size.y)
	var force: int = c.army.size() - int(not scout.is_empty())
	var massed: bool = h.view.army.size() > 1
	_plate(h, army, "army", massed, h.CYAN)
	h.label("ARMY", army.position.x+6, army.get_center().y-1, 14)
	var px := 18
	while Sidebar.span(str(force), px, Sidebar.figures()) > 21:
		px -= 1
	h.label(str(force), army.position.x+36, army.get_center().y-1, px, h.CYAN, 23, Sidebar.CENTER, Sidebar.figures())
	h.keycap(Rect2(army.end.x-16, army.position.y+2, 14, 14), "G", massed)

	var x := army.end.x + 5
	h.draw_rect(Rect2(x, r.position.y+3, 1, r.size.y-6), Sidebar.GROOVE)
	h.draw_rect(Rect2(x+1, r.position.y+3, 1, r.size.y-6), Color(1,1,1,0.14))
	x += 6
	var kinds := Rulebook.producers()
	if kinds.is_empty():
		return
	# The row cycles, so the key belongs to whichever icon comes next.
	var coming: int = c.upcoming()
	var turn: String = c.game.find(coming).get("kind", "") if coming else ""
	var w := (r.end.x - x + 4) / kinds.size() - 4
	for kind in kinds:
		_producer(c, Rect2(x, r.position.y, w, r.size.y), kind, kind == turn)
		x += w + 4


static func _plate(h, r: Rect2, key: String, lit: bool, accent: Color) -> void:
	var hover: bool = r.has_point(h.pointer)
	h.plate(r, Color("5c6569") if lit or hover else h.STEEL as Color, Color("3b4447") if lit or hover else h.STEEL_LOW as Color)
	if lit:
		h.draw_rect(Rect2(r.position.x+2, r.end.y-3.5, r.size.x-4, 2.5), accent)
	h.area(r, key)


static func _producer(c, r: Rect2, kind: String, next: bool) -> void:
	var h = c.h
	var owned: Array = c.owned.get(kind, [])
	var ready := owned.filter(func(b): return b.ready)
	var shown: Dictionary = c.building()
	var lit: bool = shown.get("kind", "") == kind and shown.owner == c.side.id
	_plate(h, r, "producer/" + kind, lit, h.GOLD)
	var wide := r.size.x > 62
	var art := Rect2(r.position + Vector2(3, 3), Vector2(36 if wide else r.size.x-6, r.size.y-6))
	Cards.structure(h, art, kind, Color.WHITE if not ready.is_empty() else ASLEEP)
	if wide:
		# With two producers there is room to say how busy each one is.
		var jobs := 0
		for b in ready:
			jobs += b.queue.size()
		var tail := "NONE" if owned.is_empty() else ("×%d" % jobs if jobs > 0 else "IDLE")
		if not owned.is_empty() and ready.is_empty():
			tail = "RISING"
		elif not ready.is_empty() and ready.all(func(b): return not b.working):
			tail = "DARK"
		var tint: Color = h.RED if tail == "DARK" else (h.CYAN if jobs > 0 or tail == "RISING" else h.MUTED)
		h.label(tail, art.end.x+1, r.end.y - (11 if lit else 8), h.fitted(tail, r.end.x-art.end.x-4, 14 if jobs > 0 else 12, 10), tint, r.end.x-art.end.x-4, Sidebar.CENTER)
	if ready.size() > 1:
		var at := Vector2(r.position.x + 15, r.position.y+2)
		h.box(Rect2(at - Vector2(13,0), Vector2(13,13)), Color("0b0e10e0"), Color("5b6568"), 2)
		h.label(str(ready.size()), at.x-13, at.y+6, 12, h.WHITE, 13, Sidebar.CENTER)
	if next:
		# Five kinds and more leave no room for it beside the count.
		h.keycap(Rect2(r.end.x-15, r.position.y+2 if r.size.x > 30 else r.end.y-14, 13, 12), "B")
	_work(h, r, ready)


## How far the busiest line of a kind is, in steps about as wide as a pixel of its
## hairline. Finer ones would paint the whole row again for nothing to see.
static func _busiest(ready: Array) -> float:
	var best := 0.0
	for b in ready:
		for value in b.progress:
			best = maxf(best, value)
	return ceilf(best * 32) / 32.0


static func _work(h, r: Rect2, ready: Array) -> void:
	var best := _busiest(ready)
	if best > 0:
		h.draw_rect(Rect2(r.position.x+2, r.position.y+1.5, r.size.x-4, 2), Color("10181b"))
		h.draw_rect(Rect2(r.position.x+2, r.position.y+1.5, (r.size.x-4) * best, 2), h.CYAN)
