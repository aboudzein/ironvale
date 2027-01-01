extends RefCounted
## Standing orders for the whole roster. Rows come from the rule books, so the
## page holds six units or fifteen and keeps every control in the same column.
##
## It draws `player.orders.report()`:
##   enabled, reserve, alloy, priority ("city" or "army"), reason, last, plans, rally
##   targets, active, queued    unit id -> count
##   levels                     building id -> level to reach, 1 is off
##   rebuild, repair, replace, fill    on or off
##   retreat                    health percentage, 0 to 80
##   cuts                       power groups, the first goes dark first
##
## and sends these to `player.orders.change()`:
##   auto/toggle  auto/priority/<city|army>  auto/preset/<industry|army|defense>
##   auto/more/<unit|reserve|alloy|retreat>  auto/less/<the same>
##   auto/tier/<building>/<1|2|3>  auto/<rebuild|repair|replace|fill>
##   auto/cut/<group>/<up|down>  auto/undo  auto/clear_rally
const Sidebar = preload("res://client/ui/sidebar.gd")
const Old = preload("res://client/ui/standing_panel.gd")
const Rulebook = preload("res://client/skirmish/console/rulebook.gd")
const Cards = preload("res://client/skirmish/console/cards.gd")
const MARGIN := 24.0
const HEAD := 34.0
const MOST := {"unit": 99, "reserve": 10000, "alloy": 500, "retreat": 80}
const RULES := [
	["rebuild", "REBUILD LOSSES", "Needs an Engineering Yard"],
	["repair", "REPAIR DAMAGE", "Worst damage first"],
	["replace", "REPLACE UNITS", "Trains back up to the army targets"],
	["fill", "FILL BUNKERS", "Free squads walk to empty places"],
]
const GROUPS := {
	"research": "RESEARCH", "hackers": "HACKERS", "trade": "TRADE", "production": "PRODUCTION",
	"radar": "RADAR", "shields": "SHIELDS", "guns": "GUNS",
}


static func draw(c) -> void:
	var h = c.h
	var d: Dictionary = c.brief()
	var size := Vector2(minf(h.size.x - 40, 1480), clampf(h.size.y - 40, 680, 800))
	var p: Vector2 = ((h.size - size) / 2).floor()
	h.panel(Rect2(p, size))
	var inner := size.x - MARGIN * 2
	_header(c, Rect2(p + Vector2(MARGIN, 14), Vector2(inner, 62)), d)
	var top := p.y + 88
	var tall := size.y - 88 - 78
	var side := 400.0
	var wide := (inner - side - 24) * 0.5
	_army(c, Rect2(p.x + MARGIN, top, wide - 20, tall), d)
	_levels(c, Rect2(p.x + MARGIN + wide - 8, top, wide + 20, tall), d)
	var right := p.x + size.x - MARGIN - side
	var rules := roundf(tall * 0.59)
	_rules(c, Rect2(right, top, side, rules), d)
	_cuts(c, Rect2(right, top + rules + 10, side, tall - rules - 10), d)
	_footer(c, Rect2(p.x + MARGIN, p.y + size.y - 66, inner, 52), d)


static func _header(c, r: Rect2, d: Dictionary) -> void:
	var h = c.h
	var x := r.position.x
	var y := r.position.y
	h.label("COMMAND POLICY    /    PAUSED", x, y+8, 15, h.GOLD)
	h.label("STANDING ORDERS", x, y+40, 38)
	var on: bool = d.enabled
	var master := Rect2(r.end.x - 270, y+1, 270, 58)
	var state := Rect2(x + 268, y+1, master.position.x - x - 282, 58)
	h.well(state)
	Sidebar.lamp(h, state.position + Vector2(20, 19), h.GREEN, on)
	h.label("NEXT", state.position.x+36, state.position.y+19, 14, h.GOLD if on else h.MUTED)
	var next := str(d.get("reason", ""))
	if next == "":
		next = "Watching your targets." if on else "Turn automation on to start."
	Old._body(h, next, state.position.x+76, state.position.y+18.5, state.size.x-90, 16, h.WHITE)
	h.label("LAST", state.position.x+36, state.position.y+41, 14, h.MUTED)
	var last := str(d.get("last", ""))
	Old._body(h, last if last != "" else "Nothing yet", state.position.x+76, state.position.y+40.5, state.size.x-90, 15, h.MUTED)

	var hover: bool = master.has_point(h.pointer)
	h.plate(master, Color("566064") if hover else h.STEEL, Color("363e41") if hover else h.STEEL_LOW, h.GOLD if on else Color("0a0d0e"))
	h.label("AUTOMATION", master.position.x+14, master.position.y+20, 20)
	h.label("Spending on your orders" if on else "No automatic spending", master.position.x+14, master.position.y+41, 14, h.WHITE if on else h.MUTED, 176, Sidebar.LEFT, h.BODY)
	_switch(h, Rect2(master.end.x-76, master.position.y+15, 64, 28), on)
	h.area(master, "auto/toggle")


static func _switch(h, track: Rect2, on: bool) -> void:
	h.box(track, h.GOLD if on else h.INK, Color("0a0d0e") if on else h.EDGE, int(track.size.y / 2))
	var radius := track.size.y * 0.5 - 3
	var knob := Vector2(track.end.x - radius - 3 if on else track.position.x + radius + 3, track.get_center().y)
	var room := track.size.x - radius * 2 - 6
	h.label("ON" if on else "OFF", track.position.x + (2.0 if on else radius * 2 + 4), track.get_center().y-0.5, 15 if track.size.y > 24 else 13, h.INK if on else h.MUTED, room, Sidebar.CENTER)
	h.draw_circle(knob, radius, h.WHITE if on else h.MUTED, true, -1, true)


static func _box(h, r: Rect2, title: String, note := "") -> Rect2:
	h.box(r, h.INK, h.EDGE, 4)
	h.gradient(Rect2(r.position + Vector2(1,1), Vector2(r.size.x-2, HEAD-1)), Color("30383b"), Color("1f2528"))
	h.draw_rect(Rect2(r.position + Vector2(1, HEAD), Vector2(r.size.x-2, 1)), Color("070909"))
	h.draw_rect(Rect2(r.position + Vector2(1, 9), Vector2(3, 17)), h.GOLD)
	h.label(title, r.position.x+13, r.position.y+17.5, 19)
	if note != "":
		h.label(note, r.position.x, r.position.y+18, 13, h.MUTED, r.size.x-12, Sidebar.RIGHT)
	return Rect2(r.position + Vector2(0, HEAD+1), r.size - Vector2(0, HEAD+1))


static func _stepper(h, r: Rect2, key: String, value: String, at_min: bool, at_max: bool, tint: Color) -> void:
	var side := Vector2(r.size.y, r.size.y)
	h.button("auto/less/" + key, Rect2(r.position, side), "−", false, 20, at_min)
	h.button("auto/more/" + key, Rect2(Vector2(r.end.x-side.x, r.position.y), side), "+", false, 20, at_max)
	var window := Rect2(r.position.x+side.x+3, r.position.y, r.size.x-side.x*2-6, r.size.y)
	h.well(window)
	h.label(value, window.position.x+2, window.get_center().y-0.5, h.fitted(value, window.size.x-6, 20 if r.size.y > 26 else 17, 12), tint, window.size.x-4, Sidebar.CENTER, Sidebar.figures())


static func _army(c, r: Rect2, d: Dictionary) -> void:
	var h = c.h
	var kinds := Rulebook.soldiers()
	var body := _box(h, r, "ARMY TARGETS", "FIELD + QUEUE OF TARGET")
	if kinds.is_empty():
		return
	var step := minf(body.size.y / kinds.size(), 78)
	for i in kinds.size():
		var kind: String = kinds[i]
		var row := Rect2(body.position + Vector2(0, i * step), Vector2(body.size.x, step))
		var y := row.get_center().y
		if i > 0:
			h.draw_rect(Rect2(row.position.x+12, row.position.y, row.size.x-24, 1), Color("2c3437"))
		var target := int(d.targets.get(kind, 0))
		var field := int(d.active.get(kind, 0))
		var queued := int(d.queued.get(kind, 0))
		var art := Rect2(row.position.x+12, row.position.y+2, minf(step * 1.3, 84), step-4)
		Cards.portrait(h, art, kind, Color.WHITE if target > 0 or field > 0 else Color("8b9293"))
		var x := row.position.x + 20 + minf(step * 1.3, 84)
		var stepper := Rect2(row.end.x-128, y - minf(step-5, 32) * 0.5, 116, minf(step-5, 32))
		var room := stepper.position.x - x - 12
		var roomy := step >= 44
		var active: bool = target > 0 or field > 0 or queued > 0
		var title: String = Rulebook.name(kind).to_upper()
		var count := "%d" % field + (" + %d" % queued if queued > 0 else "")
		var total := field + queued
		var met: bool = target > 0 and total >= target
		if roomy:
			Sidebar.title(h, title, x, y-11, room, h.WHITE if active else h.MUTED, 18, 13)
			var note := "%d in the field, %d in line" % [field, queued]
			if target > 0:
				note += ". Target met" if met else ". %d to go" % (target - total)
			h.label(Sidebar.cut(note, room, 13, h.BODY), x, y+7, 13, h.GREEN if met else h.MUTED, -1, Sidebar.LEFT, h.BODY)
			if target > 0:
				h.meter(Rect2(x+1, y+18, room-2, 3), float(total) / target, h.GREEN if met else h.CYAN)
		else:
			Sidebar.title(h, title, x, y-1, room-64, h.WHITE if active else h.MUTED, 16, 12)
			h.label(count, x, y-1, 15, h.GREEN if met else (h.CYAN if total > 0 else Sidebar.QUIET), room-4, Sidebar.RIGHT, Sidebar.figures())
			if target > 0:
				h.meter(Rect2(x+1, row.end.y-5, room-2, 2), float(total) / target, h.GREEN if met else h.CYAN)
		_stepper(h, stepper, kind, str(target) if target > 0 else "–", target <= 0, target >= MOST.unit, h.WHITE if target > 0 else Sidebar.QUIET)


static func _levels(c, r: Rect2, d: Dictionary) -> void:
	var h = c.h
	var kinds := Rulebook.raisable().filter(func(kind): return d.levels.has(kind))
	var body := _box(h, r, "BUILDING LEVELS", "UPGRADE TO")
	if kinds.is_empty():
		return
	var columns := 2
	var lines := ceili(kinds.size() / float(columns))
	var step := minf(body.size.y / lines, 62)
	var w := body.size.x / columns
	for i in columns - 1:
		h.draw_rect(Rect2(body.position.x + (i+1) * w, body.position.y+8, 1, body.size.y-16), Color("2c3437"))
	for i in kinds.size():
		var kind: String = kinds[i]
		# Down the first column, then the second, so the tabs stay together.
		var row := Rect2(body.position + Vector2(i / lines * w, i % lines * step), Vector2(w, step))
		var y := row.get_center().y
		if i % lines > 0:
			h.draw_rect(Rect2(row.position.x+10, row.position.y, w-20, 1), Color("2c3437"))
		var level := int(d.levels.get(kind, 1))
		var have: Array = c.owned.get(kind, [])
		var count := have.size()
		var ready := have.filter(func(b): return b.ready and b.level >= level).size()
		var art := Rect2(row.position.x+8, row.position.y+2, minf(step * 1.3, 52), step-4)
		Cards.structure(h, art, kind, Color.WHITE if count > 0 else Color("7f8688"))
		var x := art.end.x + 7
		var tier := minf(26, step-5)
		var keys := Rect2(row.end.x - 10 - 82, y - tier * 0.5, 82, tier)
		var room := keys.position.x - x - 6
		var tint: Color = h.WHITE if count > 0 else h.MUTED
		var title := Rulebook.short(kind, room, 14)
		if step >= 36:
			h.label(title, x, y-8, 14, tint)
			var note := "None built"
			if count > 0:
				note = "%d of %d ready" % [ready, count] if level > 1 else "%d built" % count
			h.label(Sidebar.cut(note, room, 12, h.BODY), x, y+8, 12, h.GREEN if level > 1 and count > 0 and ready >= count else h.MUTED, -1, Sidebar.LEFT, h.BODY)
		else:
			h.label(title, x, y-0.5, 14, tint)
		_tiers(h, keys, kind, level)


## Off, two or three. One press sets it, so no press has to pass through another.
static func _tiers(h, r: Rect2, kind: String, level: int) -> void:
	h.well(r)
	var w := (r.size.x - 2) / 3.0
	for i in 3:
		var cell := Rect2(r.position.x + 1 + i * w, r.position.y+1, w, r.size.y-2)
		var hover: bool = cell.has_point(h.pointer)
		var chosen := level == i + 1
		if chosen:
			h.plate(cell, Color("5c6569"), Color("3b4447"))
			h.draw_rect(Rect2(cell.position.x+2, cell.end.y-3, cell.size.x-4, 2), h.GOLD if i > 0 else h.MUTED)
		elif hover:
			h.box(cell.grow(-1), Color("2b3235"), Color.TRANSPARENT, 2)
		h.label(["OFF", "2", "3"][i], cell.position.x, cell.get_center().y-1, 14, (h.GOLD if i > 0 else h.WHITE) if chosen else (h.WHITE if hover else h.MUTED), w, Sidebar.CENTER)
		h.area(cell, "auto/tier/%s/%d" % [kind, i+1])


static func _rules(c, r: Rect2, d: Dictionary) -> void:
	var h = c.h
	var body := _box(h, r, "RULES")
	var step := body.size.y / (RULES.size() + 4.0)
	var x := body.position.x + 13
	var right := body.end.x - 12
	var y := body.position.y + step * 0.5
	var high := minf(step - 5, 30)
	for rule in RULES:
		var on: bool = d.get(rule[0], false)
		var row := Rect2(body.position.x+4, y - step * 0.5 + 1, body.size.x-8, step-2)
		if row.has_point(h.pointer):
			h.box(row, Color("20282b"), Color.TRANSPARENT, 3)
		h.label(rule[1], x, y-0.5, 16, h.WHITE if on else h.MUTED)
		var from := x + Sidebar.span(rule[1], 16) + 10
		h.label(Sidebar.cut(rule[2], right-66-from, 13, h.BODY), from, y, 13, h.MUTED, -1, Sidebar.LEFT, h.BODY)
		_switch(h, Rect2(right-54, y-10.5, 54, 21), on)
		h.area(row, "auto/" + rule[0])
		y += step
	h.draw_rect(Rect2(x, y - step * 0.5, right-x, 1), Color("2c3437"))

	var wide := 158.0
	_line(h, x, y, "PULL UNITS BACK", "below this health")
	_stepper(h, Rect2(right-wide, y-high*0.5, wide, high), "retreat", "%d%%" % d.get("retreat", 0) if d.get("retreat", 0) > 0 else "NEVER", d.get("retreat", 0) <= 0, d.get("retreat", 0) >= MOST.retreat, h.WHITE)
	y += step
	var army: bool = d.priority == "army"
	_line(h, x, y, "SPEND FIRST ON", "")
	Old._segments(h, Rect2(right-wide, y-high*0.5, wide, high), [["auto/priority/city", "CITY", not army, true], ["auto/priority/army", "ARMY", army, true]])
	y += step
	_line(h, x, y, "KEEP CREDITS", "%s now" % Sidebar.grouped(c.side.credits))
	_stepper(h, Rect2(right-wide, y-high*0.5, wide, high), "reserve", Sidebar.grouped(int(d.reserve)), d.reserve <= 0, d.reserve >= MOST.reserve, h.GOLD)
	y += step
	_line(h, x, y, "KEEP ALLOY", "%s now" % Sidebar.grouped(c.side.alloy))
	_stepper(h, Rect2(right-wide, y-high*0.5, wide, high), "alloy", str(int(d.alloy)), d.alloy <= 0, d.alloy >= MOST.alloy, Sidebar.ALLOY)


static func _line(h, x: float, y: float, title: String, note: String) -> void:
	h.label(title, x, y-0.5, 16)
	h.label(note, x + Sidebar.span(title, 16) + 9, y, 13, h.MUTED, -1, Sidebar.LEFT, h.BODY)


## The list reads downward: the first line goes dark first, the last one never
## before everything above it.
static func _cuts(c, r: Rect2, d: Dictionary) -> void:
	var h = c.h
	var body := _box(h, r, "GOES DARK FIRST", "WHEN POWER RUNS SHORT")
	var groups: Array = d.get("cuts", [])
	if groups.is_empty():
		return
	var count := {}
	var draw_of := {}
	for b: Dictionary in c.mine:
		if b.ready and b.stats.power > 0:
			var group := Rulebook.group(b.kind)
			count[group] = count.get(group, 0) + 1
			draw_of[group] = draw_of.get(group, 0) + b.stats.power
	var step := minf(body.size.y / groups.size(), 34)
	for i in groups.size():
		var group: String = groups[i]
		var row := Rect2(body.position + Vector2(0, i * step), Vector2(body.size.x, step))
		var y := row.get_center().y
		if i > 0:
			h.draw_rect(Rect2(row.position.x+12, row.position.y, row.size.x-24, 1), Color("2c3437"))
		h.label(str(i+1), row.position.x+8, y-0.5, 15, h.RED.lerp(Sidebar.QUIET, i / float(groups.size())), 18, Sidebar.CENTER, Sidebar.figures())
		h.label(GROUPS.get(group, group.to_upper()), row.position.x+34, y-0.5, 15, h.WHITE if count.has(group) else h.MUTED)
		var note := "%d building%s" % [count[group], "" if count[group] == 1 else "s"] if count.has(group) else "None yet"
		h.label(note, row.position.x+132, y, 13, h.MUTED, 96, Sidebar.LEFT, h.BODY)
		if draw_of.has(group):
			var w := Sidebar.figure(h, str(draw_of[group]), row.end.x-84, y, 15, h.CYAN)
			h.bolt(Vector2(row.end.x-92-w, y+0.5), 5.5, h.CYAN)
		var side := minf(step-4, 24)
		for j in 2:
			var key := Rect2(row.end.x - 68 + j * 30, y - side * 0.5, 27, side)
			var stuck := i == 0 if j == 0 else i == groups.size() - 1
			h.button("auto/cut/%s/%s" % [group, ["up", "down"][j]], key, "", false, 14, stuck)
			var way := -1.0 if j == 0 else 1.0
			var at := key.get_center() - Vector2(0, 0.5)
			h.draw_polyline([at + Vector2(-5, -2.5 * way), at + Vector2(0, 2.5 * way), at + Vector2(5, -2.5 * way)], Color("565f62") if stuck else h.WHITE, 2.0, true)


static func _footer(c, r: Rect2, d: Dictionary) -> void:
	var h = c.h
	var x := r.position.x
	var y := r.position.y
	h.label("QUICK PLANS", x, y+16, 16, h.MUTED)
	h.label("Replace targets", x, y+36, 13, Sidebar.QUIET, -1, Sidebar.LEFT, h.BODY)
	x += 104
	for preset in Old.PRESETS:
		var w := 118.0
		h.button("auto/preset/" + preset[0], Rect2(x, y+4, w, 44), "")
		Old._icon(h, preset[3], Vector2(x+22, y+25.5), h.GOLD)
		h.label(preset[1], x+40, y+25.5, 16, h.WHITE, w-46, Sidebar.CENTER)
		x += w + 6
	x += 14
	var plans := int(d.get("plans", 0))
	h.label("MARKED SITES", x, y+16, 16, h.MUTED)
	h.label("%d waiting" % plans if plans > 0 else "None", x, y+36, 13, h.CYAN if plans > 0 else Sidebar.QUIET, -1, Sidebar.LEFT, h.BODY)
	x += 98
	h.button("auto/plan", Rect2(x, y+4, 84, 44), "MARK", false, 16)
	h.button("auto/undo", Rect2(x+90, y+4, 66, 44), "UNDO", false, 16, plans == 0)
	x += 176
	var point: Vector2 = d.get("rally", Vector2(-1, -1))
	var placed := point.x >= 0
	h.label("ARMY RALLY", x, y+16, 16, h.MUTED)
	h.label("Point set" if placed else "At the door", x, y+36, 13, h.GOLD if placed else Sidebar.QUIET, -1, Sidebar.LEFT, h.BODY)
	x += 92
	h.button("auto/rally", Rect2(x, y+4, 84, 44), "MOVE" if placed else "SET", false, 16)
	h.button("auto/clear_rally", Rect2(x+90, y+4, 66, 44), "CLEAR", false, 16, not placed)
	var back := Rect2(r.end.x-220, y+2, 220, 48)
	h.button("back", back, "BACK TO GAME", true, 22)
