extends RefCounted
## The units a selected building can train, one plate each, in place of the
## build cards. A plate shows the price, what the unit is good at, why it can't
## be ordered, and a clock for the one on the line.
const Sidebar = preload("res://client/ui/sidebar.gd")
const Rulebook = preload("res://client/skirmish/console/rulebook.gd")
const Cards = preload("res://client/skirmish/console/cards.gd")
const MOST := 92.0


static func face(c, b: Dictionary) -> Array:
	var side = c.side
	return [b.level, b.queue.hash(), b.progress.size(), side.credits, side.alloy, side.crew_total - side.crew_used, hash(side.get("researched"))]


static func draw(c, r: Rect2, b: Dictionary) -> void:
	var h = c.h
	var kinds := Rulebook.trained(b.kind).filter(func(kind): return not Rulebook.units.spec(kind).is_empty())
	if kinds.is_empty():
		return
	r = Sidebar.vented(h, r, kinds.size() * (MOST + 6) - 6)
	var step := (r.size.y + 6) / kinds.size()
	for i in kinds.size():
		_row(c, Rect2(r.position + Vector2(0, i*step), Vector2(r.size.x, step-6)), b, kinds[i], i)


## Orders in work, as unit and progress. A third line level trains two at once.
static func working(b: Dictionary) -> Array:
	var list := []
	for i in mini(b.progress.size(), b.queue.size()):
		list.append([b.queue[i], b.progress[i]])
	return list


static func _row(c, r: Rect2, b: Dictionary, kind: String, slot: int) -> void:
	var h = c.h
	var side = c.side
	var spec: Dictionary = Rulebook.units.spec(kind)
	var lock: bool = b.level < spec.level
	var hover: bool = r.has_point(h.pointer)
	var ordered: int = b.queue.count(kind)
	var tall := r.size.y >= 58
	if lock:
		h.box(r, Color("1a1f21"), Color("b9c0c0") if hover else Color("343b3e"), 3)
	else:
		h.plate(r, Color("566064") if hover else h.STEEL as Color, Color("363e41") if hover else h.STEEL_LOW as Color, Color("b9c0c0") if hover else Color("0a0d0e"))
	var bay := Rect2(r.position + Vector2(3,3), Vector2(clampf(r.size.y * 1.3, 62, 110), r.size.y-6))
	h.gradient(bay, Color("20272a") if lock else Color("3a4347"), Color("121618"))
	if not lock:
		h.glow(bay.grow(-2), Color(0.86,0.92,0.95,0.24))
	Cards.portrait(h, bay.grow(-2), kind, Color(0.32,0.37,0.4) if lock else Color.WHITE)
	if Rulebook.reaches_up(kind):
		Cards.skyward(h, Vector2(bay.position.x + 10, bay.end.y - 8), Color(Cards.SKY, 0.6) if lock else Cards.SKY)
	# The clock of a unit in work runs over its picture by itself, with the key and the
	# count on top of it.
	var corner := func(on) -> void:
		on.keycap(Rect2(bay.position + Vector2(3,3), Vector2(14,14)), str(slot+1))
		if ordered > 0:
			Cards.badge(on, Vector2(bay.end.x-2, bay.position.y+3), "×%d" % ordered, on.CYAN)
	if working(b).any(func(job): return job[0] == kind):
		h.above.append(func():
			for job in working(b):
				if job[0] == kind:
					Cards.sweep(c.h, bay, job[1], minf(15, bay.size.y * 0.3))
					if tall:
						c.h.label("%d%%" % floori(job[1] * 100), bay.position.x+1, bay.get_center().y+1.5, 17, Color(0,0,0,0.85), bay.size.x, Sidebar.CENTER)
						c.h.label("%d%%" % floori(job[1] * 100), bay.position.x, bay.get_center().y+0.5, 17, c.h.WHITE, bay.size.x, Sidebar.CENTER)
					break
			corner.call(c.h))
	else:
		corner.call(h)

	var x := bay.end.x + 9
	var right := r.end.x - 9
	var gap := 19.0 if tall else 9.0
	var y := r.get_center().y - (0.0 if tall else 0.5)
	var quiet: Color = Sidebar.QUIET if lock else h.WHITE
	var top := y - gap
	if lock:
		var need := "LEVEL %d" % spec.level
		Cards.padlock(h, Vector2(right - 8 - Sidebar.span(need, 14), top), h.GOLD)
		h.label(need, x, top, 14, h.GOLD, right-x, Sidebar.RIGHT)
		Sidebar.title(h, spec.name.to_upper(), x, top, right-x-60, quiet, 18, 13)
	else:
		var w := Sidebar.figure(h, Sidebar.grouped(spec.price), right, top, 18, h.GOLD if side.credits >= spec.price else h.RED)
		h.bullion(Vector2(right-10-w, top+1), 0.4)
		Sidebar.title(h, spec.name.to_upper(), x, top, right-x-w-26, quiet, 18, 13)

	# Red marks the resource that is holding an order back.
	var line := y if tall else y + gap
	var metal: Color = h.RED if side.alloy < spec.alloy and not lock else quiet
	var crew: Color = h.RED if side.crew_total - side.crew_used < spec.crew and not lock else quiet
	Sidebar.ingots(h, Vector2(x+7, line+0.5), 0.66, Sidebar.ALLOY if metal == h.WHITE else metal)
	h.label(str(spec.alloy), x+19, line, 15, metal, -1, Sidebar.LEFT, Sidebar.figures())
	Sidebar.person(h, Vector2(x+50, line), 0.78, h.MUTED if crew == h.WHITE else crew)
	h.label(str(spec.crew), x+60, line, 15, crew, -1, Sidebar.LEFT, Sidebar.figures())
	var time := Rulebook.seconds(Rulebook.units.seconds(kind))
	h.label(time, x, line, 14, quiet if lock else h.MUTED, right-x, Sidebar.RIGHT)
	Sidebar.clock(h, Vector2(right - 10 - Sidebar.span(time, 14), line), quiet if lock else h.MUTED)
	if tall:
		var note: Color = Sidebar.QUIET if lock else h.MUTED
		var stats := Rulebook.unit_stats(side, kind)
		var facts := [["DAMAGE", stats.damage], ["RANGE", roundi(stats.range)], ["HEALTH", stats.health]].filter(func(fact): return fact[1] > 0)
		_traits(h, x, y + gap, right, facts.slice(0, 2), note, quiet)
	h.area(r, "train/" + kind)


static func _traits(h, x: float, y: float, right: float, facts: Array, note: Color, tint: Color) -> void:
	for i in facts.size():
		if i == 0:
			Sidebar.caption(h, facts[i][0], x, y, note, -1, Sidebar.LEFT, 11)
			h.label(str(facts[i][1]), x + Sidebar.span(facts[i][0], 11, Sidebar._spaced()) + 5, y-0.5, 13, tint, -1, Sidebar.LEFT, Sidebar.figures())
		else:
			var w := Sidebar.figure(h, str(facts[i][1]), right, y-0.5, 13, tint)
			Sidebar.caption(h, facts[i][0], x, y, note, right-w-5-x, Sidebar.RIGHT, 11)
