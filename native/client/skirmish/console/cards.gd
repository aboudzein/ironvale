extends RefCounted
## Three tabs of build cards, and the groups that Military and Defense are dealt into.
## A card answers five questions without a click: what it is, what it can hit, what it
## costs, whether it can be paid and powered now, and how far along the ones already
## ordered are.
const Sidebar = preload("res://client/ui/sidebar.gd")
const Layout = preload("res://client/skirmish/console/layout.gd")
const Layers = preload("res://client/skirmish/console/layers.gd")
const Rulebook = preload("res://client/skirmish/console/rulebook.gd")
const Signs = preload("res://client/skirmish/console/signs.gd")
## How the buttons of a row are dressed: the size of their letters, of their sign and of
## the buttons for more pages. Packs can fill so many pages that only the open group
## keeps its word.
const PLAIN := {"px": 16, "sign": 0.0, "pip": 17.0, "named": true}
const DRESSED := [{"px": 14, "sign": 19.0, "pip": 17.0, "named": true}, {"px": 12, "sign": 15.0, "pip": 13.0, "named": true}, {"px": 12, "sign": 15.0, "pip": 13.0, "named": false}]
## The name and the price below the picture.
const FOOT := 31.0
const FACT := 13.0
## The signs of what something can hit stand at the right edge of its picture. A tall
## card has a row for them below it, and its picture gets the whole width.
const EDGE := 20.0
const ROW := 18.0
const ROOMY := 116.0
## The lowest picture that still leaves room for numbers.
const STAGE := 55.0
## Whatever has to do with the air has this color, wherever it is shown.
const SKY: Color = Signs.TINTS.plane
## Whatever came with a pack.
const PACK := Color("f2a3d8")
const ICONS := {"ground": "tank", "air": "plane", "sea": "ship", "protect": "shield", "train": "train", "support": "support"}


# --- Tabs and groups -------------------------------------------------------------

static func tabs_face(c) -> Array:
	var list := [c.tab, c.group(), c.leaf[c.group()], c.desk() == ""]
	for tab in Rulebook.TABS:
		list.append(_furthest(c, Rulebook.cards(tab)))
	for group in Rulebook.groups(c.tab):
		list.append([c.pages(group), _furthest(c, Rulebook.cards(group))])
	return list


## How far the first site of some kinds has come.
static func _furthest(c, kinds: Array) -> float:
	var best := 0.0
	for kind in c.sites:
		if kind in kinds:
			for b: Dictionary in c.sites[kind]:
				best = maxf(best, maxf(c.now(b), 0.04))
	return best


## The tabs, and the groups of the open one in a groove below them. City has only one
## group and keeps its trucks there. See board.gd.
static func tabs(c, r: Rect2, below: Rect2) -> void:
	var h = c.h
	h.well(below)
	h.draw_rect(below.grow(-1), Color("23292c"))
	_row(c, r, Rulebook.TABS, 6.0, [PLAIN])
	if Rulebook.groups(c.tab).size() > 1:
		_row(c, below.grow(-3), Rulebook.groups(c.tab), 3.0, DRESSED)


## Buttons side by side, each as wide as it needs, and they share what is left. The
## first way to dress them that fits is taken.
static func _row(c, r: Rect2, list: Array, gap: float, ways: Array) -> void:
	var room := r.size.x - gap * (list.size() - 1)
	var way: Dictionary = ways[-1]
	for each: Dictionary in ways:
		if list.reduce(func(sum, which): return sum + _width(c, which, each), 0.0) <= room:
			way = each
			break
	var spare: float = list.reduce(func(left, which): return left - _width(c, which, way), room)
	var x := r.position.x
	for which: String in list:
		var w := roundf(_width(c, which, way) + spare / list.size()) if which != list[-1] else r.end.x - x
		_button(c, Rect2(x, r.position.y, w, r.size.y), which, way)
		x += w + gap


static func _width(c, which: String, way: Dictionary) -> float:
	return _pips(c, which, way) + way.sign + (Sidebar.span(which.to_upper(), way.px) + 6 if way.named or _open(c, which) else 2.0)


static func _open(c, which: String) -> bool:
	return c.desk() == "" and which in [c.tab, c.group()]


## Room for a button for each page. A tab with groups leaves the pages to them, so that
## every card is at most three clicks away.
static func _pips(c, which: String, way: Dictionary) -> float:
	var divided: bool = which in Rulebook.TABS and Rulebook.groups(which).size() > 1
	return c.pages(which) * (way.pip + 2) + 4.0 if not divided and c.pages(which) > 1 else 0.0


static func _button(c, r: Rect2, which: String, way: Dictionary) -> void:
	var h = c.h
	var pips := _pips(c, which, way)
	var open := _open(c, which)
	var face := Rect2(r.position, Vector2(r.size.x - pips, r.size.y))
	var hover: bool = face.has_point(h.pointer)
	if open:
		h.plate(r, Color("66716f") if way.sign > 0 else Color("5c6569"), Color("434d4f") if way.sign > 0 else Color("3b4447"))
		h.draw_rect(Rect2(r.position.x+2, r.end.y-4, r.size.x-4, 3), h.GOLD)
	else:
		h.plate(r, Color("566064") if hover else h.STEEL, Color("363e41") if hover else h.STEEL_LOW)
	var y := r.get_center().y - (2.0 if open else 1.0)
	var word := which.to_upper() if way.named or open else ""
	var w: float = way.sign + (Sidebar.span(word, way.px) + 4 if word != "" else 0.0)
	var x := roundf(face.position.x + (face.size.x - w) * 0.5 + (1.0 if pips > 0 else 0.0))
	if way.sign > 0:
		Signs.put(h, ICONS[which], Rect2(x, y - 8, way.sign, 16), Signs.TINTS[ICONS[which]])
	h.label(word, x + way.sign + (4 if way.sign > 0 else 2), y, way.px)
	# A thin line on the lid follows the furthest site, whichever tab is open.
	var best := _furthest(c, Rulebook.cards(which))
	if best > 0:
		h.draw_rect(Rect2(r.position.x+2, r.position.y+1.5, r.size.x-4, 2), Color("10181b"))
		h.draw_rect(Rect2(r.position.x+2, r.position.y+1.5, (r.size.x-4) * best, 2), h.CYAN)
	h.area(face, which if which in Rulebook.TABS else "group/" + which)
	for i in c.pages(which) if pips > 0 else 0:
		var pip := Rect2(r.end.x - pips + i * (way.pip + 2) + 2, r.position.y + (r.size.y - 17) * 0.5 - 0.5, way.pip, 17)
		var here: bool = open and c.leaf[which] == i
		h.box(pip, h.GOLD if here else Color("0b0e10d8"), h.WHITE if pip.has_point(h.pointer) else (Color.TRANSPARENT if here else Color("5b6568")), 2)
		h.label(str(i+1), pip.position.x, pip.get_center().y-0.5, 14 if way.pip > 15 else 12, h.INK if here else h.WHITE, pip.size.x, Sidebar.CENTER)
		h.area(pip, "page/%s/%d" % [which, i+1])


# --- Cards -----------------------------------------------------------------------

## Draws one page. Places in its last row without a card become empty bays.
static func draw(c, r: Rect2, deal: Dictionary) -> void:
	var h = c.h
	var shown: Array = c.cards()
	var layers := Layers.new()
	for i in deal.rows * Layout.COLUMNS:
		var box := Layout.place(r, deal.cell, i)
		if i >= shown.size():
			socket(h, box)
		else:
			_card(c, box, shown[i], i, layers)
	layers.paint()
	if not deal.below.has_area():
		Sidebar.vented(h, r, deal.rows * (deal.cell.y + Layout.GAP) - Layout.GAP)


## Everything on the cards except the clocks, which run on a canvas of their own.
static func face(c) -> Array:
	var list := [c.group(), c.leaf[c.group()]]
	for kind in c.cards():
		var now := state(c, kind)
		list.append([kind, now.missing, now.funded, now.powered, now.placing, now.sites.size()])
	return list


static func clocks_face(c) -> Array:
	var list := []
	if c.desk() == "":
		for kind in c.cards():
			if c.sites.has(kind):
				var now := state(c, kind)
				list.append([kind, now.work, now.sites.size(), now.placing])
	return list


## The clocks, with the corner of the card that lies above them.
static func clocks(c, r: Rect2, deal: Dictionary) -> void:
	var shown: Array = c.cards()
	for i in shown.size():
		var now := state(c, shown[i])
		if not now.sites.is_empty():
			var box := Layout.place(r, deal.cell, i)
			clock(c.h, parts(box, shown[i]).art, now.work, now.sites.size())
			corner(c.h, box, i, now.placing)


## The key and the golden frame lie above the clock, wherever that is drawn.
static func corner(h, r: Rect2, slot: int, placing := false) -> void:
	h.keycap(Rect2(r.position + Vector2(3, 3), Vector2(15, 15)), str(slot+1), placing)
	if placing:
		h.draw_rect(r.grow(-1), h.GOLD, false, 2)


## The picture, what it can hit beside or below it, and the numbers over the name.
static func parts(r: Rect2, kind: String) -> Dictionary:
	var armed := not Rulebook.aims(kind).is_empty()
	var row := ROW if armed and r.size.y >= ROOMY else 0.0
	var lines := clampi(floori((r.size.y - 4 - FOOT - row - STAGE) / FACT), 0, 3)
	var art := Rect2(r.position + Vector2(2, 2), r.size - Vector2(4 + (EDGE if armed and row == 0 else 0.0), 4 + FOOT + row + lines * FACT))
	var signs := Rect2(art.position.x, art.end.y, art.size.x, row) if row > 0 else Rect2(art.end.x, art.position.y, EDGE, art.size.y)
	return {"art": art, "signs": signs, "lines": lines, "facts": Rect2(r.position.x + 2, art.end.y + row, r.size.x - 4, lines * FACT)}


## An empty bay keeps the grid's shape without asking for attention.
static func socket(h, r: Rect2) -> void:
	h.draw_rect(Rect2(r.position.x+2, r.end.y, r.size.x-4, 1), Color(1,1,1,0.07))
	h.box(r, Color("161b1d"), Color("0c1012"), 3)
	h.gradient(Rect2(r.position + Vector2(1,1), Vector2(r.size.x-2, 12)), Color(0,0,0,0.34), Color(0,0,0,0))
	for at in [Vector2(6,6), Vector2(r.size.x-6, 6), Vector2(6, r.size.y-6), r.size - Vector2(6,6)]:
		h.draw_circle(r.position + at, 1.3, Color("2a3235"), true, -1, true)


## What one card knows before it is drawn.
static func state(c, kind: String) -> Dictionary:
	var rules := Rulebook.spec(kind)
	var missing: Array = c.missing(kind)
	var under: Array = c.sites.get(kind, [])
	return {
		"locked": not missing.is_empty(), "missing": missing,
		"funded": c.side.credits >= rules.price,
		"powered": rules.power <= 0 or c.side.demand + rules.power <= c.side.supply,
		"placing": c.h.view.placing == kind,
		"sites": under, "work": under.map(func(b): return c.now(b)).max() if not under.is_empty() else 0.0,
	}


## The plate of a card, of a building or of a unit: a stage for the picture and a foot
## for its name and its price.
static func plate(h, r: Rect2, locked: bool, placing := false) -> void:
	var hover: bool = r.has_point(h.pointer)
	h.box(r, Color("15191b"), h.GOLD if placing else (Color("b9c0c0") if hover else Color("07090a")), 3, 3)
	var stage := Rect2(r.position + Vector2(2, 2), r.size - Vector2(4, 4 + FOOT))
	if locked:
		h.gradient(stage, Color("2c3539") if hover else Color("242c30"), Color("13181a"))
	else:
		h.gradient(stage, Color("6b777b") if hover else Color("566166"), Color("1e2426"))
		h.brushed(stage, 0.8)
	var foot := Rect2(r.position.x+2, r.end.y-FOOT-2, r.size.x-4, FOOT)
	if placing:
		h.gradient(foot, Color("6b5526"), Color("35290f"))
	elif locked:
		h.gradient(foot, Color("20272a"), Color("15191b"))
	else:
		h.gradient(foot, Color("3d464a"), Color("23292c"))
	h.draw_rect(Rect2(foot.position, Vector2(foot.size.x, 1)), Color(1,1,1,0.07 if locked else 0.17))


## Numbers between the picture and the name, each with its caption.
static func facts(h, layers: Layers, r: Rect2, list: Array, quiet: bool) -> void:
	if not r.has_area():
		return
	layers.marks.append(func(): h.draw_rect(r, Color(0,0,0,0.3)))
	layers.words.append(func():
		for i in mini(roundi(r.size.y / FACT), list.size()):
			var y := r.position.y + (i + 0.5) * FACT
			var w := Sidebar.figure(h, str(list[i][1]).replace(",", ""), r.end.x-3, y-0.5, 13, h.MUTED if quiet else h.WHITE, 40)
			var space := r.size.x - 9 - w
			var wide := Sidebar.span(list[i][0], 11, Sidebar._spaced()) <= space
			h.label(Sidebar.cut(list[i][0], space, 11), r.position.x+3, y, 11, Sidebar.QUIET if quiet else h.MUTED, -1, Sidebar.LEFT, Sidebar._spaced() if wide else h.DISPLAY))


static func _card(c, r: Rect2, kind: String, slot: int, layers: Layers) -> void:
	var h = c.h
	var rules := Rulebook.spec(kind)
	var now := state(c, kind)
	var hover: bool = r.has_point(h.pointer)
	plate(h, r, now.locked, now.placing)
	var at := parts(r, kind)
	_art(h, layers, at.art, kind, now, hover)
	Signs.targets(h, layers, at.signs, kind, now.locked)
	var list := Rulebook.facts(kind).filter(func(fact): return fact.key != "power" and fact.value != "–").map(func(fact): return [fact.name, fact.value])
	facts(h, layers, at.facts, list + [["BUILDS IN", Rulebook.seconds(Rulebook.structures.seconds(kind))]], now.locked)
	layers.words.append(func():
		var title := Rulebook.label(kind, r.size.x-6, 13)
		h.label(title[0], r.position.x+2, r.end.y-FOOT+6.5, title[1], h.GOLD if now.placing else (Color("a3acae") if now.locked else h.WHITE), r.size.x-4, Sidebar.CENTER))
	if now.locked:
		_need(h, layers, r, now.missing)
	else:
		_price(h, layers, r, rules, now)
	if Rulebook.pack(kind) != "":
		# Below the key, where nothing else is.
		layers.marks.append(func(): piece(h, r.position + Vector2(11, 28), Color(PACK, 0.7) if now.locked else PACK))
	if now.sites.is_empty():
		layers.words.append(func(): corner(h, r, slot, now.placing))
	h.area(r, "build/" + kind)


static func _art(h, layers: Layers, r: Rect2, kind: String, now: Dictionary, hover: bool) -> void:
	var texture: Texture2D = h._portraits.building(kind)
	if now.placing:
		layers.light.append(func(): h.glow(r.grow_individual(4, 4, 4, 4), Color(1.0, 0.8, 0.45, 0.55)))
	elif not now.locked:
		layers.light.append(func(): h.glow(r.grow_individual(4, 2, 4, 2), Color(0.86, 0.92, 0.95, 0.38 if hover else 0.24)))
	# The picture may reach a little over the edge of its stage.
	var stage := r.grow_individual(0, -1, 0, 2)
	layers.art.append(func():
		if texture == null:
			blueprint(h, r, h.GOLD if now.placing else (Color("56666c") if now.locked else Color("8fb6c0")))
		elif now.locked:
			h.artwork(texture, stage, Color(0.45, 0.52, 0.56))
		else:
			h.artwork(texture, Rect2(stage.position + Vector2(1.5, 2.5), stage.size), Color(0,0,0,0.5))
			h.artwork(texture, stage, Color.WHITE if now.funded and now.powered else Color("9aa0a1")))


static func _price(h, layers: Layers, r: Rect2, rules: Dictionary, now: Dictionary) -> void:
	var y := r.end.y - 10.0
	var cost := str(rules.price)
	layers.words.append(func(): h.label(cost, r.position.x+7, y, 16, h.GOLD if now.funded else h.RED, -1, Sidebar.LEFT, Sidebar.figures()))
	if rules.power == 0:
		return
	var tint: Color = h.GREEN if rules.power < 0 else (h.CYAN if now.powered else h.RED)
	var left := r.position.x + 10 + Sidebar.span(cost, 16, Sidebar.figures())
	var text := Rulebook.reading("power", rules.power) if rules.power < 0 else str(rules.power)
	var w := minf(Sidebar.span(text, 15, Sidebar.figures()), r.end.x-6-left)
	layers.words.append(func(): Sidebar.figure(h, text, r.end.x-6, y, 15, tint, r.end.x-6-left))
	# A reactor's output needs the room its bolt would take. Green says it is power.
	if r.end.x - 18 - w > left:
		layers.marks.append(func(): h.bolt(Vector2(r.end.x-13-w, y+0.5), 5.4, tint))


static func _need(h, layers: Layers, r: Rect2, missing: Array) -> void:
	var y := r.end.y - 10.0
	layers.marks.append(func(): padlock(h, Vector2(r.position.x+10, y), h.GOLD))
	layers.words.append(func(): h.label(Rulebook.needs(missing, r.size.x-23, 12), r.position.x+18, y, 12, h.GOLD))


# --- Clocks and glyphs -----------------------------------------------------------

## The part still to build lies in shade, and the edge of the shade is the hand.
## `clear` keeps the hand out of the middle, where a card prints its percentage.
static func sweep(h, r: Rect2, done: float, clear := 0.0) -> void:
	var hand := Color("bfeaf3")
	done = clampf(done, 0.0, 1.0)
	var middle := r.get_center()
	var from := done * TAU
	var points := PackedVector2Array([middle, _rim(r, from)])
	var corners := [Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), r.position]
	for corner: Vector2 in corners:
		var angle := fposmod((corner - middle).angle() + PI * 0.5, TAU)
		if angle > from + 0.001:
			points.append(corner)
	points.append(_rim(r, TAU))
	if done < 0.999:
		h.draw_colored_polygon(points, Color(0.02, 0.04, 0.05, 0.72))
	for angle in [0.0, from]:
		var rim := _rim(r, angle)
		var reach := middle.distance_to(rim)
		if reach > clear:
			h.line(middle + (rim - middle) * clear / reach, rim, Color(hand, 0.35 if angle == 0.0 and done > 0 else 1.0), 1.6)


## Where a clock hand leaves the rectangle. Zero points up and turns clockwise.
static func _rim(r: Rect2, angle: float) -> Vector2:
	var d := Vector2(sin(angle), -cos(angle))
	var half := r.size * 0.5
	var reach := minf(half.x / maxf(absf(d.x), 0.0001), half.y / maxf(absf(d.y), 0.0001))
	return r.get_center() + d * reach


static func clock(h, r: Rect2, work: float, count: int) -> void:
	sweep(h, r, work, minf(12, r.size.x * 0.3))
	var text := "%d%%" % floori(work * 100)
	var px := 15 if r.size.x > 40 else 12
	h.label(text, r.position.x+1, r.get_center().y+1.5, px, Color(0,0,0,0.85), r.size.x, Sidebar.CENTER)
	h.label(text, r.position.x, r.get_center().y+0.5, px, h.WHITE, r.size.x, Sidebar.CENTER)
	if count > 1:
		badge(h, Vector2(r.end.x-1, r.position.y+1), "×%d" % count, h.CYAN)


## A small tag that hangs from its upper right corner.
static func badge(h, corner: Vector2, text: String, tint: Color) -> void:
	var w := Sidebar.span(text, 12) + 6
	var tag := Rect2(corner - Vector2(w, 0), Vector2(w, 13))
	h.box(tag, Color("0b0e10f0"), tint, 2)
	h.label(text, tag.position.x, tag.get_center().y-0.5, 12, tint, w, Sidebar.CENTER)


## A piece of a puzzle: this building came with a pack.
static func piece(h, at: Vector2, tint: Color, k := 1.0) -> void:
	for pass_ in [[1.4, Color("0a0d0e")], [0.0, tint]]:
		var out: float = pass_[0]
		h.draw_rect(Rect2(at + Vector2(-5, -3) * k, Vector2(8, 8) * k).grow(out), pass_[1])
		for knob in [Vector2(-1, -4), Vector2(4, 1)]:
			h.draw_circle(at + knob * k, 2.1 * k + out, pass_[1], true, -1, true)
	h.draw_circle(at + Vector2(-4.5, 1) * k, 1.7 * k, Color("0a0d0e"), true, -1, true)


static func padlock(h, at: Vector2, tint: Color, k := 1.0) -> void:
	h.draw_rect(Rect2(at + Vector2(-3.5,-0.5) * k, Vector2(7, 5) * k), tint)
	h.draw_arc(at + Vector2(0,-0.8) * k, 2.3 * k, PI, TAU, 10, tint, 1.4 * k, true)


## An arrow over a pair of wings: this one can aim up.
static func skyward(h, at: Vector2, tint: Color) -> void:
	for pair in [[Color(0, 0, 0, 0.75), 3.6], [tint, 1.7]]:
		h.draw_polyline([at + Vector2(-4, -0.5), at + Vector2(0, -4.5), at + Vector2(4, -0.5)], pair[0], pair[1], true)
		h.draw_line(at + Vector2(0, -4), at + Vector2(0, 4.5), pair[0], pair[1], true)


## A unit's portrait at any size, or its outline until it has a model.
static func portrait(h, r: Rect2, kind: String, tint := Color.WHITE, level := 1) -> void:
	var texture: Texture2D = h._portraits.soldier(kind, level)
	if texture:
		h.artwork(texture, r, tint)
		return
	var k := minf(r.size.x / 34.0, r.size.y / 24.0)
	var ink := Color(Color("8fb6c0") * tint, 1.0)
	var at := r.get_center()
	h.draw_polyline([at + Vector2(-13,5)*k, at + Vector2(-9,-3)*k, at + Vector2(8,-3)*k, at + Vector2(13,5)*k, at + Vector2(-13,5)*k], ink, 1.1, true)
	h.draw_polyline([at + Vector2(-5,-3)*k, at + Vector2(-3,-8)*k, at + Vector2(4,-8)*k, at + Vector2(5,-3)*k], ink, 1.1, true)
	h.draw_line(at + Vector2(4,-6)*k, at + Vector2(13,-8)*k, ink, 1.1, true)


static func structure(h, r: Rect2, kind: String, tint := Color.WHITE, level := 1, style := "vale") -> void:
	var texture: Texture2D = h._portraits.building(kind, level, style)
	if texture:
		h.artwork(texture, r, tint)
	else:
		blueprint(h, r, Color(Color("8fb6c0") * tint, 1.0))


## Stands in until a building has a model of its own.
static func blueprint(h, r: Rect2, tint: Color) -> void:
	var k := minf(r.size.x / 52.0, r.size.y / 36.0)
	var m := r.get_center() + Vector2(0, 2) * k
	var base := [Vector2(-20,2), Vector2(0,11), Vector2(20,2), Vector2(0,-7)]
	var roof := base.map(func(p: Vector2) -> Vector2: return p * 0.72 + Vector2(0,-13))
	for ring in [base, roof]:
		var line := PackedVector2Array()
		for p: Vector2 in ring + [ring[0]]:
			line.append(m + p * k)
		h.draw_polyline(line, tint, 1.2, true)
	for i in 4:
		h.draw_line(m + base[i] * k, m + roof[i] * k, Color(tint, 0.7), 1.0, true)
	h.draw_polyline([m + roof[0] * k, m + (roof[1] + Vector2(0,13)) * k, m + roof[2] * k], Color(tint, 0.35), 1.0, true)
