extends RefCounted
## Everything that sails. A Shipyard shows the hull on its slip, the ships at the
## quay and below them what it can launch. A single ship shows what makes it
## special: who is on board, whether anybody can see it, or what it could hit.
const Sidebar = preload("res://client/ui/sidebar.gd")
const Rulebook = preload("res://client/skirmish/console/rulebook.gd")
const Cards = preload("res://client/skirmish/console/cards.gd")
const Layers = preload("res://client/skirmish/console/layers.gd")
const Wing = preload("res://client/skirmish/console/wing.gd")
const GAP := 4.0
const MOST := 92.0
## Ships at the quay that have room beside the slip.
const BERTHS := 3
const WATER := Color("10222b")
const DEEP := Color("0a161d")


static func sails(u: Dictionary) -> bool:
	return u.get("layer", "") == "sea"


## Whether it stays where it is although it was told to go. The rules say why.
static func stuck(u: Dictionary) -> bool:
	return sails(u) and u.get("why", "") != ""


## What the number keys press: ships to launch first, then those at the quay.
static func keys(b: Dictionary) -> Array:
	return Rulebook.trained(b.kind).map(func(unit): return "train/" + unit) + b.dock.map(func(id): return "site/%d" % id)


static func face(c, b: Dictionary) -> Array:
	var side = c.side
	var list := [b.id, b.level, b.why, b.working, b.queue.hash(), side.alloy, side.crew_total - side.crew_used]
	for kind in Rulebook.trained(b.kind):
		list.append(side.credits >= Rulebook.units.spec(kind).price)
	for id in b.dock:
		var u: Dictionary = c.game.find(id)
		list.append([id, u.get("hp", 0), u.get("mending", false), u.get("why", ""), c.chosen.has(id)])
	return list


static func draw(c, r: Rect2, b: Dictionary) -> void:
	var h = c.h
	var quay := 48.0 if r.size.y < 180 else clampf(r.size.y * 0.33, 62, 108)
	var units := Rulebook.trained(b.kind)
	var rows := ceili(units.size() / 2.0)
	var high := minf((r.size.y - quay - GAP * rows) / rows, MOST)
	Sidebar.vented(h, r, quay + (high + GAP) * rows)
	var layers := Layers.new()
	var half := (r.size.x - GAP) * 0.5
	_slip(c, Rect2(r.position, Vector2(half, quay)), b, layers)
	_dock(c, Rect2(r.position + Vector2(half + GAP, 0), Vector2(half, quay)), b, layers)
	for i in units.size():
		_order(c, Rect2(r.position + Vector2(i % 2 * (half + GAP), quay + GAP + i / 2 * (high + GAP)), Vector2(half, high)), b, units[i], i, layers)
	layers.paint()


## The hull in work, or an empty slip. What comes after it is a word in the corner.
static func _slip(c, r: Rect2, b: Dictionary, layers: Layers) -> void:
	var h = c.h
	h.well(r)
	h.gradient(Rect2(r.position + Vector2(1, r.size.y * 0.5), Vector2(r.size.x - 2, r.size.y * 0.5 - 1)), WATER, DEEP)
	# Two rails that run down into the water.
	for dy in [0.62, 0.8]:
		h.draw_line(r.position + Vector2(6, r.size.y * (dy - 0.14)), r.position + Vector2(r.size.x - 6, r.size.y * (dy + 0.1)), Color("2c454f"), 1.2, true)
	var lid := r.position.y + 9
	if b.queue.is_empty():
		layers.words.append(func():
			Sidebar.caption(h, "SLIP", r.position.x + 7, lid, h.MUTED, -1, Sidebar.LEFT, 11)
			h.label("FREE" if b.working else "NO POWER" if b.on and not b.powered else "STANDS STILL", r.position.x, r.get_center().y + 5, 14, h.MUTED if b.working else h.RED, r.size.x, Sidebar.CENTER))
		return
	var kind: String = b.queue[0]
	var bay := Rect2(r.position + Vector2(4, 14), Vector2(r.size.x * 0.5, r.size.y - 18))
	layers.art.append(func(): Cards.portrait(h, bay, kind))
	var x := bay.end.x + 4
	var room := r.end.x - x - 5
	h.above.append(func():
		if b.queue.is_empty() or b.queue[0] != kind or b.progress.is_empty():
			return
		Cards.sweep(c.h, bay, b.progress[0])
		c.h.label("%d%%" % floori(b.progress[0] * 100), x, r.position.y + r.size.y * 0.72, 17, c.h.CYAN if b.working else c.h.RED, room, Sidebar.RIGHT, Sidebar.figures()))
	layers.words.append(func():
		Sidebar.caption(h, "SLIP", r.position.x + 7, lid, h.MUTED, -1, Sidebar.LEFT, 11)
		Sidebar.title(h, Rulebook.name(kind).to_upper(), x, r.position.y + r.size.y * 0.42, room, h.WHITE, 13, 9)
		if b.queue.size() > 1:
			h.label("+%d" % (b.queue.size() - 1), r.position.x, lid, 12, h.CYAN, r.size.x - 7, Sidebar.RIGHT))


## Who is repaired and who waits for it. Each one is a way to that ship.
static func _dock(c, r: Rect2, b: Dictionary, layers: Layers) -> void:
	var h = c.h
	h.well(r)
	h.gradient(Rect2(r.position + Vector2(1, r.size.y * 0.5), Vector2(r.size.x - 2, r.size.y * 0.5 - 1)), WATER, DEEP)
	var ships: Array = b.dock.map(func(id): return c.game.find(id)).filter(func(u): return not u.is_empty())
	var lid := r.position.y + 9
	layers.words.append(func(): Sidebar.caption(h, "QUAY", r.position.x + 7, lid, h.MUTED, -1, Sidebar.LEFT, 11))
	if ships.is_empty():
		layers.words.append(func(): h.label("FREE", r.position.x, r.get_center().y + 5, 14, h.MUTED, r.size.x, Sidebar.CENTER))
		return
	if ships.size() > BERTHS:
		layers.words.append(func(): h.label("+%d" % (ships.size() - BERTHS), r.position.x, lid, 12, h.MUTED, r.size.x - 7, Sidebar.RIGHT))
	var w := (r.size.x - 8 + 3) / BERTHS - 3
	for i in mini(BERTHS, ships.size()):
		var u: Dictionary = ships[i]
		var cell := Rect2(r.position + Vector2(4 + i * (w + 3), 15), Vector2(w, r.size.y - 19))
		var hover: bool = cell.has_point(h.pointer)
		var waits: bool = not u.mending
		h.box(cell, Color("2c3437") if hover else Color("1b2428"), h.GOLD if c.chosen.has(u.id) else (h.RED if u.why != "" and waits else (Color("b9c0c0") if hover else Color("38444a"))), 2)
		h.area(cell, "site/%d" % u.id)
		c.zone(cell, "berth/%d" % u.id)
		var ratio: float = float(u.hp) / u.max_hp
		layers.art.append(func(): Cards.portrait(h, Rect2(cell.position + Vector2(2, 1), cell.size - Vector2(4, 9)), u.kind, Color.WHITE if not waits else Color(0.6, 0.67, 0.7)))
		layers.marks.append(func(): h.meter(Rect2(cell.position.x + 4, cell.end.y - 6, w - 8, 3), ratio, h.GREEN if ratio > 0.66 else (h.GOLD if ratio > 0.33 else h.RED)))


## One ship to order: what it is, what it costs, or what it waits for.
static func _order(c, r: Rect2, b: Dictionary, kind: String, slot: int, layers: Layers) -> void:
	var h = c.h
	var side = c.side
	var spec: Dictionary = Rulebook.units.spec(kind)
	var lock: bool = b.level < spec.level
	var hover: bool = r.has_point(h.pointer)
	var deep := r.size.y >= 58
	if lock:
		h.box(r, Color("1a1f21"), Color("b9c0c0") if hover else Color("343b3e"), 3)
	else:
		h.plate(r, Color("566064") if hover else h.STEEL as Color, Color("363e41") if hover else h.STEEL_LOW as Color, Color("b9c0c0") if hover else Color("0a0d0e"))
	h.area(r, "train/" + kind)
	# A low plate has the name over its full width, a deep one a row for each number.
	var bay := Rect2(r.position + Vector2(3, 3), Vector2(r.size.x * 0.36, r.size.y - 6))
	h.gradient(bay, Color("20272a") if lock else Color("33434a"), DEEP)
	if not lock:
		layers.light.append(func(): h.glow(bay.grow(-2), Color(0.8, 0.92, 0.98, 0.22)))
	layers.art.append(func(): Cards.portrait(h, bay.grow(-2), kind, Color(0.32, 0.37, 0.4) if lock else Color.WHITE))
	Wing._cap(h, layers, Rect2(bay.position + Vector2(1, 1), Vector2(12, 12)), str(slot + 1))
	var ordered: int = b.queue.count(kind)
	if ordered > 0:
		layers.marks.append(func(): Cards.badge(h, Vector2(bay.end.x - 1, bay.end.y - 14), "×%d" % ordered, h.CYAN))
	var x := bay.end.x + 5
	var room := r.end.x - x - 5
	var step := r.size.y / (3.0 if deep else 2.0)
	var y := r.position.y + step * 0.5 + (1.0 if deep else 1.5)
	layers.words.append(func(): Sidebar.title(h, spec.name.to_upper(), x, y, room, Sidebar.QUIET if lock else h.WHITE, 14 if deep else 12, 9))
	y += step - (1.0 if deep else 2.0)
	if lock:
		layers.marks.append(func(): Cards.padlock(h, Vector2(x + 4, y), h.GOLD))
		layers.words.append(func(): h.label("LEVEL %d" % spec.level, x + 13, y, 13, h.GOLD))
	else:
		layers.words.append(func(): h.label(str(spec.price), x, y, 14, h.GOLD if side.credits >= spec.price else h.RED, -1, Sidebar.LEFT, Sidebar.figures()))
		if not deep:
			Wing._metal(h, layers, r.end.x - 7, y, spec.alloy, side.alloy >= spec.alloy)
	if not deep:
		return
	var last := y + step - 2
	Wing._metal(h, layers, x + 30, last, spec.alloy, side.alloy >= spec.alloy or lock)
	var crew: Color = h.MUTED if side.crew_total - side.crew_used >= spec.crew or lock else h.RED
	layers.marks.append(func(): Sidebar.person(h, Vector2(x + 41, last), 0.66, crew))
	layers.words.append(func():
		h.label(str(spec.crew), x + 48, last, 12, crew, -1, Sidebar.LEFT, Sidebar.figures())
		h.label(Rulebook.seconds(Rulebook.units.seconds(kind)), x, last, 12, h.MUTED, room, Sidebar.RIGHT))


# --- One ship --------------------------------------------------------------------

## What a unit without refits is good for, in one line.
static func strength(u: Dictionary, spec: Dictionary) -> String:
	if spec.get("sonar", 0) > 0:
		return "Finds submarines within %d" % roundi(spec.sonar)
	if spec.get("hack_reach", 0) > 0:
		return "Hacks within %d while standing still" % roundi(spec.hack_reach)
	return str(spec.text).trim_suffix(".")


## Everything about a ship that stands still while its clocks run.
static func ship_face(c, u: Dictionary) -> Array:
	var list := [stuck(u), u.get("hidden"), u.get("heard"), u.get("shown", 0) > 0, reach(c, u)]
	for id in u.get("aboard", []):
		var guest: Dictionary = c.game.find(id)
		list.append([id, guest.get("hp", 0)])
	return list


## What it is special for has the line below its health. True when it had something.
static func line(c, r: Rect2, u: Dictionary) -> bool:
	if u.has("aboard"):
		_seats(c, r, u)
	elif u.has("hidden"):
		_cover(c, r, u)
	elif far(u):
		_target(c, r, u)
	else:
		return false
	return true


## Reaches farther than it sees, so it matters whether something is out there.
static func far(u: Dictionary) -> bool:
	return sails(u) and u.get("range", 0) > u.get("sight", 0)


## What it would fire at from where it is, as the player knows it.
static func reach(c, u: Dictionary) -> String:
	if not far(u):
		return ""
	var id: int = c.side.in_reach(u.id)
	if not id:
		return ""
	var target: Dictionary = c.target(id)
	return Rulebook.name(target.kind) if target.has("kind") else "Radar contact"


static func _target(c, r: Rect2, u: Dictionary) -> void:
	var h = c.h
	var y := r.get_center().y
	var found := reach(c, u)
	var word := "TARGET"
	Sidebar.caption(h, word, r.position.x, y, h.MUTED, -1, Sidebar.LEFT, 12)
	var from := r.position.x + Sidebar.span(word, 12, Sidebar._spaced()) + 8
	var text := (found if found != "" else "none in reach").to_upper()
	h.label(text, from, y, h.fitted(text, r.end.x - from, 14, 10), h.RED if found != "" else h.MUTED, r.end.x - from, Sidebar.RIGHT)


## A submarine lives by not being seen.
static func _cover(c, r: Rect2, u: Dictionary) -> void:
	var h = c.h
	var y := r.get_center().y
	if u.hidden:
		eye(h, Vector2(r.position.x + 9, y), h.GREEN, true)
		h.label("HIDDEN", r.position.x + 23, y, 14, h.GREEN)
		if r.size.x > 160:
			h.label("Nobody sees it", r.position.x, y, 12, h.MUTED, r.size.x, Sidebar.RIGHT, h.BODY)
		return
	eye(h, Vector2(r.position.x + 9, y), h.RED, false)
	if u.heard:
		h.label("FOUND", r.position.x + 23, y, 14, h.RED)
		if r.size.x > 160:
			h.label("They hear it", r.position.x, y, 12, h.MUTED, r.size.x, Sidebar.RIGHT, h.BODY)
		return
	h.label("SEEN FOR", r.position.x + 23, y, 14, h.RED)
	h.above.append(func(): if u.shown > 0: Sidebar.figure(c.h, Rulebook.seconds(u.shown / 60.0), r.end.x, y, 17, c.h.RED))


## A place for everyone who fits, and who has it.
static func _seats(c, r: Rect2, u: Dictionary) -> void:
	var h = c.h
	var all := maxi(1, u.get("hold", u.aboard.size()))
	var w := minf((r.size.x + 3) / all - 3, 46)
	var tall := minf(r.size.y - 1, 24)
	for i in all:
		var cell := Rect2(r.position.x + i * (w + 3), r.get_center().y - tall * 0.5, w, tall)
		var guest: Dictionary = c.game.find(u.aboard[i]) if i < u.aboard.size() else {}
		h.box(cell, Color("181d1f") if guest.is_empty() else Color("2f383b"), Color("343b3e") if guest.is_empty() else Color("5b6568"), 2)
		if guest.is_empty():
			h.draw_circle(cell.get_center(), 2.0, Color("39444a"), true, -1, true)
			continue
		Cards.portrait(h, cell.grow_individual(-1, 0, -1, -3), guest.kind)
		var ratio: float = float(guest.hp) / guest.max_hp
		h.meter(Rect2(cell.position.x + 3, cell.end.y - 3.5, w - 6, 2), ratio, h.GREEN if ratio > 0.5 else h.RED)


## What a ship is doing, where land units have no word for it, or [].
static func doing(c, u: Dictionary) -> Array:
	var h = c.h
	if stuck(u):
		return [u.why, h.RED]
	if u.mending:
		return ["Being repaired", h.GREEN]
	match u.order.type:
		"repair": return ["Going to the quay", h.GOLD]
		"unload": return ["Going to a beach", h.CYAN]
		"patrol": return ["On patrol", h.CYAN]
	return []


## An eye, or one that is struck through.
static func eye(h, at: Vector2, tint: Color, shut: bool) -> void:
	h.draw_arc(at + Vector2(0, 4), 8, PI * 1.18, PI * 1.82, 12, tint, 1.5, true)
	h.draw_arc(at - Vector2(0, 4), 8, PI * 0.18, PI * 0.82, 12, tint, 1.5, true)
	h.draw_circle(at, 2.0, tint, true, -1, true)
	if shut:
		h.draw_line(at + Vector2(-6, 6), at + Vector2(6, -6), tint, 1.8, true)


const HULL := [Vector2(-10, 1), Vector2(-4, 1), Vector2(-3, -4), Vector2(2, -4), Vector2(3, 1), Vector2(11, 1), Vector2(7, 6), Vector2(-8, 6)]


## A ship from the side, for alerts, raids and whatever shoots at them.
static func hull(h, at: Vector2, tint: Color, k := 1.0) -> void:
	h.poly(HULL.map(func(p: Vector2) -> Vector2: return at + p * k), tint)
	h.draw_line(at + Vector2(-0.5, -4) * k, at + Vector2(-0.5, -9) * k, tint, 1.5 * k, true)


## "2 Rifle Squads, Tank". Everyone who was on board, the most of a kind first.
static func manifest(kinds: Array) -> String:
	var tally := {}
	for kind in kinds:
		tally[kind] = tally.get(kind, 0) + 1
	var order := tally.keys()
	order.sort_custom(func(a, b): return tally[a] > tally[b] if tally[a] != tally[b] else a < b)
	return ", ".join(order.map(func(kind): return ("%d %ss" % [tally[kind], Rulebook.name(kind)] if tally[kind] > 1 else Rulebook.name(kind)).replace(" ", " ")))
