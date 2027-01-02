extends RefCounted
## The units a selected building can train, on the same cards as the buildings and in
## their place. A card shows what the unit can hit, its price, why it can't be ordered,
## and a clock for the one on the line. Nine fit, one for each number key. An Airfield
## and a Shipyard deal theirs over what their pads and their quay leave.
const Sidebar = preload("res://client/ui/sidebar.gd")
const Layout = preload("res://client/skirmish/console/layout.gd")
const Layers = preload("res://client/skirmish/console/layers.gd")
const Rulebook = preload("res://client/skirmish/console/rulebook.gd")
const Cards = preload("res://client/skirmish/console/cards.gd")
const Signs = preload("res://client/skirmish/console/signs.gd")
## A card that is lower than this has no stage, only a small picture beside the price.
const FLAT := 62.0


static func face(c, b: Dictionary) -> Array:
	var side = c.side
	return [b.level, b.queue.hash(), b.progress.size(), side.credits, side.alloy, side.crew_total - side.crew_used, hash(side.get("researched"))]


static func draw(c, r: Rect2, b: Dictionary) -> void:
	var layers := Layers.new()
	units(c, r, b, layers)
	layers.paint()


static func menu(b: Dictionary) -> Array:
	return Rulebook.trained(b.kind).filter(func(kind): return not Rulebook.units.spec(kind).is_empty())


## How high the cards of a building are at their usual size.
static func height(b: Dictionary) -> float:
	return ceili(menu(b).size() / float(Layout.COLUMNS)) * (Layout.CELL.y + Layout.GAP) - Layout.GAP


static func units(c, r: Rect2, b: Dictionary, layers: Layers) -> void:
	var h = c.h
	var kinds := menu(b)
	if kinds.is_empty():
		return
	var deal := Layout.deal(r, kinds.size())
	for i in deal.rows * Layout.COLUMNS:
		var box := Layout.place(r, deal.cell, i)
		if i >= kinds.size():
			Cards.socket(h, box)
		elif box.size.y < FLAT:
			_flat(c, box, b, kinds[i], i, layers)
		else:
			_card(c, box, b, kinds[i], i, layers)
	Sidebar.vented(h, r, deal.rows * (deal.cell.y + Layout.GAP) - Layout.GAP)


## Orders in work, as unit and progress. A third line level trains two at once.
static func working(b: Dictionary) -> Array:
	var list := []
	for i in mini(b.progress.size(), b.queue.size()):
		list.append([b.queue[i], b.progress[i]])
	return list


## Why no order of this kind is taken, in a word or two, or "". Money, alloy and crew
## are red where they stand.
static func refused(b: Dictionary, spec: Dictionary) -> String:
	if b.level < spec.level:
		return "LEVEL %d" % spec.level
	return "NO PAD" if b.has("pads") and b.pads.count(0) <= b.booked.size() else ""


static func _card(c, r: Rect2, b: Dictionary, kind: String, slot: int, layers: Layers) -> void:
	var h = c.h
	var spec: Dictionary = Rulebook.units.spec(kind)
	var why := refused(b, spec)
	var lock: bool = b.level < spec.level
	var at := Cards.parts(r, kind)
	var stage: Rect2 = at.art
	Cards.plate(h, r, why != "")
	if why == "":
		layers.light.append(func(): h.glow(stage.grow_individual(4, 2, 4, 2), Color(0.86, 0.92, 0.95, 0.38 if r.has_point(h.pointer) else 0.24)))
	layers.art.append(func(): Cards.portrait(h, stage.grow_individual(-1, -1, -1, 1), kind, Color(0.45, 0.52, 0.56) if lock else (Color(0.62, 0.68, 0.7) if why != "" else Color.WHITE)))
	Signs.targets(h, layers, at.signs, kind, why != "")
	var stats := Rulebook.unit_stats(c.side, kind)
	# Bombs have no range, and a drone no damage.
	var list := [["DAMAGE", stats.damage], ["RANGE", roundi(stats.range)], ["HEALTH", stats.health], ["SPEED", roundi(stats.speed)]].filter(func(fact): return fact[1] > 0)
	list.insert(2, ["TIME", Rulebook.seconds(Rulebook.units.seconds(kind))])
	Cards.facts(h, layers, at.facts, list, why != "")
	layers.words.append(func(): h.label(spec.name.to_upper(), r.position.x+2, r.end.y-Cards.FOOT+6.5, h.fitted(spec.name.to_upper(), r.size.x-6, 13, 9), Color("a3acae") if why != "" else h.WHITE, r.size.x-4, Sidebar.CENTER))
	var y := r.end.y - 10
	if why != "":
		if lock:
			layers.marks.append(func(): Cards.padlock(h, Vector2(r.position.x + 10, y), h.GOLD))
		layers.words.append(func(): h.label(why, r.position.x + (18 if lock else 7), y, 13, h.GOLD))
	else:
		# Four digits and a lot of metal need every pixel.
		var px := 16 if spec.price < 1000 or spec.alloy < 10 else 14
		_needs(c, layers, _price(c, layers, r.position.x + 6, y, spec, px), r.end.x - 6, y, spec)
	_clock(c, layers, r, stage, b, kind, slot)
	h.area(r, "train/" + kind)


## The price, red when it is too much. Returns where the next thing may begin.
static func _price(c, layers: Layers, left: float, y: float, spec: Dictionary, px: int) -> float:
	var h = c.h
	var cost := str(spec.price)
	layers.words.append(func(): h.label(cost, left, y, px, h.GOLD if c.side.credits >= spec.price else h.RED, -1, Sidebar.LEFT, Sidebar.figures()))
	return left + Sidebar.span(cost, px, Sidebar.figures()) + 1


## The crew and the alloy that an order takes. Red is what is missing.
static func _needs(c, layers: Layers, left: float, right: float, y: float, spec: Dictionary) -> void:
	var h = c.h
	var side = c.side
	var at := right
	for need in [["crew", side.crew_total - side.crew_used], ["alloy", side.alloy]]:
		var amount: int = spec[need[0]]
		var w := Sidebar.span(str(amount), 14, Sidebar.figures())
		if amount <= 0 or at - w < left:
			continue
		var tint: Color = h.WHITE if need[1] >= amount else h.RED
		var end := at
		layers.words.append(func(): h.label(str(amount), end - w, y, 14, tint, -1, Sidebar.LEFT, Sidebar.figures()))
		# Without room for its picture the number still says how many.
		if at - w - 12 >= left:
			if need[0] == "crew":
				layers.marks.append(func(): Sidebar.person(h, Vector2(end - w - 6, y), 0.66, h.MUTED if tint == h.WHITE else tint))
			else:
				layers.marks.append(func(): Sidebar.ingots(h, Vector2(end - w - 7, y + 0.5), 0.54, Sidebar.ALLOY if tint == h.WHITE else tint))
		at -= w + (14 if need[0] == "crew" else 18)


## The clock of a unit in work runs over its picture by itself, with the key and the
## count on top of it.
static func _clock(c, layers: Layers, r: Rect2, stage: Rect2, b: Dictionary, kind: String, slot: int) -> void:
	var h = c.h
	var ordered: int = b.queue.count(kind)
	var corner := func(on) -> void:
		Cards.corner(on, r, slot)
		if ordered > 0:
			Cards.badge(on, Vector2(stage.end.x-1, stage.position.y+1), "×%d" % ordered, on.CYAN)
	if not working(b).any(func(job): return job[0] == kind):
		layers.words.append(func(): corner.call(h))
		return
	h.above.append(func():
		for job in working(b):
			if job[0] == kind:
				Cards.clock(c.h, stage, job[1], 0)
				break
		corner.call(c.h))


## Three rows in the lowest windows: the picture beside the numbers, the name below.
static func _flat(c, r: Rect2, b: Dictionary, kind: String, slot: int, layers: Layers) -> void:
	var h = c.h
	var spec: Dictionary = Rulebook.units.spec(kind)
	var why := refused(b, spec)
	var hover: bool = r.has_point(h.pointer)
	if why != "":
		h.box(r, Color("1a1f21"), Color("b9c0c0") if hover else Color("343b3e"), 3)
	else:
		h.plate(r, Color("566064") if hover else h.STEEL as Color, Color("363e41") if hover else h.STEEL_LOW as Color)
	var stage := Rect2(r.position + Vector2(18, 2), Vector2(29, r.size.y - 17))
	layers.art.append(func(): Cards.portrait(h, stage, kind, Color(0.45, 0.52, 0.56) if why != "" else Color.WHITE))
	layers.words.append(func(): h.label(spec.name.to_upper(), r.position.x+2, r.end.y-8, h.fitted(spec.name.to_upper(), r.size.x-6, 12, 9), Color("a3acae") if why != "" else h.WHITE, r.size.x-4, Sidebar.CENTER))
	var half := stage.size.y * 0.5
	if why != "":
		layers.words.append(func(): h.label(why, stage.end.x + 1, r.position.y + 2 + half, 12, h.GOLD))
	else:
		_price(c, layers, stage.end.x + 2, r.position.y + 3 + half * 0.5, spec, 14)
		_needs(c, layers, stage.end.x, r.end.x - 5, r.position.y + 2 + half * 1.5, spec)
	_clock(c, layers, r, stage, b, kind, slot)
	h.area(r, "train/" + kind)
