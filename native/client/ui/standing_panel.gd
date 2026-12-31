extends RefCounted
## Standing orders. Policy on one page; the city spends and builds to match it.
## Drawing only: every control is a hit region that the host turns into a change.
const Policy = preload("res://game/automation/policy.gd")
const SIZE := Vector2(1200, 776)
const MARGIN := 28.0
const INNER := 1144.0
const COLUMNS := 352.0
const ALLOY := Color("aacbff")
const QUIET := Color("7c8485")
const VEHICLES := ["scout", "tank", "siege"]
const UPGRADES := [
	["refinery", "REFINERIES"], ["district", "HOUSING"], ["power", "POWER PLANTS"],
	["factory", "VEHICLE WORKS"], ["defense", "DEFENSES"],
]
const PRESETS := [
	["industry", "INDUSTRY", "Grow income and alloy first", "refinery"],
	["army", "ARMY", "Train a small mixed force", "army"],
	["defense", "DEFENSE", "Raise power and tower levels", "defense"],
]
const RULES := [
	[0, 0, "Checks the plan once a second"],
	[0, 1, "Targets count field and queue"],
	[254, 0, "Upgrades existing buildings only"],
	[254, 1, "Builds only the sites you mark"],
	[524, 0, "Never spends your reserves"],
	[524, 1, "Paid jobs finish. Waves wait for you."],
]


static func draw(h) -> void:
	var d: Dictionary = h.game.directives.report(h.game)
	var p: Vector2 = ((h.size - SIZE) / 2).floor()
	h.panel(Rect2(p, SIZE))
	_header(h, p, d)
	_status(h, Rect2(p + Vector2(MARGIN, 98), Vector2(INNER, 54)), d)
	_presets(h, p + Vector2(MARGIN, 164))
	_vehicles(h, Rect2(p + Vector2(MARGIN, 236), Vector2(396, COLUMNS)), d)
	_upgrades(h, Rect2(p + Vector2(438, 236), Vector2(430, COLUMNS)), d)
	_spending(h, Rect2(p + Vector2(882, 236), Vector2(290, COLUMNS)), d)
	_sites(h, Rect2(p + Vector2(MARGIN, 602), Vector2(565, 72)), d)
	_rally(h, Rect2(p + Vector2(607, 602), Vector2(565, 72)), d)
	_footer(h, p + Vector2(MARGIN, 690))


static func _header(h, p: Vector2, d: Dictionary) -> void:
	h.label("COMMAND POLICY    /    PAUSED", p.x+MARGIN, p.y+28, 17, h.GOLD)
	h.label("STANDING ORDERS", p.x+MARGIN, p.y+63, 42)
	h.label("You set the policy. The city carries it out.", p.x+314, p.y+68, 18, h.MUTED, 470, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)
	# One wide master switch. The word states the current mode, not the action.
	var on: bool = d.enabled
	var r := Rect2(p + Vector2(882, 22), Vector2(290, 60))
	var hover: bool = r.has_point(h.pointer)
	h.plate(r, Color("566064") if hover else h.STEEL, Color("363e41") if hover else h.STEEL_LOW, h.GOLD if on else Color("0a0d0e"))
	h.label("AUTOMATION", r.position.x+16, r.position.y+20, 21)
	h.label("Spending on your orders" if on else "No new automatic spending", r.position.x+16, r.position.y+42, 15, h.WHITE if on else h.MUTED, 186, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)
	var track := Rect2(r.end.x-84, r.position.y+15, 70, 30)
	h.box(track, h.GOLD if on else h.INK, Color("0a0d0e") if on else h.EDGE, 15)
	h.label("ON" if on else "OFF", track.position.x + (8 if on else 28), track.get_center().y-0.5, 17, h.INK if on else h.MUTED, 34, HORIZONTAL_ALIGNMENT_CENTER)
	var knob := Vector2(track.end.x-15 if on else track.position.x+15, track.get_center().y)
	h.draw_circle(knob, 12, Color("0a0d0e"), true, -1, true)
	h.draw_circle(knob, 10.5, h.WHITE if on else h.MUTED, true, -1, true)
	h.area(r, "auto/toggle")


static func _status(h, r: Rect2, d: Dictionary) -> void:
	var on: bool = d.enabled
	h.well(r)
	var lamp: Color = h.GREEN if on else QUIET
	var c := r.position + Vector2(23, 27)
	if on:
		h.glow(Rect2(c - Vector2(17,17), Vector2(34,34)), Color(lamp, 0.5))
	h.draw_circle(c, 6, lamp, true, -1, true)
	h.label("NEXT", r.position.x+46, r.position.y+16, 15, h.GOLD if on else h.MUTED)
	var next := str(d.reason)
	if next.is_empty():
		next = "Watching your targets." if on else "Turn on automation to start."
	_body(h, next, r.position.x+46, r.position.y+36, 604, 18, h.WHITE)
	h.line(r.position + Vector2(668,10), r.position + Vector2(668,44), Color("333b3e"))
	h.label("LAST ACTION", r.position.x+686, r.position.y+16, 15, h.MUTED)
	var last := str(d.last)
	_body(h, last if not last.is_empty() else "Nothing yet", r.position.x+686, r.position.y+36, 444, 17, h.MUTED)


static func _presets(h, p: Vector2) -> void:
	h.label("QUICK PLANS", p.x, p.y+11, 20)
	h.label("Replace targets below", p.x, p.y+32, 14, h.MUTED, 152, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)
	h.label("and turn automation on", p.x, p.y+49, 14, h.MUTED, 152, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)
	for i in PRESETS.size():
		var preset: Array = PRESETS[i]
		var r := Rect2(p.x + 156 + i*333, p.y, 322, 58)
		var hover: bool = r.has_point(h.pointer)
		h.plate(r, Color("566064") if hover else h.STEEL, Color("363e41") if hover else h.STEEL_LOW, h.GOLD if hover else Color("0a0d0e"))
		var slot := Rect2(r.position + Vector2(8,8), Vector2(46,42))
		h.well(slot)
		_icon(h, preset[3], slot.get_center(), h.GOLD)
		h.label(preset[1], r.position.x+66, r.position.y+19, 21)
		h.label(preset[2], r.position.x+66, r.position.y+40, 15, Color("c4caca"), 220, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)
		var c := Vector2(r.end.x-20, r.get_center().y)
		h.draw_polyline([c+Vector2(-3,-7), c+Vector2(3,0), c+Vector2(-3,7)], h.GOLD if hover else h.MUTED, 2.5, true)
		h.area(r, "auto/preset/" + preset[0])


static func _vehicles(h, r: Rect2, d: Dictionary) -> void:
	_card(h, r, "VEHICLE TARGETS", "FIELD + QUEUE")
	for i in VEHICLES.size():
		var kind: String = VEHICLES[i]
		var y := r.position.y + 44 + i*102
		var x := r.position.x
		var target := int(d.targets.get(kind, 0))
		var active := int(d.active.get(kind, 0))
		var queued := int(d.queued.get(kind, 0))
		if i > 0:
			h.line(Vector2(x+14,y), Vector2(r.end.x-14,y), Color("333b3e"))
		var stage := Rect2(x+14, y+15, 88, 72)
		h.box(stage, Color("252c2f"), Color("3a4346"), 3)
		h.glow(stage.grow(-2), Color(0.86,0.92,0.95,0.42))
		# Portraits exist only for missions that can build Vehicle Works.
		if h.game.catalog.has("factory"):
			h.artwork(h._portraits.get_icon("unit/" + kind), stage.grow(-5), Color.WHITE if target > 0 or active > 0 else Color("c4caca"))
		else:
			_icon(h, "army", stage.get_center(), h.MUTED)
		h.label(kind.to_upper(), x+114, y+27, 22)
		h.label("%d field  +  %d queued" % [active, queued], x+114, y+49, 15, h.MUTED, 138, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)
		var total := active + queued
		var bar := Rect2(x+115, y+64, 126, 5)
		h.meter(bar, float(total) / maxf(1, target) if target > 0 else 0.0, h.CYAN)
		if target > 0 and active > 0:
			h.draw_rect(Rect2(bar.position, Vector2(bar.size.x * minf(1, float(active)/target), bar.size.y)), h.GREEN)
		var state := "No target"
		if target > 0:
			state = "Target met" if total >= target else "%d to go" % (target - total)
		h.label(state, x+114, y+82, 15, h.GREEN if target > 0 and total >= target else h.MUTED, 138, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)
		_stepper(h, Rect2(x+258, y+31, 124, 40), kind, str(target), target <= 0, target >= Policy.MAX_TARGET, h.WHITE if target > 0 else h.MUTED)


static func _upgrades(h, r: Rect2, d: Dictionary) -> void:
	_card(h, r, "UPGRADE TARGETS", "EXISTING BUILDINGS")
	for i in UPGRADES.size():
		var key: String = UPGRADES[i][0]
		var x := r.position.x
		var y := r.position.y + 44 + i*61
		var level := int(d.levels.get(key, 1))
		var site: Dictionary = d.sites.get(key, {"count": 0, "ready": 0})
		if i > 0:
			h.line(Vector2(x+14,y), Vector2(r.end.x-14,y), Color("333b3e"))
		_icon(h, key, Vector2(x+33, y+31), h.GOLD if level > 1 else h.MUTED)
		h.label(UPGRADES[i][1], x+62, y+22, 20)
		var note := "%d built" % site.count
		var tint: Color = h.MUTED
		if site.count == 0:
			note = "None built"
		elif level > 1:
			note = "%d of %d at level %d" % [site.ready, site.count, level]
			tint = h.GREEN if site.ready >= site.count else h.CYAN
		h.label(note, x+62, y+42, 15, tint, 148, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)
		var options := []
		for tier in [1, 2, 3]:
			options.append(["auto/tier/%s/%d" % [key, tier], "OFF" if tier == 1 else "LV %d" % tier, level == tier, tier > 1])
		_segments(h, Rect2(x+218, y+12, 198, 38), options)


static func _spending(h, r: Rect2, d: Dictionary) -> void:
	_card(h, r, "SPENDING", "")
	var x := r.position.x + 14
	var y := r.position.y
	var w := r.size.x - 28
	var army: bool = d.priority == "army"
	h.label("PRIORITY", x, y+60, 17, h.MUTED)
	h.label("Vehicles come first" if army else "Buildings come first", x+80, y+60, 15, h.WHITE, w-80, HORIZONTAL_ALIGNMENT_RIGHT, h.BODY)
	_segments(h, Rect2(x, y+76, w, 42), [
		["auto/priority/city", "CITY", not army, true], ["auto/priority/army", "ARMY", army, true],
	])
	h.line(Vector2(x,y+135), Vector2(x+w,y+135), Color("333b3e"))
	h.bullion(Vector2(x+13, y+157), 0.6)
	_reserve(h, Rect2(x, y+146, w, 96), "CREDIT RESERVE", "reserve", int(d.reserve), int(h.game.credits), Policy.MAX_CREDITS, h.GOLD)
	h.line(Vector2(x,y+244), Vector2(x+w,y+244), Color("333b3e"))
	_ingots(h, Vector2(x+12, y+266), ALLOY)
	_reserve(h, Rect2(x, y+255, w, 96), "ALLOY RESERVE", "alloy", int(d.alloy), int(h.game.industry.alloy), Policy.MAX_ALLOY, ALLOY)


static func _reserve(h, r: Rect2, title: String, key: String, kept: int, stock: int, most: int, color: Color) -> void:
	h.label(title, r.position.x+31, r.position.y+11, 17, color)
	_stepper(h, Rect2(r.position + Vector2(0,26), Vector2(r.size.x,38)), key, str(kept), kept <= 0, kept >= most, h.WHITE)
	var spare := stock - kept
	var note := "%d free to spend" % spare if spare > 0 else ("Reserve full, none to spare" if spare == 0 else "%d short of reserve" % -spare)
	_body(h, note, r.position.x, r.position.y+78, r.size.x, 15, h.GREEN if spare > 0 else h.RED, HORIZONTAL_ALIGNMENT_CENTER)


static func _sites(h, r: Rect2, d: Dictionary) -> void:
	var count := int(d.plans)
	h.box(r, h.INK, h.EDGE, 4)
	_icon(h, "plan", r.position + Vector2(34,36), h.CYAN)
	h.label("BUILD PLAN", r.position.x+66, r.position.y+25, 20)
	var note := "No sites marked"
	if count > 0:
		note = "%d site%s waiting" % [count, "" if count == 1 else "s"]
	h.label(note, r.position.x+66, r.position.y+48, 16, h.CYAN if count > 0 else h.MUTED, 180, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)
	h.button("auto/plan", Rect2(r.position + Vector2(258,14), Vector2(156,44)), "MARK SITES", false, 19)
	h.button("auto/undo", Rect2(r.position + Vector2(424,14), Vector2(127,44)), "UNDO LAST", false, 19, count == 0)


static func _rally(h, r: Rect2, d: Dictionary) -> void:
	var point: Vector2 = d.rally
	var placed := point.x >= 0 and point.y >= 0
	h.box(r, h.INK, h.EDGE, 4)
	_icon(h, "rally", r.position + Vector2(34,36), h.GOLD if placed else h.MUTED)
	h.label("RALLY POINT", r.position.x+66, r.position.y+25, 20)
	var note := "New vehicles go to %d, %d" % [roundi(point.x), roundi(point.y)] if placed else "New vehicles wait at the Works"
	_body(h, note, r.position.x+66, r.position.y+48, 226, 16, h.WHITE if placed else h.MUTED)
	h.button("auto/rally", Rect2(r.position + Vector2(304,14), Vector2(144,44)), "MOVE POINT" if placed else "SET POINT", false, 19)
	h.button("auto/clear_rally", Rect2(r.position + Vector2(458,14), Vector2(93,44)), "CLEAR", false, 19, not placed)


static func _footer(h, p: Vector2) -> void:
	h.line(p, p + Vector2(INNER,0), h.EDGE)
	for rule in RULES:
		var at := p + Vector2(rule[0], 26 + rule[1]*25)
		h.draw_polyline([at+Vector2(1,0), at+Vector2(5,4), at+Vector2(12,-5)], h.GOLD, 2, true)
		h.label(rule[2], at.x+21, at.y, 16, Color("c4caca"), -1, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)
	h.button("back", Rect2(p + Vector2(854,14), Vector2(290,52)), "BACK TO GAME", true, 23)


static func _card(h, r: Rect2, title: String, note: String) -> void:
	h.box(r, h.INK, h.EDGE, 4)
	h.gradient(Rect2(r.position + Vector2(1,1), Vector2(r.size.x-2,41)), Color("30383b"), Color("1f2528"))
	h.draw_rect(Rect2(r.position + Vector2(1,42), Vector2(r.size.x-2,1)), Color("070909"))
	h.draw_rect(Rect2(r.position + Vector2(1,12), Vector2(3,19)), h.GOLD)
	h.label(title, r.position.x+14, r.position.y+22, 22)
	if not note.is_empty():
		h.label(note, r.end.x-184, r.position.y+22, 15, h.MUTED, 170, HORIZONTAL_ALIGNMENT_RIGHT)


## Minus, value, plus. The value sits in a well so it never reads as a button.
static func _stepper(h, r: Rect2, key: String, value: String, at_min: bool, at_max: bool, tint: Color) -> void:
	var side := Vector2(38, r.size.y)
	h.button("auto/less/" + key, Rect2(r.position, side), "−", false, 25, at_min)
	h.button("auto/more/" + key, Rect2(Vector2(r.end.x-side.x, r.position.y), side), "+", false, 25, at_max)
	var window := Rect2(r.position.x+side.x+3, r.position.y, r.size.x-side.x*2-6, r.size.y)
	h.well(window)
	h.label(value, window.position.x+3, window.get_center().y-0.5, h.fitted(value, window.size.x-6, 25), tint, window.size.x-6, HORIZONTAL_ALIGNMENT_CENTER)


## Options are [key, text, chosen, lit]. An unlit choice such as OFF stays grey.
static func _segments(h, r: Rect2, options: Array) -> void:
	h.well(r)
	var w := (r.size.x - 4) / options.size()
	for i in options.size():
		var option: Array = options[i]
		var cell := Rect2(r.position.x + 2 + i*w, r.position.y+2, w, r.size.y-4)
		var hover: bool = cell.has_point(h.pointer)
		var tint: Color = h.WHITE if hover else h.MUTED
		if option[2]:
			h.plate(cell, Color("5c6569"), Color("3b4447"))
			h.draw_rect(Rect2(cell.position.x+2, cell.end.y-4, cell.size.x-4, 3), h.GOLD if option[3] else h.MUTED)
			tint = h.GOLD if option[3] else h.WHITE
		elif hover:
			h.box(cell.grow(-1), Color("2b3235"), Color.TRANSPARENT, 2)
		h.label(option[1], cell.position.x, cell.get_center().y-1.5, 18, tint, cell.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		h.area(cell, option[0])


## Body text that shrinks a little, then ends in an ellipsis rather than mid-word.
static func _body(h, text: String, x: float, y: float, w: float, px: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var font: Font = h.BODY
	while px > 14 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > w:
		px -= 1
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > w:
		while not text.is_empty() and font.get_string_size(text + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > w:
			text = text.left(-1)
		text = text.strip_edges() + "…"
	h.label(text, x, y, px, color, w, align, font)


static func _ingots(h, c: Vector2, color: Color) -> void:
	for i in 3:
		var a := c + Vector2(-11, -5 + i*6)
		h.poly([a, a+Vector2(4,-4), a+Vector2(21,-4), a+Vector2(17,0)], color)


## Flat glyphs, about 28 pixels across. Building portraits are only rendered
## for the visible catalog page, so they cannot be relied on here.
static func _icon(h, kind: String, c: Vector2, color: Color) -> void:
	match kind:
		"refinery":
			h.draw_rect(Rect2(c+Vector2(-13,-3), Vector2(12,15)), color)
			h.draw_circle(c+Vector2(-7,-3), 6, color, true, -1, true)
			h.draw_rect(Rect2(c+Vector2(2,-12), Vector2(4,24)), color)
			h.draw_rect(Rect2(c+Vector2(9,-6), Vector2(4,18)), color)
			h.line(c+Vector2(-1,6), c+Vector2(11,6), color, 2)
		"district":
			h.poly([c+Vector2(-14,0), c+Vector2(0,-12), c+Vector2(14,0)], color)
			h.draw_rect(Rect2(c+Vector2(-10,1), Vector2(7,11)), color)
			h.draw_rect(Rect2(c+Vector2(3,1), Vector2(7,11)), color)
			h.draw_rect(Rect2(c+Vector2(-3,1), Vector2(6,4)), color)
		"power":
			h.bolt(c, 14.0, color)
		"factory":
			for i in 3:
				var a := c + Vector2(-13 + i*9, 0)
				h.poly([a, a+Vector2(0,-9), a+Vector2(9,0)], color)
			h.draw_rect(Rect2(c+Vector2(-13,0), Vector2(27,4)), color)
			for i in 3:
				h.draw_rect(Rect2(c+Vector2(-13+i*10.5,4), Vector2(6,8)), color)
		"defense":
			h.shield(c, 14.0, color)
		"army":
			h.box(Rect2(c+Vector2(-14,3), Vector2(28,9)), color, Color.TRANSPARENT, 4)
			h.poly([c+Vector2(-8,1), c+Vector2(-5,-7), c+Vector2(5,-7), c+Vector2(8,1)], color)
			h.line(c+Vector2(4,-4), c+Vector2(16,-8), color, 3)
		"plan":
			for corner in [Vector2(-1,-1), Vector2(1,-1), Vector2(1,1), Vector2(-1,1)]:
				var a: Vector2 = c + corner*13
				h.line(a, a - Vector2(corner.x*8,0), color, 2)
				h.line(a, a - Vector2(0,corner.y*8), color, 2)
			h.line(c-Vector2(6,0), c+Vector2(6,0), color, 2.5)
			h.line(c-Vector2(0,6), c+Vector2(0,6), color, 2.5)
		"rally":
			h.line(c+Vector2(-7,13), c+Vector2(-7,-13), color, 2.5)
			h.poly([c+Vector2(-7,-13), c+Vector2(12,-7), c+Vector2(-7,0)], color)
			h.line(c+Vector2(-13,13), c+Vector2(-1,13), color, 2.5)
