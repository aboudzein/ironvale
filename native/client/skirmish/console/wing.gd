extends RefCounted
## Everything that flies. An Airfield shows its pads, who stands there and who is
## away, and below them what it can build. A single aircraft shows its arms, its home
## and the clock it lives by without one. The airstrike counts jets from here as well.
const Sidebar = preload("res://client/ui/sidebar.gd")
const Rulebook = preload("res://client/skirmish/console/rulebook.gd")
const Cards = preload("res://client/skirmish/console/cards.gd")
const Keys = preload("res://client/skirmish/console/keys.gd")
const Bezel = preload("res://client/skirmish/console/bezel.gd")
const Pads = preload("res://game/skirmish/jobs/pads.gd")
const GAP := 4.0
## One word for what an aircraft is out for, and the same in a sentence.
const AWAY := {
	"move": ["FLIES", "On its way"], "guard": ["GUARDS", "Guarding a place"], "attack": ["ATTACKS", "Attacking"],
	"patrol": ["PATROLS", "On patrol"], "strike": ["STRIKES", "On an airstrike"],
}


static func flies(u: Dictionary) -> bool:
	return u.has("flight")


## Pads that nobody has and nobody waits for.
static func vacant(b: Dictionary) -> int:
	return b.pads.count(0) - b.booked.size()


## Whether an aircraft has an order that it can't follow. `why` says what keeps it.
static func stuck(u: Dictionary) -> bool:
	return flies(u) and u.flight == "parked" and u.why != ""


static func running(b: Dictionary) -> bool:
	return not b.is_empty() and b.working and not b.spell.has("lock")


## How much of its arms an aircraft has, while they are put on as well.
static func filled(u: Dictionary) -> float:
	if u.kind == "jet" and not u.run.is_empty():
		return 1.0 - u.run.dropped / 6.0
	if u.flight == "parked" and u.arms < 1.0 and u.kind == "jet":
		return 1.0 - clampf(u.cooldown / u.arm, 0, 1)
	return u.arms


## What an aircraft does: a word, a sentence, a color, and whether a clock belongs
## to it.
static func state(c, u: Dictionary) -> Dictionary:
	var h = c.h
	match u.flight:
		"circling": return {"word": "CIRCLES", "text": "Circling, no pad", "tint": h.RED, "clock": false}
		"rolling": return {"word": "ROLLS", "text": "Rolling to its pad", "tint": h.CYAN, "clock": false}
		"landing": return {"word": "LANDS", "text": "Landing", "tint": h.CYAN, "clock": false}
		"parked":
			if stuck(u):
				return {"word": "GROUNDED", "text": u.why, "tint": h.RED, "clock": false}
			var left: int = c.side.armed_in(u)
			if left > 0:
				return {"word": "", "text": "Being armed", "tint": h.GOLD, "clock": true}
			if left < 0 or not running(c.game.find(u.home)):
				return {"word": "DARK", "text": "Its Airfield is dark", "tint": h.RED, "clock": false}
			if u.hp < u.max_hp and u.mending:
				return {"word": "REPAIR", "text": "Being repaired", "tint": h.GREEN, "clock": false}
			return {"word": "READY", "text": "Ready on its pad", "tint": h.GREEN, "clock": false}
	if not u.run.is_empty():
		return {"word": "BOMBS", "text": "On an airstrike" if u.order.type == "strike" else "Bombing", "tint": h.RED, "clock": false}
	if u.retreating or u.arms <= 0 or u.order.type in ["home", "hold"]:
		return {"word": "RETURNS", "text": "Coming home", "tint": h.GOLD, "clock": false}
	var words: Array = AWAY.get(u.order.type, AWAY.move)
	var target: Dictionary = c.target(u.order.get("target", 0))
	var text: String = words[1]
	if u.order.type == "attack":
		text = ("Following" if u.damage <= 0 else text) + (" " + Rulebook.name(target.kind) if target.has("kind") else "")
	return {"word": "FOLLOWS" if u.order.type == "attack" and u.damage <= 0 else words[0], "text": text, "tint": h.RED if u.order.type in ["attack", "strike"] else h.CYAN, "clock": false}


## The seconds until an aircraft is armed. They run by themselves, like those of a
## hacker, so that a pad, a panel and the airstrike change together.
static func clock(c, u: Dictionary, r: Rect2, px: int, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	c.h.above.append(func():
		var left: int = c.side.armed_in(u)
		if left > 0:
			c.h.label(Rulebook.seconds(left), r.position.x, r.position.y, px, c.h.GOLD, r.size.x, align, Sidebar.figures()))


## The bar of its arms, wherever it is shown. It only runs while they are put on.
static func magazine(c, u: Dictionary, r: Rect2) -> void:
	var paint := func():
		var full := filled(u)
		c.h.meter(r, full, c.h.GREEN if full >= 1.0 else (c.h.GOLD if u.flight == "parked" else (c.h.CYAN if full > 0.25 else c.h.RED)))
	if c.side.armed_in(u) > 0:
		c.h.above.append(paint)
	else:
		paint.call()


## What the number keys press: units first, then the pads.
static func keys(b: Dictionary) -> Array:
	var list := Rulebook.trained(b.kind).map(func(unit): return "train/" + unit)
	for id in b.pads:
		list.append("pad/%d" % id if id else "")
	return list


static func face(c, b: Dictionary) -> Array:
	var side = c.side
	var list := [b.id, b.level, b.why, running(b), b.queue.hash(), b.booked.hash(), c.h.view.get("aim", "") == "mark",
		side.alloy, side.crew_total - side.crew_used]
	for kind in Rulebook.trained(b.kind):
		list.append(side.credits >= Rulebook.units.spec(kind).price)
	for id in b.pads:
		var u: Dictionary = c.game.find(id) if id else {}
		if u.is_empty():
			list.append(0)
			continue
		var now := state(c, u)
		list.append([id, now.word, now.text, now.tint, now.clock, 0.0 if now.clock else filled(u), u.hp, c.chosen.has(id), Rulebook.seconds(maxi(0, side.armed_in(u))).length()])
	return list


## The same kind of thing is drawn in one go: first every plate, then every picture,
## then every word. Pad by pad it would cost the graphics card twice as much.
class Layers extends RefCounted:
	var light := []
	var art := []
	var marks := []
	var words := []

	func paint() -> void:
		for layer in [light, art, marks, words]:
			for each: Callable in layer:
				each.call()


static func draw(c, r: Rect2, b: Dictionary) -> void:
	var h = c.h
	var low := r.size.y < 180
	var pads := 50.0 if low else clampf(r.size.y * 0.35, 70, 112)
	var head := 17.0 if low else 20.0
	var high := minf(r.size.y - pads - head - GAP, 190)
	Sidebar.vented(h, r, pads + head + GAP + high)
	var layers := Layers.new()
	var count: int = b.pads.size()
	var w := (r.size.x + GAP) / count - GAP
	for i in count:
		_pad(c, Rect2(r.position + Vector2(i * (w + GAP), 0), Vector2(w, pads)), b, i, layers)
	_head(c, Rect2(r.position.x, r.position.y + pads, r.size.x, head), b, layers)
	var units := Rulebook.trained(b.kind)
	w = (r.size.x + GAP) / units.size() - GAP
	for i in units.size():
		_order(c, Rect2(r.position + Vector2(i * (w + GAP), pads + head + GAP), Vector2(w, high)), b, units[i], i, layers)
	layers.paint()


## A key in the corner of a plate, in the layers it belongs to.
static func _cap(h, layers: Layers, r: Rect2, text: String, lit := false) -> void:
	layers.marks.append(func(): h.box(r, h.GOLD if lit else Color("0b0e10d8"), Color.TRANSPARENT if lit else Color("5b6568"), 2))
	layers.words.append(func(): h.label(text, r.position.x, r.get_center().y-0.5, 14, h.INK if lit else h.WHITE, r.size.x, Sidebar.CENTER))


## Why nothing can be ordered or start comes before how many pads are free.
static func _head(c, r: Rect2, b: Dictionary, layers: Layers) -> void:
	var h = c.h
	var left := vacant(b)
	var text := "%d OF %d PADS FREE" % [left, b.pads.size()]
	var tint: Color = h.MUTED
	if not running(b):
		text = "NOTHING TAKES OFF"
		tint = h.RED
	elif left <= 0:
		text = "EVERY PAD IS TAKEN"
		tint = h.RED
	var y := r.get_center().y + 1.0
	c.zone(Rect2(r.position, Vector2(r.size.x - 120, r.size.y)), "pads")
	var lit: bool = h.view.get("aim", "") == "mark"
	var mark := Rect2(r.end.x - 116, r.position.y + 2, 116, r.size.y - 1)
	h.button("mark", mark, "")
	if lit:
		h.draw_rect(mark.grow(-1), h.CYAN, false, 1.5)
	layers.marks.append(func(): Bezel.key(h, Rect2(mark.end.x - 17, y - 7, 13, 13), Keys.LETTERS.mark, lit))
	layers.words.append(func():
		h.label(text, r.position.x+2, y, 14, tint)
		h.label("MARK TARGETS", mark.position.x + 8, y - 0.5, 12, h.CYAN if lit else h.WHITE))


## One pad. An aircraft keeps its place here while it is away, as a shade.
static func _pad(c, r: Rect2, b: Dictionary, i: int, layers: Layers) -> void:
	var h = c.h
	var u: Dictionary = c.game.find(b.pads[i]) if b.pads[i] else {}
	var slot := Rulebook.trained(b.kind).size() + i
	var wide := r.size.x >= 100
	var foot := r.end.y - 12.5
	var bay := Rect2(r.position + Vector2(2, 3), Vector2(r.size.x * 0.37 if wide else r.size.x - 4, r.size.y - (22 if not wide else 12)))
	if u.is_empty():
		h.box(r, Color("14191b"), Color("2b3437"), 3)
		var turn: int = b.booked.find(i)
		if turn >= 0 and turn < b.queue.size():
			layers.art.append(func(): Cards.portrait(h, bay.grow(-2), b.queue[turn], Color(0.45, 0.52, 0.56)))
			if turn < b.progress.size():
				h.above.append(func(): if turn < b.progress.size(): Cards.sweep(c.h, bay, b.progress[turn]))
			var first := turn == 0
			layers.words.append(func(): h.label("IN WORK" if first else "NEXT", r.position.x, foot, h.fitted("IN WORK", r.size.x-4, 12, 9), h.CYAN if first else h.MUTED, r.size.x, Sidebar.CENTER))
			return
		# The corners of a painted pad.
		var box := Rect2(r.get_center() - Vector2(11, 15), Vector2(22, 22))
		for corner in [Vector2(0,0), Vector2(1,0), Vector2(0,1), Vector2(1,1)]:
			var at: Vector2 = box.position + corner * box.size
			var inward: Vector2 = Vector2.ONE - corner * 2
			h.draw_rect(Rect2(at, Vector2(7 * inward.x, 1.5 * inward.y)).abs(), Color("3f4b4f"))
			h.draw_rect(Rect2(at, Vector2(1.5 * inward.x, 7 * inward.y)).abs(), Color("3f4b4f"))
		layers.words.append(func(): h.label("FREE", r.position.x, foot, 12, h.MUTED, r.size.x, Sidebar.CENTER))
		return
	var hover: bool = r.has_point(h.pointer)
	var chosen: bool = c.chosen.has(u.id)
	var here: bool = u.flight in ["parked", "rolling", "landing"]
	var now := state(c, u)
	if stuck(u):
		# Red all over, with a sign across it: this one isn't coming.
		h.plate(r, Color("6e3a31") if hover else Color("562c26"), Color("43211c") if hover else Color("311814"), h.GOLD if chosen else h.RED)
		layers.marks.append(func(): barred(h, bay.get_center(), minf(11, bay.size.y * 0.34)))
	elif here:
		h.plate(r, Color("566064") if hover else h.STEEL, Color("363e41") if hover else h.STEEL_LOW, h.GOLD if chosen else Color("0a0d0e"))
		layers.light.append(func(): h.glow(bay, Color(0.86, 0.92, 0.95, 0.22)))
	else:
		h.box(r, Color("252d30") if hover else Color("1a2023"), h.GOLD if chosen else (Color("b9c0c0") if hover else Color("38444a")), 3)
	layers.art.append(func(): Cards.portrait(h, bay.grow(-1), u.kind, Color.WHITE if here else Color(0.66, 0.74, 0.78)))
	h.area(r, "pad/%d" % u.id)
	_cap(h, layers, Rect2(r.position + Vector2(2,2), Vector2(12,12)), str(slot + 1), chosen)
	if wide:
		var x := bay.end.x + 5
		var room := r.end.x - x - 5
		var line := Rect2(x, r.position.y + r.size.y * 0.55, room, 0)
		if now.clock:
			clock(c, u, line, 14, Sidebar.RIGHT)
		layers.words.append(func():
			Sidebar.title(h, Rulebook.name(u.kind).to_upper(), x, r.position.y + r.size.y * 0.27, room, h.WHITE, 14, 10)
			h.label("ARMING" if now.clock else now.word, x, line.position.y, 14, h.MUTED if now.clock else now.tint))
	elif now.clock:
		clock(c, u, Rect2(r.position.x, foot, r.size.x, 0), 13)
	else:
		layers.words.append(func(): h.label(now.word, r.position.x, foot, h.fitted(now.word, r.size.x-4, 12, 9), now.tint, r.size.x, Sidebar.CENTER))
	layers.marks.append(func():
		if u.damage > 0:
			magazine(c, u, Rect2(r.position.x+3, r.end.y-4, r.size.x-6, 2))
		if u.hp < u.max_hp:
			var ratio: float = float(u.hp) / u.max_hp
			h.meter(Rect2(r.position.x+17, r.position.y+4, r.size.x-21, 2), ratio, h.GREEN if ratio > 0.66 else (h.GOLD if ratio > 0.33 else h.RED)))


## One kind of aircraft to build. It says what stops it in place of its price.
static func _order(c, r: Rect2, b: Dictionary, kind: String, slot: int, layers: Layers) -> void:
	var h = c.h
	var side = c.side
	var spec: Dictionary = Rulebook.units.spec(kind)
	var lock: bool = b.level < spec.level
	var full := vacant(b) <= 0
	var hover: bool = r.has_point(h.pointer)
	var deep := r.size.y >= 90
	var bay := Rect2(r.position + Vector2(3,3), Vector2(r.size.x - 6, r.size.y - (56 if deep else 38)))
	if lock or full:
		h.box(r, Color("1a1f21"), Color("b9c0c0") if hover else Color("343b3e"), 3)
	else:
		h.plate(r, Color("566064") if hover else h.STEEL as Color, Color("363e41") if hover else h.STEEL_LOW as Color, Color("b9c0c0") if hover else Color("0a0d0e"))
		layers.light.append(func(): h.glow(bay.grow(-2), Color(0.86, 0.92, 0.95, 0.24)))
	h.gradient(bay, Color("20272a") if lock or full else Color("3a4347"), Color("121618"))
	layers.art.append(func(): Cards.portrait(h, bay.grow(-2), kind, Color(0.32, 0.37, 0.4) if lock else (Color(0.62, 0.68, 0.7) if full else Color.WHITE)))
	h.area(r, "train/" + kind)
	_cap(h, layers, Rect2(bay.position + Vector2(2,2), Vector2(13,13)), str(slot+1))
	var ordered: int = b.queue.count(kind)
	if ordered > 0:
		layers.marks.append(func(): Cards.badge(h, Vector2(bay.end.x-1, bay.position.y+1), "×%d" % ordered, h.CYAN))
	var title := bay.end.y + (11 if deep else 9)
	var y := title + (17 if deep else 14)
	layers.words.append(func(): Sidebar.title(h, spec.name.to_upper(), r.position.x+6, title, r.size.x-12, Sidebar.QUIET if lock else h.WHITE, 14 if deep else 12, 10))
	if lock or full:
		if lock:
			layers.marks.append(func(): Cards.padlock(h, Vector2(r.position.x+10, y), h.GOLD))
		layers.words.append(func(): h.label("LEVEL %d" % spec.level if lock else "NO PAD", r.position.x + (19 if lock else 6), y, 13, h.GOLD))
	else:
		layers.words.append(func(): h.label(str(spec.price), r.position.x+6, y, 14, h.GOLD if side.credits >= spec.price else h.RED, -1, Sidebar.LEFT, Sidebar.figures()))
		if not deep:
			_metal(h, layers, r.end.x - 8, y, spec.alloy, side.alloy >= spec.alloy)
	if not deep:
		return
	var last := y + 16
	_metal(h, layers, r.position.x + 32, last, spec.alloy, side.alloy >= spec.alloy or lock)
	var crew: Color = h.MUTED if side.crew_total - side.crew_used >= spec.crew or lock else h.RED
	layers.marks.append(func(): Sidebar.person(h, Vector2(r.position.x+44, last), 0.7, crew))
	layers.words.append(func():
		h.label(str(spec.crew), r.position.x+52, last, 13, crew, -1, Sidebar.LEFT, Sidebar.figures())
		h.label(Rulebook.seconds(Rulebook.units.seconds(kind)), r.position.x, last, 12, h.MUTED, r.size.x-7, Sidebar.RIGHT))


static func _metal(h, layers: Layers, right: float, y: float, amount: int, enough: bool) -> void:
	var w := Sidebar.span(str(amount), 13, Sidebar.figures())
	layers.marks.append(func(): Sidebar.ingots(h, Vector2(right - w - 9, y+0.5), 0.58, Sidebar.ALLOY if enough else h.RED))
	layers.words.append(func(): Sidebar.figure(h, str(amount), right, y, 13, h.WHITE if enough else h.RED))


static func barred(h, at: Vector2, radius: float) -> void:
	for pair in [[Color(0, 0, 0, 0.7), 4.4], [h.RED, 2.2]]:
		h.draw_arc(at, radius, 0, TAU, 28, pair[0], pair[1], true)
		h.draw_line(at - Vector2(1, 1) * radius * 0.68, at + Vector2(1, 1) * radius * 0.68, pair[0], pair[1], true)


# --- One aircraft ----------------------------------------------------------------

## The line below its health: how its arms are, or how long it still has.
static func line(c, r: Rect2, u: Dictionary) -> void:
	var h = c.h
	var y := r.get_center().y
	if u.left > 0:
		h.label("LOST IN", r.position.x, y, 14, h.RED)
		h.above.append(func(): if u.left > 0: Sidebar.figure(c.h, Rulebook.seconds(u.left / 60.0), r.end.x, y, 19, c.h.RED))
		return
	if u.damage <= 0:
		Sidebar.caption(h, "SIGHT", r.position.x, y, h.MUTED, -1, Sidebar.LEFT, 12)
		Sidebar.figure(h, str(roundi(u.sight)), r.end.x, y, 14, h.WHITE)
		return
	Sidebar.caption(h, "ARMS", r.position.x, y, h.MUTED, -1, Sidebar.LEFT, 12)
	magazine(c, u, Rect2(r.position.x + 42, y - 2, r.size.x - 88, 4))
	var paint := func():
		var left: int = c.side.armed_in(u)
		var full := filled(u)
		var text := Rulebook.seconds(left) if left > 0 else ("READY" if full >= 1.0 else ("EMPTY" if full <= 0 else "%d%%" % ceili(full * 100)))
		Sidebar.figure(c.h, text, r.end.x, y, 14, c.h.GOLD if left > 0 else (c.h.GREEN if full >= 1.0 else c.h.WHITE))
	if c.side.armed_in(u) > 0:
		h.above.append(paint)
	else:
		paint.call()


## Where it belongs, and the way there.
static func home(c, r: Rect2, u: Dictionary) -> void:
	var h = c.h
	var b: Dictionary = c.game.find(u.home)
	var y := r.get_center().y - 0.5
	if b.is_empty():
		h.box(r, Color("2b1512"), h.RED, 3)
		h.label("A free pad or a new Airfield saves it", r.position.x, y, 13, h.WHITE, r.size.x, Sidebar.CENTER, h.BODY)
		return
	h.button("site/%d" % b.id, r, "")
	Sidebar.caption(h, "HOME", r.position.x+8, y, h.MUTED, -1, Sidebar.LEFT, 12)
	h.label("%s, PAD %d" % [Rulebook.name(b.kind).to_upper(), u.pad + 1], r.position.x, y, 14, h.WHITE, r.size.x-8, Sidebar.RIGHT)


## Everything about an aircraft that stands still while its clocks run.
static func aircraft_face(c, u: Dictionary) -> Array:
	var now := state(c, u)
	return [u.id, u.hp, u.max_hp, now.text, now.tint, now.clock, 0.0 if now.clock else filled(u), u.home, u.pad, u.left > 0]


## How many of a group have all their arms, and how many carry any.
static func armed(units: Array) -> Array:
	var guns := units.filter(func(u): return u.damage > 0)
	return [guns.filter(func(u): return u.arms >= 1.0).size(), guns.size()]


## A line over a group, for those of it that have no pad.
static func stranded(c, r: Rect2, lost: Array) -> void:
	var h = c.h
	h.box(r, Color("2b1512"), h.RED, 2)
	var y := r.get_center().y - 0.5
	h.label("ONE HAS NO PAD" if lost.size() == 1 else "%d HAVE NO PAD" % lost.size(), r.position.x + 7, y, 13, h.WHITE)
	var first: Dictionary = lost[0]
	h.label("LOST IN", r.position.x, y, 12, h.MUTED, r.size.x - 48, Sidebar.RIGHT)
	h.above.append(func(): if first.left > 0: Sidebar.figure(c.h, Rulebook.seconds(first.left / 60.0), r.end.x - 7, y, 14, c.h.RED))


# --- Anti-air --------------------------------------------------------------------

## The tubes of a battery that fires by the pod, or the wait for a fresh one.
static func tubes(c, r: Rect2, b: Dictionary) -> void:
	var h = c.h
	h.well(r)
	c.zone(r, "rounds")
	var most: int = b.stats.rounds
	var step := minf(20, (r.size.x - 120) / most)
	var y := r.get_center().y
	for i in most:
		var tube := Rect2(r.position.x + 9 + i * step, y - r.size.y * 0.3, step - 4, r.size.y * 0.6)
		h.box(tube, Cards.SKY if i < b.rounds else Color("20282b"), Color("0a0d0e") if i < b.rounds else Color("49555a"), 3)
	var right := r.end.x - 9
	if b.rounds > 0:
		h.label("%d OF %d" % [b.rounds, most], r.position.x, y-0.5, 17, h.WHITE, right - r.position.x, Sidebar.RIGHT, Sidebar.figures())
		return
	# Two lines where there is height for them, else one.
	var low := r.size.y < 30
	Sidebar.caption(h, "RELOADS", r.position.x, y if low else y - 7.0, h.MUTED, right - r.position.x - (44 if low else 0), Sidebar.RIGHT, 11)
	h.above.append(func():
		if b.rounds <= 0:
			Sidebar.figure(c.h, Rulebook.seconds(b.cooldown), right, y - 0.5 if low else y + 7.0, 16, c.h.GOLD if b.working else c.h.RED))


const JET := [Vector2(0,-9), Vector2(2,-3), Vector2(9,4), Vector2(9,6), Vector2(2,4), Vector2(3,8), Vector2(-3,8), Vector2(-2,4), Vector2(-9,6), Vector2(-9,4), Vector2(-2,-3)]


static func jet(h, at: Vector2, tint: Color, k := 1.0, turn := 0.0) -> void:
	h.poly(JET.map(func(p: Vector2) -> Vector2: return at + p.rotated(turn) * k), tint)


# --- The airstrike ---------------------------------------------------------------

## Whether the player has an Airfield, finished or not.
static func based(c) -> bool:
	return c.mine.any(func(b): return b.jobs.has("pads"))


## The jets that could take part: those ready, the wait for the second one or -1,
## and how many there are at all. `hurt` is true when only repairs are missing.
static func strike(c) -> Dictionary:
	var times := []
	var all := 0
	var grounded := 0
	var hurt := 0
	for u: Dictionary in c.army:
		if u.kind == "jet":
			all += 1
			var left: int = c.side.armed_in(u)
			if u.flight == "parked" and not running(c.game.find(u.home)):
				grounded += 1
			elif left >= 0 and Pads.below_line(c.side, u):
				hurt += 1
			elif left >= 0:
				times.append(left)
	times.sort()
	return {"ready": times.count(0), "wait": times[1] if times.size() > 1 else -1, "jets": all, "grounded": times.size() < 2 and times.size() + grounded >= 2,
		"hurt": times.size() < 2 and times.size() + hurt >= 2}
