extends RefCounted
## Standing orders for the whole roster, on two pages. The first has the army and the
## base, the second aircraft, ships, hackers, research, freight and what the third tier
## may do by itself. Rows come from the rule
## books, so a page holds six units or fifteen and keeps every control in the same
## column.
##
## It draws `player.orders.report()`:
##   enabled, reserve, alloy, priority ("city" or "army"), reason, last, plans, rally
##   targets, active, queued    unit id -> count
##   levels                     building id -> level to reach, 1 is off
##   rebuild, repair, replace, fill    on or off
##   retreat                    health percentage, 0 to 80
##   cuts                       power groups, the first goes dark first
##   hackers                    how many to keep at the Bureaus
##   watch, guard, strike       on or off
##   siphon                     bank below which to steal, 0 is never
##   stock                      [buy below, sell above] for Terminals on AUTO
##   projects                   research in this order
##   watch_at                   where a drone keeps watch, or (-1, -1)
##   marks                      enemy buildings for jets, the first one first
##   cover                      armed jets that stay home for an airstrike, 0 to 6
##   rigs                       how many Offshore Rigs to keep, on a map with a sea
##   scan                       when the station looks: "off", "hq" or "attack"
##   dome                       what the shield covers: "off", "hq", "army" or "both"
##   notes                      one short line about each of these
##
## and sends these to `player.orders.change()`:
##   auto/toggle  auto/priority/<city|army>  auto/preset/<industry|army|defense>
##   auto/more/<unit|reserve|alloy|retreat>  auto/less/<the same>
##   auto/tier/<building>/<1|2|3>  auto/<rebuild|repair|replace|fill>
##   auto/cut/<group>/<up|down>  auto/undo  auto/clear_rally
##   auto/hack/<watch|guard|strike>  auto/hack/<count|siphon>/<n>
##   auto/stock/<low|high>/<n>  auto/project/<id>
##   auto/scan/<off|hq|attack>  auto/dome/<off|hq|army|both>
##   auto/watch_at/clear  auto/cover/<n>  auto/mark/<enemy building>  auto/rigs/<n>
## The place to watch is picked on the map, so auto/watch_at belongs to whoever owns
## input. console.gd has that key, and orders/<n> for the pages.
const Sidebar = preload("res://client/ui/sidebar.gd")
const Old = preload("res://client/ui/standing_panel.gd")
const Rulebook = preload("res://client/skirmish/console/rulebook.gd")
const Cards = preload("res://client/skirmish/console/cards.gd")
const Wing = preload("res://client/skirmish/console/wing.gd")
const Arsenal = preload("res://client/skirmish/console/arsenal.gd")
const Terrain = preload("res://game/terrain.gd")
const MARGIN := 24.0
const PAGES := ["ARMY AND BASE", "AIR, HACKERS AND MORE"]
const COVER := 6
const HEAD := 34.0
const MOST := {"unit": 99, "reserve": 10000, "alloy": 500, "retreat": 80}
const RULES := [
	["rebuild", "REBUILD LOSSES", "Needs a Yard"],
	["repair", "REPAIR DAMAGE", "Worst first"],
	["replace", "REPLACE UNITS", "Up to targets"],
	["fill", "FILL BUNKERS", "Free squads"],
]
## Under each name stands what it means, or what it does while it is on.
const HACKERS := [
	["watch", "INVESTIGATE", "Keep one in their headquarters"],
	["guard", "DEFEND", "Keep one against intruders"],
	["strike", "SUPPORT ATTACKS", "Power, gates and guns as I arrive"],
]
## What may happen by itself: the word of its key, its name, the job it needs, what
## there is to choose from, what each choice means, and the building.
const STRATEGIC := [
	["scan", "SCAN", "scan", [["off", "OFF"], ["hq", "THEIR HQ"], ["attack", "MY ATTACKS"]],
		{"off": "Only where you aim it yourself", "hq": "Looks at their headquarters whenever it can", "attack": "Looks at the target 10 seconds before I arrive"}, "Satellite Station"],
	["dome", "SHIELD", "bastion", [["off", "OFF"], ["hq", "MY HQ"], ["army", "ARMY"], ["both", "BOTH"]],
		{"off": "Only where you place it yourself", "hq": "Over the HQ when a missile will land near it", "army": "Over my largest group when an attack comes under fire",
			"both": "Over the HQ under a missile, or a group under fire"}, "Bastion Projector"],
]
const STEPS := {"siphon": 250, "stock": 10}
const GROUPS := {
	"research": "RESEARCH", "hackers": "HACKERS", "trade": "TRADE", "production": "PRODUCTION",
	"radar": "RADAR", "shields": "SHIELDS", "guns": "GUNS",
}


static func draw(c) -> void:
	var h = c.h
	var d: Dictionary = c.brief()
	var size := Vector2(minf(h.size.x - 40, 1560), clampf(h.size.y - 40, 680, 800))
	var p: Vector2 = ((h.size - size) / 2).floor()
	h.panel(Rect2(p, size))
	var inner := size.x - MARGIN * 2
	_header(c, Rect2(p + Vector2(MARGIN, 14), Vector2(inner, 62)), d)
	var top := p.y + 88
	var tall := size.y - 88 - 78
	var columns := []
	var x := p.x + MARGIN
	for part in [0.27, 0.48, 0.25] if c.policy == 0 else [0.37, 0.33, 0.3]:
		var w := roundf((inner - 24) * part)
		columns.append(Rect2(x, top, w, tall))
		x += w + 12
	var r: Rect2 = columns[2]
	if c.policy == 0:
		# Units, buildings, and everything that holds money back.
		_army(c, columns[0], d)
		_levels(c, columns[1], d)
		var rules := roundf(tall * 0.59)
		_rules(c, Rect2(r.position, Vector2(r.size.x, rules)), d)
		_cuts(c, Rect2(r.position + Vector2(0, rules + 10), Vector2(r.size.x, tall - rules - 10)), d)
	else:
		_air(c, columns[0], d)
		var wires := minf(tall, 420)
		if Rulebook.coastal():
			wires = minf(tall - 98, 420)
			_sea(c, Rect2(columns[1].position + Vector2(0, wires + 10), Vector2(columns[1].size.x, 88)), d)
		_signals(c, Rect2(columns[1].position, Vector2(columns[1].size.x, wires)), d)
		# Three boxes share the last column. The one with sentences takes what it needs.
		var orders := 212.0
		var goods := minf((tall - orders - 20) * 0.42, 132)
		var first := tall - orders - goods - 20
		_projects(c, Rect2(r.position, Vector2(r.size.x, first)), d)
		_stock(c, Rect2(r.position + Vector2(0, first + 10), Vector2(r.size.x, goods)), d)
		_strategic(c, Rect2(r.position + Vector2(0, tall - orders), Vector2(r.size.x, orders)), d)
	_footer(c, Rect2(p.x + MARGIN, p.y + size.y - 66, inner, 52), d)


static func _header(c, r: Rect2, d: Dictionary) -> void:
	var h = c.h
	var x := r.position.x
	var y := r.position.y
	h.label("STANDING ORDERS", x, y+12, 30)
	h.label("PAUSED", x, y+14, 14, h.GOLD, 292, Sidebar.RIGHT)
	var left := x
	for i in PAGES.size():
		var title: String = PAGES[i] if i == 0 or not Rulebook.coastal() else "AIR, SEA AND MORE"
		var tab := Rect2(left, y + 31, Sidebar.span(title, 15) + (32 if not Rulebook.coastal() else 20), 29)
		var here: bool = c.policy == i
		left = tab.end.x + 5
		h.plate(tab, Color("5c6569") if here else (Color("566064") if tab.has_point(h.pointer) else h.STEEL), Color("3b4447") if here else (Color("363e41") if tab.has_point(h.pointer) else h.STEEL_LOW))
		if here:
			h.draw_rect(Rect2(tab.position.x+2, tab.end.y-4, tab.size.x-4, 3), h.GOLD)
		h.label(title, tab.position.x, tab.get_center().y - (2.0 if here else 1.0), 15, h.WHITE if here else h.MUTED, tab.size.x, Sidebar.CENTER)
		h.area(tab, "orders/%d" % (i + 1))
	var on: bool = d.enabled
	var master := Rect2(r.end.x - 270, y+1, 270, 58)
	var state := Rect2(x + 308, y+1, master.position.x - x - 322, 58)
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
	_steps(h, r, "auto/less/" + key, "auto/more/" + key, value, at_min, at_max, tint)


static func _steps(h, r: Rect2, less: String, more: String, value: String, at_min: bool, at_max: bool, tint: Color) -> void:
	var side := Vector2(r.size.y, r.size.y)
	h.button(less, Rect2(r.position, side), "−", false, 20, at_min)
	h.button(more, Rect2(Vector2(r.end.x-side.x, r.position.y), side), "+", false, 20, at_max)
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
			var note := "%d %s" % [field, "at sea" if Rulebook.marine(kind) else "in the field"]
			if target > 0:
				note = "Target met" if met else "%d to go" % (target - total)
			if queued > 0:
				note += ", %d in line" % queued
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
	var columns := 3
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
		_aside(h, rule[2], from, y, right - 62 - from)
		_switch(h, Rect2(right-54, y-10.5, 54, 21), on)
		h.area(row, "auto/" + rule[0])
		y += step
	h.draw_rect(Rect2(x, y - step * 0.5, right-x, 1), Color("2c3437"))

	var wide := 142.0
	_line(h, x, y, right - wide, "PULL BACK BELOW", "")
	_stepper(h, Rect2(right-wide, y-high*0.5, wide, high), "retreat", "%d%%" % d.get("retreat", 0) if d.get("retreat", 0) > 0 else "NEVER", d.get("retreat", 0) <= 0, d.get("retreat", 0) >= MOST.retreat, h.WHITE)
	y += step
	var army: bool = d.priority == "army"
	_line(h, x, y, right - wide, "SPEND FIRST ON", "")
	Old._segments(h, Rect2(right-wide, y-high*0.5, wide, high), [["auto/priority/city", "CITY", not army, true], ["auto/priority/army", "ARMY", army, true]])
	y += step
	_line(h, x, y, right - wide, "KEEP CREDITS", "")
	_stepper(h, Rect2(right-wide, y-high*0.5, wide, high), "reserve", Sidebar.grouped(int(d.reserve)), d.reserve <= 0, d.reserve >= MOST.reserve, h.GOLD)
	y += step
	_line(h, x, y, right - wide, "KEEP ALLOY", "%s now" % Sidebar.grouped(c.side.alloy))
	_stepper(h, Rect2(right-wide, y-high*0.5, wide, high), "alloy", str(int(d.alloy)), d.alloy <= 0, d.alloy >= MOST.alloy, Sidebar.ALLOY)


static func _line(h, x: float, y: float, right: float, title: String, note: String) -> void:
	h.label(title, x, y-0.5, 16)
	var from := x + Sidebar.span(title, 16) + 9
	_aside(h, note, from, y, right - 8 - from)


## A remark that stays away when there is no room for all of it.
static func _aside(h, note: String, x: float, y: float, room: float) -> void:
	if Sidebar.span(note, 13, h.BODY) <= room:
		h.label(note, x, y, 13, h.MUTED, -1, Sidebar.LEFT, h.BODY)


# --- Air -------------------------------------------------------------------------

## A place for a drone, the jets that stay home, and the buildings the others bomb.
static func _air(c, r: Rect2, d: Dictionary) -> void:
	var h = c.h
	var pads := 0
	var left := 0
	for b: Dictionary in c.mine:
		if b.ready and b.jobs.has("pads"):
			pads += b.pads.size()
			left += Wing.vacant(b)
	var body := _box(h, r, "AIR", "%d OF %d PADS TAKEN" % [pads - left, pads] if pads > 0 else "NO AIRFIELD YET")
	var notes: Dictionary = d.notes
	var step := 48.0
	var high := 30.0
	var row := Rect2(body.position, Vector2(body.size.x, step))
	var set_at: bool = d.watch_at.x >= 0
	var clear := Rect2(row.end.x - 12 - 66, row.get_center().y - high * 0.5, 66, high)
	var place := Rect2(clear.position.x - 5 - 66, clear.position.y, 66, high)
	_order(h, row, "WATCH A PLACE", str(notes.get("air_watch", "")) if set_at and notes.get("air_watch", "") != "" else "A drone circles over it and is replaced", place.position.x - row.position.x, set_at)
	h.button("auto/watch_at", place, "MOVE" if set_at else "SET", false, 15)
	h.button("auto/watch_at/clear", clear, "CLEAR", false, 15, not set_at)
	row.position.y += step
	h.draw_rect(Rect2(row.position.x+12, row.position.y, row.size.x-24, 1), Color("2c3437"))
	var cover: int = d.cover
	var keep := Rect2(row.end.x - 12 - 137, row.get_center().y - high * 0.5, 137, high)
	_order(h, row, "JETS STAY HOME", str(notes.get("cover", "")) if cover > 0 and notes.get("cover", "") != "" else "Armed, for your airstrike", keep.position.x - row.position.x, cover > 0)
	_steps(h, keep, "auto/cover/%d" % maxi(0, cover - 1), "auto/cover/%d" % mini(COVER, cover + 1), str(cover) if cover > 0 else "NONE", cover <= 0, cover >= COVER, h.WHITE)
	row.position.y += step
	_marks(c, Rect2(row.position, Vector2(row.size.x, body.end.y - row.position.y)), d)


static func _sea(c, r: Rect2, d: Dictionary) -> void:
	var h = c.h
	var most := Terrain.DEPOSITS.size()
	var have := 0
	for b: Dictionary in c.mine:
		have += int(Rulebook.spec(b.kind).get("site") == "deposit")
	var body := _box(h, r, "SEA", "%d OF %d DEPOSITS HELD" % [have, most])
	var keep := Rect2(body.end.x - 12 - 137, body.get_center().y - 15, 137, 30)
	var rigs: int = d.rigs
	_order(h, body, "KEEP RIGS", str(d.notes.get("rigs", "")) if rigs > 0 and d.notes.get("rigs", "") != "" else "On free deposits near a Shipyard", keep.position.x - body.position.x, rigs > 0)
	_steps(h, keep, "auto/rigs/%d" % maxi(0, rigs - 1), "auto/rigs/%d" % mini(most, rigs + 1), str(rigs) if rigs > 0 else "NONE", rigs <= 0, rigs >= most, h.WHITE)


static func _marks(c, r: Rect2, d: Dictionary) -> void:
	var h = c.h
	var marks: Array = d.marks
	var lid := Rect2(r.position + Vector2(1, 0), Vector2(r.size.x - 2, 26))
	h.gradient(lid, Color("262d30"), Color("1c2225"))
	Wing.jet(h, lid.position + Vector2(19, 13), h.GOLD if marks else h.MUTED, 0.72)
	h.label("MARKED FOR JETS", lid.position.x + 34, lid.get_center().y - 0.5, 15, h.WHITE if marks else h.MUTED)
	var note := str(d.notes.get("marks", "")) if marks else ""
	h.label(note, lid.position.x, lid.get_center().y, 13, h.CYAN, lid.size.x - 12, Sidebar.RIGHT, h.BODY)
	var body := Rect2(r.position + Vector2(0, 28), r.size - Vector2(0, 30))
	if marks.is_empty():
		h.paragraph("Select jets or an Airfield, press the period key and click enemy buildings you have scouted. Turn on automation to send spare jets in pairs to the first mark until it is gone.",
			body.position.x + 13, body.position.y + 12, body.size.x - 26, 5, h.MUTED, 14)
		return
	var room := floori(body.size.y / 32.0)
	var step := minf(body.size.y / mini(room, marks.size()), 40)
	for i in mini(room, marks.size()):
		var row := Rect2(body.position + Vector2(0, i * step), Vector2(body.size.x, step))
		var y := row.get_center().y
		if i > 0:
			h.draw_rect(Rect2(row.position.x+12, row.position.y, row.size.x-24, 1), Color("2c3437"))
		if i == room - 1 and marks.size() > room:
			h.label("And %d more after these" % (marks.size() - i), row.position.x, y, 14, h.MUTED, row.size.x, Sidebar.CENTER, h.BODY)
			return
		# What the player knows of it, which may be long out of date.
		var b: Dictionary = c.game.scouted.get(marks[i], {})
		h.label(str(i + 1), row.position.x + 10, y - 0.5, 15, h.GOLD if i == 0 else h.MUTED, 18, Sidebar.CENTER, Sidebar.figures())
		var off := Rect2(row.end.x - 12 - 30, y - 12, 30, 24)
		h.button("auto/mark/%d" % marks[i], off, "×", false, 18)
		if b.is_empty():
			h.label("Unknown building", row.position.x + 88, y, 14, h.MUTED, -1, Sidebar.LEFT, h.BODY)
			continue
		Cards.structure(h, Rect2(row.position.x + 34, row.position.y + 2, 46, step - 4), b.kind, Color.WHITE, b.get("level", 1), "cinder")
		var live: Dictionary = c.game.find(marks[i]) if c.game.sees(b.pos) else {}
		var known: Dictionary = live if not live.is_empty() else b
		var state := "%d%% health" % ceili(100.0 * known.hp / maxf(1, known.max_hp)) + ("" if not live.is_empty() else " when last seen")
		h.label(state, row.position.x, y, 13, h.MUTED, off.position.x - row.position.x - 10, Sidebar.RIGHT, h.BODY)
		Sidebar.title(h, Rulebook.name(b.kind).to_upper(), row.position.x + 88, y - 0.5, off.position.x - row.position.x - 106 - Sidebar.span(state, 13, h.BODY), h.WHITE, 16, 12)


# --- Hackers, research and freight -----------------------------------------------

## A name with a line under it, and how far its control may reach to the left.
static func _order(h, r: Rect2, title: String, note: String, room: float, on: bool) -> void:
	h.label(title, r.position.x+13, r.get_center().y-7, 15, h.WHITE if on else h.MUTED)
	h.label(Sidebar.cut(note, room - 15, 12, h.BODY), r.position.x+13, r.get_center().y+8, 12, h.CYAN if on else h.MUTED, -1, Sidebar.LEFT, h.BODY)


static func _signals(c, r: Rect2, d: Dictionary) -> void:
	var h = c.h
	var desks := 0
	for b: Dictionary in c.mine:
		desks += b.stats.get("seats", 0) if b.ready else 0
	var body := _box(h, r, "HACKERS", "%d OF %d SEATS" % [c.hackers().filter(func(each): return each.seat != 0).size(), desks])
	var step := body.size.y / (HACKERS.size() + 2.0)
	var notes: Dictionary = d.notes
	var high := minf(step - 10, 28)
	var row := Rect2(body.position, Vector2(body.size.x, step))
	var keep := Rect2(row.end.x - 12 - 108, row.get_center().y - high * 0.5, 108, high)
	_order(h, row, "KEEP HIRED", notes.get("hackers", "") if d.hackers > 0 and notes.get("hackers", "") != "" else "Into free seats", keep.position.x - row.position.x, d.hackers > 0)
	_steps(h, keep, "auto/hack/count/%d" % (d.hackers - 1), "auto/hack/count/%d" % (d.hackers + 1), str(int(d.hackers)) if d.hackers > 0 else "NONE", d.hackers <= 0, d.hackers >= 12, h.WHITE)
	for rule in HACKERS:
		row.position.y += step
		var on: bool = d.get(rule[0], false)
		h.draw_rect(Rect2(row.position.x+12, row.position.y, row.size.x-24, 1), Color("2c3437"))
		if row.has_point(h.pointer):
			h.box(row.grow(-2), Color("20282b"), Color.TRANSPARENT, 3)
		_order(h, row, rule[1], notes.get(rule[0], "") if on and notes.get(rule[0], "") != "" else rule[2], row.size.x - 70, on)
		_switch(h, Rect2(row.end.x-66, row.get_center().y-10.5, 54, 21), on)
		h.area(row, "auto/hack/" + rule[0])
	row.position.y += step
	h.draw_rect(Rect2(row.position.x+12, row.position.y, row.size.x-24, 1), Color("2c3437"))
	var bank: int = d.siphon
	var steal := Rect2(row.end.x - 12 - 128, row.get_center().y - high * 0.5, 128, high)
	_order(h, row, "SIPHON", notes.get("siphon", "") if bank > 0 and notes.get("siphon", "") != "" else "While I have less than", steal.position.x - row.position.x, bank > 0)
	_steps(h, steal, "auto/hack/siphon/%d" % maxi(0, bank - STEPS.siphon), "auto/hack/siphon/%d" % mini(5000, bank + STEPS.siphon), Sidebar.grouped(bank) if bank > 0 else "NEVER", bank <= 0, bank >= 5000, h.GOLD if bank > 0 else h.WHITE)


## Pressing them in turn makes the order. A number says whose turn it is.
static func _projects(c, r: Rect2, d: Dictionary) -> void:
	var h = c.h
	var body := _box(h, r, "RESEARCH", "PRESS IN ORDER")
	var ids: Array = Rulebook.Projects.ids()
	var step := (body.size.y - 8) / ceilf(ids.size() / 2.0)
	var w := (body.size.x - 24 - 6) * 0.5
	var turn := 0
	var turns := {}
	for id in d.projects:
		if id not in c.side.researched:
			turn += 1
			turns[id] = turn
	for i in ids.size():
		var id: String = ids[i]
		var cell := Rect2(body.position.x + 12 + i % 2 * (w + 6), body.position.y + 5 + i / 2 * step, w, step - 4)
		var done: bool = id in c.side.researched
		var listed := turns.has(id)
		h.button("auto/project/" + id, cell, "", false, 14, done)
		if listed:
			h.draw_rect(cell.grow(-1), h.GOLD, false, 1.5)
		var mark := Rect2(cell.end.x - 19, cell.get_center().y - 7.5, 15, 15)
		if done:
			h.draw_polyline([mark.position + Vector2(2,8), mark.position + Vector2(6,12), mark.position + Vector2(14,3)], h.GREEN, 2.2, true)
		else:
			h.box(mark, h.GOLD if listed else Color("0b0e10d8"), Color("5b6568"), 7)
			h.label(str(turns.get(id, "+")), mark.position.x, mark.get_center().y-0.5, 13, h.INK if listed else h.MUTED, mark.size.x, Sidebar.CENTER)
		Sidebar.title(h, Rulebook.Projects.spec(id).name.to_upper(), cell.position.x+7, cell.get_center().y-0.5, w - 30, h.GREEN if done else (h.GOLD if listed else h.WHITE), 13, 10)


static func _stock(c, r: Rect2, d: Dictionary) -> void:
	var h = c.h
	var body := _box(h, r, "FREIGHT ON AUTO", "%s ALLOY NOW" % Sidebar.grouped(c.side.alloy))
	var step := body.size.y / 2.0
	var high := minf(step - 6, 28)
	var low: int = d.stock[0]
	var top: int = d.stock[1]
	for i in 2:
		var y := body.position.y + (i + 0.5) * step
		var which: String = ["low", "high"][i]
		var now: int = d.stock[i]
		_line(h, body.position.x+13, y, body.end.x-140, ["BUY BELOW", "SELL ABOVE"][i], "")
		_steps(h, Rect2(body.end.x - 12 - 128, y - high * 0.5, 128, high), "auto/stock/%s/%d" % [which, now - STEPS.stock], "auto/stock/%s/%d" % [which, now + STEPS.stock], str(now),
			now - STEPS.stock < (0 if i == 0 else low + 10), now + STEPS.stock > (top - 10 if i == 0 else 500), Sidebar.ALLOY)


## What the station and the Projector may do by themselves. The missile isn't on the
## list, and the box says so, because whoever looks for it should not have to wonder.
static func _strategic(c, r: Rect2, d: Dictionary) -> void:
	var h = c.h
	var body := _box(h, r, "STRATEGIC WEAPONS")
	var row := Rect2(body.position, Vector2(body.size.x, 60))
	for each in STRATEGIC:
		var now: String = d.get(each[0], "off")
		var on := now != "off"
		var title: String = each[1]
		h.label(title, row.position.x + 13, row.position.y + 20, 16, h.WHITE if on else h.MUTED)
		var wide: float = 58.0 * each[3].size() + 46
		var choices := []
		for pair in each[3]:
			choices.append(["auto/%s/%s" % [each[0], pair[0]], pair[1], now == pair[0], pair[0] != "off"])
		_choices(h, Rect2(row.end.x - 12 - wide, row.position.y + 6, wide, 28), choices)
		var note := str(d.notes.get(each[0], ""))
		var mine: bool = c.mine.any(func(b): return b.ready and b.jobs.has(each[2]))
		if not on or note == "":
			note = each[4].get(now, "")
		if on and not mine:
			note = "Needs a %s" % each[5]
		h.label(Sidebar.cut(note, row.size.x - 26, 13, h.BODY), row.position.x + 13, row.position.y + 47, 13, (h.CYAN if mine else h.GOLD) if on else h.MUTED, -1, Sidebar.LEFT, h.BODY)
		row.position.y += row.size.y
		h.draw_rect(Rect2(row.position.x+12, row.position.y, row.size.x-24, 1), Color("2c3437"))
	Arsenal.rocket(h, row.position + Vector2(24, 29), h.RED, 1.35)
	h.label("A missile is never fired by an order.", row.position.x + 44, row.position.y + 19, 15, h.WHITE, -1, Sidebar.LEFT, h.BODY)
	h.label("Launch it from the Silo. Interceptors save rounds one by one.", row.position.x + 44, row.position.y + 40, 13, h.MUTED, -1, Sidebar.LEFT, h.BODY)


## One of several, each as wide as its word needs.
static func _choices(h, r: Rect2, options: Array) -> void:
	h.well(r)
	var spare := r.size.x - 4
	for option in options:
		spare -= Sidebar.span(option[1], 14)
	var x := r.position.x + 2
	for option in options:
		var cell := Rect2(x, r.position.y + 2, Sidebar.span(option[1], 14) + spare / options.size(), r.size.y - 4)
		x = cell.end.x
		var hover: bool = cell.has_point(h.pointer)
		var tint: Color = h.WHITE if hover else h.MUTED
		if option[2]:
			h.plate(cell, Color("5c6569"), Color("3b4447"))
			h.draw_rect(Rect2(cell.position.x+2, cell.end.y-4, cell.size.x-4, 3), h.GOLD if option[3] else h.MUTED)
			tint = h.GOLD if option[3] else h.WHITE
		elif hover:
			h.box(cell.grow(-1), Color("2b3235"), Color.TRANSPARENT, 2)
		h.label(option[1], cell.position.x, cell.get_center().y - 1.0, 14, tint, cell.size.x, Sidebar.CENTER)
		h.area(cell, option[0])


## The list reads downward: the first line goes dark first, the last one never
## before everything above it.
static func _cuts(c, r: Rect2, d: Dictionary) -> void:
	var h = c.h
	var body := _box(h, r, "GOES DARK FIRST", "IN A POWER CUT")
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
		h.label("× %d" % count[group] if count.has(group) else "None", row.position.x+122, y, 13, h.MUTED, 40, Sidebar.LEFT, h.BODY)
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
