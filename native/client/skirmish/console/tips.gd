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
const WIDTH := 356.0
const PAD := 16.0
const ORDERS := {
	"hold": "Stay put and fire at anything in range.",
	"guard": "Pick a place. The units go there, fight whatever they meet and hold it.",
	"enter": "Pick a Bunker with room. Only squads can go inside.",
	"mend": "Pick a damaged building or unit. Engineers repair it on the spot.",
	"capture": "Pick an enemy building below a quarter of its health.",
}
const LINES := {
	"economy": "Ledger with income, trucks, power by group, crew and losses",
	"home": "Center on the headquarters and reset the view    Home",
	"in": "Zoom in    +", "out": "Zoom out    −", "speed": "Change game speed    F", "mute": "Toggle sound    M",
	"help": "Field manual    H", "pause": "Pause    P", "extensions": "Manage extensions    E",
	"survey": "Start a new game    N", "cancel": "Clear the selection    Esc",
	"lookouts": "Lookouts you hold. Send Vanguard to a gold flag for permanent sight.",
	"army": "Select every unit    G", "city": "Power, money, crew and repairs", "military": "Production, radar and research",
	"defense": "Guns, shields, bunkers and walls", "cancel_job": "Cancel the last order and get everything back",
	"switch": "Switch it off to save power. Production and orders wait.",
	"rally": "Pick the place new units go to when they are ready",
	"leave": "Send everyone inside back out",
	"halt": "Call off the work and get back the part that isn’t built",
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
		"rebuild": _line(h, "Rebuild it on the same spot with an Engineering Yard crew", true)
		"page": _line(h, "Page %s of %s" % [parts[2], parts[1].capitalize()])
		"upgrade": _upgrade(c)
		"refit": _refit(c)
		"sell": _sell(c)
		"repair": _repair(c)
		"inspect": _line(h, "Return to your previous view    I" if h.camera.inspecting else "Look at it up close    I")
		"tank": _vanguard(c)
		"directives": _orders_strip(c)
		"grid", "crew", "builders", "base", "primary", "rival": _reading(c, parts[0])
		_:
			if ORDERS.has(key):
				card(h, Squad.WORDS[key] + "    /    " + Keys.LETTERS[key], [["text", ORDERS[key]]])
			elif LINES.has(key):
				_line(h, LINES[key])


# --- Blocks ----------------------------------------------------------------------

static func _lines(h, text: String, px: int, w: float) -> float:
	return h.BODY.get_multiline_string_size(text, Sidebar.LEFT, w, px).y


## A card grows with its blocks. Measuring and drawing share one list, so the
## frame always ends where the text does.
static func card(h, title: String, blocks: Array, tag := "", tint := Color.TRANSPARENT) -> void:
	var inner := WIDTH - PAD * 2
	var total := 40.0
	for block in blocks:
		total += _height(h, block, inner)
	total += 10
	var x: float = h.size.x - h.WIDTH - 14 - WIDTH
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
		"row": return 22.0
		"rule": return 9.0
		"level": return maxf(20.0, _lines(h, block[2], 14, w-92) + 4)
	return 0.0


static func _block(h, block: Array, x: float, y: float, w: float) -> void:
	match block[0]:
		"text": h.paragraph(block[1], x, y, w, -1, h.WHITE, 15)
		"note": h.paragraph(block[1], x, y, w, -1, block[2], 15)
		"rule": h.draw_rect(Rect2(x, y+2, w, 1), Color("3a4346"))
		"row": _pairs(h, block[1], x, y + 9, w)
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


static func _line(h, text: String, left := false) -> void:
	var w := Sidebar.span(text, 15, h.BODY) + 28
	var y := clampf(h.pointer.y, 28, h.size.y-28)
	var x: float = h.size.x - h.WIDTH - 14 - w
	if left:
		x = h.pointer.x + 22
		y = clampf(h.pointer.y + 34, 28, h.size.y-28)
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
	var rows := [
		["COST", Sidebar.grouped(rules.price), h.GOLD if now.funded else h.RED],
		["BUILDS IN", Rulebook.seconds(Rulebook.structures.seconds(kind)), h.WHITE],
	]
	if rules.power != 0:
		rows.append(["POWER", Rulebook.reading("power", rules.power), h.GREEN if supply else (h.CYAN if now.powered else h.RED)])
	var blocks := [["row", rows], ["text", rules.text]]
	var facts := Rulebook.facts(kind).filter(func(fact): return fact.key != "power")
	if not facts.is_empty():
		blocks.append(["row", facts.map(func(fact): return [fact.name, fact.value, h.WHITE])])
	blocks.append(["rule"])
	for level in Rulebook.LEVELS:
		var price := "" if level == 0 else Sidebar.grouped(Rulebook.structures.price(kind, level+1))
		blocks.append(["level", "LV %d" % (level+1), str(rules.adds[level]), price])
	if not rules.needs.is_empty():
		blocks.append(["rule"])
		for need in rules.needs:
			var have: bool = need not in now.missing
			blocks.append(["level", "NEEDS", Rulebook.name(need), "READY" if have else "MISSING", h.GREEN if have else h.RED])
	var trouble := ""
	if not now.locked and c.side.builders_used >= c.side.builders_total:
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
	var blocks := [
		["row", [["COST", Sidebar.grouped(spec.price), h.GOLD if side.credits >= spec.price else h.RED],
			["ALLOY", str(spec.alloy), Sidebar.ALLOY if side.alloy >= spec.alloy else h.RED],
			["CREW", str(spec.crew), h.WHITE if side.crew_total - side.crew_used >= spec.crew else h.RED],
			["TIME", Rulebook.seconds(Rulebook.units.seconds(kind)), h.WHITE]]],
		["text", spec.text],
		["row", [["HEALTH", str(spec.health), h.WHITE], ["DAMAGE", str(spec.damage) if spec.damage > 0 else "–", h.WHITE],
			["RANGE", str(roundi(spec.range)) if spec.range > 0 else "–", h.WHITE], ["SPEED", str(roundi(spec.speed)), h.WHITE]]],
	]
	var trouble := ""
	if not line.is_empty() and line.level < spec.level:
		trouble = "Upgrade the %s to level %d first." % [Rulebook.name(line.kind), spec.level]
	elif side.credits < spec.price:
		trouble = "%s more credits needed." % Sidebar.grouped(spec.price - side.credits)
	elif side.alloy < spec.alloy:
		trouble = "%d more alloy needed. Trucks bring it with the ore." % (spec.alloy - side.alloy)
	elif side.crew_total - side.crew_used < spec.crew:
		trouble = "No crew left. Build or upgrade Housing."
	if trouble != "":
		blocks.append(["note", trouble, h.GOLD])
	card(h, spec.name.to_upper(), blocks, "MK 1", h.CYAN)


static func _producer(c, kind: String) -> void:
	var owned: Array = c.owned.get(kind, [])
	var names := Rulebook.trained(kind).filter(func(unit): return not Rulebook.units.spec(unit).is_empty()).map(func(unit): return Rulebook.name(unit))
	var text := "None built yet. This opens its card."
	if not owned.is_empty():
		text = "Click again for the next one. B cycles through everything that trains units."
	card(c.h, Rulebook.name(kind).to_upper(), [["text", "Trains " + ", ".join(names) + "."], ["note", text, c.h.MUTED]], "%d OWNED" % owned.size(), c.h.CYAN)


static func _upgrade(c) -> void:
	var h = c.h
	var b: Dictionary = c.building()
	if b.is_empty():
		_line(h, "Upgrade each building by one level    U")
		return
	if b.level >= Rulebook.LEVELS:
		_line(h, "This building has every upgrade")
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
	var now: Dictionary = Rulebook.units.stats(u.kind, u.level)
	var next: Dictionary = Rulebook.units.stats(u.kind, mini(Rulebook.LEVELS, u.level+1))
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
	if not b.is_empty():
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
				card(h, "AIRSTRIKE    /    SPACE", [["text", "Click ground in sight to bomb it. The next strike takes a minute to prepare."]])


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
