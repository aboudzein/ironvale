extends RefCounted
## Selected units. One unit gets a portrait and its refit. A group gets counts
## and average health by kind. Both end in the orders those units can carry out.
const Sidebar = preload("res://client/ui/sidebar.gd")
const Rulebook = preload("res://client/skirmish/console/rulebook.gd")
const Bezel = preload("res://client/skirmish/console/bezel.gd")
const Cards = preload("res://client/skirmish/console/cards.gd")
const Keys = preload("res://client/skirmish/console/keys.gd")
const Hacks = preload("res://client/skirmish/console/hacks.gd")
const Wing = preload("res://client/skirmish/console/wing.gd")
const Arsenal = preload("res://client/skirmish/console/arsenal.gd")
const Refit = preload("res://game/skirmish/refit.gd")
const Fleet = preload("res://client/skirmish/console/fleet.gd")
## What a unit can do, as its rules file names it, and the order that asks for it.
const SPECIAL := {"garrison": "enter", "mend": "mend", "capture": "capture"}
const WORDS := {"hold": "HOLD", "guard": "GUARD", "enter": "ENTER", "mend": "MEND", "capture": "CAPTURE",
	"patrol": "PATROL", "land": "LAND", "mark": "MARK", "unload": "UNLOAD", "refit": "REFIT", "protect": "PROTECT"}
## A single row of orders gets too narrow to read with more than these.
const ROW := 5


static func draw(c, r: Rect2) -> void:
	var units: Array = c.squad()
	if units.size() == 1:
		_one(c, r, units[0])
	else:
		_many(c, r, units)


## The orders that somebody in the group can carry out. Landing is how an aircraft
## holds, so aircraft by themselves have one button for both. Nobody guards or patrols
## without a weapon, except a drone, whose eyes are its weapon.
static func orders(units: Array) -> Array:
	var kinds := []
	for u: Dictionary in units:
		if u.kind not in kinds:
			kinds.append(u.kind)
	var wing := kinds.filter(func(kind): return Rulebook.units.spec(kind).get("layer") == "air")
	var keys := [] if wing.size() == kinds.size() else ["hold"]
	var watchful := kinds.filter(func(kind): return Rulebook.units.spec(kind).damage > 0 or kind in wing)
	if not watchful.is_empty():
		keys.append("guard")
	if watchful.any(func(kind): return Rulebook.units.spec(kind).get("layer", "ground") != "ground"):
		keys.append("patrol")
	if not wing.is_empty():
		keys.append("land")
	for able in SPECIAL:
		if kinds.any(func(kind): return able in Rulebook.units.spec(kind).get("can", [])):
			keys.append(SPECIAL[able])
	if wing.any(func(kind): return Rulebook.units.spec(kind).weapon == "bomb"):
		keys.append("mark")
	if kinds.any(func(kind): return Rulebook.units.spec(kind).has("hold")):
		keys.append("unload")
	return keys


## A ready Projector that reaches them covers them at once, and moves with them.
static func shielded(c, units: Array) -> Array:
	return ["protect"] if Arsenal.cover(c, units) else []


## The same keys in the rows they are drawn in.
static func rows(c, units: Array) -> Array:
	var keys := orders(units) + shielded(c, units)
	if keys.size() <= ROW:
		return [keys]
	var first := ceili(keys.size() * 0.5)
	return [keys.slice(0, first), keys.slice(first)]


static func _orders(c, r: Rect2, keys: Array) -> void:
	var h = c.h
	# Each button is as wide as its word needs, and they share what is left. Five long
	# words take smaller letters.
	var px := 14 if keys.size() < 5 else 13
	var need := func(size: int) -> float: return keys.reduce(func(sum, key): return sum + Sidebar.span(WORDS[key], size) + 20 + (13 if Keys.LETTERS.has(key) else 0), 0.0)
	while px > 10 and need.call(px) > r.size.x + 4:
		px -= 1
	var spare := r.size.x + 4
	for key in keys:
		spare -= Sidebar.span(WORDS[key], px) + 20
	var at := r.position.x
	for i in keys.size():
		var cell := Rect2(at, r.position.y, Sidebar.span(WORDS[keys[i]], px) + 16 + spare / keys.size(), r.size.y)
		at = cell.end.x + 4
		var lit: bool = h.view.get("aim", "") == keys[i]
		# A craft with nobody on board has nobody to put ashore.
		var empty: bool = keys[i] == "unload" and not c.squad().any(func(u): return u.get("aboard"))
		h.button(keys[i], cell, "", false, 20, empty)
		if lit:
			h.draw_rect(cell.grow(-1), h.CYAN, false, 1.5)
		# One key boards and unloads. With both on show it boards.
		var letter: String = Keys.LETTERS.get(keys[i], "") if keys[i] != "unload" or c.squad().all(Fleet.sails) else ""
		var text: String = WORDS[keys[i]]
		var all := Sidebar.span(text, px) + (15 if letter != "" else 0)
		var x := cell.get_center().x - all * 0.5
		h.label(text, x, cell.get_center().y-0.5, px, Color("7c8485") if empty else (h.CYAN if lit else h.WHITE))
		if letter != "":
			Bezel.key(h, Rect2(x + all - 12, cell.get_center().y-7, 12, 13), letter, lit)


## What a unit is doing, in words a commander would use.
static func doing(c, u: Dictionary) -> Array:
	var h = c.h
	if Wing.flies(u):
		var now := Wing.state(c, u)
		return [now.text, now.tint]
	if u.refitting:
		return ["Refitting", h.CYAN]
	if u.inside:
		return ["On board" if c.game.find(u.inside).has("aboard") else "Inside a Bunker", h.GREEN]
	if Fleet.sails(u):
		var now := Fleet.doing(c, u)
		if not now.is_empty():
			return now
	var squad: bool = u.armor == "soldier"
	if u.retreating:
		return ["Pulling back to recover" if squad else "Pulling back for repairs", h.GOLD]
	if u.mending:
		return ["Recovering" if squad else "Being repaired", h.GREEN]
	for each: Dictionary in c.hackers():
		if each.unit == u.id and each.op != "":
			var now := Hacks.status(c, each)
			return ["Breaking into " + now.where, h.CYAN] if each.state == "breaking" else ["%s. Stay here." % now.title.capitalize(), now.tint]
	var target: Dictionary = c.target(u.order.get("target", 0))
	var goal := " " + Rulebook.name(target.kind) if target.has("kind") else ""
	match u.order.type:
		"attack": return ["Attacking" + goal, h.RED]
		"guard": return ["On guard", h.GREEN]
		"enter": return ["Entering" + goal, h.CYAN]
		"board": return ["Going on board", h.CYAN]
		"mend": return ["Repairing" + goal, h.GREEN]
		"capture": return ["Capturing" + goal, h.GOLD]
		"repair": return ["Going for repairs", h.GOLD]
		"move": return ["Moving", h.CYAN]
	return ["Moving", h.CYAN] if u.moving else ["Holding", h.GREEN]


static func _one(c, r: Rect2, u: Dictionary) -> void:
	var h = c.h
	var m: Dictionary = Bezel.measure(r)
	var wing := Wing.flies(u)
	Bezel.heading(c, r, Rulebook.name(u.kind).to_upper(), h.CYAN, "MK %d" % u.level if refits(u) or Rulebook.units.spec(u.kind).price <= 0 else "", h.CYAN, true, true, u.kind)
	var x := r.position.x + 8
	var w := r.size.x - 16
	var rows: float = m.row if m.short else m.row * 2 + m.gap
	var top := r.position.y + 28
	var bay := Rect2(x, top, 0, r.end.y - 5 - rows - 5 - top)
	# A very tall panel sets the numbers under the picture instead of beside it.
	var under := bay.size.y > 190
	bay.size.x = w if under else clampf(bay.size.y * 1.38, 60, 126)
	if under:
		bay.size.y -= 122
	h.well(bay)
	h.gradient(bay.grow(-1), Color("343d40"), Color("101416"))
	h.glow(bay.grow(-3), Color(0.8,0.9,0.97,0.34))
	Cards.portrait(h, bay.grow(-2), u.kind, Color.WHITE, u.level)
	var left := x + 4 if under else bay.end.x + 9
	var right := x + w - (4 if under else 0)
	var state := doing(c, u)
	# A tall panel has a line for each number, a short one sets them side by side.
	var stacked := bay.size.y >= 120
	var step := minf(bay.size.y / (5.2 if stacked else 3.0), 28)
	var y := top + (bay.size.y - step * (5.2 if stacked else 3.0)) * 0.5 + step * 0.5
	if under:
		stacked = true
		step = 22
		y = bay.end.y + 15
	Sidebar.lamp(h, Vector2(left+5, y+0.5), state[1])
	var reason := wing or Fleet.sails(u)
	if (stacked or step > 25) and reason and Sidebar.span(state[0], 14, h.BODY) > right-left-16:
		# Beside a large picture a reason needs two lines, and there is height for them.
		h.paragraph(state[0], left+15, y-14, right-left-15, 2, state[1], 12)
	else:
		var px := 12 if reason and Sidebar.span(state[0], 14, h.BODY) > right-left-16 else 14
		h.label(Sidebar.cut(state[0], right-left-16, px, h.BODY), left+15, y, px, state[1], -1, Sidebar.LEFT, h.BODY)
	y += step
	var ratio: float = float(u.hp) / u.max_hp
	var tint: Color = h.GREEN if ratio > 0.66 else (h.GOLD if ratio > 0.33 else h.RED)
	Sidebar.caption(h, "HEALTH", left, y-2, h.MUTED, -1, Sidebar.LEFT, 12)
	Sidebar.figure(h, "%d/%d" % [ceili(u.hp), u.max_hp], right, y-2, 14, h.WHITE if ratio > 0.33 else h.RED)
	h.meter(Rect2(left+1, y+6, right-left-2, 3), ratio, tint)
	y += step + 1
	if wing:
		Wing.line(c, Rect2(left, y - step * 0.5, right-left, step), u)
		if stacked:
			_gains(c, Rect2(left, y + step * 0.5, right-left, step), u, ["damage", "speed"] if u.damage > 0 else ["speed"])
	elif Fleet.line(c, Rect2(left, y - step * 0.5, right-left, step), u):
		if stacked:
			_gains(c, Rect2(left, y + step * 0.5, right-left, step), u, ["damage", "speed"] if u.damage > 0 else ["speed"])
	elif stacked:
		_gains(c, Rect2(left, y - step * 0.5, right-left, step), u)
	else:
		_traits(c, Rect2(left, y - step * 0.5, right-left, step), u)
	var row := Rect2(x, r.end.y - 5 - rows, w, m.row)
	if not m.short:
		if wing:
			Wing.home(c, row, u)
		else:
			_refit(c, row, u)
		row.position.y += m.row + m.gap
	# A low panel has no row of its own for a refit, so it stands with the orders.
	_orders(c, row, orders([u]) + shielded(c, [u]) + (["refit"] if m.short and not quote(c, u).is_empty() and not u.refitting else []))


static func _traits(c, r: Rect2, u: Dictionary) -> void:
	var h = c.h
	var spec: Dictionary = Rulebook.units.spec(u.kind)
	var now: Dictionary = Rulebook.unit_stats(c.side, u.kind, u.level)
	var facts := [["DMG", now.damage], ["RNG", roundi(now.range)], ["SPD", roundi(now.speed)], ["REACH", roundi(spec.get("hack_reach", 0))], ["SONAR", roundi(spec.get("sonar", 0))]].filter(func(fact): return fact[1] > 0)
	# A low panel has no other place for it, and who hunts submarines is fast anyway.
	if facts.size() > 3:
		facts.remove_at(2)
	var w := r.size.x / maxi(1, facts.size())
	for i in facts.size():
		var x := r.position.x + i * w
		Sidebar.caption(h, facts[i][0], x, r.get_center().y, h.MUTED, -1, Sidebar.LEFT, 11)
		h.label(str(facts[i][1]), x + Sidebar.span(facts[i][0], 11, Sidebar._spaced()) + 4, r.get_center().y-0.5, 14, h.WHITE, -1, Sidebar.LEFT, Sidebar.figures())
	if facts.is_empty():
		h.label(spec.text, r.position.x, r.get_center().y, 12, h.MUTED, r.size.x, Sidebar.LEFT, h.BODY)


## Each number with what the next refit adds to it.
static func _gains(c, r: Rect2, u: Dictionary, keys := ["damage", "range", "speed"]) -> void:
	var h = c.h
	var now: Dictionary = Rulebook.unit_stats(c.side, u.kind, u.level)
	var next: Dictionary = Rulebook.unit_stats(c.side, u.kind, u.level+1) if u.level < Rulebook.LEVELS and refits(u) else now
	var y := r.get_center().y
	for key in keys:
		if now[key] <= 0:
			if key != "range" or now.get("hack_reach", 0) <= 0:
				continue
			Sidebar.caption(h, "HACKS WITHIN", r.position.x, y, h.MUTED, -1, Sidebar.LEFT, 12)
			Sidebar.figure(h, str(roundi(now.hack_reach)), r.end.x, y-0.5, 16, h.WHITE)
			y += r.size.y
			continue
		Sidebar.caption(h, key.to_upper(), r.position.x, y, h.MUTED, -1, Sidebar.LEFT, 12)
		var by := roundi(next[key]) - roundi(now[key])
		var w := Sidebar.figure(h, "+%d" % by, r.end.x, y, 13, h.GREEN) + 6 if by > 0 else 0.0
		Sidebar.figure(h, str(roundi(now[key])), r.end.x-w, y-0.5, 16, h.WHITE)
		y += r.size.y


## The side may quote a refit. Until it does the button carries no price.
static func quote(c, u: Dictionary) -> Dictionary:
	return c.side.refit_cost(u.id)


## Whether the rules know better marks of this unit at all. Only vehicles have them.
static func refits(u: Dictionary) -> bool:
	return not Refit.cost(u.merged({"level": 1}, true)).is_empty()


static func _refit(c, r: Rect2, u: Dictionary) -> void:
	var h = c.h
	var spec: Dictionary = Rulebook.units.spec(u.kind)
	if u.refitting:
		h.well(r)
		h.draw_rect(Rect2(r.position + Vector2(1,1), Vector2((r.size.x-2) * u.refit_progress, r.size.y-2)), Color("2c5a66"))
		h.label("FITTING MK %d" % (u.level+1), r.position.x+8, r.get_center().y-0.5, 14, h.WHITE)
		h.label("%d%%" % floori(u.refit_progress * 100), r.position.x, r.get_center().y-0.5, 14, h.CYAN, r.size.x-8, Sidebar.RIGHT, Sidebar.figures())
		return
	if spec.price <= 0:
		h.well(r)
		h.label("Upgrade the %s for a stronger gun" % Rulebook.name(spec.from), r.position.x, r.get_center().y-0.5, 12, h.MUTED, r.size.x, Sidebar.CENTER, h.BODY)
		return
	if not refits(u):
		# The room belongs to what it is good for.
		h.well(r)
		var text := Fleet.strength(u, spec)
		if Sidebar.span(text, 13, h.BODY) > r.size.x - 12 and " and " in text:
			# The first half is a sentence too, and the orders below say the rest.
			text = text.get_slice(" and ", 0)
		h.label(Sidebar.cut(text, r.size.x-12, 13, h.BODY), r.position.x, r.get_center().y-0.5, 13, Cards.SKY if Fleet.sails(u) else h.MUTED, r.size.x, Sidebar.CENTER, h.BODY)
		return
	if u.level >= Rulebook.LEVELS:
		h.well(r)
		h.label("Carries every refit", r.position.x, r.get_center().y-0.5, 13, h.GOLD, r.size.x, Sidebar.CENTER, h.BODY)
		return
	var cost := quote(c, u)
	var ready: bool = cost.is_empty() or (c.side.credits >= cost.credits and c.side.alloy >= cost.alloy)
	var tint := Sidebar.face(h, "refit", r, ready)
	var y := r.get_center().y - 0.5
	h.label("REFIT TO MK %d" % (u.level+1), r.position.x+8, y, 14, tint)
	h.keycap(Rect2(r.position.x + 13 + Sidebar.span("REFIT TO MK %d" % (u.level+1), 14), y-7, 14, 14), "U")
	if cost.is_empty():
		return
	var at := r.end.x - 7 - Sidebar.figure(h, str(cost.alloy), r.end.x-7, y, 14, h.WHITE if c.side.alloy >= cost.alloy else h.RED, 24)
	Sidebar.ingots(h, Vector2(at-10, y+0.5), 0.6, Sidebar.ALLOY)
	at -= 25
	at -= Sidebar.figure(h, Sidebar.grouped(cost.credits), at, y, 14, h.GOLD if c.side.credits >= cost.credits else h.RED, 40)
	h.bullion(Vector2(at-9, y+0.5), 0.34)


## How many of a group don't follow their order, in the word that fits all of them.
static func stuck(units: Array) -> String:
	var held := units.filter(func(u): return Wing.stuck(u) or Fleet.stuck(u))
	if held.is_empty():
		return ""
	var word := "FLY" if held.all(Wing.flies) else ("SAIL" if held.all(Fleet.sails) else "GO")
	# Ships that wait behind the firing line or for a spotter got there well enough.
	if word == "SAIL" and held.all(func(u): return u.order.type == "attack"):
		word = "FIRE"
	return "%d CAN’T %s" % [held.size(), word]


static func _many(c, r: Rect2, units: Array) -> void:
	var h = c.h
	var m: Dictionary = Bezel.measure(r)
	var wing := units.filter(Wing.flies)
	var lines := rows(c, units)
	var row := Rect2(r.position.x + 8, r.end.y - 5 - m.row * lines.size() - m.gap * (lines.size() - 1), r.size.x - 16, m.row)
	var top := r.position.y + 28
	var bottom := row.position.y - 5
	# The first one to fall is the clock that counts. A short panel with two rows of
	# orders has no room for a line of its own, so there it takes the badge.
	var lost := wing.filter(func(u): return u.left > 0)
	lost.sort_custom(func(a, b): return a.left < b.left)
	var tight := not lost.is_empty() and bottom - top < 48
	var armed := Wing.armed(wing)
	var badge := "%d OF %d ARMED" % armed if armed[1] > 0 else ""
	var tint: Color = h.GREEN if armed[0] == armed[1] else h.GOLD
	if tight:
		badge = "%d LOST IN" % lost.size()
		tint = h.RED
	var all := "AIRCRAFT" if wing.size() == units.size() else ("SHIPS" if units.all(Fleet.sails) else "UNITS")
	var plate := Bezel.heading(c, r, "%d %s" % [units.size(), all], h.CYAN, badge, tint, false, true, "", stuck(units), 30.0 if tight else 0.0)
	if tight:
		var first: Dictionary = lost[0]
		h.above.append(func(): if first.left > 0: Sidebar.figure(c.h, Rulebook.seconds(first.left / 60.0), plate.end.x - 5, plate.get_center().y - 0.5, 13, c.h.RED))
	elif not lost.is_empty():
		bottom -= 19
		Wing.stranded(c, Rect2(row.position.x, bottom + 2, row.size.x, 17), lost)
	var tally := {}
	var health := {}
	# The roster's order keeps a kind in one place while the group changes.
	for kind in ["vanguard"] + Rulebook.soldiers():
		tally[kind] = 0
		health[kind] = 0.0
	for u: Dictionary in units:
		tally[u.kind] += 1
		health[u.kind] += float(u.hp) / u.max_hp
	for kind in tally.keys():
		if tally[kind] == 0:
			tally.erase(kind)
			health.erase(kind)
		else:
			health[kind] /= tally[kind]
	Bezel.kinds(c, Rect2(row.position.x, top, row.size.x, bottom - top), tally, health, Cards.portrait)
	for line in lines:
		_orders(c, row, line)
		row.position.y += m.row + m.gap
