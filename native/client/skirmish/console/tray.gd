extends RefCounted
## The lower left of the field. Everyone who is inside an enemy building has a line
## here with the seconds left and a way out, whatever is selected. Above it stands
## what investigators are reading, and the next attack before anything else.
const Sidebar = preload("res://client/ui/sidebar.gd")
const Rulebook = preload("res://client/skirmish/console/rulebook.gd")
const Cards = preload("res://client/skirmish/console/cards.gd")
const Hacks = preload("res://client/skirmish/console/hacks.gd")
const Wing = preload("res://client/skirmish/console/wing.gd")
const Fleet = preload("res://client/skirmish/console/fleet.gd")
const Arsenal = preload("res://client/skirmish/console/arsenal.gd")
const WIDE := 350.0
const LEFT := 14.0
const ROW := 27.0
## Leave room above the tray for two break-in alerts.
const CLEAR := 216.0
## How a raid is called, by the way it comes: what it is, and who takes part.
const RAIDS := {"air": ["AIR RAID", "aircraft", "aircraft"], "sea": ["RAID BY SEA", "ship", "ships"], "ground": ["ATTACK", "unit", "units"], "missile": ["MISSILE", "", ""]}
## How long a line says why a connection ended.
const PARTING := 6.0


## Who is breaking in or connected. Guarding the own base needs no watching.
static func busy(c) -> Array:
	return c.hackers().filter(func(each): return each.target != 0 and each.state in ["breaking", "connected"])


## The rules say why when a connection ended by itself.
static func hear(c, event: Dictionary) -> void:
	if event.state == "left" and str(event.get("why", "")) != "":
		c.farewells.push_front({"id": event.id, "text": event.why, "at": c.alerts.clock()})
		c.farewells = c.farewells.slice(0, 2)


static func tick(c) -> void:
	c.farewells = c.farewells.filter(func(each): return c.alerts.clock() - each.at < PARTING)


static func _room(c) -> int:
	return maxi(2, floori((c.h.size.y - CLEAR - _card(c)) / (ROW + 3)) - c.farewells.size())


static func lines(c) -> int:
	return mini(_room(c), busy(c).size()) + c.farewells.size()


static func _card(c) -> float:
	var found: Dictionary = c.readings()
	return 92.0 + mini(3, found.size()) * 28.0 if not found.is_empty() else 0.0


## What the alerts above have to leave free.
static func height(c) -> float:
	var rows := lines(c) * (ROW + 3)
	var card := _card(c)
	return rows + card + (6.0 if card > 0 and rows > 0 else 0.0)


static func place(c) -> Rect2:
	var tall := height(c)
	return Rect2(0, c.h.size.y - 14 - tall - 4, LEFT + WIDE + 4, tall + 12)


static func face(c) -> Array:
	var list := [c.h.menu, c.farewells.hash(), c.readings().size()]
	for each: Dictionary in busy(c):
		var now := Hacks.status(c, each)
		list.append([each.id, each.op, now.title, now.where, now.tint, Rulebook.seconds(now.left).length()])
	return list + [_next(c)]


## The hacker among those without a line of their own who is due first.
static func _next(c) -> int:
	var list := busy(c)
	var room := _room(c)
	if list.size() <= room:
		return 0
	var rest := list.slice(room - 1)
	var times := rest.map(func(each): return c.side.due(each.id))
	return rest[times.find(times.min())].id


static func draw(c) -> void:
	var h = c.h
	if h.menu != "":
		return
	var list := busy(c)
	var y: float = h.size.y - 14 - lines(c) * (ROW + 3) + 3
	var room := _room(c)
	for i in mini(room, list.size()):
		var r := Rect2(LEFT, y, WIDE, ROW)
		if i == room - 1 and list.size() > room:
			_more(c, r, list, i)
		else:
			_row(c, r, list[i])
		y += ROW + 3
	for each: Dictionary in c.farewells:
		var r := Rect2(LEFT, y, WIDE, ROW)
		_back(h, r, Sidebar.QUIET, false)
		h.label(Hacks.callsign(c, each.id), r.position.x+12, r.get_center().y-0.5, 14, h.MUTED)
		h.label(Sidebar.cut(each.text, WIDE-80, 13, h.BODY), r.position.x + 20 + Sidebar.span(Hacks.callsign(c, each.id), 14), r.get_center().y-0.5, 13, h.GOLD, -1, Sidebar.LEFT, h.BODY)
		y += ROW + 3


static func _back(h, r: Rect2, tint: Color, hover: bool) -> void:
	h.draw_rect(Rect2(r.position + Vector2(0,2), r.size).grow(1), Color(0,0,0,0.28))
	h.draw_rect(r, Color(Color("1d2528") if hover else Color("12181b"), 0.94))
	h.draw_rect(r, Color("5a676c") if hover else Color("3b464a"), false, 1.0)
	h.draw_rect(Rect2(r.position, Vector2(3, r.size.y)), tint)


static func _row(c, r: Rect2, each: Dictionary) -> void:
	var h = c.h
	var now := Hacks.status(c, each)
	var face := Rect2(r.position, r.size - Vector2(66, 0))
	var hover: bool = face.has_point(h.pointer)
	h.below.append(func():
		var live := Hacks.status(c, each)
		_back(c.h, r, live.tint, hover)
		c.h.draw_rect(Rect2(r.position + Vector2(3,1), Vector2((r.size.x - 4) * live.ratio, r.size.y-2)), Color(live.tint, 0.13))
		c.h.draw_rect(Rect2(r.position.x+3, r.end.y-3, (r.size.x-4) * live.ratio, 2), live.tint))
	h.area(face, "hacker/%d" % each.id)
	var y := r.get_center().y - 1.0
	var x := r.position.x + 12
	h.label(Hacks.callsign(c, each.id), x, y, 14, h.WHITE)
	x += maxf(40, Sidebar.span(Hacks.callsign(c, each.id), 14) + 8)
	Hacks.glyph(h, each.op, Vector2(x+6, y), now.tint, 0.72)
	x += 18
	var right := face.end.x - 4
	right -= Hacks.clock(c, each, right, y, 16, 7)
	h.label(now.title, x, y, 13, now.tint)
	x += Sidebar.span(now.title, 13) + 7
	h.label(Sidebar.cut(now.where, right-x, 12, h.BODY), x, y, 12, h.MUTED, -1, Sidebar.LEFT, h.BODY)
	h.button("unhack/%d" % each.id, Rect2(r.end.x-62, r.position.y+2, 60, r.size.y-4), "LEAVE", false, 14)


## Too many to list. The countdown and the button both point to the next one due.
static func _more(c, r: Rect2, list: Array, from: int) -> void:
	var h = c.h
	var rest := list.slice(from)
	var next := _next(c)
	_back(h, r, h.MUTED, r.has_point(h.pointer))
	h.area(r, "hacker/%d" % next)
	h.label("AND %d MORE" % rest.size(), r.position.x+12, r.get_center().y-0.5, 14, h.WHITE)
	h.above.append(func(): c.h.label("next in %s" % Rulebook.seconds(maxf(0, c.side.due(next))), r.position.x, r.get_center().y-0.5, 12, h.MUTED, r.size.x-10, Sidebar.RIGHT, h.BODY))


# --- What investigators read -----------------------------------------------------

static func reading(c) -> void:
	var h = c.h
	var found: Dictionary = c.readings()
	if h.menu != "" or found.is_empty():
		return
	var tall := _card(c)
	var r := Rect2(LEFT, h.size.y - 14 - height(c) + 3, WIDE, tall - 3)
	if lines(c) == 0:
		r.position.y -= 3
	var any: Dictionary = found.values()[0]
	h.draw_rect(Rect2(r.position + Vector2(0,3), r.size).grow(1), Color(0,0,0,0.28))
	h.draw_rect(r, Color("12181bf0"))
	h.draw_rect(r, Color("475256"), false, 1.0)
	h.area(r, "block")
	var lid := Rect2(r.position + Vector2(1,1), Vector2(WIDE-2, 20))
	h.gradient(lid, Color("2f4a52"), Color("1e3036"))
	Hacks.glyph(h, "investigate", lid.position + Vector2(15, 10), h.CYAN, 0.8)
	Sidebar.caption(h, "READING THE ENEMY", lid.position.x+29, lid.get_center().y, h.WHITE, -1, Sidebar.LEFT, 12)
	h.label(c.game.rival.name.to_upper(), lid.position.x, lid.get_center().y, 13, h.RED, lid.size.x-9, Sidebar.RIGHT)
	_attack(c, Rect2(r.position.x+5, lid.end.y+4, WIDE-10, 34), any.attack)
	_state(h, Rect2(r.position.x+5, lid.end.y+42, WIDE-10, 20), any)
	var y := lid.end.y + 66
	var shown := found.keys().slice(0, 3)
	var chosen: int = c.hacker().get("id", 0)
	if found.has(chosen) and chosen not in shown:
		shown[-1] = chosen
	for id in shown:
		_building(c, Rect2(r.position.x+5, y, WIDE-10, 26), found[id])
		y += 28


## The one thing worth hacking for: how many, where to, and when.
static func _attack(c, r: Rect2, attack: Dictionary) -> void:
	var h = c.h
	if attack.is_empty():
		h.box(r, Color("1b2124"), Color("343d40"), 3)
		h.label("NO ATTACK PLANNED", r.position.x, r.get_center().y-0.5, 15, h.GREEN, r.size.x, Sidebar.CENTER)
		return
	var hover: bool = r.has_point(h.pointer)
	h.box(r, Color("4a211a") if hover else Color("35190f"), h.RED, 3)
	h.area(r, "incoming")
	var target: Dictionary = c.game.find(attack.target)
	var size: int = attack.get("size", 0)
	var by: String = attack.get("by", "ground")
	var raid: Array = RAIDS.get(by, RAIDS.ground)
	if by == "sea":
		Fleet.hull(h, Vector2(r.position.x+17, r.get_center().y+1), h.RED, 1.1)
	elif by == "missile":
		Arsenal.rocket(h, Vector2(r.position.x+17, r.get_center().y), h.RED, 1.2)
	elif by == "air":
		Wing.jet(h, Vector2(r.position.x+17, r.get_center().y), h.RED, 1.05, PI)
	else:
		Hacks.glyph(h, "takeover", Vector2(r.position.x+17, r.get_center().y), h.RED, 1.15)
	# At zero the column has left, and its size counts who is still marching.
	var left: float = attack["in"]
	Sidebar.caption(h, ("NEXT " if left else "") + raid[0], r.position.x+34, r.position.y+9, h.RED, -1, Sidebar.LEFT, 11)
	var time := Rulebook.seconds(left) if left > 0 else ("NO TIME YET" if left else ("LAUNCHING" if by == "missile" else "ON ITS WAY"))
	var w := Sidebar.figure(h, time, r.end.x-9, r.get_center().y-0.5, 21 if left > 0 else 13, h.WHITE)
	var goal := Rulebook.name(target.kind) if target.has("stats") else ("a truck" if target.has("cargo") else "your base")
	# A raid may bring Gunships with its jets, a column squads with its tanks, and a
	# landing escorts with its craft.
	var text := "Aimed at " + goal if by == "missile" else "%d %s to %s" % [size, raid[1] if size == 1 else raid[2], goal]
	h.label(Sidebar.cut(text, r.size.x-50-w, 14, h.BODY), r.position.x+34, r.position.y+23, 14, h.WHITE, -1, Sidebar.LEFT, h.BODY)


static func _state(h, r: Rect2, any: Dictionary) -> void:
	h.well(r)
	var y := r.get_center().y - 0.5
	var w := r.size.x / 3.0
	h.bullion(Vector2(r.position.x+14, y+0.5), 0.36)
	h.label(Sidebar.grouped(any.credits), r.position.x+26, y, 14, h.GOLD, -1, Sidebar.LEFT, Sidebar.figures())
	Sidebar.ingots(h, Vector2(r.position.x+w+14, y+0.5), 0.62, Sidebar.ALLOY)
	h.label(Sidebar.grouped(any.alloy), r.position.x+w+27, y, 14, Sidebar.ALLOY, -1, Sidebar.LEFT, Sidebar.figures())
	var short: bool = any.demand > any.supply
	h.bolt(Vector2(r.position.x+w*2+4, y+0.5), 6, h.RED if short else h.CYAN)
	h.label("%d/%d" % [any.demand, any.supply], r.position.x+w*2+14, y, 14, h.RED if short else h.WHITE, -1, Sidebar.LEFT, Sidebar.figures())


static func _building(c, r: Rect2, each: Dictionary) -> void:
	var h = c.h
	h.box(r, Color("1b2124"), Color("343d40"), 3)
	Cards.structure(h, Rect2(r.position.x+3, r.position.y+2, 34, r.size.y-4), each.kind, Color.WHITE, each.level, "cinder")
	var y := r.get_center().y - 0.5
	var right := r.end.x - 5
	var shown: Array = each.queue.slice(0, 4)
	for i in range(shown.size() - 1, -1, -1):
		var cell := Rect2(right - 30, r.position.y+2, 30, r.size.y-4)
		h.box(cell, Color("2f383b"), h.CYAN if i < each.progress.size() else Color("3a4447"), 2)
		Cards.portrait(h, cell.grow(-1.5), shown[i])
		if i < each.progress.size():
			Cards.sweep(h, cell.grow(-1), each.progress[i])
		right -= 32
	if each.queue.is_empty():
		var note: String = each.why if each.why != "" else ("Makes nothing now" if Rulebook.desk(each.kind) == "produce" else "%d%% health" % ceili(100.0 * each.hp / maxf(1, each.max_hp)))
		note = Sidebar.cut(note, 130, 12, h.BODY)
		h.label(note, r.position.x, y, 12, h.MUTED if each.working else h.GOLD, r.size.x-8, Sidebar.RIGHT, h.BODY)
		right -= Sidebar.span(note, 12, h.BODY) + 4
	var room := right - r.position.x - 46
	h.label("%s %d" % [Rulebook.short(each.kind, room - Sidebar.span(" 3", 14), 14), each.level], r.position.x+43, y, 14, h.WHITE)
