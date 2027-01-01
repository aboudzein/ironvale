extends RefCounted
## Three tabs of build cards. A card answers four questions without a click:
## what it is, what it costs, whether it can be paid and powered now, and how
## far along the ones already ordered are.
const Sidebar = preload("res://client/ui/sidebar.gd")
const Layout = preload("res://client/skirmish/console/layout.gd")
const Rulebook = preload("res://client/skirmish/console/rulebook.gd")
const PIP := 17.0
const FOOT := 29.0
const FACT := 13.0
## Whatever can aim up is marked in this color, wherever it is shown.
const SKY := Color("9fd4ff")
## Whatever came with a pack.
const PACK := Color("f2a3d8")


# --- Tabs ------------------------------------------------------------------------

## A tab with more than one page carries a button for each page, so every card in
## the game is one click on the tab row and one click on the card.
static func tabs_face(c) -> Array:
	var list := [c.tab, c.leaf[c.tab], c.desk() == ""]
	for tab in Rulebook.TABS:
		list.append(c.pages(tab))
		list.append(_furthest(c, tab))
	return list


## How far the first site of a tab has come.
static func _furthest(c, tab: String) -> float:
	var best := 0.0
	for kind in c.sites:
		if Rulebook.spec(kind).get("tab") == tab:
			for b: Dictionary in c.sites[kind]:
				best = maxf(best, maxf(c.now(b), 0.04))
	return best


static func tabs(c, r: Rect2) -> void:
	var h = c.h
	var spare := r.size.x - 6.0 * (Rulebook.TABS.size() - 1)
	var widths := []
	for tab in Rulebook.TABS:
		var pages: int = c.pages(tab)
		var w := Sidebar.span(tab.to_upper(), 16) + (pages * (PIP + 3) + 5 if pages > 1 else 0.0)
		widths.append(w)
		spare -= w
	var x := r.position.x
	for i in Rulebook.TABS.size():
		var tab: String = Rulebook.TABS[i]
		var w: float = roundf(widths[i] + spare / Rulebook.TABS.size())
		if i == Rulebook.TABS.size() - 1:
			w = r.end.x - x
		_tab(c, Rect2(x, r.position.y, w, r.size.y), tab)
		x += w + 6


static func _tab(c, r: Rect2, tab: String) -> void:
	var h = c.h
	var open: bool = c.tab == tab and c.desk() == ""
	var pages: int = c.pages(tab)
	var pips := pages * (PIP + 3) + 5 if pages > 1 else 0.0
	var face := Rect2(r.position, Vector2(r.size.x - pips, r.size.y))
	var hover: bool = face.has_point(h.pointer)
	if open:
		h.plate(r, Color("5c6569"), Color("3b4447"))
		h.draw_rect(Rect2(r.position.x+2, r.end.y-4, r.size.x-4, 3), h.GOLD)
	else:
		h.plate(r, Color("566064") if hover else h.STEEL, Color("363e41") if hover else h.STEEL_LOW)
	var y := r.get_center().y - (2.0 if open else 1.0)
	h.label(tab.to_upper(), face.position.x + (4.0 if pips > 0 else 0.0), y, 16, h.WHITE, face.size.x, Sidebar.CENTER)
	# A thin line on the lid follows the furthest site, whichever tab is open.
	var best := _furthest(c, tab)
	if best > 0:
		h.draw_rect(Rect2(r.position.x+2, r.position.y+1.5, r.size.x-4, 2), Color("10181b"))
		h.draw_rect(Rect2(r.position.x+2, r.position.y+1.5, (r.size.x-4) * best, 2), h.CYAN)
	h.area(face, tab)
	for i in pages if pages > 1 else 0:
		var pip := Rect2(r.end.x - pips + i * (PIP + 3) + 2, r.position.y + 5, PIP, PIP)
		var here: bool = open and c.leaf[tab] == i
		var over: bool = pip.has_point(h.pointer)
		h.box(pip, h.GOLD if here else Color("0b0e10d8"), h.WHITE if over else (Color.TRANSPARENT if here else Color("5b6568")), 2)
		h.label(str(i+1), pip.position.x, pip.get_center().y-0.5, 14, h.INK if here else h.WHITE, pip.size.x, Sidebar.CENTER)
		h.area(pip, "page/%s/%d" % [tab, i+1])


# --- Cards -----------------------------------------------------------------------

## Draws `rows` rows. Places without a card become empty bays.
static func draw(c, r: Rect2, cell: Vector2, rows: int) -> void:
	var h = c.h
	var shown: Array = c.cards()
	var lines := _lines(shown, cell)
	for i in rows * Layout.COLUMNS:
		var box := _box(r, cell, i)
		if i >= shown.size():
			_socket(h, box)
		elif shown[i].size() > 1:
			_pair(c, box, shown[i], i, lines)
		else:
			_card(c, box, shown[i][0], i, lines)


static func _box(r: Rect2, cell: Vector2, i: int) -> Rect2:
	return Rect2(r.position + Vector2(i % Layout.COLUMNS, i / Layout.COLUMNS) * (cell + Vector2.ONE * Layout.GAP), cell)


## Lines of numbers that fit on a card of this height.
static func _lines(shown: Array, cell: Vector2) -> int:
	if cell.y < Layout.CELL.y + FACT:
		return 0
	var most := 0
	for card in shown:
		most = maxi(most, Rulebook.spec(card[0]).facts.size())
	return mini(most, floori((cell.y - Layout.CELL.y - 2) / FACT))


## Everything on the cards except the clocks, which run on a canvas of their own.
static func face(c) -> Array:
	var list := [c.tab, c.leaf[c.tab]]
	for card in c.cards():
		for kind in card:
			var now := state(c, kind)
			list.append([kind, now.missing, now.funded, now.powered, now.placing, now.sites.size()])
	return list


static func clocks_face(c) -> Array:
	var list := []
	if c.desk() == "":
		for card in c.cards():
			for kind in card:
				if c.sites.has(kind):
					var now := state(c, kind)
					list.append([kind, now.work, now.sites.size(), now.placing])
	return list


## The clocks, with the corner of the card that lies above them.
static func clocks(c, r: Rect2, cell: Vector2) -> void:
	var h = c.h
	var shown: Array = c.cards()
	var lines := _lines(shown, cell)
	for i in shown.size():
		var box := _box(r, cell, i)
		var stage := _stage(box)
		var kinds: Array = shown[i]
		var under := false
		for k in kinds.size():
			var now := state(c, kinds[k])
			if now.sites.is_empty():
				continue
			under = true
			if kinds.size() > 1:
				var half := box.size.x * 0.5
				_clock(h, Rect2(box.position.x + k * half + 2, stage.position.y, half-3, stage.size.y), now.work, now.sites.size())
				if now.placing:
					h.draw_rect(Rect2(box.position.x + k * half, box.position.y, half, box.size.y).grow(-1), h.GOLD, false, 2)
			else:
				_clock(h, Rect2(stage.position, Vector2(stage.size.x, stage.size.y - lines * FACT)), now.work, now.sites.size())
		if under and kinds.size() > 1:
			_seam(h, box, false)
		if under:
			_corner(h, box, i, kinds.has(h.view.placing), kinds.size() == 1)


## The key and the golden frame lie above the clock, wherever that is drawn.
static func _corner(h, r: Rect2, slot: int, placing: bool, framed: bool) -> void:
	if slot < 9:
		h.keycap(Rect2(r.position + Vector2(3,3), Vector2(13,13)), str(slot+1), placing)
	if placing and framed:
		h.draw_rect(r.grow(-1), h.GOLD, false, 2)


static func _seam(h, r: Rect2, locked: bool) -> void:
	var foot := r.end.y - (16 if locked else 3)
	h.draw_rect(Rect2(r.get_center().x-0.5, r.position.y+2, 1, foot - r.position.y - 2), Color("0a0d0e"))
	h.draw_rect(Rect2(r.get_center().x+0.5, r.position.y+2, 1, foot - r.position.y - 2), Color(1,1,1,0.12))


static func _stage(r: Rect2) -> Rect2:
	return Rect2(r.position + Vector2(2,2), r.size - Vector2(4, 4 + FOOT))


## An empty bay keeps the grid's shape without asking for attention.
static func _socket(h, r: Rect2) -> void:
	h.draw_rect(Rect2(r.position.x+2, r.end.y, r.size.x-4, 1), Color(1,1,1,0.07))
	h.box(r, Color("161b1d"), Color("0c1012"), 3)
	h.gradient(Rect2(r.position + Vector2(1,1), Vector2(r.size.x-2, 12)), Color(0,0,0,0.34), Color(0,0,0,0))
	for corner in [Vector2(6,6), Vector2(r.size.x-6, 6), Vector2(6, r.size.y-6), r.size - Vector2(6,6)]:
		h.draw_circle(r.position + corner, 1.3, Color("2a3235"), true, -1, true)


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


static func _frame(h, r: Rect2, now: Dictionary, hover: bool) -> Rect2:
	var rim: Color = h.GOLD if now.placing else (Color("b9c0c0") if hover else Color("07090a"))
	h.box(r, Color("15191b"), rim, 3, 3)
	var stage := _stage(r)
	if now.locked:
		h.gradient(stage, Color("232a2d") if hover else Color("1d2326"), Color("111517"))
	else:
		h.gradient(stage, Color("5d676b") if hover else Color("485256"), Color("1a1f21"))
		h.brushed(stage, 0.8)
	var foot := Rect2(r.position.x+2, r.end.y-FOOT-2, r.size.x-4, FOOT)
	if now.placing:
		h.gradient(foot, Color("6b5526"), Color("35290f"))
	elif now.locked:
		h.gradient(foot, Color("20272a"), Color("15191b"))
	else:
		h.gradient(foot, Color("3d464a"), Color("23292c"))
	h.draw_rect(Rect2(foot.position, Vector2(foot.size.x, 1)), Color(1,1,1,0.07 if now.locked else 0.17))
	return stage


static func _art(c, r: Rect2, kind: String, now: Dictionary, hover: bool) -> void:
	var h = c.h
	var texture: Texture2D = h._portraits.building(kind)
	if now.placing:
		h.glow(r.grow_individual(10, 6, 10, 6), Color(1.0, 0.8, 0.45, 0.5))
	elif not now.locked:
		h.glow(r.grow_individual(8, 4, 8, 4), Color(0.86, 0.92, 0.95, 0.34 if hover else 0.2))
	if texture == null:
		blueprint(h, r, h.GOLD if now.placing else (Color("56666c") if now.locked else Color("8fb6c0")))
		return
	if now.locked:
		h.artwork(texture, r, Color(0.28, 0.33, 0.36))
		return
	h.artwork(texture, Rect2(r.position + Vector2(1.5, 2.5), r.size), Color(0,0,0,0.5))
	h.artwork(texture, r, Color.WHITE if now.funded and now.powered else Color("9aa0a1"))


static func _card(c, r: Rect2, kind: String, slot: int, lines: int) -> void:
	var h = c.h
	var rules := Rulebook.spec(kind)
	var now := state(c, kind)
	var hover: bool = r.has_point(h.pointer)
	var stage := _frame(h, r, now, hover)
	var facts := Rulebook.facts(kind).slice(0, lines)
	var art := Rect2(stage.position + Vector2(1, 1), Vector2(stage.size.x-2, stage.size.y + 3 - lines * FACT))
	_art(c, art, kind, now, hover)
	var y := stage.end.y - lines * FACT
	if lines > 0:
		h.draw_rect(Rect2(stage.position.x, y, stage.size.x, lines * FACT), Color(0,0,0,0.3))
	for fact in facts:
		y += FACT
		var w := Sidebar.figure(h, fact.value.replace(",", ""), r.end.x-5, y-7, 12, h.MUTED if now.locked else h.WHITE, 30)
		var room := r.size.x - 13 - w
		var wide := Sidebar.span(fact.name, 10, Sidebar._spaced()) <= room
		h.label(Sidebar.cut(fact.name, room, 10), r.position.x+5, y-6.5, 10, Sidebar.QUIET if now.locked else h.MUTED, -1, Sidebar.LEFT, Sidebar._spaced() if wide else h.DISPLAY)
	_name(h, r, Rulebook.label(kind, r.size.x-5, 11), now, r.position.x+2, r.size.x-4)
	if now.locked:
		_need(h, r, now.missing)
	else:
		_price(h, r, rules, now)
	if Rulebook.reaches_up(kind) or Rulebook.aims(kind) == ["hull"]:
		(skyward if Rulebook.reaches_up(kind) else afloat).call(h, r.position + Vector2(r.size.x - (21 if now.locked else 10), 10.5), Color(SKY, 0.6) if now.locked else SKY)
	if Rulebook.pack(kind) != "":
		# Below the lock or the arrow, so that a building can have both.
		piece(h, r.position + Vector2(r.size.x - 10, 24), Color(PACK, 0.6) if now.locked else PACK)
	if now.sites.is_empty():
		_corner(h, r, slot, now.placing, true)
	h.area(r, "build/" + kind)


static func _name(h, r: Rect2, title: Array, now: Dictionary, x: float, w: float) -> void:
	var tint: Color = h.GOLD if now.placing else (Color("8d9698") if now.locked else h.WHITE)
	h.label(title[0], x, r.end.y-FOOT+5.5, title[1], tint, w, Sidebar.CENTER)


static func _price(h, r: Rect2, rules: Dictionary, now: Dictionary) -> void:
	var y := r.end.y - 9.5
	var cost := str(rules.price)
	h.label(cost, r.position.x+6, y, 14, h.GOLD if now.funded else h.RED, -1, Sidebar.LEFT, Sidebar.figures())
	if rules.power == 0:
		return
	var tint: Color = h.GREEN if rules.power < 0 else (h.CYAN if now.powered else h.RED)
	var left := r.position.x + 9 + Sidebar.span(cost, 14, Sidebar.figures())
	var w := Sidebar.figure(h, Rulebook.reading("power", rules.power) if rules.power < 0 else str(rules.power), r.end.x-5, y, 13, tint, r.end.x-5-left)
	# A reactor's output needs the room its bolt would take. Green says it is power.
	if r.end.x - 16 - w > left:
		h.bolt(Vector2(r.end.x-11-w, y+0.5), 4.8, tint)


static func _need(h, r: Rect2, missing: Array) -> void:
	padlock(h, r.position + Vector2(r.size.x-9, 11), h.GOLD)
	h.label(Rulebook.needs(missing, r.size.x-7, 10), r.position.x+2, r.end.y-9.5, 10, h.GOLD, r.size.x-4, Sidebar.CENTER)


## Two things on one card, split down the middle. Both halves keep their own
## price, and one line names what the pair is waiting for.
static func _pair(c, r: Rect2, kinds: Array, slot: int, lines: int) -> void:
	var h = c.h
	var half := r.size.x * 0.5
	var first := state(c, kinds[0])
	first.placing = kinds.has(h.view.placing)
	var stage := _frame(h, r, first, false)
	for i in 2:
		var kind: String = kinds[i]
		var rules := Rulebook.spec(kind)
		var now := state(c, kind)
		var part := Rect2(r.position.x + i * half, r.position.y, half, r.size.y)
		var hover: bool = part.has_point(h.pointer)
		if hover and not now.locked:
			h.draw_rect(Rect2(part.position.x+2, stage.position.y, half-3, r.size.y-4), Color(1,1,1,0.1))
		_art(c, Rect2(part.position.x+2, stage.position.y+4, half-3, stage.size.y-2), kind, now, hover)
		_name(h, r, Rulebook.label(kind, half-4, 11), now, part.position.x, half)
		if not now.locked:
			h.label(str(rules.price), part.position.x, r.end.y-9.5, 14, h.GOLD if now.funded else h.RED, half, Sidebar.CENTER, Sidebar.figures())
		if now.placing and now.sites.is_empty():
			h.draw_rect(part.grow(-1), h.GOLD, false, 2)
		h.area(part, "build/" + kind)
	if first.locked:
		_need(h, r, first.missing)
	if not kinds.any(func(kind): return c.sites.has(kind)):
		_seam(h, r, first.locked)
		_corner(h, r, slot, first.placing, false)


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


static func _clock(h, r: Rect2, work: float, count: int) -> void:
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


## A hull on a line: this one only shoots at ships.
static func afloat(h, at: Vector2, tint: Color) -> void:
	var line := PackedVector2Array([at + Vector2(-5.5, -0.5), at + Vector2(5.5, -0.5), at + Vector2(3.5, 3.5), at + Vector2(-3.8, 3.5), at + Vector2(-5.5, -0.5)])
	h.draw_polyline(line, Color(0, 0, 0, 0.75), 3.4, true)
	h.draw_line(at + Vector2(-0.5, -1), at + Vector2(-0.5, -5), Color(0, 0, 0, 0.75), 3.2, true)
	h.draw_polyline(line, tint, 1.5, true)
	h.draw_line(at + Vector2(-0.5, -1), at + Vector2(-0.5, -5), tint, 1.5, true)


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
