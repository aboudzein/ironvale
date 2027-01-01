extends RefCounted
## Where the money, the power and the crew go. Everything here is measured from
## the match itself. Nothing is a promise about the next minute.
const Sidebar = preload("res://client/ui/sidebar.gd")
const Terrain = preload("res://game/terrain.gd")
const Rulebook = preload("res://client/skirmish/console/rulebook.gd")
const Cards = preload("res://client/skirmish/console/cards.gd")
const Standing = preload("res://client/skirmish/console/standing.gd")
const Hacks = preload("res://client/skirmish/console/hacks.gd")
const Freight = preload("res://client/skirmish/console/freight.gd")
const Wing = preload("res://client/skirmish/console/wing.gd")
## Credits that changed hands since the start, as `side.flows` counts them.
const FLOWS := [["siphoned", "SIPHONED", "Taken by your hackers", 1], ["stolen", "STOLEN", "Lost to theirs", -1], ["sold", "ALLOY SOLD", "By freight", 1], ["bought", "ALLOY BOUGHT", "By freight", -1]]
const MARGIN := 24.0


static func draw(c) -> void:
	var h = c.h
	var size := Vector2(minf(h.size.x - 40, 1280), clampf(h.size.y - 40, 680, 760))
	var p: Vector2 = ((h.size - size) / 2).floor()
	h.panel(Rect2(p, size))
	var inner := size.x - MARGIN * 2
	var x := p.x + MARGIN
	h.label("%s    /    %s" % [Terrain.current.name.to_upper().left(32), "CEASEFIRE" if c.game.phase == "prep" else "AT WAR"], x, p.y+24, 15, h.GOLD)
	h.label("CITY LEDGER", x, p.y+54, 38)
	h.label("Played %s    •    Paused" % Rulebook.seconds(c.game.time), x, p.y+56, 16, h.MUTED, inner, Sidebar.RIGHT, h.BODY)
	_metrics(c, Rect2(x, p.y+82, inner, 74))
	var top := p.y + 168
	var tall := size.y - 168 - 76
	var step := (tall - 12) * 0.5
	var w := (inner - 24) / 3.0
	_income(c, Rect2(x, top, w, step))
	_trucks(c, Rect2(x + w + 12, top, w, step))
	_power(c, Rect2(x + (w + 12) * 2, top, w, step))
	top += step + 12
	_crew(c, Rect2(x, top, w * 2 + 12, step))
	_losses(c, Rect2(x + (w + 12) * 2, top, w, step))
	var foot := p.y + size.y - 62
	h.label("NEXT STEP", x, foot+12, 15, h.GOLD)
	h.label(_advice(c), x, foot+33, 17, h.WHITE, inner-210, Sidebar.LEFT, h.BODY)
	h.button("back", Rect2(p.x + size.x - MARGIN - 190, foot, 190, 46), "BACK", true, 21)


static func _metrics(c, r: Rect2) -> void:
	var h = c.h
	var side = c.side
	var spare: int = side.supply - side.demand
	var free: int = side.crew_total - side.crew_used
	var items := [
		["CREDITS", Sidebar.grouped(side.credits), "%s last minute" % Sidebar.signed(side.per_minute), h.GOLD, h.GREEN],
		["ALLOY", Sidebar.grouped(side.alloy), "From refinery trucks", Sidebar.ALLOY, h.MUTED],
		["POWER", "%d / %d" % [side.demand, side.supply], "%d spare" % spare if spare >= 0 else "%d short, %d dark" % [-spare, side.dark.size()], h.CYAN if spare >= 0 else h.RED, h.MUTED if spare >= 0 else h.RED],
		["CREW", "%d / %d" % [side.crew_used, side.crew_total], "%d free" % free if free >= 0 else "%d short" % -free, Color("cfd6d3") if free > 0 else h.RED, h.MUTED],
		["EARNED", Sidebar.grouped(side.earned), "Since the start", h.GOLD, h.MUTED],
	]
	var w := (r.size.x + 10) / items.size() - 10
	for i in items.size():
		var item: Array = items[i]
		var box := Rect2(r.position.x + i * (w + 10), r.position.y, w, r.size.y)
		h.box(box, h.INK, h.EDGE, 4)
		var icon := box.position + Vector2(24, 24)
		match item[0]:
			"CREDITS", "EARNED": h.bullion(icon, 0.66)
			"ALLOY": Sidebar.ingots(h, icon, 1.0)
			"POWER": h.bolt(icon, 10, item[3])
			"CREW": Sidebar.person(h, icon, 1.15, item[3])
		h.label(item[0], box.position.x+44, box.position.y+23, 16, item[3])
		h.label(item[1], box.position.x, box.position.y+23, h.fitted(item[1], w-110, 26, 16), h.WHITE, w-14, Sidebar.RIGHT, Sidebar.figures())
		h.label(item[2], box.position.x+14, box.position.y+55, 15, item[4], w-28, Sidebar.LEFT, h.BODY)


## A ruled list. The last column is the one to compare.
static func _row(h, r: Rect2, i: int, name: String, note: String, value: String, tint: Color, strong := true) -> void:
	if i > 0:
		h.draw_rect(Rect2(r.position.x+12, r.position.y, r.size.x-24, 1), Color("2c3437"))
	var y := r.get_center().y
	var value_w := Sidebar.figure(h, value, r.end.x-13, y-0.5, 17, tint)
	var name_w := Sidebar.title(h, name, r.position.x+13, y-0.5, r.size.x-36-value_w, h.WHITE if strong else h.MUTED, 16, 12)
	var left := r.size.x - 40 - value_w - name_w
	if left > 40:
		h.label(Sidebar.cut(note, left, 13, h.BODY), r.position.x+21+name_w, y, 13, h.MUTED, -1, Sidebar.LEFT, h.BODY)


static func _income(c, r: Rect2) -> void:
	var h = c.h
	var body := Standing._box(h, r, "INCOME", "CURRENT RATES / MIN")
	var rows := []
	for kind in Rulebook.structures.ids():
		var sum := 0
		var count := 0
		for b: Dictionary in c.owned.get(kind, []):
			if b.working and b.stats.get("income", 0) > 0:
				sum += b.stats.income
				count += 1
		if count > 0:
			rows.append([sum, Rulebook.name(kind).to_upper(), "%d site%s" % [count, "" if count == 1 else "s"]])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	var flows: Dictionary = c.side.get("flows") if c.side.get("flows") else {}
	var moved := FLOWS.filter(func(flow): return flows.get(flow[0], 0) > 0)
	var step := minf(body.size.y / (rows.size() + moved.size() + 1.0), 32)
	for i in rows.size():
		_row(h, Rect2(body.position + Vector2(0, i * step), Vector2(body.size.x, step)), i, rows[i][1], rows[i][2], Sidebar.grouped(rows[i][0]), h.GOLD if rows[i][0] > 0 else Sidebar.QUIET)
	# These are sums, not rates, and a brighter rule sets them apart.
	for i in moved.size():
		var row := Rect2(body.position + Vector2(0, (rows.size() + i) * step), Vector2(body.size.x, step))
		_row(h, row, 1, moved[i][1], moved[i][2] + ", so far", Sidebar.signed(flows[moved[i][0]] * moved[i][3]), h.GREEN if moved[i][3] > 0 else h.RED)
		if i == 0:
			h.draw_rect(Rect2(row.position, Vector2(row.size.x, 1)), h.EDGE)
	var last := Rect2(body.position.x, body.end.y - step, body.size.x, step)
	h.draw_rect(Rect2(last.position, Vector2(last.size.x, last.size.y)).grow(-1), Color("1b2326"))
	_row(h, last, 0, "LAST MINUTE", "Taxes and deliveries", Sidebar.signed(c.side.per_minute), h.GREEN)


static func _trucks(c, r: Rect2) -> void:
	var h = c.h
	var words: Dictionary = preload("res://client/ui/city_deck.gd").HARVESTER_STATES
	var trucks: Array = c.game.trucks.filter(func(t): return t.owner == c.side.id)
	var body := Standing._box(h, r, "TRUCKS", "%d WORKING" % trucks.filter(func(t): return c.truck_state(t) not in ["idle", "blocked", "paused"]).size())
	if trucks.is_empty():
		h.label("No refinery, no trucks", body.position.x, body.get_center().y, 15, h.MUTED, body.size.x, Sidebar.CENTER, h.BODY)
		return
	var room := floori(body.size.y / 26.0)
	var step := minf(body.size.y / mini(room, trucks.size()), 40)
	for i in mini(room, trucks.size()):
		var row := Rect2(body.position + Vector2(0, i * step), Vector2(body.size.x, step))
		if i == room - 1 and trucks.size() > room:
			h.label("%d more trucks" % (trucks.size() - i), row.position.x, row.get_center().y, 14, h.MUTED, row.size.x, Sidebar.CENTER, h.BODY)
			break
		if i > 0:
			h.draw_rect(Rect2(row.position.x+12, row.position.y, row.size.x-24, 1), Color("2c3437"))
		var t: Dictionary = trucks[i]
		var y := row.get_center().y - 0.5
		var state: String = c.truck_state(t)
		var stuck := state in ["idle", "blocked", "paused"]
		var home: Dictionary = c.game.find(t.home)
		var ratio: float = float(t.hp) / maxf(1, t.max_hp)
		Sidebar.truck(h, Vector2(row.position.x+24, y), h.RED if stuck or ratio < 0.33 else h.WHITE)
		var freight: bool = Freight.drives(t)
		h.label(Freight.WORDS.get(state, "") if freight else words.get(state, state.to_upper()), row.position.x+42, y, 15, h.RED if stuck else h.CYAN)
		h.meter(Rect2(row.position.x+124, y-1.5, 92, 4), t.cargo, Sidebar.ALLOY if freight else h.GOLD)
		h.label("%d%%" % roundi(t.cargo * 100), row.position.x+222, y, 13, h.MUTED, 36, Sidebar.RIGHT, Sidebar.figures())
		if freight:
			h.label("TRADE: %s" % str(home.get("trade", "")).to_upper(), row.position.x, y, 13, h.MUTED, row.size.x-13, Sidebar.RIGHT)
			continue
		var pay: int = home.stats.get("load", 0) if home.has("stats") else 0
		var metal: int = home.stats.get("alloy", 0) if home.has("stats") else 0
		var at := row.end.x - 13 - Sidebar.figure(h, "+%d" % metal, row.end.x-13, y, 15, Sidebar.ALLOY)
		Sidebar.figure(h, "+%d" % pay, at-12, y, 15, h.GOLD)


static func _power(c, r: Rect2) -> void:
	var h = c.h
	var side = c.side
	var body := Standing._box(h, r, "POWER BY GROUP", "%d OF %d USED" % [side.demand, side.supply])
	var sum := {}
	var count := {}
	var out := {}
	for b: Dictionary in c.mine:
		if b.ready and b.on and b.stats.power > 0:
			var group := Rulebook.group(b.kind)
			sum[group] = sum.get(group, 0) + b.stats.power
			count[group] = count.get(group, 0) + 1
			out[group] = out.get(group, 0) + int(b.id in side.dark)
	var groups: Array = c.brief().get("cuts", sum.keys())
	var step := minf(body.size.y / maxf(1, groups.size()), 32)
	var most := 1.0
	for group in sum:
		most = maxf(most, sum[group])
	for i in groups.size():
		var group: String = groups[i]
		var row := Rect2(body.position + Vector2(0, i * step), Vector2(body.size.x, step))
		var y := row.get_center().y - 0.5
		if i > 0:
			h.draw_rect(Rect2(row.position.x+12, row.position.y, row.size.x-24, 1), Color("2c3437"))
		var dark: int = out.get(group, 0)
		h.label(Standing.GROUPS.get(group, group.to_upper()), row.position.x+13, y, 15, h.WHITE if count.has(group) else Sidebar.QUIET)
		h.meter(Rect2(row.position.x+112, y-2, 90, 5), sum.get(group, 0) / most, h.RED if dark > 0 else h.CYAN)
		if dark > 0:
			h.label("%d DARK" % dark, row.position.x+212, y, 14, h.RED)
		elif count.has(group):
			h.label("%d on" % count[group], row.position.x+212, y, 13, h.MUTED, -1, Sidebar.LEFT, h.BODY)
		Sidebar.figure(h, str(sum.get(group, 0)) if sum.has(group) else "–", row.end.x-13, y, 16, h.CYAN if sum.has(group) else Sidebar.QUIET)


static func _crew(c, r: Rect2) -> void:
	var h = c.h
	var body := Standing._box(h, r, "CREW", "%d OF %d ASSIGNED" % [c.side.crew_used, c.side.crew_total])
	# Where they live on the left, where they serve on the right.
	var left := Rect2(body.position, Vector2(body.size.x * 0.34, body.size.y))
	var homes := []
	for kind in Rulebook.structures.ids():
		var beds := 0
		var count := 0
		for b: Dictionary in c.owned.get(kind, []):
			if b.working and b.stats.get("crew", 0) > 0:
				beds += b.stats.crew
				count += 1
		if count > 0:
			homes.append([Rulebook.name(kind).to_upper(), "%d" % count, beds])
	var step := 30.0
	for i in mini(homes.size(), floori((left.size.y - (step * 2 if Wing.based(c) else 0.0)) / step)):
		_row(h, Rect2(left.position + Vector2(0, i * step), Vector2(left.size.x, step)), i, homes[i][0], "× " + homes[i][1], "+%d" % homes[i][2], h.GREEN)
	if Wing.based(c):
		_wing(c, Rect2(left.position.x, left.end.y - step * 2, left.size.x, step * 2))
	h.draw_rect(Rect2(left.end.x, left.position.y+8, 1, left.size.y-16), Color("2c3437"))
	var kinds := ["vanguard"] + Rulebook.soldiers()
	var queued := {}
	for b: Dictionary in c.mine:
		for unit in b.queue:
			queued[unit] = queued.get(unit, 0) + 1
	kinds = kinds.filter(func(kind): return not Rulebook.units.spec(kind).is_empty())
	var desks: int = c.hackers().filter(func(each): return each.seat != 0).size()
	if desks > 0:
		kinds.append("")
	var columns := 2 if kinds.size() <= 10 else 3
	var lines := ceili(kinds.size() / float(columns))
	var w := (body.end.x - left.end.x) / columns
	step = minf(body.size.y / lines, 36)
	for i in kinds.size():
		var kind: String = kinds[i]
		var cell := Rect2(left.end.x + i / lines * w, body.position.y + i % lines * step, w, step)
		var y := cell.get_center().y - 0.5
		if i % lines > 0:
			h.draw_rect(Rect2(cell.position.x+10, cell.position.y, w-20, 1), Color("2c3437"))
		if kind == "":
			# Hackers at a desk take crew as well, but no unit shows it.
			Hacks.desk(h, Vector2(cell.position.x+28, y), h.CYAN)
			h.label("HACKERS", cell.position.x+54, y, 14, h.WHITE)
			Sidebar.figure(h, str(desks), cell.end.x-12, y, 16, h.CYAN)
			continue
		var field: int = c.army.filter(func(u): return u.kind == kind).size()
		var next: int = queued.get(kind, 0)
		var busy := field + next > 0
		Cards.portrait(h, Rect2(cell.position.x+8, cell.position.y+2, 40, step-4), kind, Color.WHITE if busy else Color("6d7475"))
		var tally := str(field) + (" + %d" % next if next > 0 else "")
		var all := Sidebar.figure(h, tally if busy else "–", cell.end.x-12, y, 16, h.CYAN if busy else Sidebar.QUIET)
		Sidebar.title(h, Rulebook.name(kind).to_upper(), cell.position.x+54, y, w-72-all, h.WHITE if busy else Sidebar.QUIET, 14, 11)


## Pads and arms, which decide how much of the air force can fly.
static func _wing(c, r: Rect2) -> void:
	var h = c.h
	var pads := 0
	var taken := 0
	for b: Dictionary in c.mine:
		if b.ready and b.jobs.has("pads"):
			pads += b.pads.size()
			taken += b.pads.size() - Wing.vacant(b)
	var wing: Array = c.army.filter(Wing.flies)
	var armed := Wing.armed(wing)
	var half := Vector2(r.size.x, r.size.y * 0.5)
	h.draw_rect(Rect2(r.position - Vector2(-12, 1), Vector2(r.size.x - 24, 1)), h.EDGE)
	_row(h, Rect2(r.position, half), 0, "PADS TAKEN", "", "%d/%d" % [taken, pads], h.CYAN if taken < pads else h.GOLD)
	_row(h, Rect2(r.position + Vector2(0, half.y), half), 1, "AIRCRAFT ARMED", "", "%d/%d" % armed, h.GREEN if armed[0] == armed[1] else h.GOLD)


static func _losses(c, r: Rect2) -> void:
	var h = c.h
	var body := Standing._box(h, r, "LOSSES")
	var half := body.size.x * 0.5
	h.draw_rect(Rect2(body.position.x + half, body.position.y+8, 1, body.size.y-16), Color("2c3437"))
	var sides := [["YOURS", c.tolls(c.side.id), h.RED], [c.game.rival.name.to_upper(), c.tolls(c.game.rival.id), h.GREEN]]
	for i in 2:
		var x := body.position.x + i * half
		var tally: Dictionary = sides[i][1]
		var total := 0
		for kind in tally:
			total += tally[kind]
		h.label(sides[i][0], x+13, body.position.y+14, 14, h.MUTED)
		Sidebar.figure(h, str(total), x+half-13, body.position.y+14, 18, sides[i][2] if total > 0 else Sidebar.QUIET)
		var kinds := tally.keys()
		kinds.sort_custom(func(a, b): return tally[a] > tally[b] if tally[a] != tally[b] else a < b)
		var room := floori((body.size.y - 30) / 21.0)
		if kinds.is_empty():
			h.label("None yet", x+13, body.position.y+42, 14, Sidebar.QUIET, -1, Sidebar.LEFT, h.BODY)
		for j in mini(room, kinds.size()):
			var y := body.position.y + 40 + j * 21
			if j == room - 1 and kinds.size() > room:
				h.label("%d other kinds" % (kinds.size() - j), x+13, y, 13, h.MUTED, -1, Sidebar.LEFT, h.BODY)
				break
			var w := Sidebar.figure(h, str(tally[kinds[j]]), x+half-13, y, 14, h.WHITE)
			Sidebar.title(h, Rulebook.name(kinds[j]).to_upper(), x+13, y, half-36-w, h.WHITE, 14, 11)


## One thing worth doing now, the most urgent first.
static func _advice(c) -> String:
	var side = c.side
	if not side.dark.is_empty():
		return "Build or repair a Power Plant. %d building%s dark." % [side.dark.size(), " is" if side.dark.size() == 1 else "s are"]
	for b: Dictionary in c.mine:
		if not b.get("breaches", []).is_empty():
			return "Somebody is inside your %s. Switch it off, or put a hacker on Defend." % Rulebook.name(b.kind)
	var homeless: int = c.army.filter(func(u): return u.get("left", 0) > 0).size()
	if homeless > 0:
		return "%d aircraft %s no pad and will be lost. Free a pad or finish another Airfield." % [homeless, "has" if homeless == 1 else "have"]
	var trucks: Array = c.game.trucks.filter(func(t): return t.owner == side.id and not Freight.drives(t))
	if trucks.is_empty():
		return "Build a Refinery close to ore. Its truck brings most of the money."
	if trucks.any(func(t): return c.truck_state(t) == "paused"):
		return "A truck is stopped. Check its refinery for power or a switch left off."
	if trucks.any(func(t): return t.state == "blocked"):
		return "A truck has no way through. Open a path between the ore and its refinery."
	if trucks.any(func(t): return t.state == "idle"):
		return "A truck is waiting for ore. Send Vanguard to scout for gold deposits."
	if side.builders_used < side.builders_total and side.credits > 800:
		return "A construction crew is free and there is money in the bank. Build or upgrade something."
	if side.crew_used >= side.crew_total:
		return "Every crew member is assigned. Housing makes room for more units."
	if side.credits > 3000:
		return "%s credits are lying idle. Train units or raise a building to the next level." % Sidebar.grouped(side.credits)
	return "Everything is running. Press O to let standing orders spend for you."
