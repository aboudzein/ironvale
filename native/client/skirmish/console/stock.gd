extends RefCounted
## Money and metal on the left, people on the right, and the whole grid on one
## bar below. Supply marks the bar, so what runs past it is what went dark.
const Sidebar = preload("res://client/ui/sidebar.gd")
const PIP := Vector2(11, 8)


static func face(c) -> Array:
	var side = c.side
	var keep: Dictionary = c.game.find(side.hq)
	return [side.credits, side.per_minute, side.alloy, side.crew_used, side.crew_total, side.builders_used, side.builders_total,
		side.demand, side.supply, side.dark.size(), keep.get("hp", 0), keep.get("max_hp", 0), c.game.phase == "lost"]


static func draw(c, r: Rect2) -> void:
	var left := Rect2(r.position, Vector2(150, 52))
	var right := Rect2(r.position.x + 156, r.position.y, 130, 52)
	_bank(c, left)
	_people(c, right)
	_grid(c, Rect2(r.position.x, r.end.y - 24, r.size.x, 24))


static func _bank(c, r: Rect2) -> void:
	var h = c.h
	var side = c.side
	var x := r.position.x
	var y := r.position.y
	var hover: bool = r.has_point(h.pointer)
	h.well(r, h.GOLD if hover else Sidebar.GROOVE)
	h.bullion(Vector2(x+15, y+15), 0.56)
	var income: Color = h.GREEN if side.per_minute > 0 else h.MUTED
	var w := maxf(Sidebar.figure(h, Sidebar.signed(side.per_minute), x+143, y+10, 15, income, 42), 37)
	h.label("A MINUTE", x+143-w, y+22.5, 10, h.MUTED, w, Sidebar.RIGHT)
	# The bank reads first. It gives up size before it touches the income.
	var text := Sidebar.grouped(side.credits)
	var px := 26
	while px > 15 and Sidebar.span(text, px, Sidebar.figures()) > 112 - w:
		px -= 1
	h.label(text, x+28, y+15, px, h.GOLD, -1, Sidebar.LEFT, Sidebar.figures())
	h.draw_rect(Rect2(x+7, y+31, r.size.x-14, 1), Sidebar.HAIRLINE)
	Sidebar.ingots(h, Vector2(x+15, y+42), 0.72)
	var metal := Sidebar.grouped(side.alloy)
	h.label(metal, x+28, y+41, 18, Sidebar.ALLOY, -1, Sidebar.LEFT, Sidebar.figures())
	# The ingots name it well enough once the number needs the room.
	if metal.length() < 3:
		Sidebar.caption(h, "ALLOY", x+33+Sidebar.span(metal, 18, Sidebar.figures()), y+41.5, h.MUTED, -1, Sidebar.LEFT, 11)
	h.label("LEDGER", x+88, y+41.5, 13, h.WHITE if hover else h.MUTED, 36, Sidebar.RIGHT)
	h.keycap(Rect2(r.end.x-21, y+34, 15, 15), "C", hover)
	h.area(r, "economy")


static func _people(c, r: Rect2) -> void:
	var h = c.h
	var side = c.side
	h.well(r)
	var x := r.position.x
	var right := r.end.x - 7
	var step := r.size.y / 3.0
	for i in [1, 2]:
		h.draw_rect(Rect2(x+6, r.position.y + i*step, r.size.x-12, 1), Sidebar.HAIRLINE)
	var y := r.position.y + step * 0.5
	var full: bool = side.crew_used >= side.crew_total
	Sidebar.person(h, Vector2(x+12, y), 0.78, h.RED if full else Color("cfd6d3"))
	Sidebar.caption(h, "CREW", x+24, y, h.MUTED, -1, Sidebar.LEFT, 12)
	Sidebar.figure(h, "%d/%d" % [side.crew_used, side.crew_total], right, y, 15, h.RED if full else h.WHITE, 62)
	c.zone(Rect2(x, r.position.y, r.size.x, step), "crew")
	y += step
	wrench(h, Vector2(x+12, y), h.GOLD if side.builders_used > 0 else Color("cfd6d3"))
	Sidebar.caption(h, "BUILDERS", x+24, y, h.MUTED, -1, Sidebar.LEFT, 12)
	for i in 3:
		var pip := Rect2(Vector2(right - (3-i) * (PIP.x+3) + 3, y - PIP.y * 0.5), PIP)
		h.draw_rect(pip, Color("050708"))
		if i < side.builders_used:
			h.draw_rect(pip.grow(-1), h.GOLD)
		elif i < side.builders_total:
			h.draw_rect(pip.grow(-1), Color("59666a"))
		else:
			h.draw_rect(pip.grow(-0.5), Color("343d40"), false, 1)
	c.zone(Rect2(x, r.position.y + step, r.size.x, step), "builders")
	y += step
	var keep: Dictionary = c.game.find(side.hq)
	var ratio: float = float(keep.hp) / keep.max_hp if not keep.is_empty() else 0.0
	var tint: Color = h.GREEN if ratio > 0.5 else (h.GOLD if ratio > 0.25 else h.RED)
	h.shield(Vector2(x+12, y), 6.6, tint)
	Sidebar.caption(h, "HQ", x+24, y, h.MUTED, -1, Sidebar.LEFT, 12)
	if c.game.phase == "lost":
		h.label("FALLEN", x, y, 14, h.RED, right - x, Sidebar.RIGHT)
	else:
		h.meter(Rect2(x+42, y-2, 46, 4), ratio, tint)
		Sidebar.figure(h, "%d%%" % ceili(ratio * 100), right, y, 15, h.WHITE if ratio > 0.25 else h.RED, 30)
	c.zone(Rect2(x, r.position.y + step*2, r.size.x, step), "base")


static func _grid(c, r: Rect2) -> void:
	var h = c.h
	var side = c.side
	var out: int = side.dark.size()
	var strain: float = side.demand / maxf(1.0, side.supply)
	var tint: Color = h.RED if strain > 1.0 or out > 0 else (h.GOLD if strain > 0.85 else h.CYAN)
	var y := r.get_center().y - 0.5
	h.well(r, Color("8c3a2c") if out > 0 else Sidebar.GROOVE)
	h.bolt(Vector2(r.position.x+14, y+0.5), 8, tint)
	var bar := Rect2(r.position.x+28, y-4, r.size.x-36, 9)
	if out > 0:
		var tag := "%d DARK" % out
		var w := Sidebar.span(tag, 14) + 12
		var plate := Rect2(r.end.x-w-4, r.position.y+4, w, r.size.y-8)
		h.box(plate, Color("a3402f"), h.RED, 2)
		h.label(tag, plate.position.x, y, 14, h.WHITE, w, Sidebar.CENTER)
		bar.size.x -= w
	var text := "%d/%d" % [side.demand, side.supply]
	var room := Sidebar.span(text, 15, Sidebar.figures())
	bar.size.x -= room + 6
	h.label(text, bar.end.x+8, y, 15, h.RED if tint == h.RED else h.WHITE, -1, Sidebar.LEFT, Sidebar.figures())
	_gauge(h, bar, side.demand, side.supply, tint)
	c.zone(r, "grid")


## Full width is whichever is larger. The white tick is what the plants give.
static func _gauge(h, r: Rect2, demand: int, supply: int, tint: Color) -> void:
	var whole := maxf(1.0, maxi(demand, supply))
	h.draw_rect(r.grow(1), Color("050708"))
	h.draw_rect(r, Color("263034"))
	var used := r.size.x * minf(demand, supply) / whole
	h.gradient(Rect2(r.position, Vector2(used, r.size.y)), tint.lightened(0.18), tint.darkened(0.24))
	if demand > supply:
		var over := Rect2(r.position.x + used, r.position.y, r.size.x - used, r.size.y)
		h.draw_rect(over, Color("5a2018"))
		for i in floori(over.size.x / 5.0):
			h.draw_rect(Rect2(over.position.x + 2 + i * 5, over.position.y, 2, over.size.y), h.RED)
	for i in range(1, ceili(r.size.x / 11.0)):
		h.draw_rect(Rect2(r.position.x + i * 11, r.position.y, 1, r.size.y), Color(0, 0, 0, 0.38))
	h.draw_rect(Rect2(r.position.x + r.size.x * supply / whole - 1, r.position.y - 2, 2, r.size.y + 4), h.WHITE)


static func wrench(h, at: Vector2, tint: Color, k := 1.0) -> void:
	h.draw_set_transform(at, -0.78, Vector2.ONE * k)
	h.draw_rect(Rect2(-6, -1.4, 10, 2.8), tint)
	h.draw_arc(Vector2(5, 0), 2.9, 0.62, TAU - 0.62, 12, tint, 2.2, true)
	h.draw_set_transform(Vector2.ZERO)
