extends RefCounted
## The desks of a Signals Bureau, or the Field Operators in hand. Each hacker has
## a row that says who it is, what it does, where, and how many seconds are left.
## Below are the operations for the one in hand. A dark one says what it waits for.
const Sidebar = preload("res://client/ui/sidebar.gd")
const Rulebook = preload("res://client/skirmish/console/rulebook.gd")
const Cards = preload("res://client/skirmish/console/cards.gd")
## Operators that still get a row each when several are selected.
const MOST := 4
## The rules only know a number, so the screen gives everyone a name from it.
const SIGNS := [
	"MOTH", "LYNX", "WREN", "ONYX", "FLUX", "RUNE", "PIKE", "JADE", "CROW", "HAZE", "KITE", "DUSK", "MINT", "SAGE", "ROOK", "FERN", "ZINC",
	"IBEX", "COIL", "NEON", "PLUM", "ORCA", "TEAL", "VOLE", "QUIL", "BYTE", "EMBER", "GNAT", "HERON", "INDRI", "KOI", "LARK", "MICA", "NEWT",
	"OPAL", "PUMA", "RUST", "SLATE", "TERN", "UMBRA", "VIPER", "WASP", "YARROW", "ZEBU", "ASH", "BRIAR", "CEDAR",
]
## What a connection does, in a few words under the button.
const EFFECTS := {
	"investigate": "See their next attack", "siphon": "Steal {amount} every {period} s", "blackout": "Cut a plant’s power", "lock": "Stop a factory",
	"takeover": "Use a gun on its owner", "open": "Hold a gate open", "defend": "Slow and find intruders",
}
## The same for the side it happens to. Empty while the break-in is still going on.
const HARM := {
	"": "Breaking in. Nothing is lost yet.", "investigate": "Reads your plans and your bank.", "siphon": "Steals {amount} credits every {period} seconds.",
	"blackout": "The plant gives no power.", "lock": "Production stands still.", "takeover": "The gun fires on your own base.",
	"open": "The gate stands open to everyone.",
}
## A refusal that fits on a button. The hint has all of it.
const TAGS := {
	"Only after war is declared": "WAR ONLY", FAR: "TOO FAR", "Stand still to connect": "MOVING", "Already connected there": "IN USE", "Already defending the base": "IN USE",
	"Choose a working building": "DARK NOW",
}
const FAR := "Out of reach"
const EVERY := ["Hire a hacker first", "The Bureau has no power", "Leave the current operation first"]


# --- Words -----------------------------------------------------------------------

## Always the same name for the same hacker. Two of a kind count upwards.
static func callsign(_c, id: int) -> String:
	var title: String = SIGNS[id % SIGNS.size()]
	var twins := id / SIGNS.size()
	return title if twins == 0 else "%s %d" % [title, twins + 1]


## Green while there is time, red when it is time to go.
static func tone(h, trace: float) -> Color:
	return h.GREEN if trace < 0.5 else (h.GOLD if trace < 0.75 else h.RED)


## What an operation does, for whoever sends it and for whoever it happens to.
## The numbers come from the catalog.
static func effect(op: String) -> String:
	var rules: Dictionary = Rulebook.Operations.spec(op)
	return str(EFFECTS.get(op, rules.text.trim_suffix("."))).format(rules)


static func harm(op: String) -> String:
	return str(HARM.get(op, operation(op))).format(Rulebook.Operations.spec(op))


## The enemy building as the player knows it.
static func place(c, id: int) -> String:
	var b: Dictionary = c.game.scouted.get(id, c.game.find(id))
	return Rulebook.name(b.kind) if b.has("kind") else "Unknown building"


## One line about a hacker: `title` is what it does, `where` the building, `left`
## the seconds that matter or -1, `ratio` and `tint` its bar.
static func status(c, each: Dictionary) -> Dictionary:
	var h = c.h
	var now := {"title": "READY", "where": "", "left": -1.0, "ratio": 0.0, "tint": h.GREEN, "busy": each.op != ""}
	match each.state:
		"breaking":
			now.merge({"title": operation(each.op), "where": place(c, each.target), "left": c.side.due(each.id), "ratio": each.work, "tint": h.CYAN}, true)
		"connected":
			now.merge({"title": operation(each.op), "where": "Your base" if each.target == 0 else place(c, each.target)}, true)
			if each.target:
				now.merge({"left": c.side.due(each.id), "ratio": each.trace, "tint": tone(h, each.trace)}, true)
		"cut":
			now.merge({"title": "CUT OFF", "where": "The trace was full", "left": each.rest / 60.0, "ratio": each.rest / 60.0 / Rulebook.Operations.REST, "tint": h.RED}, true)
		_:
			if not c.manned(each):
				now.merge({"title": "NO POWER" if each.seat else "ON THE MOVE", "tint": Sidebar.QUIET}, true)
			elif each.trace > 0:
				now.merge({"where": "Trace is fading", "ratio": each.trace, "tint": h.MUTED}, true)
	return now


static func operation(op: String) -> String:
	return str(Rulebook.Operations.spec(op).get("name", op)).to_upper()


## The most time left on this trace. Enemy defenses can shorten it.
static func safe(c, op: String) -> float:
	var remaining: float = 1.0 - c.hacker().get("trace", 0.0)
	return ceili(remaining * Rulebook.Operations.spec(op).trace / c.side.boost("ghost") - 1e-8)


static func article(title: String) -> String:
	return ("an " if title.left(1) in Rulebook.VOWELS else "a ") + title


## Why an operation can't start, before anybody points at a building. One that it
## works on and that lets it in is enough. The known ones come nearest first, so
## the first that is too far away ends the search.
static func refusal(c, each: Dictionary, op: String) -> String:
	if each.is_empty():
		return "Hire a hacker first"
	if each.seat and not c.manned(each):
		return "The Bureau has no power"
	var rules: Dictionary = Rulebook.Operations.spec(op)
	var reason: String = c.side.hackable(each.id, op, 0)
	if reason != "" or rules.break_in <= 0:
		return reason
	var known := false
	var kinds := Rulebook.targets(op)
	for b: Array in c.nearest():
		if not rules.on.is_empty() and b[2] not in kinds:
			continue
		known = true
		reason = c.side.hackable(each.id, op, b[1])
		if reason in ["", FAR]:
			return reason
	if known:
		return reason
	return "Scout their base first" if rules.on.is_empty() else "Scout %s first" % article(Rulebook.prey(op))


## What fits of it beside the name. What stops all of them alike is said once above.
static func tag(reason: String, room: float) -> String:
	if reason in EVERY:
		return ""
	var text: String = TAGS.get(reason, "NOT NOW")
	if reason.begins_with("Scout"):
		text = "SCOUT FIRST"
	elif reason.begins_with("Cut off"):
		text = "CUT OFF"
	return text if Sidebar.span(text, 10) <= room else text.get_slice(" ", 0)


## What the number keys press: the operations, then leaving, then an operator.
static func keys(c) -> Array:
	var list: Array = Rulebook.Operations.ids().map(func(op): return "op/" + op)
	var each: Dictionary = c.hacker()
	list.append("unhack/%d" % each.id if each.get("op", "") != "" else "")
	if not c.line().is_empty():
		list.append("train/" + Rulebook.trained(c.line().kind)[0])
	return list


# --- The deck --------------------------------------------------------------------

static func face(c) -> Array:
	var each: Dictionary = c.hacker()
	var list := [c.building().get("id", 0), c.building().get("level", 0), c.building().get("why", ""), each.get("id", 0), c.parting(), c.h.view.get("hack", {}), c.h.view.get("aim", ""),
		c.side.credits >= Rulebook.Operations.PRICE, c.side.crew_used < c.side.crew_total, c.side.boost("ghost")]
	for seat: Dictionary in c.seated():
		# Its bar and its clock run by themselves. See _seat().
		var now := status(c, seat)
		list.append([seat.id, seat.op, seat.state, now.title, now.where, now.tint, now.ratio > 0, Rulebook.seconds(now.left).length()])
	for op in Rulebook.Operations.ids():
		list.append(c.refusal(op))
	return list


static func measure(r: Rect2, seats: int) -> Dictionary:
	var short := r.size.y < 180
	var gap := 2.0 if short else 3.0
	var lines := 2 if short else 4
	var row := clampf(floorf(r.size.y * 0.46 / seats) - gap, 16, 42)
	var head := 16.0
	var cell := (r.size.y - seats * (row + gap) - head + gap) / lines - gap
	if cell < (27 if short else 20):
		cell += head / lines
		head = 0
	return {"gap": gap, "lines": lines, "columns": 8 / lines, "row": row, "head": head, "cell": minf(cell, 58)}


static func draw(c, r: Rect2) -> void:
	var h = c.h
	var b: Dictionary = c.line()
	var here: Array = c.seated()
	var seats: int = maxi(here.size(), b.stats.seats if not b.is_empty() else 1)
	var m := measure(r, seats)
	Sidebar.vented(h, r, seats * (m.row + m.gap) + m.head + m.lines * (m.cell + m.gap) - m.gap)
	var each: Dictionary = c.hacker()
	for i in seats:
		var row := Rect2(r.position + Vector2(0, i * (m.row + m.gap)), Vector2(r.size.x, m.row))
		if i < here.size():
			_seat(c, row, here[i], here[i].id == each.get("id", 0))
		elif not b.is_empty():
			_hire(c, row, b)
	var y: float = r.position.y + seats * (m.row + m.gap)
	if m.head > 0:
		var title := "HIRE A HACKER TO USE THESE"
		if each.get("seat", 0) and not c.manned(each):
			title = "NO POWER AT THE BUREAU"
		elif each.get("seat", 0) and each.op != "":
			title = "%s IS BUSY. LEAVE FIRST" % callsign(c, each.id)
		elif not each.is_empty():
			title = "%s HAS TO STAND STILL" % callsign(c, each.id) if each.unit else "OPERATIONS FOR %s" % callsign(c, each.id)
		Sidebar.caption(h, title, r.position.x+2, y + 7.5, h.GOLD if each.get("unit", 0) else h.MUTED, -1, Sidebar.LEFT, 11)
		Sidebar.caption(h, "MAX TIME INSIDE", r.position.x, y + 7.5, h.MUTED, r.size.x-4, Sidebar.RIGHT, 11)
		y += m.head
	var ops: Array = Rulebook.Operations.ids()
	var size := Vector2((r.size.x + m.gap) / m.columns - m.gap, m.cell)
	for i in 8:
		var cell := Rect2(Vector2(r.position.x + i % m.columns * (size.x + m.gap), y + i / m.columns * (size.y + m.gap)), size)
		if i < ops.size():
			_operation(c, cell, ops[i], i, each)
		else:
			_way_out(c, cell, each)


## One hacker. The bar lies along the lower edge and tints the whole row.
static func _seat(c, r: Rect2, each: Dictionary, chosen: bool) -> void:
	var h = c.h
	var now := status(c, each)
	var key := "hacker/%d" % each.id
	var face := Rect2(r.position, r.size - Vector2(24 if now.busy else 0, 0))
	var hover: bool = face.has_point(h.pointer)
	h.below.append(func():
		c.h.box(r, Color("2c3437") if hover or chosen else Color("1b2124"), c.h.GOLD if chosen else (Color("b9c0c0") if hover else Color("343d40")), 3)
		_bar(c.h, r, status(c, each)))
	h.area(face, key)
	var x := r.position.x + 9
	var right := r.end.x - (26 if now.busy else 8)
	if now.left >= 0:
		right -= clock(c, each, right, r.get_center().y-1, 16 if r.size.y > 24 else 13, 6)
	if r.size.y >= 32:
		_portrait(c, Rect2(x-4, r.position.y+2, 38, r.size.y-6), each)
		x += 38
		h.label(callsign(c, each.id), x, r.get_center().y-8, 14, h.GOLD if chosen else h.WHITE)
		h.label(now.title, x + Sidebar.span(callsign(c, each.id), 14) + 7, r.get_center().y-8, 14, now.tint)
		var note: String = now.where
		if each.state == "breaking":
			note = "Breaking into " + now.where
		elif note == "" and now.title == "READY":
			note = "Pick an operation below" if chosen else "Nothing to do"
		h.label(Sidebar.cut(note, right-x, 12, h.BODY), x, r.get_center().y+7, 12, h.MUTED, -1, Sidebar.LEFT, h.BODY)
	else:
		var y := r.get_center().y - (1.0 if now.ratio > 0 else 0.5)
		h.label(callsign(c, each.id), x, y, 13, h.GOLD if chosen else h.WHITE)
		x += maxf(36, Sidebar.span(callsign(c, each.id), 13) + 7)
		h.label(now.title, x, y, 13, now.tint)
		x += Sidebar.span(now.title, 13) + 7
		if chosen and now.title == "READY":
			now.where = "Pick an operation"
		h.label(Sidebar.cut(now.where, right-x, 12, h.BODY), x, y, 12, h.MUTED, -1, Sidebar.LEFT, h.BODY)
	if now.busy:
		h.button("unhack/%d" % each.id, Rect2(r.end.x-22, r.position.y+1.5, 20, r.size.y-3), "×", false, 17 if r.size.y > 20 else 15)


## The seconds that matter to a hacker. They run by themselves, so that every place
## that shows them changes in the same frame. Returns the room they take.
static func clock(c, each: Dictionary, right: float, y: float, px: int, gap: float) -> float:
	c.h.above.append(func():
		var now := status(c, each)
		if now.left >= 0:
			Sidebar.figure(c.h, Rulebook.seconds(now.left), right, y, px, now.tint))
	return Sidebar.span(Rulebook.seconds(status(c, each).left), px, Sidebar.figures()) + gap


static func _bar(h, r: Rect2, now: Dictionary) -> void:
	if now.ratio <= 0:
		return
	var w: float = (r.size.x - 2) * clampf(now.ratio, 0, 1)
	h.draw_rect(Rect2(r.position + Vector2(1,1), Vector2(w, r.size.y-2)), Color(now.tint, 0.16))
	h.draw_rect(Rect2(r.position.x+1, r.end.y-3, r.size.x-2, 2), Color("0b0f11"))
	h.draw_rect(Rect2(r.position.x+1, r.end.y-3, w, 2), now.tint)


## The building it is in, or the operator who carries the dish.
static func _portrait(c, r: Rect2, each: Dictionary) -> void:
	var b: Dictionary = c.game.scouted.get(each.target, {})
	if not b.is_empty():
		Cards.structure(c.h, r, b.kind, Color.WHITE, b.level, b.get("style", "cinder"))
	elif each.unit:
		Cards.portrait(c.h, r, c.game.find(each.unit).get("kind", ""))
	else:
		desk(c.h, r.get_center(), c.h.GREEN if c.manned(each) and each.state != "cut" else Sidebar.QUIET)


static func _hire(c, r: Rect2, b: Dictionary) -> void:
	var h = c.h
	var price: int = Rulebook.Operations.PRICE
	var crew: bool = c.side.crew_used < c.side.crew_total
	var ready: bool = b.working and crew and c.side.credits >= price
	var tint := Sidebar.face(h, "recruit/%d" % b.id, r, ready)
	var y := r.get_center().y - 0.5
	var px := 14 if r.size.y > 20 else 13
	Sidebar.person(h, Vector2(r.position.x+14, y), 0.72, tint if crew else h.RED)
	h.label("HIRE A HACKER", r.position.x+27, y, px, tint)
	h.label(b.why if not b.working else ("No crew left" if not crew else "Free seat"), r.position.x + 34 + Sidebar.span("HIRE A HACKER", px), y, 12, h.RED if not crew or not b.working else h.MUTED, -1, Sidebar.LEFT, h.BODY)
	var w := Sidebar.figure(h, str(price), r.end.x-8, y, px, h.GOLD if c.side.credits >= price else h.RED)
	h.bullion(Vector2(r.end.x-18-w, y+0.5), 0.34)


static func _operation(c, r: Rect2, op: String, slot: int, each: Dictionary) -> void:
	var h = c.h
	var rules: Dictionary = Rulebook.Operations.spec(op)
	var armed: bool = h.view.get("aim", "") == "hack" and h.view.get("hack", {}).get("op", "") == op
	var running: bool = each.get("op", "") == op
	var reason: String = "" if running or armed else c.refusal(op)
	var hover: bool = r.has_point(h.pointer)
	if reason != "":
		h.box(r, Color("1a1f21"), Color("b9c0c0") if hover else Color("343b3e"), 3)
	else:
		h.plate(r, Color("6b5526") if armed else (Color("566064") if hover else h.STEEL), Color("35290f") if armed else (Color("363e41") if hover else h.STEEL_LOW))
	if armed or running:
		h.draw_rect(r.grow(-1), h.GOLD if armed else h.CYAN, false, 1.5)
	h.area(r, "op/" + op)
	var tint: Color = Sidebar.QUIET if reason != "" else (h.GOLD if armed else (h.CYAN if running else h.WHITE))
	var limit := Rulebook.seconds(safe(c, op)) if rules.trace > 0 else "NEVER"
	var inside: bool = running and each.state == "connected" and rules.trace > 0
	var title: String = rules.name.to_upper()
	if r.size.x < 100:
		var top := r.position.y + minf(9, r.size.y * 0.29)
		h.keycap(Rect2(r.position.x+3, top-6, 12, 12), str(slot+1), armed)
		if reason != "":
			h.label(tag(reason, r.size.x-21), r.position.x, top, 10, h.GOLD, r.size.x-4, Sidebar.RIGHT)
		else:
			glyph(h, op, Vector2(r.position.x+25, top), tint, 0.72)
			_limit(c, each, inside, limit, Rect2(r.position.x, top, r.size.x-4, 0), 12)
		h.label(title, r.position.x, r.end.y - minf(9, r.size.y * 0.29), 12, tint, r.size.x, Sidebar.CENTER)
		return
	var deep := r.size.y >= 36
	var y := r.position.y + 12 if deep else r.get_center().y-0.5
	h.keycap(Rect2(r.position.x+4, y-6.5, 13, 13), str(slot+1), armed)
	glyph(h, op, Vector2(r.position.x+28, y), tint, 0.8)
	h.label(title, r.position.x+39, y, 13, tint)
	if reason != "":
		h.label(tag(reason, r.size.x-50-Sidebar.span(title, 13)), r.position.x, y, 10, h.GOLD, r.size.x-5, Sidebar.RIGHT)
	else:
		_limit(c, each, inside, limit, Rect2(r.position.x, y, r.size.x-6, 0), 13 if limit != "NEVER" else 11)
	if deep:
		h.label(Sidebar.cut(effect(op), r.size.x-10, 12, h.BODY), r.position.x+6, r.end.y-10, 12, Sidebar.QUIET if reason != "" else h.MUTED, -1, Sidebar.LEFT, h.BODY)


## How long there is, or how long there still is for the hacker who is in there.
static func _limit(c, each: Dictionary, inside: bool, limit: String, r: Rect2, px: int) -> void:
	if inside:
		c.h.above.append(func(): _limit(c, each, false, Rulebook.seconds(maxf(0, c.side.due(each.id))), r, px))
	else:
		c.h.label(limit, r.position.x, r.position.y, px, c.h.MUTED, r.size.x, Sidebar.RIGHT, Sidebar.figures())


## The eighth button ends what the hacker is doing. Somebody with nothing to do can
## be sent away for good, which pays nothing back and so asks twice.
static func _way_out(c, r: Rect2, each: Dictionary) -> void:
	var h = c.h
	var busy: bool = each.get("op", "") != ""
	if each.is_empty() or not busy and each.unit:
		h.box(r, Color("161b1d"), Color("0c1012"), 3)
		return
	var y := r.get_center().y - 0.5
	if busy:
		h.button("unhack/%d" % each.id, r, "")
		var x := r.position.x + (4.0 if r.size.x > 100 else 3.0)
		h.keycap(Rect2(x, (r.position.y + 12 if r.size.y >= 36 and r.size.x > 100 else (r.position.y + minf(9, r.size.y * 0.29) if r.size.x < 100 else y)) - 6.5, 13, 13), "8")
		h.label("LEAVE", r.position.x + (39 if r.size.x > 100 else 0), y if r.size.x > 100 else r.end.y - minf(9, r.size.y * 0.29), 13 if r.size.x > 100 else 12, h.WHITE, -1 if r.size.x > 100 else r.size.x, Sidebar.LEFT if r.size.x > 100 else Sidebar.CENTER)
		return
	var sure: bool = c.parting() == each.id
	h.button("dismiss/%d" % each.id, r, "")
	if r.size.x > 100:
		h.label("NO REFUND. SURE?" if sure else "SEND AWAY", r.position.x, y, 13, h.RED if sure else h.MUTED, r.size.x, Sidebar.CENTER)
		return
	h.label("NO REFUND" if sure else "SEND", r.position.x, y-6, 11, h.RED if sure else h.MUTED, r.size.x, Sidebar.CENTER)
	h.label("SURE?" if sure else "AWAY", r.position.x, y+6, 11, h.RED if sure else h.MUTED, r.size.x, Sidebar.CENTER)


# --- On the building's own panel --------------------------------------------------

## A Bureau trains Field Operators besides its hackers. One button, and the line.
static func training(c, r: Rect2, b: Dictionary) -> void:
	var h = c.h
	var kind: String = Rulebook.trained(b.kind)[0]
	var spec: Dictionary = Rulebook.units.spec(kind)
	var ready: bool = b.working and c.side.credits >= spec.price and c.side.crew_total - c.side.crew_used >= spec.crew
	var face := Rect2(r.position, Vector2(r.size.x if b.queue.is_empty() else r.size.x - 84, r.size.y))
	var tint := Sidebar.face(h, "train/" + kind, face, ready)
	var y := face.get_center().y - 0.5
	h.keycap(Rect2(face.position.x+5, y-6.5, 13, 13), "9")
	Cards.portrait(h, Rect2(face.position.x+20, face.position.y+2, 36, face.size.y-4), kind)
	var w := Sidebar.figure(h, str(spec.price), face.end.x-8, y, 14, h.GOLD if c.side.credits >= spec.price else h.RED)
	h.bullion(Vector2(face.end.x-17-w, y+0.5), 0.34)
	Sidebar.title(h, spec.name.to_upper() if not b.queue.is_empty() else "TRAIN " + spec.name.to_upper(), face.position.x+61, y, face.size.x-61-w-32, tint, 14, 11)
	if b.queue.is_empty():
		return
	var rest := Rect2(face.end.x+4, r.position.y, 80, r.size.y)
	h.button("cancel_job", rest, "")
	h.label("UNDO ×%d" % b.queue.size(), rest.position.x, y-5.5, 13, h.WHITE, rest.size.x, Sidebar.CENTER)
	h.above.append(func():
		if not b.queue.is_empty():
			var left: float = Rulebook.units.seconds(b.queue[0]) * (1.0 - (b.progress[0] if not b.progress.is_empty() else 0.0))
			c.h.label("%s left" % Rulebook.seconds(left), rest.position.x, y+6, 11, c.h.CYAN, rest.size.x, Sidebar.CENTER, c.h.BODY))


## Takes the place of a building's numbers while somebody is in it.
static func intrusion(c, r: Rect2, b: Dictionary) -> void:
	var h = c.h
	var worst := foremost(b.breaches)
	h.box(r, Color("2b1512"), h.RED, 3)
	prompt(h, Vector2(r.position.x+15, r.get_center().y), h.RED)
	var low := r.size.y < 30
	var top := r.position.y + (r.size.y * 0.5 - 3 if low else r.size.y * 0.5 - 7)
	var w := Sidebar.span(countdown(worst), 13, Sidebar.figures())
	h.above.append(func():
		if b.breaches.is_empty():
			return
		var now := foremost(b.breaches)
		var done: float = now.trace if now.op != "" else now.work
		var tint: Color = h.GREEN if now.op != "" else h.RED
		Sidebar.figure(c.h, countdown(now), r.end.x-8, top, 13, h.WHITE)
		if low:
			c.h.meter(Rect2(r.position.x + 29, r.end.y-7, r.size.x - 37, 3), done, tint)
		else:
			c.h.draw_rect(Rect2(r.position.x+1, r.end.y-3, (r.size.x-2) * done, 2), tint))
	h.label(Sidebar.cut("HACKED" if worst.op != "" else "BREAK-IN", r.size.x-40-w, 14), r.position.x+29, top, 14, h.RED)
	var x := r.position.x + 29
	if not low:
		h.label(harm(worst.op), x, r.get_center().y+6, 12, h.WHITE, -1, Sidebar.LEFT, h.BODY)


## The break-in to talk about when a building has several: one that is connected,
## and of those the one that is found last.
static func foremost(breaches: Array) -> Dictionary:
	var best: Dictionary = breaches[0]
	for each: Dictionary in breaches:
		if [each.op != "", each.left] > [best.op != "", best.left]:
			best = each
	return best


static func countdown(breach: Dictionary) -> String:
	return "%s in %s" % ["Found" if breach.op != "" else "Inside", Rulebook.seconds(breach.left)]


# --- Glyphs ----------------------------------------------------------------------

## The mark of an intruder: a prompt that waits for the next line.
static func prompt(h, at: Vector2, tint: Color, k := 1.0) -> void:
	h.draw_polyline([at + Vector2(-8,-5.5)*k, at + Vector2(-2,0)*k, at + Vector2(-8,5.5)*k], tint, 2.2*k, true)
	h.draw_rect(Rect2(at + Vector2(0.5,3.6)*k, Vector2(8,2.2)*k), tint)


static func desk(h, at: Vector2, tint: Color) -> void:
	h.draw_rect(Rect2(at + Vector2(-11,-9), Vector2(22,13)), tint, false, 1.5)
	prompt(h, at + Vector2(0,-2.5), tint, 0.7)
	h.line(at + Vector2(-6,8), at + Vector2(6,8), tint, 1.8)


static func glyph(h, op: String, at: Vector2, tint: Color, k := 1.0) -> void:
	match op:
		"investigate":
			h.draw_arc(at + Vector2(0,6)*k, 10*k, PI * 1.2, PI * 1.8, 12, tint, 1.5*k, true)
			h.draw_arc(at - Vector2(0,6)*k, 10*k, PI * 0.2, PI * 0.8, 12, tint, 1.5*k, true)
			h.draw_circle(at, 2.4*k, tint, true, -1, true)
		"siphon":
			h.draw_circle(at - Vector2(3,0)*k, 4.5*k, tint, false, 1.6*k, true)
			h.line(at + Vector2(1,0)*k, at + Vector2(9,0)*k, tint, 1.6*k)
			h.draw_polyline([at + Vector2(6,-3)*k, at + Vector2(9,0)*k, at + Vector2(6,3)*k], tint, 1.6*k, true)
		"blackout":
			h.bolt(at, 8*k, tint)
			h.line(at + Vector2(-7,-7)*k, at + Vector2(7,7)*k, tint, 1.6*k)
		"lock": Cards.padlock(h, at, tint, 1.5*k)
		"takeover":
			h.draw_arc(at, 5.5*k, 0, TAU, 18, tint, 1.5*k, true)
			for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				h.line(at + d * 3.5*k, at + d * 8.5*k, tint, 1.5*k)
		"open":
			for way in [-1.0, 1.0]:
				h.line(at + Vector2(1.5*way,0)*k, at + Vector2(8.5*way,0)*k, tint, 1.6*k)
				h.draw_polyline([at + Vector2(5.5*way,-3)*k, at + Vector2(8.5*way,0)*k, at + Vector2(5.5*way,3)*k], tint, 1.6*k, true)
		"defend": h.shield(at, 7.5*k, tint)
		_: prompt(h, at, tint, 0.8*k)
