extends RefCounted
## The third tier on its own panels: a Satellite Station, a Missile Silo and a Bastion
## Projector each have one thing to do and a clock until they can, an Interceptor
## Battery has rounds to spend or to save, and a Reactor has a circle one should know.
const Sidebar = preload("res://client/ui/sidebar.gd")
const Rulebook = preload("res://client/skirmish/console/rulebook.gd")
const Cards = preload("res://client/skirmish/console/cards.gd")
const Bezel = preload("res://client/skirmish/console/bezel.gd")
const Terrain = preload("res://game/terrain.gd")
## What a building is there for, by its job. The word is its button, and the key is
## the button's region and `view.aim` while it waits for a click.
const DEEDS := {"scan": ["scan", "SCAN"], "silo": ["fire_silo", "LAUNCH"], "bastion": ["protect", "PROTECT"]}
## Rounds that a strategic missile takes.
const COST := 3
const VIOLET := Color("b9a4ff")


static func deed(b: Dictionary) -> Array:
	for job in DEEDS:
		if b.get("jobs", {}).has(job):
			return DEEDS[job]
	return []


## Ticks until it can do it, whatever its clock is called.
static func wait(b: Dictionary) -> int:
	return b.get("clock", b.get("ready_in", 0))


static func whole(b: Dictionary) -> float:
	return 60.0 * (b.stats.build if b.has("clock") else b.stats.wait)


## Why it can't be done now, in the words of the rules, or "". Any place will do for
## the question, so this one asks about its own.
static func refusal(c, b: Dictionary) -> String:
	match deed(b).front():
		"scan": return c.side.scannable(b.id, b.pos)
		"fire_silo": return c.side.fireable(b.id, b.pos)
		"protect": return c.side.protectable(b.id, b.pos)
	return ""


## A Projector that could cover these units at once, or 0.
static func cover(c, units: Array) -> int:
	if units.is_empty():
		return 0
	var ids := units.map(func(u): return u.id)
	var middle: Vector2 = units.reduce(func(sum, u): return sum + u.pos, Vector2.ZERO) / units.size()
	for b: Dictionary in c.mine:
		if b.ready and b.jobs.has("bastion") and not b.ready_in and c.side.protectable(b.id, middle, ids) == "":
			return b.id
	return 0


## What of its work is going on right now: the scan or the shield, with its ticks.
static func running(c, b: Dictionary) -> Dictionary:
	for row: Dictionary in (c.side.scans() if b.jobs.has("scan") else (c.side.domes() if b.jobs.has("bastion") else [])):
		if row.id == b.id:
			return row
	return {}


## A clock in minutes once it is that long. All of them round up.
static func clock(ticks: float) -> String:
	return Rulebook.seconds(ticks / 60.0)


static func face(c, b: Dictionary) -> Array:
	var list := [wait(b) > 0, clock(wait(b)).length(), b.get("paid", true), c.game.phase == "prep"]
	if b.has("paid"):
		list.append_array([c.side.credits >= b.stats.price, c.side.alloy >= b.stats.alloy])
	if not deed(b).is_empty():
		list.append_array([refusal(c, b).get_slice(" in ", 0), not running(c, b).is_empty()])
	if b.jobs.has("intercept"):
		list.append_array([b.rounds, b.ration])
	if b.stats.has("blast_reach"):
		list.append(blast(c, b.pos, b.stats.blast_reach, b.id))
	return list


## The clock on the left, the button on the right.
static func gauge(c, r: Rect2, b: Dictionary) -> void:
	var h = c.h
	var what := deed(b)
	var button := Rect2(r.end.x - 104, r.position.y, 104, r.size.y)
	var well := Rect2(r.position, Vector2(r.size.x - 108, r.size.y))
	h.well(well)
	var now := running(c, b)
	var ready := wait(b) <= 0
	var idle: Color = h.MUTED if c.game.phase == "prep" else h.RED
	var stuck: bool = not b.working or b.why != ""
	var y := r.get_center().y - (0.5 if not b.get("paid", true) else (2.5 if r.size.y < 30 else 4.0))
	var title: String = "NEXT " + {"scan": "SCAN", "fire_silo": "MISSILE", "protect": "SHIELD"}[what[0]]
	if not now.is_empty():
		title = {"scan": "LOOKING", "protect": "HOLDING"}.get(what[0], "")
	if not b.get("paid", true):
		title = "PRICE"
	Sidebar.caption(h, title, well.position.x + 9, y, h.MUTED, -1, Sidebar.LEFT, 11)
	if not b.get("paid", true):
		# Its clock starts once this is paid.
		_price(c, well, b)
		_trigger(c, button, what, refusal(c, b))
		return
	var bar := Rect2(well.position.x + 9, well.end.y - 7, well.size.x - 18, 3)
	var right := well.end.x - 9
	if not now.is_empty():
		var lasts: float = 60.0 * b.stats.lasts
		h.above.append(func():
			if now.left > 0:
				Sidebar.figure(c.h, clock(now.left), right, y, 19, VIOLET if what[0] == "protect" else c.h.CYAN)
				c.h.meter(bar, now.left / lasts, VIOLET if what[0] == "protect" else c.h.CYAN))
	elif ready:
		h.label("READY", right - 80, y, 19, h.GREEN, 80, Sidebar.RIGHT)
		h.meter(bar, 1.0, h.GREEN)
	else:
		h.above.append(func():
			var left := wait(b)
			if left > 0:
				Sidebar.figure(c.h, clock(left), right, y, 19, idle if stuck else c.h.WHITE)
				c.h.meter(bar, 1.0 - left / whole(b), idle if stuck else c.h.GOLD))
	_trigger(c, button, what, refusal(c, b))


## What the next missile costs, and which part of it is missing.
static func _price(c, well: Rect2, b: Dictionary) -> void:
	var h = c.h
	var y := well.get_center().y - 0.5
	var right := well.end.x - 9
	right -= Sidebar.figure(h, str(b.stats.alloy), right, y, 16, Sidebar.ALLOY if c.side.alloy >= b.stats.alloy else h.RED) + 9
	Sidebar.ingots(h, Vector2(right, y), 0.56, Sidebar.ALLOY)
	right -= 17
	right -= Sidebar.figure(h, Sidebar.grouped(b.stats.price), right, y, 16, h.GOLD if c.side.credits >= b.stats.price else h.RED) + 9
	h.bullion(Vector2(right, y + 0.5), 0.36)


## The one thing it does. Dark until the rules allow it, and the hint says why.
static func _trigger(c, r: Rect2, what: Array, why: String) -> void:
	var h = c.h
	var lit: bool = h.view.get("aim", "") == what[0]
	var open := why == "" or lit
	h.button(what[0], r, "", open and not lit, 20, not open)
	if lit:
		h.draw_rect(r.grow(-1), h.CYAN, false, 1.5)
	var px := 17
	var all := Sidebar.span(what[1], px) + 21
	var x := r.get_center().x - all * 0.5
	h.label(what[1], x, r.get_center().y - 0.5, px, Color("7c8485") if not open else (h.CYAN if lit else h.INK))
	Bezel.key(h, Rect2(x + all - 15, r.get_center().y - 7.5, 15, 14), "Enter", lit)
	c.zone(r, "deed/" + what[0])


# --- Interceptor Battery ---------------------------------------------------------

## Its rounds, when the next one comes, and whether it saves them.
static func rounds(c, r: Rect2, b: Dictionary) -> void:
	var h = c.h
	var button := Rect2(r.end.x - 104, r.position.y, 104, r.size.y)
	var well := Rect2(r.position, Vector2(r.size.x - 108, r.size.y))
	h.well(well)
	c.zone(well, "intercept")
	var most: int = b.stats.rounds
	var y := r.get_center().y
	for i in most:
		var tube := Rect2(well.position.x + 9 + i * 15, y - r.size.y * 0.31, 11, r.size.y * 0.62)
		# The first three are what a strategic missile takes.
		h.box(tube, (VIOLET if i < COST else h.CYAN) if i < b.rounds else Color("20282b"), Color("0a0d0e") if i < b.rounds else (Color(VIOLET, 0.6) if i < COST else Color("49555a")), 3)
	if b.rounds < most:
		var right := well.end.x - 8
		if r.size.y >= 30:
			Sidebar.caption(h, "NEXT", right - 50, y - 7, h.MUTED, 50, Sidebar.RIGHT, 11)
		h.above.append(func():
			if b.rounds < most:
				Sidebar.figure(c.h, Rulebook.seconds(b.cooldown), right, y + (7 if r.size.y >= 30 else 0), 15, c.h.GOLD if b.working else c.h.RED))
	var hover: bool = button.has_point(h.pointer)
	h.plate(button, Color("566064") if hover else h.STEEL, Color("363e41") if hover else h.STEEL_LOW, VIOLET if b.ration else Color("0a0d0e"))
	h.area(button, "ration")
	c.zone(button, "ration")
	h.label("SAVE %d" % COST, button.position.x + 9, y - 0.5, 15, h.WHITE if b.ration else h.MUTED)
	var track := Rect2(button.end.x - 45, y - 8, 38, 16)
	h.box(track, VIOLET if b.ration else h.INK, Color("0a0d0e") if b.ration else h.EDGE, 8)
	h.draw_circle(Vector2(track.end.x - 8 if b.ration else track.position.x + 8, y), 5.5, h.WHITE if b.ration else h.MUTED, true, -1, true)


# --- Reactor ---------------------------------------------------------------------

## The player's own buildings in a blast, without the one that goes off.
static func blast(c, pos: Vector2, reach: float, but := 0) -> Array:
	return c.side.caught(pos, reach).filter(func(id): return id != but)


## How many of them it would take along, for the panel of the Reactor itself.
static func risk(c, b: Dictionary) -> Dictionary:
	var near := blast(c, b.pos, b.stats.blast_reach, b.id)
	return {"name": "IN REACH", "value": str(near.size()), "tint": c.h.RED if c.side.hq in near else (c.h.GOLD if near else c.h.GREEN)}


## "It hits your Command Center and 4 more buildings."
static func loss(c, ids: Array, lead: String) -> String:
	var worst: String = named(c, ids).get_slice(",", 0)
	var rest := ids.size() - (worst.to_int() if "×" in worst else 1)
	return "%s %s%s." % [lead, worst, " and %d more building%s" % [rest, "" if rest == 1 else "s"] if rest > 0 else ""]


## "Command Center, 2 × Power Plant". What counts most comes first.
static func named(c, ids: Array) -> String:
	var tally := {}
	for id in ids:
		var kind: String = c.game.find(id).get("kind", "")
		if kind != "":
			tally[kind] = tally.get(kind, 0) + 1
	var order := tally.keys()
	order.sort_custom(func(a, b): return Rulebook.structures.price(a) > Rulebook.structures.price(b) if (a == "hq") == (b == "hq") else a == "hq")
	var words := order.map(func(kind): return ("%d × %s" % [tally[kind], Rulebook.name(kind)] if tally[kind] > 1 else Rulebook.name(kind)).replace(" ", "\u00a0"))
	return ", ".join(words.slice(0, 5)) + (" and more" if words.size() > 5 else "")


## How far the damage of a missile reaches, for marks that don't know its Silo. With
## a pack there may be several kinds, and a warning is better too wide than too narrow.
static func scar() -> float:
	return Rulebook.keep("scar", func(): return Rulebook.kinds().filter(func(kind): return Rulebook.spec(kind).jobs.has("silo")).map(
		func(kind): return Rulebook.structures.stats(kind, 1).reach)).reduce(func(most, reach): return maxf(most, reach), 0.0)


# --- Places and glyphs -----------------------------------------------------------

## Where something happens, by what the player knows to stand there.
static func whereabouts(c, pos: Vector2) -> String:
	var best := 700.0
	var text := "On open ground"
	var known: Array = c.mine + c.game.scouted.values()
	# Where their headquarters stands is no secret.
	var keep: Dictionary = c.game.find(c.game.rival.hq)
	if not keep.is_empty():
		known.append(keep)
	for b: Dictionary in known:
		var far: float = Terrain.distance(b.pos, pos)
		if far < best:
			best = far
			text = "%s %s %s" % ["On" if far <= b.radius + 60 else "Near", "your" if b.owner == c.side.id else "their", Rulebook.name(b.kind)]
	return text


## A missile that points up, or down with half a turn.
static func rocket(h, at: Vector2, tint: Color, k := 1.0, turn := 0.0) -> void:
	h.poly([Vector2(0,-10), Vector2(2.6,-5.5), Vector2(2.6,4), Vector2(6,8.5), Vector2(6,10), Vector2(2,8), Vector2(-2,8), Vector2(-6,10), Vector2(-6,8.5), Vector2(-2.6,4), Vector2(-2.6,-5.5)].map(
		func(p: Vector2) -> Vector2: return at + p.rotated(turn) * k), tint)
