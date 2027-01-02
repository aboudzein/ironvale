extends RefCounted
## Hints beside the console. Cards and units read theirs from the rules files,
## so a new building explains itself without a line of text here.
const Sidebar = preload("res://client/ui/sidebar.gd")
const Terrain = preload("res://game/terrain.gd")
const Rulebook = preload("res://client/skirmish/console/rulebook.gd")
const Cards = preload("res://client/skirmish/console/cards.gd")
const Selection = preload("res://client/skirmish/console/selection.gd")
const Squad = preload("res://client/skirmish/console/squad.gd")
const Keys = preload("res://client/skirmish/console/keys.gd")
const Hacks = preload("res://client/skirmish/console/hacks.gd")
const Freight = preload("res://client/skirmish/console/freight.gd")
const Wing = preload("res://client/skirmish/console/wing.gd")
const Fleet = preload("res://client/skirmish/console/fleet.gd")
const Arsenal = preload("res://client/skirmish/console/arsenal.gd")
const Doom = preload("res://client/skirmish/console/doom.gd")
const Layers = preload("res://client/skirmish/console/layers.gd")
const Signs = preload("res://client/skirmish/console/signs.gd")
const WIDTH := 356.0
const PAD := 16.0
## Right of the buttons that belong to an alert.
const BESIDE := 422.0
const ORDERS := {
	"hold": "Stay put and fire at anything in range.",
	"guard": "Pick a place. The units go there, fight whatever they meet and hold it.",
	"enter": "Pick a Bunker with room. Only squads can go inside.",
	"mend": "Pick a damaged building or unit. Engineers repair it on the spot.",
	"capture": "Pick an enemy building below a quarter of its health.",
	"patrol": "Pick two places. They go back and forth between them and fight whatever they meet.",
	"unload": "Put everyone ashore at once. The craft has to lie at a beach. Right-click a beach to send it there first.",
	"land": "Fly home and stay on the pad until the next order.",
	"protect": "A ready Bastion Projector puts its shield over them at once, and it moves with them.",
	"mark": "Pick scouted enemy buildings. With automation on, spare jets bomb them in pairs. Click a marked one to remove it.",
}
const SIGHTS := {
	"ground": "Hits {land}, but no aircraft", "air": "Hits aircraft only", "ground air": "Hits {land} first, then aircraft",
	"air ground": "Hits aircraft first, then {land}", "hull": "Hits ships and rigs only",
}
const LINES := {
	"economy": "Ledger with income, trucks, power by group, crew and losses",
	"home": "Center on the headquarters and reset the view    Home",
	"in": "Zoom in    +", "out": "Zoom out    −", "speed": "Change game speed    F", "mute": "Toggle sound    M",
	"help": "Field manual    H", "pause": "Pause    P", "extensions": "Manage extensions    E",
	"survey": "Start a new game    N", "cancel": "Clear the selection    Esc",
	"lookouts": "Lookouts you hold. Send Vanguard to a gold flag for permanent sight.",
	"army": "Select every unit    G", "city": "Power, money, crew, repairs and freight    Shift 1", "military": "Everything that trains units, radar, hackers and research",
	"defense": "Guns by what they hit, and everything that protects", "cancel_job": "Cancel the last order and get everything back",
	"switch": "Switch it off to save power. Production and orders wait.",
	"rally": "Pick the place new units go to when they are ready",
	"leave": "Send everyone inside back out",
	"halt": "Call off the work and get back the part that isn’t built",
	"abandon": "Stop the project and get back the part that isn’t done",
	"unhack": "Leave now. Nobody finds out, and the trace fades.",
	"dismiss": "Send this hacker away. The crew is free again, the credits are not.",
	"pads": "An aircraft keeps its pad while it is away. Upgrades and more Airfields add pads.",
	"rounds": "One missile for each tube. All of them are replaced once the last has gone.",
}

const GROUPS := {
	"city": "Every building of the city", "train": "Buildings that train units", "support": "Radar, hackers, research and strategic weapons", "ground": "Guns that hit whatever is on the ground",
	"air": "Guns that hit aircraft", "sea": "Guns that hit ships", "protect": "Shields, bunkers, walls and everything else that protects",
}


static func draw(c) -> void:
	var h = c.h
	var key: String = c.zone_at(h.pointer)
	if key == "":
		key = h.hit(h.pointer)
	if key == "" or key == "block" or key == "minimap":
		return
	var parts := key.split("/")
	match parts[0]:
		"build": _building(c, parts[1])
		"train": _unit(c, parts[1])
		"producer": _producer(c, parts[1])
		"site", "alert":
			_line(h, "Go there" + ("    Backspace for the newest" if parts[0] == "alert" else ""), parts[0] == "alert")
		"recruit": _hire(c)
		"hacker": _hacker(c, parts[1].to_int())
		"op": _operation(c, parts[1])
		"project": _project(c, parts[1])
		"trade": _trade(c, parts[1])
		"unhack", "dismiss": _line(h, LINES[parts[0]], h.pointer.x < h.size.x - h.WIDTH)
		"shut": _line(h, "Without power there is nothing to hack. They are out at once.", true, BESIDE)
		"wake": _line(h, "Give it power again", true, BESIDE)
		"defend":
			var why: String = c.defenseless()
			_line(h, why if why != "" else "Break-ins take twice as long, and intruders are found twice as fast", true, BESIDE)
		"pack": _line(h, "Comes with the pack “%s”" % Rulebook.pack(parts[1]))
		"deed": _deed(c, parts[1])
		"blast": _blast(c)
		"intercept": _rounds(c)
		"ration": _ration(c)
		"countdown": _countdown(c, parts[1].to_int())
		"shelter": _line(h, "Put your shield over this place now. Whatever you hold stays in hand.", true)
		"incoming_missile": _line(h, "Go to where it lands", true)
		"incoming": _line(h, "Go to where they will strike", true)
		"aims": _line(h, SIGHTS.get(" ".join(Rulebook.aims(parts[1])), "").format({"land": "land and sea" if Rulebook.coastal() else "the ground"}))
		"pad": _pad(c, parts[1].to_int())
		"berth": _berth(c, parts[1].to_int())
		"auto": _line(h, "With automation on, spare jets bomb marked buildings in pairs")
		"rebuild": _line(h, "Rebuild it on the same spot with an Engineering Yard crew", true)
		"page": _line(h, "Page %s of %s" % [parts[2], parts[1].capitalize()])
		"group": _line(h, "%s    Shift %d" % [GROUPS[parts[1]], range(9).find_custom(func(slot): return c.group_key(slot) == key) + 1])
		"upgrade": _upgrade(c)
		"refit": _refit(c)
		"sell": _sell(c)
		"repair": _repair(c)
		"inspect": _line(h, "Return to your previous view    I" if h.camera.inspecting else "Look at it up close    I")
		"tank": _vanguard(c)
		"directives": _orders_strip(c)
		"grid", "crew", "builders", "base", "primary", "rival": _reading(c, parts[0])
		_:
			if key == "enter" and Rulebook.coastal():
				card(h, "ENTER    /    J", [["text", "Pick a Bunker with room, or a Landing Craft. Only squads can go into a Bunker. A craft carries vehicles as well."]])
			elif key == "unload" and not c.squad().all(Fleet.sails):
				card(h, Squad.WORDS[key], [["text", ORDERS[key]]])
			elif ORDERS.has(key):
				card(h, Squad.WORDS[key] + "    /    " + Keys.SPOKEN.get(Keys.LETTERS[key], Keys.LETTERS[key]), [["text", ORDERS[key]]])
			elif LINES.has(key):
				_line(h, LINES[key])


# --- Blocks ----------------------------------------------------------------------

static func _lines(h, text: String, px: int, w: float) -> float:
	return h.BODY.get_multiline_string_size(text, Sidebar.LEFT, w, px).y


## A card grows with its blocks. Measuring and drawing share one list, so the
## frame always ends where the text does.
static func card(h, title: String, blocks: Array, tag := "", tint := Color.TRANSPARENT, before := -1.0) -> void:
	var inner := WIDTH - PAD * 2
	var total := 40.0
	for block in blocks:
		total += _height(h, block, inner)
	total += 10
	var x: float = h.size.x - h.WIDTH - 14 - WIDTH
	if before >= 0:
		x = before - WIDTH
	elif h.pointer.x < x:
		x = h.pointer.x + 24
	var r := Rect2(x, clampf(h.pointer.y - 60, 14, maxf(14, h.size.y - total - 14)), WIDTH, total)
	h.box(r, Color("14181af8"), Color("626b6e"), 3, 8)
	h.gradient(Rect2(r.position + Vector2.ONE, Vector2(WIDTH-2, 33)), Color("3a4246"), Color("262c2f"))
	h.brushed(Rect2(r.position + Vector2.ONE, Vector2(WIDTH-2, 33)))
	h.draw_rect(Rect2(r.position + Vector2(1,34), Vector2(WIDTH-2, 1)), Color("07090a"))
	var room := inner
	if tag != "":
		var w := Sidebar.span(tag, 14)
		h.label(tag, x+PAD, r.position.y+18, 14, tint, inner, Sidebar.RIGHT)
		room -= w + 12
	Sidebar.title(h, title, x+PAD, r.position.y+18, room, h.GOLD, 20, 14)
	var y := r.position.y + 42
	for block in blocks:
		_block(h, block, x+PAD, y, inner)
		y += _height(h, block, inner)


static func _height(h, block: Array, w: float) -> float:
	match block[0]:
		"text", "note": return _lines(h, block[1], 15, w) + 7
		"row", "signs": return 22.0
		"rule": return 9.0
		"level": return maxf(20.0, _lines(h, block[2], 14, w-92) + 4)
	return 0.0


static func _block(h, block: Array, x: float, y: float, w: float) -> void:
	match block[0]:
		"text": h.paragraph(block[1], x, y, w, -1, h.WHITE, 15)
		"note": h.paragraph(block[1], x, y, w, -1, block[2], 15)
		"rule": h.draw_rect(Rect2(x, y+2, w, 1), Color("3a4346"))
		"row": _pairs(h, block[1], x, y + 9, w)
		"signs": _signs(h, block[1], x, y)
		"level":
			h.label(block[1], x, y+8, 14, h.MUTED if block.size() < 5 else block[4])
			h.paragraph(block[2], x+38, y, w-92, -1, h.WHITE, 14)
			h.label(block[3], x, y+8, 14, h.GOLD if block.size() < 5 else block[4], w, Sidebar.RIGHT, Sidebar.figures())


## Small captions with their values, set one after the other.
static func _pairs(h, items: Array, x: float, y: float, w: float) -> void:
	var at := x
	for item in items:
		var name_w := Sidebar.span(item[0], 12, Sidebar._spaced())
		var value_w := Sidebar.span(item[1], 16, Sidebar.figures())
		if at + name_w + value_w + 5 > x + w + 1:
			return
		if item[0] != "":
			Sidebar.caption(h, item[0], at, y, h.MUTED, -1, Sidebar.LEFT, 12)
			at += name_w + 5
		h.label(item[1], at, y-0.5, 16, item[2], -1, Sidebar.LEFT, Sidebar.figures())
		at += value_w + 15


static func _line(h, text: String, left := false, clear := 0.0) -> void:
	var w := Sidebar.span(text, 15, h.BODY) + 28
	var y := clampf(h.pointer.y, 28, h.size.y-28)
	var x: float = h.size.x - h.WIDTH - 14 - w
	if left:
		x = maxf(h.pointer.x + 22, clear)
		y = clampf(h.pointer.y + (34 if clear == 0 else 0), 28, h.size.y-28)
	h.box(Rect2(x, y-18, w, 36), Color("14181af5"), Color("626b6e"), 3, 6)
	h.label(text, x+14, y, 15, h.WHITE, -1, Sidebar.LEFT, h.BODY)


# --- Buildings and units ---------------------------------------------------------

static func _building(c, kind: String) -> void:
	var h = c.h
	var rules := Rulebook.spec(kind)
	if rules.is_empty():
		return
	var now := Cards.state(c, kind)
	var supply: bool = rules.power < 0
	var stats: Dictionary = Rulebook.structures.stats(kind, 1)
	var rows := [
		["COST", Sidebar.grouped(rules.price), h.GOLD if now.funded else h.RED],
		["BUILDS IN", Rulebook.seconds(Rulebook.structures.seconds(kind)), h.WHITE],
	]
	# To draw nothing is worth as much as to supply some, so it is said as well.
	var free: bool = rules.power == 0
	rows.append(["POWER", "NONE" if free else Rulebook.reading("power", rules.power), h.GREEN if supply or free else (h.CYAN if now.powered else h.RED)])
	var blocks := [["row", rows], ["text", rules.text]]
	var facts := Rulebook.facts(kind).filter(func(fact): return fact.key != "power")
	if not facts.is_empty():
		blocks.append(["row", facts.map(func(fact): return [fact.name, fact.value, h.WHITE])])
	_aims(h, kind, blocks)
	if stats.has("blast_reach"):
		blocks.append(["note", "Whatever stands within %d is hit, yours too, half as hard at the edge. Selling it is safe." % stats.blast_reach, h.RED])
	if rules.jobs.has("shield"):
		blocks.append(["note", "It can’t hold a missile from a Silo or the blast of a Reactor. Only a Bastion Projector can.", h.MUTED])
	blocks.append(["rule"])
	for level in Rulebook.LEVELS:
		var price := "" if level == 0 else Sidebar.grouped(Rulebook.structures.price(kind, level+1))
		blocks.append(["level", "LV %d" % (level+1), str(rules.adds[level]), price])
	if not rules.needs.is_empty() or Selection.SITES.has(rules.get("site", "")):
		blocks.append(["rule"])
		if Selection.SITES.has(rules.get("site", "")):
			blocks.append(["level", "SITE", _place(rules.site), "", h.CYAN])
		for need in rules.needs:
			var have: bool = need not in now.missing
			blocks.append(["level", "NEEDS", Rulebook.name(need), "READY" if have else "MISSING", h.GREEN if have else h.RED])
	if Rulebook.pack(kind) != "":
		blocks.append(["rule"])
		blocks.append(["level", "PACK", Rulebook.pack(kind), "", Cards.PACK])
	var trouble := ""
	if not now.locked and rules.get("site") == "deposit" and c.side.offshore_deposits().is_empty():
		trouble = "No free deposit in sight yet. Scout the sea first."
	elif not now.locked and c.side.builders_used >= c.side.builders_total:
		trouble = "Every construction crew is busy." + (" An Engineering Yard adds one." if c.side.builders_total < 3 else "")
	elif not now.locked and not now.funded:
		trouble = "%s more credits needed." % Sidebar.grouped(rules.price - c.side.credits)
	elif not now.locked and not now.powered:
		trouble = "The grid is %d power short. Something will go dark." % (c.side.demand + rules.power - c.side.supply)
	if trouble != "":
		blocks.append(["note", trouble, h.GOLD])
	var owned: int = c.owned.get(kind, []).filter(func(b): return b.ready).size()
	var tag := "%d BUILT" % owned if owned > 0 else ""
	if not now.sites.is_empty():
		tag = "%d UNDER WAY" % now.sites.size()
	card(h, rules.name.to_upper(), blocks, "LOCKED" if now.locked else tag, h.RED if now.locked else h.CYAN)


static func _unit(c, kind: String) -> void:
	var h = c.h
	var spec: Dictionary = Rulebook.units.spec(kind)
	if spec.is_empty():
		return
	var line: Dictionary = c.line()
	var side = c.side
	var stats := Rulebook.unit_stats(side, kind)
	var blocks := [
		["row", [["COST", Sidebar.grouped(spec.price), h.GOLD if side.credits >= spec.price else h.RED],
			["ALLOY", str(spec.alloy), Sidebar.ALLOY if side.alloy >= spec.alloy else h.RED],
			["CREW", str(spec.crew), h.WHITE if side.crew_total - side.crew_used >= spec.crew else h.RED],
			["TIME", Rulebook.seconds(Rulebook.units.seconds(kind)), h.WHITE]]],
		["text", spec.text],
		["row", [["HEALTH", str(stats.health), h.WHITE], ["DAMAGE", str(spec.damage) if spec.damage > 0 else "–", h.WHITE],
			["RANGE", str(roundi(stats.range)) if spec.range > 0 else "–", h.WHITE], ["SPEED", str(roundi(spec.speed)), h.WHITE]]],
	]
	_aims(h, kind, blocks)
	if spec.has("hold"):
		blocks.append(["row", [["CARRIES", "%d LAND UNITS" % spec.hold, h.CYAN]]])
	if spec.get("hack_reach", 0) > 0:
		blocks.append(["row", [["HACKS WITHIN", str(roundi(spec.hack_reach)), h.CYAN]]])
	var trouble := ""
	if not line.is_empty() and line.level < spec.level:
		trouble = "Upgrade the %s to level %d first." % [Rulebook.name(line.kind), spec.level]
	elif line.has("pads") and Wing.vacant(line) <= 0:
		trouble = "Every pad is taken. An aircraft needs one of its own."
	elif side.credits < spec.price:
		trouble = "%s more credits needed." % Sidebar.grouped(spec.price - side.credits)
	elif side.alloy < spec.alloy:
		trouble = "%d more alloy needed. Trucks bring it with the ore." % (spec.alloy - side.alloy)
	elif side.crew_total - side.crew_used < spec.crew:
		trouble = "No crew left. Build or upgrade Housing."
	if trouble != "":
		blocks.append(["note", trouble, h.GOLD])
	card(h, spec.name.to_upper(), blocks, {"air": "AIRCRAFT", "sea": "SHIP"}.get(spec.get("layer"), "MK 1"), h.CYAN)


## "On the shore", from the sentence that asks for it.
static func _place(site: String) -> String:
	var words: String = Selection.SITES[site][0].trim_prefix("Build it ")
	return words.left(1).to_upper() + words.substr(1)


## A ship at the quay: whether it is its turn, and if not, why.
static func _berth(c, id: int) -> void:
	var h = c.h
	var u: Dictionary = c.game.find(id)
	if c.still("site/%d" % id) == "block":
		return
	var text: String = "Being repaired" if u.mending else (u.why if u.why != "" else "Waits for its turn")
	card(h, Rulebook.name(u.kind).to_upper(), [["row", [["HEALTH", "%d/%d" % [ceili(u.hp), u.max_hp], h.WHITE]]], ["text", text + "."], ["note", "Click to select it. With an order it leaves as soon as it can sail.", h.MUTED]], "AT THE QUAY", h.CYAN)


static func _aims(h, kind: String, blocks: Array) -> void:
	if Rulebook.aims(kind).is_empty():
		return
	blocks.append(["signs", kind])
	if Rulebook.best(kind) != "":
		blocks.append(["row", [["BEST AGAINST", Rulebook.best(kind).to_upper(), h.WHITE]]])


## What it hits, as on its card and then in words.
static func _signs(h, kind: String, x: float, y: float) -> void:
	var layers := Layers.new()
	var w := 30.0 * Rulebook.strikes(kind).size()
	Sidebar.caption(h, "HITS", x, y + 9, h.MUTED, -1, Sidebar.LEFT, 12)
	Signs.targets(h, layers, Rect2(x + 36, y, w, 18), kind)
	layers.paint()
	h.label(Rulebook.sights(kind), x + 44 + w, y + 8.5, 16, h.WHITE)


## Whoever owns a pad, on it or away.
static func _pad(c, id: int) -> void:
	var h = c.h
	var u: Dictionary = c.game.find(id)
	if u.is_empty():
		return
	var now := Wing.state(c, u)
	var left: int = c.side.armed_in(u)
	var rows := [["HEALTH", "%d/%d" % [ceili(u.hp), u.max_hp], h.WHITE]]
	if u.damage > 0:
		rows.append(["ARMED IN", Rulebook.seconds(left), h.GOLD] if left > 0 else ["ARMS", "%d%%" % ceili(Wing.filled(u) * 100), h.GREEN if u.arms >= 1.0 else h.GOLD])
	card(h, Rulebook.name(u.kind).to_upper(), [["row", rows], ["text", now.text + "."], ["note", "Click to select it, wherever it is.", h.MUTED]], "PAD %d" % (u.pad + 1), h.CYAN)


# --- Strategic weapons -------------------------------------------------------------

static func _deed(c, key: String) -> void:
	var h = c.h
	var b: Dictionary = c.building()
	if b.is_empty() or Arsenal.deed(b).is_empty():
		return
	var s: Dictionary = b.stats
	var rows := []
	var text := ""
	var note := ""
	match key:
		"scan":
			rows = [["LASTS", Rulebook.seconds(s.lasts), h.WHITE], ["SCAN AGAIN IN", Rulebook.seconds(s.wait), h.WHITE]]
			text = "Shows the whole map, wherever you aim it." if s.all else "Shows everything in a circle %s across, anywhere on the map." % Sidebar.grouped(s.width * 2)
			note = "What stands under a Veil Tower stays hidden."
		"fire_silo":
			rows = [["DAMAGE", Sidebar.grouped(s.damage), h.WHITE], ["AT THE EDGE", Sidebar.grouped(s.edge), h.WHITE], ["BLAST", str(s.reach), h.WHITE]]
			text = "Hits any place on the map 12 seconds after launch. Both sides see where it will land. A healthy Command Center survives one."
			note = "The next one costs %s credits and %d alloy, paid when its clock starts. If the Silo falls, its missile is lost." % [Sidebar.grouped(s.price), s.alloy]
		"protect":
			rows = [["LASTS", Rulebook.seconds(s.lasts), h.WHITE], ["THEN WAITS", Rulebook.seconds(s.wait), h.WHITE], ["REACH", str(s.reach), h.WHITE]]
			text = "Nothing of yours in its circle takes damage, not even from a missile. Pick a place you can see within %s." % Sidebar.grouped(s.away)
			note = "Select units instead, and their PROTECT button makes the shield move with them."
	var blocks := [["row", rows], ["text", text], ["note", note, h.MUTED]]
	var why := Arsenal.refusal(c, b)
	# How long it still takes stands on the panel already.
	if why != "" and Arsenal.wait(b) <= 0 or not b.working:
		blocks.append(["note", why + ".", h.GOLD])
	card(h, "%s    /    %s" % [Arsenal.deed(b)[1], Keys.LETTERS[key].to_upper()], blocks, "READY" if why == "" else "NOT NOW", h.GREEN if why == "" else h.RED)


static func _blast(c) -> void:
	var h = c.h
	var b: Dictionary = c.building()
	if not b.get("stats", {}).has("blast_reach"):
		return
	var near := Arsenal.blast(c, b.pos, b.stats.blast_reach, b.id)
	var blocks := [["text", "When it falls it deals %s damage to everything within %d, and half of that at the edge. Selling it is safe." % [Sidebar.grouped(b.stats.blast), b.stats.blast_reach]]]
	blocks.append(["note", "In reach now: %s." % Arsenal.named(c, near) if near else "Nothing of yours is in reach.", (h.RED if c.side.hq in near else h.GOLD) if near else h.GREEN])
	card(h, "BLAST", blocks)


static func _rounds(c) -> void:
	var h = c.h
	var b: Dictionary = c.building()
	if b.is_empty() or not b.jobs.has("intercept"):
		return
	card(h, "ROUNDS", [["row", [["LOADED", "%d/%d" % [b.rounds, b.stats.rounds], h.WHITE], ["EACH TAKES", Rulebook.seconds(b.stats.reload), h.WHITE], ["REACH", str(b.stats.reach), h.WHITE]]],
		["text", "One round stops the bombs of a jet, a salvo of rockets or a mortar shell%s. A strategic missile takes %d. Batteries that reach the same one add up." % [", or the missile of a Frigate" if Rulebook.coastal() else "", Arsenal.COST]],
		["note", "Shells of cannons and tanks can’t be stopped.", h.MUTED]])


static func _ration(c) -> void:
	var b: Dictionary = c.building()
	if b.is_empty() or not b.jobs.has("intercept"):
		return
	card(c.h, "SAVE %d" % Arsenal.COST, [["text", "It keeps its last %d rounds for a strategic missile and lets bombs and rockets through." % Arsenal.COST if b.ration else "It fires at whatever comes first, and may be empty when a strategic missile arrives."],
		["note", "Click to spend them on everything." if b.ration else "Click to keep %d rounds for a strategic missile." % Arsenal.COST, c.h.MUTED]], "ON" if b.ration else "OFF", Arsenal.VIOLET if b.ration else c.h.MUTED)


## The clock of a Silo at the edge of the field.
static func _countdown(c, id: int) -> void:
	var h = c.h
	for row: Dictionary in c.side.countdowns():
		if row.id != id:
			continue
		var mine: bool = row.side == c.side.id
		var ready: bool = row.left <= 0
		var text := ""
		if mine:
			text = "Ready. Select the Silo and pick where it lands." if ready else ("Your Silo is building it." if row.runs else "The clock stands still. Select the Silo to see why.")
		else:
			text = "They can launch at any moment. You will see where it lands 12 seconds before." if ready else ("If their Silo falls, the missile is lost." if row.runs else "The clock stands still, without power or money.")
		var note := "Click to go there." if row.has("pos") else "Nobody has found this Silo yet. Scout for it, or scan their base."
		card(h, "YOUR MISSILE" if mine else "THEIR MISSILE", [["text", text], ["note", note, h.MUTED]], "READY" if ready else Arsenal.clock(row.left), h.CYAN if mine else h.RED, Doom.place(c).position.x - 6)


# --- Hackers, research and freight -----------------------------------------------

static func _hire(c) -> void:
	var h = c.h
	var price: int = Rulebook.Operations.PRICE
	var blocks := [["row", [["COST", str(price), h.GOLD if c.side.credits >= price else h.RED], ["CREW", "1", h.WHITE if c.side.crew_used < c.side.crew_total else h.RED]]],
		["text", "Sits down at once. Then pick an operation and click a building you have scouted, or let them defend your base."]]
	var b: Dictionary = c.building()
	if b and not b.working:
		blocks.append(["note", b.why + ".", h.GOLD])
	elif c.side.crew_used >= c.side.crew_total:
		blocks.append(["note", "No crew left. Build or upgrade Housing.", h.GOLD])
	card(h, "HIRE A HACKER", blocks)


static func _hacker(c, id: int) -> void:
	var h = c.h
	for each: Dictionary in c.hackers():
		if each.id != id:
			continue
		var now := Hacks.status(c, each)
		var text := "Free. Pick an operation, then click a building you have scouted."
		var note := "The trace fades when nobody is connected."
		match each.state:
			"breaking":
				text = "Breaking into their %s. Inside in %s." % [now.where, Rulebook.seconds(now.left)]
				note = "%s starts then, and so does the trace." % Hacks.operation(each.op).capitalize()
			"connected":
				text = "Guards your base. Break-ins take twice as long and are traced twice as fast."
				note = "Nobody traces a defender."
				if each.target:
					text = "Inside their %s. Traced in %s." % [now.where, Rulebook.seconds(now.left)]
					note = "Leave before that and nothing happens. Too late, and they see %s." % ("the operator" if each.unit else "your Bureau")
			"cut":
				text = "They traced the connection. Back in %s." % Rulebook.seconds(now.left)
				note = "They know where it came from."
		card(h, Hacks.callsign(c, id), [["text", text], ["note", note, h.MUTED]], now.title, now.tint)


static func _operation(c, op: String) -> void:
	var h = c.h
	var rules: Dictionary = Rulebook.Operations.spec(op)
	var blocks := []
	if rules.trace > 0:
		blocks.append(["row", [["MIN TO ENTER", Rulebook.seconds(rules.break_in), h.WHITE], ["MAX INSIDE", Rulebook.seconds(Hacks.safe(c, op)), h.GOLD]]])
	blocks.append(["text", rules.text])
	blocks.append(["level", "ON", "Your own base" if rules.break_in <= 0 else ("Any building you have scouted" if rules.on.is_empty() else Rulebook.prey(op).left(1).to_upper() + Rulebook.prey(op).substr(1)), "", h.CYAN])
	if rules.trace > 0:
		blocks.append(["note", "A full trace cuts the hacker off for %d seconds and shows them where you sit." % Rulebook.Operations.REST, h.MUTED])
	var running: bool = c.hacker().get("op", "") == op
	var reason: String = "" if running else c.refusal(op)
	if reason != "":
		blocks.append(["note", reason + ".", h.GOLD])
	card(h, "%s    /    %d" % [rules.name.to_upper(), Rulebook.Operations.ids().find(op) + 1], blocks, "RUNNING" if running else ("" if reason == "" else "NOT NOW"), h.CYAN if running else h.RED)


static func _project(c, id: String) -> void:
	var h = c.h
	var b: Dictionary = c.line()
	if b.is_empty():
		return
	var rules: Dictionary = Rulebook.Projects.spec(id)
	var blocks := [["row", [["COST", Sidebar.grouped(rules.price), h.GOLD if c.side.credits >= rules.price else h.RED], ["TIME", Rulebook.seconds(Rulebook.Projects.seconds(id)), h.WHITE], ["LAB", "LEVEL %d" % rules.level, h.WHITE]]],
		["text", rules.text]]
	var tag := ""
	if id in c.side.researched:
		tag = "DONE"
		blocks.append(["note", "It stays, even if the Lab falls.", h.MUTED])
	elif b.project == id:
		tag = "RUNNING" if b.working else "STOPPED"
		blocks.append(["note", "The work is lost if the Lab falls before it is done.", h.MUTED])
	else:
		var reason: String = c.side.researchable(b.id, id)
		if reason == "Takes a second Lab":
			reason = "This Lab has made its choice at this level. A second Lab can take the other one"
		blocks.append(["note", "One of the two at each level. A second Lab can take the other." if reason == "" else reason + ".", h.MUTED if reason == "" else h.GOLD])
	card(h, rules.name.to_upper(), blocks, tag, h.GREEN if tag == "DONE" else h.CYAN)


static func _trade(c, mode: String) -> void:
	var h = c.h
	var b: Dictionary = c.line()
	if b.is_empty():
		return
	var stock: Array = c.brief().stock
	var text: String = {
		"hold": "The trucks finish their trip and stay home.",
		"sell": "Each trip takes %d alloy and brings %d credits when the truck reaches the edge of the map." % [b.stats.lot, b.stats.sell],
		"buy": "Each trip costs %d credits and brings %d alloy when the truck is back." % [b.stats.buy, b.stats.lot],
		"auto": "Buys below %d alloy and sells above %d. Standing orders set both numbers." % [stock[0], stock[1]],
	}[mode]
	var blocks := [["text", text]]
	if mode != "hold":
		blocks.append(["note", "Whoever destroys the truck on the road destroys the goods.", h.MUTED])
	card(h, "%s    /    %d" % [mode.to_upper(), Freight.MODES.find(mode) + 1], blocks, "NOW" if b.trade == mode else "", h.GOLD)


static func _producer(c, kind: String) -> void:
	var owned: Array = c.owned.get(kind, [])
	var names := Rulebook.trained(kind).filter(func(unit): return not Rulebook.units.spec(unit).is_empty()).map(func(unit): return Rulebook.name(unit))
	var text := "None built yet. This opens its card."
	if not owned.is_empty():
		text = "Click again for the next one. B cycles through everything that trains units."
	card(c.h, Rulebook.name(kind).to_upper(), [["text", ("Builds " if Rulebook.spec(kind).jobs.has("pads") or Rulebook.marine(kind) else "Trains ") + ", ".join(names) + "."], ["note", text, c.h.MUTED]], "%d OWNED" % owned.size(), c.h.CYAN)


static func _upgrade(c) -> void:
	var h = c.h
	var b: Dictionary = c.building()
	if b.is_empty():
		_line(h, "Upgrade each building by one level    U")
		return
	if b.level >= Rulebook.LEVELS:
		_line(h, "This building has every upgrade")
		return
	if c.missing(b.kind):
		_line(h, "The next level needs %s. Build that first." % Hacks.article(Rulebook.name(c.missing(b.kind)[0])))
		return
	var rules := Rulebook.spec(b.kind)
	var price: int = Rulebook.structures.price(b.kind, b.level+1)
	var demand: int = Rulebook.structures.stats(b.kind, b.level+1).power - b.stats.power
	var rows := [["COST", Sidebar.grouped(price), h.GOLD if c.side.credits >= price else h.RED], ["TIME", Rulebook.seconds(Rulebook.structures.seconds(b.kind, b.level+1)), h.WHITE]]
	if demand != 0:
		rows.append(["POWER", Sidebar.signed(-demand), h.GREEN if demand < 0 else h.CYAN])
	card(h, "%s    /    LEVEL %d" % [rules.name.to_upper(), b.level+1], [["row", rows], ["text", str(rules.adds[b.level]) + "."], ["note", "It keeps working at level %d until the crew is done." % b.level, h.MUTED]])


static func _refit(c) -> void:
	var units: Array = c.squad()
	if units.size() != 1:
		return
	var u: Dictionary = units[0]
	var now: Dictionary = Rulebook.unit_stats(c.side, u.kind, u.level)
	var next: Dictionary = Rulebook.unit_stats(c.side, u.kind, mini(Rulebook.LEVELS, u.level+1))
	var rows := []
	for key in ["damage", "range"]:
		if next[key] > now[key]:
			rows.append([key.to_upper(), "%d → %d" % [roundi(now[key]), roundi(next[key])], c.h.GREEN])
	var blocks := [["text", "The unit stops moving and firing while it is refitted."]]
	if not rows.is_empty():
		blocks.push_front(["row", rows])
	card(c.h, "%s    /    MK %d" % [Rulebook.name(u.kind).to_upper(), u.level+1], blocks)


static func _sell(c) -> void:
	var b: Dictionary = c.building()
	var kept := Selection.unsellable(c, b) if not b.is_empty() else ""
	if kept != "":
		_line(c.h, "It can’t be sold now. %s." % kept)
	elif not b.is_empty():
		_line(c.h, "Sell it and get %s credits back. Damage lowers the price." % Sidebar.grouped(Selection.refund(b)))


## Half the price restores a building from nothing, so a part costs its share.
static func _repair(c) -> void:
	var b: Dictionary = c.building()
	if b.is_empty():
		_line(c.h, "Repair every damaged building. A full repair costs half the price.")
	elif b.mending:
		_line(c.h, "Repairs are under way")
	else:
		_line(c.h, "Repair it for %s credits" % Sidebar.grouped(roundi(Rulebook.structures.price(b.kind) * 0.5 * (b.max_hp - b.hp) / b.max_hp)))


static func _vanguard(c) -> void:
	var u: Dictionary = c.vanguard
	if u.is_empty():
		_line(c.h, "Vanguard is lost. The headquarters builds a new one in a minute.")
		return
	card(c.h, "VANGUARD    /    T", [["row", [["HEALTH", "%d/%d" % [ceili(u.hp), u.max_hp], c.h.WHITE], ["LOOKOUTS", "%d/%d" % [c.game.outposts.size(), Terrain.CAMPS.size()], c.h.GOLD]]],
		["text", Rulebook.units.spec("vanguard").get("text", "Scouts ahead and claims lookouts.")]], "MK %d" % u.level, c.h.CYAN)


static func _orders_strip(c) -> void:
	var d: Dictionary = c.brief()
	card(c.h, "STANDING ORDERS    /    O", [["text", str(d.get("reason", "")) if d.enabled else "Set army and upgrade targets, keep a reserve and choose what goes dark first. The base does the rest."]], "ON" if d.enabled else "OFF", c.h.GREEN if d.enabled else c.h.MUTED)


static func _reading(c, key: String) -> void:
	var h = c.h
	var side = c.side
	match key:
		"grid":
			var free: int = side.supply - side.demand
			var rows := [["SUPPLY", str(side.supply), h.WHITE], ["DEMAND", str(side.demand), h.WHITE], ["FREE" if free >= 0 else "SHORT", str(absi(free)), h.GREEN if free >= 0 else h.RED]]
			var blocks := [["row", rows]]
			if side.dark.is_empty():
				blocks.append(["text", "When demand passes supply, buildings go dark in the order set under standing orders."])
			else:
				blocks.append(["text", "Dark now: " + _listed(c, side.dark) + "."])
				blocks.append(["note", "Build or repair a Power Plant, or switch something off.", h.GOLD])
			card(h, "POWER", blocks)
		"crew":
			var left: int = side.crew_total - side.crew_used
			card(h, "CREW", [["row", [["IN USE", str(side.crew_used), h.WHITE], ["FREE", str(left), h.GREEN if left > 0 else h.RED]]], ["text", "Every unit needs crew, and so does every order in a line. Housing adds more."]])
		"builders":
			card(h, "CONSTRUCTION CREWS", [["row", [["BUSY", str(side.builders_used), h.GOLD], ["TOTAL", str(side.builders_total), h.WHITE]]], ["text", "Each crew builds or upgrades one thing at a time. The headquarters has one, and each Engineering Yard adds another, up to three."]])
		"base":
			var keep: Dictionary = c.game.find(side.hq)
			if not keep.is_empty():
				card(h, "HEADQUARTERS", [["row", [["HEALTH", "%s/%s" % [Sidebar.grouped(ceili(keep.hp)), Sidebar.grouped(keep.max_hp)], h.WHITE]]], ["text", "The war is lost when it falls."]])
		"rival":
			var seen: int = c.game.scouted.size()
			card(h, "%s HQ" % c.game.rival.name.to_upper(), [["text", "Takes you to the red diamond. Destroy it to win the war."], ["note", "%d enemy building%s scouted." % [seen, "" if seen == 1 else "s"], h.MUTED]])
		"primary":
			if c.game.phase == "prep":
				card(h, "DECLARE WAR    /    SPACE", [["text", "Both sides build in peace until you declare war. Then it goes on until one headquarters falls."]])
			else:
				_strike(c)


static func _strike(c) -> void:
	var h = c.h
	var jets := Wing.strike(c)
	var rows := [["READY", str(jets.ready), h.GREEN if jets.ready >= 2 else h.RED], ["JETS", str(jets.jets), h.WHITE]]
	if jets.ready < 2 and jets.wait > 0:
		rows.append(["TWO ARMED IN", Rulebook.seconds(jets.wait), h.GOLD])
	var blocks := [["row", rows], ["text", "Two armed jets take off from their pads, drop twelve bombs on a place in sight and fly home. Whoever shoots them down stops the strike."]]
	if c.game.phase == "combat" and c.side.strike_ready() != "":
		blocks.append(["note", "%s. This takes you to %s." % ["Airfield offline" if jets.grounded else ("Jets need repairs" if jets.hurt else c.side.strike_ready()), "the Airfield" if Wing.based(c) else "its card"], h.GOLD])
	card(h, "AIRSTRIKE    /    SPACE", blocks)


## "2 Cannons, Vehicle Works". Counts first, in the order they went dark.
static func _listed(c, ids: Array) -> String:
	var tally := {}
	for id in ids:
		var b: Dictionary = c.game.find(id)
		if not b.is_empty():
			tally[b.kind] = tally.get(b.kind, 0) + 1
	var words := []
	for kind in tally:
		# No-break spaces keep a count with its building when the line wraps.
		words.append((Rulebook.name(kind) + (" ×%d" % tally[kind] if tally[kind] > 1 else "")).replace(" ", "\u00a0"))
	return ", ".join(words.slice(0, 7)) + (" and more" if words.size() > 7 else "")
