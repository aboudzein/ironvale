extends RefCounted
## What the commander has in hand. A building shows its state, its numbers with
## what the next level adds, and everything that can be done to it. With nothing
## selected the panel follows the construction crews.
const Sidebar = preload("res://client/ui/sidebar.gd")
const Rulebook = preload("res://client/skirmish/console/rulebook.gd")
const Terrain = preload("res://game/terrain.gd")
const Cards = preload("res://client/skirmish/console/cards.gd")
const Bezel = preload("res://client/skirmish/console/bezel.gd")
const Stock = preload("res://client/skirmish/console/stock.gd")
const Squad = preload("res://client/skirmish/console/squad.gd")
const Hacks = preload("res://client/skirmish/console/hacks.gd")
const Lab = preload("res://client/skirmish/console/lab.gd")
const Freight = preload("res://client/skirmish/console/freight.gd")
const Wing = preload("res://client/skirmish/console/wing.gd")
const Fleet = preload("res://client/skirmish/console/fleet.gd")
const Arsenal = preload("res://client/skirmish/console/arsenal.gd")
const Keys = preload("res://client/skirmish/console/keys.gd")
const Builders = preload("res://game/skirmish/jobs/builders.gd")
const HEAD := Bezel.HEAD
const SIDE := 8.0
const QUEUE := 5
const AIMS := {
	"guard": ["GUARD", "Click a place to guard", "Units fight whatever they meet on the way and hold the place."],
	"enter": ["ENTER", "Click a Bunker with room", "Squads inside are under cover and reach farther."],
	"mend": ["REPAIR", "Click a damaged building or unit", "Engineers restore health while they stand beside it."],
	"capture": ["CAPTURE", "Click an enemy building", "It has to be below a quarter of its health."],
	"patrol": ["PATROL", "Click where it begins", "Then click where it ends. They move between both points."],
	"mark": ["MARK FOR JETS", "Click a scouted enemy building", "Use automation (O) to send jet pairs. Hold Shift for more marks."],
}

## Where a building belongs that doesn't stand on just any ground, and what else
## there is to know. The rules refuse in the same words.
const SITES := {
	"shore": ["Build it on the shore", "It turns toward the water by itself"],
	"coast": ["Build it near the shore", "Its gun has to look over the water"],
	"deposit": ["Build it on an offshore deposit", ""],
}


## Everything the panel can show. A record carries its own state, and the numbers
## of the bank decide what its buttons look like.
static func face(c) -> Array:
	var view: Dictionary = c.h.view
	var list := [_purse(c), view.placing, view.planning, view.rallying, c.watching, view.targeting, view.get("aim", ""),
		view.get("site_issue", ""), view.valid, c.h.camera.inspecting, c.side.get("rate"),
		c.brief().get("plans", 0) if view.planning else 0, [c.missing(view.placing), _berths(c, view.placing), _near_blast(c, view.placing)] if view.placing != "" else [], view.get("hack", {}).hash(), view.get("patrol"), [view.get("zero"), _under_zero(c)], Hacks.safe(c, view.hack.op) if view.get("aim", "") == "hack" else 0.0]
	for b: Dictionary in c.picked:
		list.append([_state(b), c.game.sees(b.pos)] if c.picked.size() == 1 else [b.id, b.hp, b.level, b.raising, b.ready, b.on, b.mending])
	var units: Array = c.squad()
	for u: Dictionary in units:
		list.append([u.id, u.hp, u.level])
	if units.size() == 1:
		list.append(Arsenal.cover(c, units) != 0)
		if Wing.flies(units[0]):
			list.append([Wing.aircraft_face(c, units[0]), c.game.find(units[0].home).get("kind", "")])
		elif Fleet.sails(units[0]):
			list.append([Squad.doing(c, units[0]), Fleet.ship_face(c, units[0]), units[0].refitting, units[0].refit_progress])
		else:
			list.append([units[0].hash(), c.target(units[0].order.get("target", 0)).get("kind", "")])
		for each: Dictionary in c.seated():
			list.append([each.state, each.op, each.target])
	elif not units.is_empty():
		var wing := units.filter(Wing.flies)
		list.append([Wing.armed(wing), Arsenal.cover(c, units) != 0, Squad.stuck(units), units.any(func(u): return u.get("aboard")), wing.filter(func(u): return u.left > 0).map(func(u): return u.id)])
	elif c.picked.size() < 2:
		# A site counts in the rest of its line, and no site at all shows every job.
		if c.picked.is_empty() or not c.picked[0].ready:
			for b: Dictionary in c.raising:
				list.append([b.id, c.now(b), b.why, b.raising, c.crewed(b)])
		for b: Dictionary in c.picked:
			if b.owner != c.side.id:
				list.append([c.side.orders.marks.find(b.id), Wing.based(c)])
			for id in b.get("garrison", []):
				list.append(c.game.find(id).get("hp", 0))
			var truck: Dictionary = c.truck(b.id)
			if not truck.is_empty():
				list.append([c.truck_state(truck), truck.cargo])
			for t: Dictionary in Freight.trucks(c, b) if b.stats.has("trucks") else []:
				list.append(c.truck_state(t))
			if b.owner == c.side.id and b.ready:
				list.append([unsellable(c, b), c.missing(b.kind), Arsenal.face(c, b)])
			if b.stats.has("projects"):
				list.append(c.side.researched.hash())
			if b.stats.has("seats"):
				list.append(c.seated().filter(func(each): return each.op != "").size())
	return list


## What the bank means here. Income counts up all the time, and a single building
## only asks whether there is enough.
static func _purse(c) -> Array:
	var side = c.side
	var view: Dictionary = c.h.view
	var b: Dictionary = c.building()
	if view.placing != "" or not view.army.is_empty() or c.picked.size() > 1:
		return Stock.face(c)
	var list := [side.builders_used, side.builders_total]
	if not b.is_empty():
		var prices := Rulebook.trained(b.kind).map(func(unit): return Rulebook.units.spec(unit).get("price", 0))
		prices.append(Rulebook.structures.price(b.kind, mini(Rulebook.LEVELS, b.level + 1)))
		list.append_array([side.supply, side.demand, side.crew_total - side.crew_used])
		list.append_array(prices.map(func(price): return side.credits >= price))
	return list


## A record as a whole, except for the bars that run by themselves.
static func _state(b: Dictionary) -> Variant:
	var still := b
	# These clocks run by themselves. See what the panel hands to `above`.
	if b.get("rounds") is int or not b.queue.is_empty() or b.has("clock") or b.has("ready_in"):
		still = b.duplicate()
		for clock in ["clock", "ready_in"]:
			still.erase(clock)
		still.progress = b.progress.size()
		if b.get("rounds") is int:
			still.erase("cooldown")
	if b.get("breaches", []).is_empty():
		return still.hash()
	still = still.duplicate()
	still.breaches = Hacks.foremost(b.breaches).op
	return [still.hash(), Hacks.countdown(Hacks.foremost(b.breaches)).length()]


static func draw(c, r: Rect2) -> void:
	var view: Dictionary = c.h.view
	var aim: String = view.get("aim", "")
	if view.placing != "" and not view.planning:
		_blueprint(c, r, view.placing)
	elif view.planning:
		_plan(c, r)
	elif view.rallying and c.watching:
		_mode(c, r, "WATCH A PLACE", c.h.CYAN, "Click the place to watch", "A drone circles over it. If it is lost, the next one takes over.")
	elif view.rallying and c.building().has("dock"):
		_mode(c, r, "RALLY POINT", c.h.CYAN, "Click open water", "New ships sail there as soon as they leave the slip.")
	elif view.rallying:
		_mode(c, r, "RALLY POINT", c.h.CYAN, "Click an explored place", "New units go there as soon as they are ready.")
	elif view.targeting:
		_mode(c, r, "AIRSTRIKE", c.h.RED, "Click a place in sight", "Two jets fly one pass and drop twelve bombs.")
	elif aim in ["scan", "fire_silo", "protect"]:
		_strategic(c, r, aim)
	elif aim == "hack":
		_break_in(c, r, view.hack)
	elif aim == "patrol" and view.get("patrol", c.NOWHERE) != c.NOWHERE:
		_mode(c, r, AIMS.patrol[0], c.h.CYAN, "Click where it ends", "They move between both points until you order something else.")
	elif aim == "enter" and Rulebook.coastal():
		var squads: bool = c.squad().any(func(u): return "garrison" in u.can)
		var ask := "Click a Bunker or Landing Craft" if squads else "Click a Landing Craft"
		_mode(c, r, "BOARD", c.h.CYAN, ask, "Only squads can enter a Bunker. A Landing Craft carries vehicles too." if squads else "The selected ground units walk or drive to the shore to board.")
	elif AIMS.has(aim):
		_mode(c, r, AIMS[aim][0], c.h.CYAN, AIMS[aim][1], AIMS[aim][2])
	elif c.picked.size() > 1:
		_group(c, r)
	elif not c.building().is_empty():
		var b: Dictionary = c.building()
		if b.owner != c.side.id:
			_enemy(c, r, b)
		elif not b.ready:
			_site(c, r, b)
		else:
			_building(c, r, b)
	elif not c.squad().is_empty():
		Squad.draw(c, r)
	else:
		_crews(c, r)


# --- One building ----------------------------------------------------------------

static func _building(c, r: Rect2, b: Dictionary) -> void:
	var h = c.h
	var m := Bezel.measure(r)
	var held := Bezel.heading(c, r, Rulebook.name(b.kind).to_upper(), h.GOLD, "LV %d" % b.level, h.GOLD, true, true, b.kind)
	if Rulebook.pack(b.kind) != "":
		var mark := Rect2(held.end.x + 4 + Bezel.sights(b.kind), held.position.y, 18, 15)
		if mark.end.x < r.end.x - 60:
			Cards.piece(h, mark.get_center(), Cards.PACK, 0.85)
			c.zone(mark, "pack/" + b.kind)
	var x := r.position.x + SIDE
	var w := r.size.x - SIDE * 2
	var y := r.position.y + HEAD + 4
	if m.stage > 0:
		_stage(c, Rect2(x, y, w, m.stage), b)
		y += m.stage + 6
	y = _health(c, Rect2(x, y, w, 20), b, _status(c, b))
	_numbers(c, Rect2(x, y, w, m.gauge), b)
	y += m.gauge + m.gap + 2
	_commands(c, Rect2(x, y, w, m.row), b, m)


## A portrait with the sentence that says what the building is for.
static func _stage(c, r: Rect2, b: Dictionary) -> void:
	var h = c.h
	h.well(r)
	h.gradient(r.grow(-1), Color("313a3e"), Color("0f1315"))
	var rules := Rulebook.spec(b.kind)
	var note := ""
	if b.level < Rulebook.LEVELS and b.owner == c.side.id:
		note = "Level %d: %s" % [b.level + 1, rules.adds[b.level]]
	# Beside the picture while the panel is low, below it once there is height.
	var under := r.size.y > 150
	var art := Rect2(r.position + Vector2(4,3), Vector2(minf(r.size.y * 1.33, r.size.x * 0.52), r.size.y-6))
	if under:
		art.size = r.size - Vector2(8, 66)
	h.glow(art.grow(4), Color(0.77,0.88,0.96,0.3))
	if h._portraits.building(b.kind, b.level, b.get("style", "vale")):
		Cards.structure(h, Rect2(art.position + Vector2(2,3), art.size), b.kind, Color(0,0,0,0.6), b.level, b.get("style", "vale"))
	Cards.structure(h, art, b.kind, Color.WHITE, b.level, b.get("style", "vale"))
	var x := r.position.x + 9 if under else art.end.x + 8
	var room := r.end.x - x - 8
	h.paragraph(rules.text, x, art.end.y+4 if under else r.position.y+5, room, 2 if under else mini(5, floori((r.size.y - 10) / 16.0)), h.WHITE, 13)
	if note != "" and r.size.y > 118:
		var tall: float = h.BODY.get_multiline_string_size(note, Sidebar.LEFT, room, 12).y
		h.paragraph(note, x, r.end.y-tall-5, room, -1, h.GREEN, 12)


## Lamp, what it is doing, and how much of it still stands.
static func _health(c, r: Rect2, b: Dictionary, state: Array) -> float:
	var h = c.h
	var y := r.position.y + 7
	var ratio: float = clampf(float(b.hp) / maxf(1, b.max_hp), 0, 1)
	var tint: Color = h.GREEN if ratio > 0.66 else (h.GOLD if ratio > 0.33 else h.RED)
	var text := "%s/%s" % [Sidebar.grouped(ceili(b.hp)), Sidebar.grouped(roundi(b.max_hp))]
	var w := Sidebar.figure(h, text, r.end.x, y, 14, h.WHITE if ratio > 0.33 else h.RED, 92)
	if b.get("mending", false):
		Stock.wrench(h, Vector2(r.end.x-w-11, y), h.GREEN, 0.9)
		w += 20
	Sidebar.lamp(h, Vector2(r.position.x+6, y+0.5), state[1], state[1] != Sidebar.QUIET)
	h.label(Sidebar.cut(state[0], r.size.x-w-26, 13, h.BODY), r.position.x+17, y, 13, state[1] if state[1] != Sidebar.QUIET else h.MUTED, -1, Sidebar.LEFT, h.BODY)
	h.meter(Rect2(r.position.x+1, r.position.y+16, r.size.x-2, 3), ratio, tint)
	return r.position.y + 24


## The reason a building stands idle matters more than anything it does.
static func _status(c, b: Dictionary) -> Array:
	var h = c.h
	var free: bool = b.working and not b.get("spell", {}).has("lock")
	if free and b.get("clock", 0) > 0 and c.game.phase == "prep":
		return ["Starts with the war", h.GOLD]
	if free and not b.get("paid", true):
		# The gauge below has the whole price. Here stands what there is too little of.
		return ["Waits for %s" % ("%s credits" % Sidebar.grouped(b.stats.price) if c.side.credits < b.stats.price else "%d alloy" % b.stats.alloy), h.GOLD]
	if b.why != "":
		return [b.why, Sidebar.QUIET if not b.on else (h.GOLD if b.working or b.raising > 0 else h.RED)]
	if not b.working:
		return ["Switched off" if not b.on else ("Low power" if not b.powered else "Not working"), Sidebar.QUIET if not b.on else h.RED]
	if b.raising > 0:
		return ["Raising to level %d" % b.raising, h.CYAN]
	if not b.queue.is_empty():
		return ["%s %s" % ["Building" if b.has("pads") or b.has("dock") else "Training", Rulebook.name(b.queue[0])], h.CYAN]
	if b.mending:
		return ["Repairs under way", h.GREEN]
	if b.stats.has("seats"):
		var busy: int = c.hackers().filter(func(each): return each.seat == b.id and each.op != "").size()
		return ["%d hacker%s at work" % [busy, "" if busy == 1 else "s"] if busy > 0 else "Ready for orders", h.CYAN if busy > 0 else h.GREEN]
	if b.stats.has("projects"):
		return ["Working on %s" % Rulebook.Projects.spec(b.project).name if b.project != "" else "No project under way", h.CYAN if b.project != "" else h.GOLD]
	var strategic := _third(c, b)
	if not strategic.is_empty():
		return strategic
	if b.get("rounds") is int and b.rounds <= 0:
		return ["Empty until it has reloaded", h.GOLD]
	if Rulebook.aims(b.kind) == ["air"]:
		return ["Watching the sky", h.GREEN]
	if b.has("dock") and not b.dock.is_empty():
		return ["%d ship%s at the quay" % [b.dock.size(), "" if b.dock.size() == 1 else "s"], h.CYAN]
	if Rulebook.aims(b.kind) == ["hull"]:
		return ["Watching the sea", h.GREEN]
	if Rulebook.marine(b.kind) and b.stats.get("income", 0) > 0:
		return ["Earning %s a minute" % Sidebar.grouped(b.stats.income), h.GREEN]
	return ["Ready for orders" if not Rulebook.trained(b.kind).is_empty() else "Working", h.GREEN]


## The same for the third tier, or [].
static func _third(c, b: Dictionary) -> Array:
	var h = c.h
	if b.stats.has("blast_reach") and c.side.hq in c.side.caught(b.pos, b.stats.blast_reach):
		return ["The HQ stands inside its blast", h.GOLD]
	if b.jobs.has("intercept"):
		if b.get("spell", {}).has("takeover"):
			return ["Hackers let everything through", h.RED]
		return ["Can stop a missile", h.GREEN] if b.rounds >= Arsenal.COST else ["A missile takes %d rounds" % Arsenal.COST, h.GOLD]
	var what := Arsenal.deed(b)
	if what.is_empty():
		return []
	if not Arsenal.running(c, b).is_empty():
		return [{"scan": "Looking from above", "protect": "Its shield holds"}.get(what[0], "Working"), h.CYAN]
	if Arsenal.wait(b) <= 0:
		return [{"scan": "Ready to look", "fire_silo": "The missile is ready", "protect": "Ready to protect"}[what[0]], h.GREEN]
	return [{"scan": "Turning its dishes back", "fire_silo": "Building a missile", "protect": "Recharging"}[what[0]], h.CYAN]


static func _numbers(c, r: Rect2, b: Dictionary) -> void:
	var jobs: Dictionary = Rulebook.spec(b.kind).jobs
	if b.get("breaches", []):
		Hacks.intrusion(c, r, b)
	elif not Arsenal.deed(b).is_empty():
		Arsenal.gauge(c, r, b)
	elif jobs.has("intercept"):
		Arsenal.rounds(c, r, b)
	elif jobs.has("hack"):
		Hacks.training(c, r, b)
	elif jobs.has("research"):
		Lab.gauge(c, r, b)
	elif jobs.has("trade"):
		Freight.gauge(c, r, b)
	elif jobs.has("produce"):
		_queue(c, r, b)
	elif jobs.has("garrison"):
		_garrison(c, r, b)
	elif b.get("rounds") is int:
		Wing.tubes(c, r, b)
	elif jobs.has("truck") and not c.truck(b.id).is_empty():
		_haul(c, r, b, c.truck(b.id))
	else:
		var items := readings(c, b)
		if b.stats.has("blast_reach"):
			items.append(Arsenal.risk(c, b))
			c.zone(Rect2(r.position + Vector2(r.size.x * (1.0 - 1.0 / items.size()), 0), Vector2(r.size.x / items.size(), r.size.y)), "blast")
		Sidebar.gauges(c.h, r, items)


## Facts from the rules file, and the draw on the grid if they leave it out.
static func readings(c, b: Dictionary) -> Array:
	var h = c.h
	var list := []
	var facts := Rulebook.facts(b.kind, b.level, b)
	if not facts.any(func(fact): return fact.key == "power") and b.stats.power != 0:
		var next: Dictionary = Rulebook.structures.stats(b.kind, b.level+1) if b.level < Rulebook.LEVELS else b.stats
		facts.append({"name": "POWER", "key": "power", "value": Rulebook.reading("power", b.stats.power), "gain": Rulebook.gain("power", b.stats.power, next.power), "good": next.power <= b.stats.power})
	for fact in facts.slice(0, 4):
		var item := {"name": fact.name, "value": fact.value, "gain": fact.get("gain", "")}
		if fact.key == "power":
			item.tint = h.GREEN if b.stats.power < 0 else h.CYAN
		if not fact.get("good", true):
			item.gain_tint = h.MUTED
		list.append(item)
	return list


static func _queue(c, r: Rect2, b: Dictionary) -> void:
	var h = c.h
	h.well(r)
	var queue: Array = b.queue
	var slots := clampi(queue.size(), QUEUE, 6)
	var cell := Vector2(32, r.size.y-8)
	for i in slots:
		var box := Rect2(r.position + Vector2(4 + i * (cell.x+2), 4), cell)
		var filled := i < queue.size()
		var busy: bool = filled and i < b.progress.size()
		h.box(box, Color("2f383b") if filled else Color("181d1f"), h.CYAN if busy else Color("343b3e"), 2)
		if filled:
			Cards.portrait(h, box.grow(-2), queue[i])
			if busy:
				h.above.append(func(): if i < b.progress.size() and i < b.queue.size(): Cards.sweep(c.h, box.grow(-1), b.progress[i]))
	var x := r.position.x + 8 + slots * (cell.x+2)
	var room := r.end.x - x - 5
	if queue.is_empty():
		h.label("LINE IDLE", x, r.get_center().y-7, 14, h.WHITE, room, Sidebar.CENTER)
		h.label("Pick a ship" if b.has("dock") else ("Pick an aircraft" if b.has("pads") else "Pick a unit"), x, r.get_center().y+8, 12, h.MUTED, room, Sidebar.CENTER, h.BODY)
		return
	var extra := " +%d" % (queue.size() - slots) if queue.size() > slots else ""
	h.button("cancel_job", Rect2(x, r.position.y+4, room, r.size.y-8), "")
	var middle := r.get_center().y
	h.label("UNDO LAST" + extra, x, middle - (6 if r.size.y > 28 else 0), 13, h.WHITE, room, Sidebar.CENTER)
	if r.size.y > 28:
		h.above.append(func(): left(c, b, Rect2(x, middle+7, room, 0), 12))


## How long the first one in the line still takes, where it runs by itself.
static func left(c, b: Dictionary, r: Rect2, px: int) -> void:
	if not b.queue.is_empty():
		var rest: float = Rulebook.units.seconds(b.queue[0]) * (1.0 - (b.progress[0] if not b.progress.is_empty() else 0.0))
		c.h.label("%s left" % Rulebook.seconds(rest), r.position.x, r.position.y, px, c.h.CYAN, r.size.x, Sidebar.CENTER, c.h.BODY)


static func _garrison(c, r: Rect2, b: Dictionary) -> void:
	var h = c.h
	h.well(r)
	var slots: int = b.stats.get("slots", b.garrison.size())
	var w := minf(46, (r.size.x - 92) / maxi(1, slots))
	for i in slots:
		var box := Rect2(r.position + Vector2(4 + i * w, 4), Vector2(w-3, r.size.y-8))
		var unit: Dictionary = c.game.find(b.garrison[i]) if i < b.garrison.size() else {}
		h.box(box, Color("181d1f") if unit.is_empty() else Color("2f383b"), Color("343b3e") if unit.is_empty() else Color("5b6568"), 2)
		if unit.is_empty():
			Sidebar.person(h, box.get_center(), 0.7, Color("39444a"))
			continue
		Cards.portrait(h, box.grow_individual(-2,-1,-2,-4), unit.kind)
		var ratio: float = float(unit.hp) / unit.max_hp
		h.meter(Rect2(box.position.x+3, box.end.y-4, box.size.x-6, 2), ratio, h.GREEN if ratio > 0.5 else h.RED)
	var x := r.position.x + 6 + slots * w
	var room := r.end.x - x - 5
	h.label("%d/%d INSIDE" % [b.garrison.size(), slots], x, r.get_center().y - 7, 14, h.WHITE, room, Sidebar.CENTER)
	h.label("+%d range" % b.stats.get("bonus", 0), x, r.get_center().y + 8, 12, h.MUTED, room, Sidebar.CENTER, h.BODY)


static func _haul(c, r: Rect2, b: Dictionary, truck: Dictionary) -> void:
	var h = c.h
	var words: Dictionary = preload("res://client/ui/city_deck.gd").HARVESTER_STATES
	var state: String = c.truck_state(truck)
	var stuck := state in ["blocked", "idle", "paused"]
	var half := r.size.x * 0.5
	h.well(r)
	var x := r.position.x
	var y := r.get_center().y
	Sidebar.truck(h, Vector2(x+17, y-6), h.RED if stuck else h.WHITE)
	h.label(words.get(state, state.to_upper()), x+32, y-6.5, 14, h.RED if stuck else h.CYAN)
	h.label("%d%%" % roundi(truck.cargo * 100), x, y-6.5, 13, h.GOLD, half-7, Sidebar.RIGHT, Sidebar.figures())
	h.meter(Rect2(x+8, y+6, half-16, 3), truck.cargo, h.GOLD)
	h.line(Vector2(x+half, r.position.y+5), Vector2(x+half, r.end.y-5), Sidebar.HAIRLINE)
	var facts := Rulebook.facts(b.kind, b.level, b).slice(0, 2)
	for i in facts.size():
		var cell := Rect2(x + half + i * half * 0.5, r.position.y, half * 0.5, r.size.y)
		Sidebar.caption(h, facts[i].name, cell.position.x, y-7, h.MUTED, cell.size.x, Sidebar.CENTER, 11)
		var gain: String = facts[i].get("gain", "")
		var value: String = facts[i].value
		var w := Sidebar.span(value, 16, Sidebar.figures())
		var all := w + (Sidebar.span(gain, 12, Sidebar.figures()) + 3 if gain != "" else 0.0)
		var at := cell.get_center().x - all * 0.5
		h.label(value, at, y+6.5, 16, h.WHITE, -1, Sidebar.LEFT, Sidebar.figures())
		h.label(gain, at+w+3, y+7, 12, h.GREEN, -1, Sidebar.LEFT, Sidebar.figures())


# --- Commands --------------------------------------------------------------------

## What selling returns: three quarters of everything spent, scaled by health.
static func refund(b: Dictionary) -> int:
	var spent := 0
	for level in b.level:
		spent += Rulebook.structures.price(b.kind, level + 1)
	return floori(b.get("spent", spent) * 0.75 * b.hp / maxf(1, b.max_hp))


## Why the rules won't buy a building back now, or "". They only answer when asked to
## do it, so this has to say the same. A test compares both for every building.
static func unsellable(c, b: Dictionary) -> String:
	if b.has("pads") and c.army.any(func(u): return Wing.flies(u) and u.home == b.id and u.armor == "light"):
		return "Aircraft are on the pads"
	if b.raising or b.project or not b.queue.is_empty() or not b.garrison.is_empty():
		return "Cancel work and empty the building first"
	if b.working and b.stats.has("crew") and c.side.crew_total - b.stats.crew < c.side.crew_used:
		return "Provide housing for the displaced crew first"
	return ""


static func _commands(c, r: Rect2, b: Dictionary, m: Dictionary) -> void:
	var home: bool = b.id == c.side.hq
	var second := Rect2(r.position + Vector2(0, r.size.y + m.gap), r.size)
	var short: bool = m.short
	var wide := r.size.x if home and not short else roundf(r.size.x * (0.5 if short else 0.62))
	_raise(c, Rect2(r.position, Vector2(wide, r.size.y)), b)
	var jobs: Dictionary = Rulebook.spec(b.kind).jobs
	var extras := []
	if not home:
		extras.append(["switch", "SWITCH OFF" if b.on else "SWITCH ON"])
	extras.append(["repair", "REPAIRING" if b.mending or b.get("repair_requested", false) else "REPAIR"])
	if jobs.has("produce"):
		extras.append(["rally", "RALLY"])
	if jobs.has("garrison"):
		extras.append(["leave", "LEAVE"])
	var kept := "" if home else unsellable(c, b)
	var idle := func(key: String) -> bool:
		return key == "repair" and b.hp >= b.max_hp or key == "leave" and b.garrison.is_empty()
	if short:
		# Glyphs replace the words, and each keeps its hint.
		var x := r.position.x + wide + 4
		if not home:
			Bezel.command(c, "sell", Rect2(x, r.position.y, 54, r.size.y), "SELL", "", -1, false, kept != "")
			c.zone(Rect2(x, r.position.y, 54, r.size.y), "sell")
			x += 58
		var w := (r.end.x - x + 3) / extras.size() - 3
		for extra in extras:
			_glyph_button(c, extra[0], Rect2(x, r.position.y, w, r.size.y), b, idle.call(extra[0]))
			x += w + 3
		return
	if not home:
		var sell := Rect2(r.position.x + wide + 4, r.position.y, r.size.x - wide - 4, r.size.y)
		Bezel.command(c, "sell", sell, "SELL", "", refund(b) if kept == "" else -1, false, kept != "")
		c.zone(sell, "sell")
	var w := (second.size.x + 4) / extras.size() - 4
	for i in extras.size():
		var cell := Rect2(second.position.x + i * (w + 4), second.position.y, w, second.size.y)
		_word_button(c, extras[i][0], cell, extras[i][1], b, idle.call(extras[i][0]))


## Upgrade, or how far the upgrade has come and a way to call it off.
static func _raise(c, r: Rect2, b: Dictionary) -> void:
	var h = c.h
	if b.raising > 0:
		h.well(r)
		h.draw_rect(Rect2(r.position + Vector2(1,1), Vector2((r.size.x-2) * c.now(b), r.size.y-2)), Color("2c5a66"))
		h.draw_rect(Rect2(r.position.x+1, r.end.y-3, (r.size.x-2) * c.now(b), 2), h.CYAN)
		h.label("LEVEL %d" % b.raising, r.position.x+8, r.get_center().y-0.5, 14, h.WHITE)
		h.label("%d%%" % floori(c.now(b) * 100), r.position.x, r.get_center().y-0.5, 14, h.CYAN, r.size.x-27, Sidebar.RIGHT, Sidebar.figures())
		h.button("halt", Rect2(r.end.x-22, r.position.y+2, 20, r.size.y-4), "×", false, 16)
		return
	if b.level >= Rulebook.LEVELS:
		Bezel.command(c, "upgrade", r, "HIGHEST LEVEL", "", -1, false, true)
		return
	var lacks: Array = c.missing(b.kind)
	if lacks:
		# What it was built with has to stand for the next level as well.
		var text := "NEEDS " + Rulebook.short(lacks[0], r.size.x - 50, 14)
		Bezel.command(c, "upgrade", r, text, "", -1, false, true)
		c.zone(r, "upgrade")
		return
	var price: int = Rulebook.structures.price(b.kind, b.level+1)
	var demand: int = Rulebook.structures.stats(b.kind, b.level+1).power - b.stats.power
	Bezel.command(c, "upgrade", r, "UPGRADE", "U", price, c.side.credits >= price, false, demand)


static func _word_button(c, key: String, r: Rect2, text: String, b: Dictionary, idle: bool) -> void:
	var h = c.h
	h.button(key, r, "", false, 14, idle)
	var tint: Color = Color("7c8485") if idle else h.WHITE
	var w := Sidebar.span(text, 14) + 17
	var x := r.get_center().x - w * 0.5
	_glyph(h, key, Vector2(x+6, r.get_center().y-0.5), b, tint)
	h.label(text, x+17, r.get_center().y-0.5, 14, tint)


static func _glyph_button(c, key: String, r: Rect2, b: Dictionary, idle: bool) -> void:
	c.h.button(key, r, "", false, 14, idle)
	_glyph(c.h, key, r.get_center() - Vector2(0,0.5), b, c.h.WHITE if not idle else Color("7c8485"))


static func _glyph(h, key: String, at: Vector2, b: Dictionary, tint: Color) -> void:
	match key:
		"switch":
			var lit: Color = h.GREEN if b.on else h.RED
			h.draw_arc(at + Vector2(0,0.5), 5, -PI * 0.5 + 0.7, PI * 1.5 - 0.7, 16, lit, 1.7, true)
			h.line(at - Vector2(0,6), at, lit, 1.7)
		"repair":
			Stock.wrench(h, at, h.GREEN if b.mending else tint, 0.9)
		"rally":
			h.line(at + Vector2(-3,6), at - Vector2(3,6), tint, 1.6)
			h.poly([at - Vector2(3,6), at + Vector2(6,-3), at - Vector2(3,0)], h.GOLD if b.rally.x >= 0 else tint)
		"leave":
			h.draw_polyline([at + Vector2(0,-5.5), at + Vector2(-5.5,-5.5), at + Vector2(-5.5,5.5), at + Vector2(0,5.5)], tint, 1.5, true)
			h.line(at - Vector2(2,0), at + Vector2(6,0), tint, 1.5)
			h.draw_polyline([at + Vector2(3,-3), at + Vector2(6,0), at + Vector2(3,3)], tint, 1.5, true)


# --- Sites and crews -------------------------------------------------------------

static func _left(c, b: Dictionary) -> float:
	var rate: float = c.side.get("rate") if c.side.get("rate") else 1.0
	return Rulebook.structures.seconds(b.kind, maxi(1, b.raising)) * (1.0 - c.now(b)) / rate


## What a site without a crew waits for, in the words of the rules.
static func waiting(b: Dictionary) -> String:
	return b.why if b.why != "" else "Waiting for a construction crew"


static func _site(c, r: Rect2, b: Dictionary) -> void:
	var h = c.h
	var m := Bezel.measure(r)
	# Cancelling any of them stops the entire unfinished part of a wall or a line.
	var job := [b.id]
	if c.side.get("projects"):
		for line: Array in c.side.projects:
			if b.id in line:
				job = line
				break
	var back := 0
	var seconds := 0.0
	for id in job:
		var site: Dictionary = c.game.find(id)
		back += floori(Rulebook.structures.price(site.kind) * (1.0 - c.now(site)) + 1e-8)
		seconds += _left(c, site)
	var first: Dictionary = c.game.find(job.front())
	var idle: bool = not c.crewed(first)
	Bezel.heading(c, r, Rulebook.name(b.kind).to_upper(), h.CYAN, "SITE", h.CYAN, true)
	var x := r.position.x + SIDE
	var w := r.size.x - SIDE * 2
	var y := r.position.y + HEAD + 4
	if m.stage > 0:
		_stage(c, Rect2(x, y, w, m.stage), b)
		y += m.stage + 6
	y = _health(c, Rect2(x, y, w, 20), b, [waiting(first) if idle else "One crew at work", h.GOLD if idle else h.CYAN])
	var bar := Rect2(x, y, w, m.gauge)
	h.well(bar)
	h.gradient(Rect2(bar.position + Vector2(1,1), Vector2((w-2) * c.now(b), bar.size.y-2)), Color("3b7583"), Color("204048"))
	for i in range(1, 12):
		h.draw_rect(Rect2(bar.position.x + i * w / 12, bar.position.y+1, 1, bar.size.y-2), Color(0,0,0,0.25))
	h.label("%d%%" % floori(c.now(b) * 100), x+10, bar.get_center().y-0.5, 22, h.WHITE, -1, Sidebar.LEFT, Sidebar.figures())
	var note := "%s left" % Rulebook.seconds(seconds)
	if job.size() > 1:
		note = "%s for the line" % Rulebook.seconds(seconds)
	h.label(note, x, bar.get_center().y-0.5, 14, h.WHITE, w-10, Sidebar.RIGHT, h.BODY)
	y += m.gauge + m.gap + 2
	var label := "CANCEL SITE"
	if job.size() > 1:
		label = "CANCEL %d %s" % [job.size(), "SECTIONS" if b.kind == "wall" else "SITES"]
	Bezel.command(c, "halt", Rect2(x, y, w, m.row), label, "", back, false)
	if m.short:
		return
	y += m.row + m.gap
	h.label("Cancelling returns the part that isn’t built", x, y + m.row * 0.5, 13, h.MUTED, w, Sidebar.CENTER, h.BODY)


## The idle panel. Each crew is a row with its job, or an invitation.
static func _crews(c, r: Rect2) -> void:
	var h = c.h
	var side = c.side
	var busy: Array = c.raising
	Bezel.heading(c, r, "CONSTRUCTION", h.GOLD, "%d OF %d CREWS BUSY" % [side.builders_used, side.builders_total], h.GOLD if side.builders_used > 0 else h.MUTED, false, false)
	var top := r.position.y + HEAD + 4
	var room := r.end.y - top - 4
	var rows := clampi(floori(room / 32.0), 2, 6)
	if busy.size() > rows:
		rows = mini(busy.size(), floori(room / 24.0))
	rows = maxi(rows, mini(3, side.builders_total))
	var step := minf(room / rows, 42)
	var spare := Rect2(r.position.x + 5, top + maxi(3, mini(rows, busy.size())) * step, r.size.x - 10, 0)
	spare.size.y = r.end.y - 6 - spare.position.y
	if spare.size.y > 50:
		Sidebar.vented(h, spare, -6)
	for i in rows:
		var row := Rect2(r.position.x + 5, top + i * step, r.size.x - 10, step - 3)
		if i < busy.size():
			if i == rows - 1 and busy.size() > rows:
				_bare(h, row, "And %d more" % (busy.size() - i), h.GOLD)
				break
			_job(c, row, busy[i])
		elif i < side.builders_total:
			_bare(h, row, "Crew free. Pick a building above.", Color("c4caca"))
		elif i < 3:
			var source := Rulebook.priced().filter(func(kind): return Rulebook.spec(kind).jobs.has("builders"))
			var text := "No other crews"
			if not source.is_empty():
				# The headquarters brings the first crew, and each Yard one more.
				text = "Another crew needs an %s" % Rulebook.name(source[0])
				if i == 2:
					text = ("A third crew needs two %ss" if side.builders_total < 2 else "A third crew needs a second %s") % Rulebook.spec(source[0]).get("short", Rulebook.name(source[0]))
			_bare(h, row, text, Sidebar.QUIET)


static func _bare(h, r: Rect2, text: String, tint: Color) -> void:
	h.box(r, Color("161b1d"), Color("2b3437"), 3)
	Stock.wrench(h, Vector2(r.position.x+17, r.get_center().y), Color(tint, 0.7), 1.1)
	h.label(Sidebar.cut(text, r.size.x-42, 13, h.BODY), r.position.x+34, r.get_center().y-0.5, 13, tint, -1, Sidebar.LEFT, h.BODY)


static func _job(c, r: Rect2, b: Dictionary) -> void:
	var h = c.h
	var hover: bool = r.has_point(h.pointer)
	var waits: bool = not c.crewed(b)
	h.box(r, Color("2c3437") if hover else Color("1b2124"), Color("b9c0c0") if hover else Color("343d40"), 3)
	h.draw_rect(Rect2(r.position + Vector2(1,1), Vector2((r.size.x-2) * c.now(b), r.size.y-2)), Color(0.29, 0.56, 0.63, 0.28))
	h.draw_rect(Rect2(r.position.x+1, r.end.y-3, (r.size.x-2) * c.now(b), 2), h.GOLD if waits else h.CYAN)
	var bay := Rect2(r.position + Vector2(3,1), Vector2(36, r.size.y-4))
	Cards.structure(h, bay, b.kind)
	var right := r.end.x - 8
	var text := "%d%%" % floori(c.now(b) * 100)
	if r.size.y < 27:
		# A short row keeps the name and how far it is. Waiting turns it gold.
		h.label(text, r.position.x, r.get_center().y-0.5, 14, h.GOLD if waits else h.WHITE, r.size.x-8, Sidebar.RIGHT, Sidebar.figures())
		var w := Sidebar.title(h, Rulebook.name(b.kind).to_upper(), bay.end.x+7, r.get_center().y-0.5, right-bay.end.x-48, h.WHITE, 14, 12)
		if b.raising > 1:
			h.label("LV %d" % b.raising, bay.end.x+13+w, r.get_center().y-0.5, 12, h.CYAN)
		elif waits:
			h.label("WAITS", bay.end.x+13+w, r.get_center().y-0.5, 12, h.GOLD)
		h.area(r, "site/%d" % b.id)
		return
	# The line under a low row would run through the tails of the letters.
	var middle := r.get_center().y - (1.5 if r.size.y < 31 else 0.0)
	h.label(text, r.position.x, middle-7, 14, h.WHITE, r.size.x-8, Sidebar.RIGHT, Sidebar.figures())
	h.label(Rulebook.seconds(_left(c, b)), r.position.x, middle+6.5, 12, h.MUTED, r.size.x-8, Sidebar.RIGHT, h.BODY)
	var x := bay.end.x + 7
	Sidebar.title(h, Rulebook.name(b.kind).to_upper(), x, middle-7, right-x-40, h.WHITE, 15, 12)
	var note: String = waiting(b) if waits else ("New building" if b.raising == 1 else "Upgrade to level %d" % b.raising)
	h.label(Sidebar.cut(note, right-x-40, 12, h.BODY), x, middle+6.5, 12, h.GOLD if waits else h.MUTED, -1, Sidebar.LEFT, h.BODY)
	h.area(r, "site/%d" % b.id)


# --- Other selections ------------------------------------------------------------

## An order that waits for a click on the battlefield.
static func _mode(c, r: Rect2, title: String, accent: Color, ask: String, note: String) -> void:
	var h = c.h
	Bezel.heading(c, r, title, accent, "CHOOSE", accent)
	_asking(h, r, ask, note, h.MUTED, "ESC CANCELS")


## One thing to click, what it does, and the way out if there is room to say so.
static func _asking(h, r: Rect2, ask: String, note: String, tint: Color, way_out: String) -> void:
	var middle := r.position.y + HEAD + (r.size.y - HEAD) * 0.5
	h.label(ask, r.position.x, middle - 22, h.fitted(ask, r.size.x-20, 19, 13), h.WHITE, r.size.x, Sidebar.CENTER)
	h.paragraph(note, r.position.x+12, middle-8, r.size.x-24, 2, tint, 14 if r.size.y > 120 else 13, Sidebar.CENTER)
	if r.size.y > 120:
		h.label(way_out, r.position.x, r.end.y-12, 12, Sidebar.QUIET, r.size.x, Sidebar.CENTER)


## Scan, missile and shield wait for a place. A missile asks twice: the first click
## only pins the place, and then the panel says what the next one does.
static func _strategic(c, r: Rect2, aim: String) -> void:
	var h = c.h
	var b: Dictionary = c.building()
	var stats: Dictionary = b.get("stats", {})
	match aim:
		"scan":
			var all: bool = stats.get("all", false)
			_mode(c, r, "SCAN", h.CYAN, "Click any place on the map", ("The whole map for %s, wherever you click." if all else "You see all around it for %s. Veil Towers still hide what they cover.") % Rulebook.seconds(stats.get("lasts", 0)))
		"protect":
			_mode(c, r, "PROTECT", Arsenal.VIOLET, "Click a place you can see", "Nothing of yours inside takes damage for %s, not even from a missile." % Rulebook.seconds(stats.get("lasts", 0)))
		_:
			if view_zero(c) == c.NOWHERE:
				_mode(c, r, "LAUNCH", h.RED, "Click where it should land", "%s damage in the middle, %s at its edge. It takes 12 seconds to get there." % [Sidebar.grouped(stats.get("damage", 0)), Sidebar.grouped(stats.get("edge", 0))])
				return
			var own := _under_zero(c)
			Bezel.heading(c, r, "LAUNCH", h.RED, "AIMED", h.RED)
			var where := Arsenal.whereabouts(c, view_zero(c))
			_asking(h, r, "Click it again to launch", Arsenal.loss(c, own, "It hits your") if own else "%s. Click elsewhere to move the mark." % where, h.RED if own else h.MUTED, "ESC KEEPS THE MISSILE")


static func view_zero(c) -> Vector2:
	return c.h.view.get("zero", c.NOWHERE) if c.h.view.get("zero") != null else c.NOWHERE


## The player's own buildings where the missile would land.
static func _under_zero(c) -> Array:
	var b: Dictionary = c.building()
	if c.h.view.get("aim", "") != "fire_silo" or view_zero(c) == c.NOWHERE or b.is_empty():
		return []
	return c.side.caught(view_zero(c), b.stats.get("reach", 0))


## What a Reactor would take with it from where the pointer is, or [].
static func _near_blast(c, kind: String) -> Array:
	var reach: float = Rulebook.structures.stats(kind, 1).get("blast_reach", 0) if kind != "" else 0.0
	var at: Vector2 = c.h.view.get("pointer", c.NOWHERE)
	return c.side.caught(at, reach) if reach > 0 and Terrain.inside(at) else []


## An operation that waits for its target: what to click, what it will do there,
## and how long there is. What stops it over this building comes first.
static func _break_in(c, r: Rect2, order: Dictionary) -> void:
	var h = c.h
	var rules: Dictionary = Rulebook.Operations.spec(order.op)
	Bezel.heading(c, r, rules.name.to_upper(), h.CYAN, Hacks.callsign(c, order.hacker), h.CYAN)
	var ask := "Click a building you have scouted" if rules.on.is_empty() else "Click %s" % Hacks.article(Rulebook.prey(order.op))
	var issue: String = h.view.get("site_issue", "")
	var note := issue
	if issue == "":
		note = "%s. At least %s to break in, then up to %s inside." % [Hacks.effect(order.op), Rulebook.seconds(rules.break_in), Rulebook.seconds(Hacks.safe(c, order.op))]
	_asking(h, r, ask, note, h.RED if issue != "" else h.MUTED, "ESC CANCELS")


static func _blueprint(c, r: Rect2, kind: String) -> void:
	var h = c.h
	var m := Bezel.measure(r)
	var rules := Rulebook.spec(kind)
	Bezel.heading(c, r, Rulebook.name(kind).to_upper(), h.GOLD, "PLACING", h.GOLD)
	var x := r.position.x + SIDE
	var w := r.size.x - SIDE * 2
	var y := r.position.y + HEAD + 5
	if m.stage > 0:
		_stage(c, Rect2(x, y, w, m.stage), {"kind": kind, "level": 1, "owner": ""})
		y += m.stage + 6
	var strained: bool = rules.power > 0 and c.side.demand + rules.power > c.side.supply
	var items := [{"name": "COST", "value": Sidebar.grouped(rules.price), "tint": h.GOLD if c.side.credits >= rules.price else h.RED}]
	if rules.power != 0:
		items.append({"name": "POWER", "value": Rulebook.reading("power", rules.power), "tint": h.RED if strained else (h.GREEN if rules.power < 0 else h.CYAN)})
	items.append({"name": "TIME", "value": Rulebook.seconds(Rulebook.structures.seconds(kind))})
	for fact in Rulebook.facts(kind):
		if fact.key != "power" and items.size() < 4:
			items.append({"name": fact.name, "value": fact.value})
	Sidebar.gauges(h, Rect2(x, y, w, 36), items)
	y += 44
	var issue: String = h.view.get("site_issue", "")
	if issue == "" and not h.view.valid:
		var missing: Array = c.missing(kind)
		if missing:
			issue = "Requires " + Rulebook.name(missing[0])
		elif c.side.builders_used >= c.side.builders_total:
			issue = "All construction crews are busy"
		elif c.side.credits < rules.price:
			issue = "Insufficient credits"
	# Before anything is refused, the panel says where it belongs.
	var site: Array = SITES.get(rules.get("site", ""), [])
	var hint := "Drag along the line you want closed" if rules.jobs.has("wall") else "Click to place. Hold Shift for more."
	var more := ""
	var keys := "ESC CANCELS"
	if Builders.turns(kind):
		hint = "Click to place. Hold and drag to turn it."
		more = "Hold Shift for more, and drag for a line." if Builders.lines_up(kind) else "Hold Shift for more."
		keys = "[  ]  TURN IT    •    ESC CANCELS"
	if issue != "":
		h.label(Sidebar.cut(issue, w, 15, h.BODY), x, y+5, 15, h.RED, w, Sidebar.CENTER, h.BODY)
	elif _near_blast(c, kind):
		# It may be built there. But when it falls, this goes with it.
		var near := _near_blast(c, kind)
		var hq: bool = c.side.hq in near
		h.label("The HQ stands inside its blast" if hq else "Its blast reaches %d of your buildings" % near.size(), x, y+5, 15, h.RED if hq else h.GOLD, w, Sidebar.CENTER, h.BODY)
	elif site and not h.view.valid:
		h.label(site[0], x, y+5, 15, h.WHITE, w, Sidebar.CENTER, h.BODY)
	elif strained:
		h.label("Short of power. Something will go dark.", x, y+5, 14, h.GOLD, w, Sidebar.CENTER, h.BODY)
	elif m.stage == 0 and more == "":
		h.label(Sidebar.cut(rules.text, w, 14, h.BODY), x, y+5, 14, h.WHITE, w, Sidebar.CENTER, h.BODY)
	elif m.stage == 0:
		# The card has said what it does. Here is what to do with it.
		h.label(hint, x, y+5, 14, h.WHITE, w, Sidebar.CENTER, h.BODY)
		hint = more
		more = ""
	else:
		h.label("Ready to build", x, y+5, 14, h.GREEN, w, Sidebar.CENTER, h.BODY)
	if m.short:
		return
	if site and not h.view.valid:
		more = site[1]
		if rules.site == "deposit":
			var known := _berths(c, kind)
			more = "Scout the sea to find one" if known == 0 else "%d free deposit%s in sight so far" % [known, "" if known == 1 else "s"]
		hint = more if issue in ["", site[0]] else site[0]
		more = ""
	# The second line only where it has room above the keys.
	var room: bool = more != "" and y + 52 < r.end.y - 18
	h.label(hint, x, y + (25 if room else 27), 13, h.MUTED, w, Sidebar.CENTER, h.BODY)
	if room:
		h.label(more, x, y+41, 13, h.MUTED, w, Sidebar.CENTER, h.BODY)
	h.label(keys, x, r.end.y-12, 12, Sidebar.QUIET, w, Sidebar.CENTER)


## Free deposits that the player knows of, for whatever stands on one.
static func _berths(c, kind: String) -> int:
	return c.side.offshore_deposits().size() if Rulebook.spec(kind).get("site") == "deposit" else -1


static func _plan(c, r: Rect2) -> void:
	var h = c.h
	var brief: Dictionary = c.brief()
	Bezel.heading(c, r, "BUILD PLAN", h.CYAN, "%d MARKED" % brief.get("plans", 0), h.CYAN)
	var ask: String = "Mark a site for %s" % Rulebook.name(h.view.placing) if h.view.placing != "" else "Pick a card, then mark its site"
	var issue: String = h.view.get("site_issue", "")
	var note := issue if issue != "" else "Standing orders build marked sites when they can pay. Click a mark to remove it."
	_asking(h, r, ask, note, h.RED if issue != "" else h.MUTED, "ESC CLOSES")


static func _enemy(c, r: Rect2, b: Dictionary) -> void:
	var h = c.h
	var m := Bezel.measure(r)
	var live: bool = c.shows(b)
	Bezel.heading(c, r, Rulebook.name(b.kind).to_upper(), h.RED, "LV %d" % b.level, h.RED, true)
	var x := r.position.x + SIDE
	var w := r.size.x - SIDE * 2
	var y := r.position.y + HEAD + 4
	if m.stage > 0:
		_stage(c, Rect2(x, y, w, m.stage), b)
		y += m.stage + 6
	y = _health(c, Rect2(x, y, w, 20), b, ["In sight" if live else "As last seen", h.RED if live else Sidebar.QUIET])
	Sidebar.gauges(h, Rect2(x, y, w, m.gauge), readings(c, b).map(func(item): return {"name": item.name, "value": item.value}))
	if Wing.based(c):
		_jet_target(c, Rect2(x, maxf(y + m.gauge + m.gap + 2, r.end.y - 5 - m.row), w, m.row), b)
		if not m.short:
			h.label("Select units and right-click to attack", x, (y + m.gauge + r.end.y - 5 - m.row) * 0.5, 13, h.MUTED, w, Sidebar.CENTER, h.BODY)
	elif not m.short:
		y += m.gauge + 12
		h.label(c.game.rival.name.to_upper(), x, y, 15, h.RED, w, Sidebar.CENTER)
		h.label("Select units and right-click to attack", x, y+18, 13, h.MUTED, w, Sidebar.CENTER, h.BODY)


## Free jets take the marked buildings in turn. One press marks it, another takes
## the mark off.
static func _jet_target(c, r: Rect2, b: Dictionary) -> void:
	var h = c.h
	var turn: int = c.side.orders.marks.find(b.id)
	h.button("auto/mark/%d" % b.id, r, "")
	if turn >= 0:
		h.draw_rect(r.grow(-1), h.GOLD, false, 1.5)
	Wing.jet(h, Vector2(r.position.x + 17, r.get_center().y), h.GOLD if turn >= 0 else h.WHITE, 0.75)
	h.label("MARKED FOR JETS" if turn >= 0 else "MARK FOR JETS", r.position.x + 33, r.get_center().y - 0.5, 14, h.GOLD if turn >= 0 else h.WHITE)
	if turn >= 0:
		h.label("NEXT" if turn == 0 else "%d BEFORE IT" % turn, r.position.x, r.get_center().y - 0.5, 13, h.MUTED, r.size.x - 9, Sidebar.RIGHT)


static func _group(c, r: Rect2) -> void:
	var h = c.h
	var m := Bezel.measure(r)
	var mine: Array = c.picked.filter(func(b): return b.owner == c.side.id)
	Bezel.heading(c, r, "%d BUILDINGS" % mine.size(), h.GOLD)
	var tally := {}
	for b in mine:
		tally[b.kind] = tally.get(b.kind, 0) + 1
	var x := r.position.x + SIDE
	var w := r.size.x - SIDE * 2
	var bottom: float = r.end.y - 5 - (m.row if m.short else m.row * 2 + m.gap)
	var top := r.position.y + HEAD + 4
	Bezel.kinds(c, Rect2(x, top, w, bottom - top - 5), tally, {}, Cards.structure)
	var able := mine.filter(func(b): return b.ready and b.raising == 0 and b.level < Rulebook.LEVELS and c.missing(b.kind).is_empty())
	var cost := 0
	var demand := 0
	for b in able:
		cost += Rulebook.structures.price(b.kind, b.level+1)
		demand += Rulebook.structures.stats(b.kind, b.level+1).power - b.stats.power
	var row := Rect2(x, bottom, w, m.row)
	if able.is_empty():
		var busy := mine.any(func(b): return not b.ready or b.raising)
		var held := mine.filter(func(b): return b.level < Rulebook.LEVELS and not c.missing(b.kind).is_empty())
		var why := "WORK IN PROGRESS" if busy else "ALL AT THE HIGHEST LEVEL"
		if not busy and not held.is_empty():
			why = "NEEDS " + Rulebook.short(c.missing(held[0].kind)[0], w - 60, 14)
		Bezel.command(c, "upgrade", row, why, "", -1, false, true)
	else:
		Bezel.command(c, "upgrade", row, "UPGRADE %d" % able.size() if able.size() == mine.size() else "UPGRADE %d OF %d" % [able.size(), mine.size()], "U", cost, c.side.credits >= cost, false, demand)
	if not m.short:
		var hurt := mine.filter(func(b): return b.ready and b.hp < b.max_hp).size()
		var incomplete := mine.any(func(b): return not b.ready)
		var can_switch := mine.any(func(b): return b.ready and b.id != c.side.hq)
		var half := (w - 4) * 0.5
		_word_button(c, "repair", Rect2(x, bottom + m.row + m.gap, half, m.row), "REPAIR %d" % hurt if hurt > 0 else ("NO REPAIRS" if incomplete else "ALL INTACT"), mine[0].merged({"mending": false}, true), hurt == 0)
		_word_button(c, "switch", Rect2(x + half + 4, bottom + m.row + m.gap, half, m.row), "SWITCH", mine[0], not can_switch)
