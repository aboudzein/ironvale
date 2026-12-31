extends RefCounted
## The working half of the console. Tabs choose a catalog, and the deck and the
## panel below it follow whatever the commander has selected.
const Sidebar = preload("res://client/ui/sidebar.gd")
const Industry = preload("res://game/industry.gd")
const Army = preload("res://game/army.gd")
const CITY := ["power", "refinery", "district", "factory"]
const CLASSES := ["scout", "tank", "siege"]
const LEFT := HORIZONTAL_ALIGNMENT_LEFT
const RIGHT := HORIZONTAL_ALIGNMENT_RIGHT
const CENTER := HORIZONTAL_ALIGNMENT_CENTER
const HARVESTER_STATES := {
	"outbound": "TO ORE", "loading": "MINING", "returning": "RETURNING",
	"unloading": "UNLOADING", "idle": "IDLE", "blocked": "BLOCKED",
}


static func building(h) -> Dictionary:
	var i: int = h.view.selected
	return h.game.buildings[i] if i >= 0 and i < h.game.buildings.size() else {}


static func factory(h) -> bool:
	return building(h).get("kind", "") == "factory"


static func vehicle(h) -> bool:
	return h.view.army.size() == 1 and not h.view.tank_selected


static func draw(h, places: Dictionary) -> void:
	_tabs(h, places.tabs)
	var deck: Rect2 = places.deck
	var panel: Rect2 = places.panel
	if h.game.no_rush and vehicle(h):
		# One vehicle fills both bays, so its portrait and refit read together.
		var sheet := Sidebar.vented(h, Rect2(deck.position, panel.end - deck.position), 704)
		_dossier(h, sheet, h.game.army.get_unit(h.view.army[0]))
		return
	if h.game.no_rush and factory(h):
		_production(h, deck, building(h))
	else:
		_catalog(h, deck)
	_selection(h, panel)


static func _tabs(h, r: Rect2) -> void:
	var x := r.position.x
	var y := r.position.y
	if not h.game.no_rush:
		h.label("CONSTRUCTION", x+2, y+13, 19)
		h.rule(x+116, y+14, 168)
		return
	var producing := factory(h)
	var browsing := not producing and not vehicle(h)
	h.tab("city", Rect2(x,y,44,28), "CITY", browsing and h.page == 0, 16)
	h.tab("defense", Rect2(x+47,y,63,28), "DEFENSE", browsing and h.page > 0, 16)
	var works := Rect2(x+113,y,75,28)
	h.tab("works", works, "", producing)
	Sidebar.keyed(h, works.grow_individual(0,0,0,-2 if producing else 0), "WORKS", "B", 16, h.WHITE, producing)
	# The army is a selection rather than a catalog, so it stands apart.
	var army := Rect2(x+195,y,91,28)
	var massed: bool = not h.view.army.is_empty()
	h.button("army", army, "")
	if massed:
		h.draw_rect(Rect2(army.position.x+2, army.end.y-4, army.size.x-4, 3), h.CYAN)
	var middle := y + (12.0 if massed else 13.5)
	h.label("ARMY", army.position.x+8, middle, 16)
	var count := str(h.game.army.units.size())
	var left := army.position.x + 13 + Sidebar.span("ARMY", 16)
	# A large army needs the room its key would take. The key still works.
	var keyed := count.length() < 3
	var right := army.end.x - (27 if keyed else 6)
	h.label(count, left, middle, 17, h.CYAN, right-left, CENTER, Sidebar.figures())
	if keyed:
		h.keycap(Rect2(army.end.x-22, middle-8, 16, 16), "G", massed)


# --- Construction --------------------------------------------------------------

static func _catalog(h, r: Rect2) -> void:
	var city: bool = h.game.no_rush and h.page == 0
	var columns := 2 if city else 3
	var rows: int = 2 if city else h.rows()
	r = Sidebar.vented(h, r, rows * (302 if city else 206) - 6)
	var cell := Vector2(139 if city else 90, (r.size.y + 6) / rows - 6)
	var stride := cell + Vector2(8, 6)
	var kinds: Array = h.cards()
	var fit := _fit(h, kinds, cell)
	var one: int = h.keyed()
	for i in kinds.size():
		var at := Vector2(i % columns, floori(i / float(columns)))
		var letter := str(i-one+1) if i >= one and i < one+6 else ""
		# A bracket marks the card that takes key 1 next, unless the page tile shows it.
		if i == one+6 and h.remaining() == 0:
			letter = "]"
		elif i == one-6 and h.first() == 0:
			letter = "["
		_card(h, Rect2(r.position + at * stride, cell), kinds[i], letter, fit)
	if not city and (h.first() > 0 or h.remaining() > 0):
		_page_tile(h, Rect2(r.position + Vector2(columns-1, rows-1) * stride, cell))


## Extra height on tall displays goes to the numbers worth comparing.
static func _facts(g, kind: String) -> Array:
	var spec: Dictionary = g.catalog[kind]
	var now: Dictionary = g.stats(kind, 1)
	match spec.sprite:
		"refinery":
			if g.no_rush:
				var haul: Dictionary = g.hauling.reward(1)
				return [["INCOME","+%d" % now.income], ["ALLOY","+%d" % Industry.alloy_for({"sprite":"refinery","level":1})], ["EACH LOAD","+%d" % haul.credits]]
			return [["INCOME","+%d" % now.income]]
		"district":
			return [["CREW","+%d" % Industry.crew_for({"sprite":"district","level":1})], ["INCOME","+%d" % now.income]]
		"factory":
			return [["BUILDS","VEHICLES"], ["QUEUE",str(Industry.MAX_QUEUE)]]
		"power":
			return [["POWER",Sidebar.signed(-now.power)]]
		"shield":
			return [["CHARGES",str(now.shield)], ["RANGE",str(roundi(now.range))]]
		"radar":
			return [["RANGE",str(roundi(now.range))]]
	return [["DAMAGE",str(now.damage)], ["RANGE",str(roundi(now.range))], ["RELOAD","%.1fs" % now.interval]]


## One plan for the whole page, so every portrait shares a scale. Portraits claim
## their full size first, then the numbers join, then whole descriptions.
static func _fit(h, kinds: Array, cell: Vector2) -> Dictionary:
	var wide := cell.x > 120
	var art := cell.y - (28 if wide else 43)
	var ideal := 100.0 if wide else 62.0
	var most := 0
	var prose := 0.0
	for kind in kinds:
		most = maxi(most, _facts(h.game, kind).size())
		if wide:
			var size: Vector2 = h.BODY.get_multiline_string_size(h.game.catalog[kind].description, LEFT, cell.x-16, 13)
			prose = maxf(prose, size.y + 6)
	var lines := clampi(floori((art - ideal - 4) / 16.0), 0, most)
	art -= lines * 16 + 5 if lines > 0 else 0
	if art - prose < ideal:
		prose = 0
	return {"art": art - prose, "lines": lines, "prose": prose}


static func _card(h, r: Rect2, kind: String, letter: String, fit: Dictionary) -> void:
	var g = h.game
	var spec: Dictionary = g.catalog[kind]
	var selected: bool = h.view.placing == kind
	var funded: bool = g.credits >= spec.cost or h.view.planning
	var powered: bool = g.used() + spec.power <= g.capacity() or h.view.planning
	var ready := funded and powered
	var wide := r.size.x > 120
	var p := r.position
	var cap := Rect2(p + Vector2(5,5), Vector2(16,16))
	var turn: String = {"[": "prev", "]": "next"}.get(letter, "")
	var turning: bool = turn != "" and cap.grow(3).has_point(h.pointer)
	var hover: bool = r.has_point(h.pointer) and not turning
	h.box(r, Color("15191b"), h.GOLD if selected else (Color("b9c0c0") if hover else Color("07090a")), 3, 3)
	var foot := Rect2(p.x+2, r.end.y - (26 if wide else 41), r.size.x-4, 24 if wide else 39)
	var stage := Rect2(p + Vector2(2,2), Vector2(r.size.x-4, foot.position.y-p.y-2))
	h.gradient(stage, Color("566064") if hover else Color("414a4d"), Color("171b1d"))
	h.brushed(stage, 0.8)

	var facts := _facts(g, kind)
	var lines := mini(fit.lines, facts.size())
	var room: float = stage.size.y - fit.prose - (lines * 16 + 5 if lines > 0 else 0)
	var art := Rect2(stage.position + Vector2(2, 2 + (room - fit.art) / 2), Vector2(stage.size.x-4, fit.art-3))
	if wide and fit.art < 118:
		art.size.x = 98
	h.glow(Rect2(art.get_center() - Vector2(62,room*0.55), Vector2(124,room*1.1)), Color(1.0,0.8,0.45,0.42) if selected else Color(0.86,0.92,0.95,0.3 if hover else 0.19))
	var texture: Texture2D = h._portraits.get_icon(kind)
	h.artwork(texture, Rect2(art.position + Vector2(2,3), art.size), Color(0,0,0,0.5))
	h.artwork(texture, art, Color.WHITE if ready else Color("858b8c"))
	var y := stage.position.y + room
	if fit.prose > 0:
		h.paragraph(spec.description, p.x+8, y, r.size.x-16, -1, h.MUTED, 13)
		y += fit.prose
	if lines > 0:
		h.draw_rect(Rect2(stage.position.x, y, stage.size.x, stage.end.y-y), Color(0,0,0,0.3))
		h.draw_rect(Rect2(stage.position.x, y, stage.size.x, 1), Color(1,1,1,0.07))
	for i in lines:
		Sidebar.caption(h, facts[i][0], p.x+7, y+10+i*16, h.MUTED, -1, LEFT, 12)
		Sidebar.figure(h, facts[i][1], r.end.x-7, y+10+i*16, 14, h.WHITE, 60)

	h.gradient(foot, Color("3a4245"), Color("22282a"))
	h.draw_rect(Rect2(foot.position, Vector2(foot.size.x,1)), Color(1,1,1,0.16))
	var title: String = spec.name.to_upper()
	var tint: Color = h.WHITE if ready else h.MUTED
	var price: Color = h.GOLD if funded else h.RED
	var grid: Color = h.RED if not powered else (h.GREEN if spec.power < 0 else h.CYAN)
	var watts := str(spec.power) if spec.power >= 0 else Sidebar.signed(-spec.power)
	if wide:
		Sidebar.title(h, title, p.x+8, foot.get_center().y-0.5, r.size.x-16, tint, 17, 13)
		var w := Sidebar.figure(h, str(spec.cost), r.end.x-8, p.y+15, 18, price)
		h.bullion(Vector2(r.end.x-18-w, p.y+16), 0.42)
		w = Sidebar.figure(h, watts, r.end.x-8, p.y+35, 15, grid)
		h.bolt(Vector2(r.end.x-16-w, p.y+35), 6, grid)
	else:
		Sidebar.title(h, title, p.x+6, foot.position.y+11, r.size.x-11, tint, 14, 11)
		h.bullion(Vector2(p.x+13, foot.position.y+28.5), 0.38)
		var w := Sidebar.figure(h, watts, r.end.x-7, foot.position.y+28, 14, grid)
		h.bolt(Vector2(r.end.x-15-w, foot.position.y+28), 5.4, grid)
		var cost := str(spec.cost)
		var px := 15
		while px > 11 and Sidebar.span(cost, px, Sidebar.figures()) > r.size.x-46-w:
			px -= 1
		h.label(cost, p.x+23, foot.position.y+28, px, price, -1, LEFT, Sidebar.figures())
	if letter != "":
		h.keycap(cap, letter, turning or (selected and turn == ""))
	if selected:
		h.draw_rect(r.grow(-1), h.GOLD, false, 2)
	h.area(r, "build/" + kind)
	if turn != "":
		h.area(cap.grow(3), turn)


## A full catalog turns its page from the last slot, never out of the tab.
static func _page_tile(h, r: Rect2) -> void:
	var turns := []
	if h.first() > 0:
		turns.append(["prev", "BACK", "[", -1])
	if h.remaining() > 0:
		turns.append(["next", "%d MORE" % h.remaining(), "]", 1])
	var w := (r.size.x - 4 * (turns.size() - 1)) / turns.size()
	for i in turns.size():
		var turn: Array = turns[i]
		var part := Rect2(r.position + Vector2(i * (w + 4), 0), Vector2(w, r.size.y))
		h.button(turn[0], part, "")
		var c := part.get_center() - Vector2(0, 9)
		for dx in [-4, 5]:
			var tip := c + Vector2(dx + 3.5 * turn[3], 0)
			h.draw_polyline([tip - Vector2(7 * turn[3],8), tip, tip - Vector2(7 * turn[3],-8)], h.GOLD, 3.2, true)
		h.label(turn[1], part.position.x, c.y+23, h.fitted(turn[1], w-8, 16, 11), h.WHITE, w, CENTER)
		h.keycap(Rect2(part.position + Vector2(5,5), Vector2(16,16)), turn[2])


# --- Vehicle works -------------------------------------------------------------

static func assembly_stage(progress: float) -> String:
	if progress < 0.25:
		return "CHASSIS"
	if progress < 0.55:
		return "HULL"
	if progress < 0.8:
		return "TURRET"
	if progress < 0.96:
		return "FINISHING"
	return "ROLLOUT"


static func _production(h, r: Rect2, b: Dictionary) -> void:
	var g = h.game
	var plant = g.industry
	var queue: Array = plant.queue_for(b.pos)
	var free: int = plant.capacity(g.buildings) - plant.used(g.army)
	r = Sidebar.vented(h, r, CLASSES.size() * 206 - 6)
	var step := (r.size.y + 6) / CLASSES.size()
	var gap := clampf(step * 0.27, 18, 27)
	for i in CLASSES.size():
		var kind: String = CLASSES[i]
		var spec: Dictionary = Industry.UNITS[kind]
		var row := Rect2(r.position + Vector2(0, i*step), Vector2(r.size.x, step-6))
		var lock: bool = b.level < spec.level
		var hover: bool = row.has_point(h.pointer)
		if lock:
			h.box(row, Color("1a1f21"), Color("343b3e"), 3)
		else:
			h.plate(row, Color("566064") if hover else h.STEEL as Color, Color("363e41") if hover else h.STEEL_LOW as Color, Color("b9c0c0") if hover else Color("0a0d0e"))
		var bay := Rect2(row.position + Vector2(3,3), Vector2(clampf(row.size.y*1.36, 88, 124), row.size.y-6))
		h.gradient(bay, Color("272e31") if lock else Color("3a4347"), Color("121618"))
		if not lock:
			h.glow(bay.grow(-2), Color(0.86,0.92,0.95,0.24))
		h.artwork(h._portraits.get_icon("unit/"+kind), bay.grow(-3), Color("6d7475") if lock else Color.WHITE)
		h.keycap(Rect2(bay.position + Vector2(3,3), Vector2(16,16)), str(i+1))
		var ordered := queue.count(kind)
		if ordered > 0:
			var tag := Rect2(bay.end - Vector2(26,19), Vector2(23,16))
			h.box(tag, Color("0b0e10e6"), h.CYAN, 2)
			h.label("×%d" % ordered, tag.position.x, tag.get_center().y-0.5, 14, h.CYAN, tag.size.x, CENTER)

		var x := bay.end.x + 10
		var right := row.end.x - 10
		var y := row.get_center().y - 1
		h.label(spec.name.to_upper(), x, y-gap, 19, Sidebar.QUIET if lock else h.WHITE)
		if lock:
			h.label("REQUIRES LV %d" % spec.level, x, y-gap, 15, h.GOLD, right-x, RIGHT)
		else:
			var w := Sidebar.figure(h, str(spec.cost), right, y-gap, 19, h.GOLD if g.credits >= spec.cost else h.RED)
			h.bullion(Vector2(right-11-w, y-gap+1), 0.44)
		# Red marks the resource that is holding an order back.
		var quiet: Color = Sidebar.QUIET if lock else h.WHITE
		var alloy: Color = h.RED if plant.alloy < spec.alloy and not lock else quiet
		var crew: Color = h.RED if free < spec.crew and not lock else quiet
		Sidebar.ingots(h, Vector2(x+8, y+1), 0.72, Sidebar.ALLOY if alloy == h.WHITE else alloy)
		h.label(str(spec.alloy), x+21, y, 16, alloy)
		Sidebar.person(h, Vector2(x+62, y), 0.85, h.MUTED if crew == h.WHITE else crew)
		h.label(str(spec.crew), x+73, y, 16, crew)
		var seconds := "%.1f s" % Industry.duration(kind, b.level)
		h.label(seconds, x, y, 15, quiet if lock else h.MUTED, right-x, RIGHT)
		Sidebar.clock(h, Vector2(right - 11 - Sidebar.span(seconds, 15), y), quiet if lock else h.MUTED)

		if ordered > 0 and queue[0] == kind:
			var blocked: bool = plant.blocked(b.pos)
			var tint: Color = h.RED if blocked else h.CYAN
			var progress: float = plant.progress(b.pos)
			h.label("EXIT BLOCKED" if blocked else assembly_stage(progress), x, y+gap-3, 14, tint)
			if not blocked:
				Sidebar.figure(h, "%.1f s" % plant.seconds_left(b), right, y+gap-3, 14, h.WHITE)
			h.meter(Rect2(x, y+gap+6, right-x, 3), progress, tint)
		else:
			var arms: Dictionary = Army.TYPES[kind]
			var note: Color = Sidebar.QUIET if lock else h.MUTED
			Sidebar.caption(h, "DAMAGE", x, y+gap, note, -1, LEFT, 12)
			h.label(str(arms.damage), x+46, y+gap-0.5, 14, quiet, -1, LEFT, Sidebar.figures())
			# Range closes on the margin the price and build time already share.
			var reach := Sidebar.figure(h, str(roundi(arms.range)), right, y+gap-0.5, 14, quiet)
			Sidebar.caption(h, "RANGE", x, y+gap, note, right-reach-6-x, RIGHT, 12)
		h.area(row, "train/"+kind)


# --- Selection -----------------------------------------------------------------

## Every selection opens the same way: what it is, its state, and the way out.
static func _heading(h, r: Rect2, title: String, accent: Color, badge := "", tint := Color.TRANSPARENT, focus := false) -> void:
	h.plate(r, Color("414b4f"), Color("20262a"))
	h.draw_rect(Rect2(r.position + Vector2(1.5,1.5), Vector2(3, r.size.y-3)), accent)
	var y := r.position.y + 16
	var x := r.position.x + 12
	var tag := Sidebar.span(badge, 14) + 10 if badge != "" else 0.0
	var w := Sidebar.title(h, title, x, y, (162.0 if focus else 236.0) - tag - (7 if tag > 0 else 0), h.WHITE, 19, 13)
	if badge != "":
		var plate := Rect2(x + w + 7, y-8, tag, 16)
		var tone: Color = tint if tint.a > 0 else accent
		h.box(plate, Color("0b0e10d8"), Color(tone, 0.75), 2)
		h.label(badge, plate.position.x, y-0.5, 14, tone, tag, CENTER)
	if focus:
		h.inspect_button(Rect2(r.position.x+180, r.position.y+5, 74, 23))
	h.button("cancel", Rect2(r.position.x+257, r.position.y+5, 24, 23), "×", false, 21)


static func _selection(h, r: Rect2) -> void:
	var view: Dictionary = h.view
	if view.planning or view.rallying:
		_plan(h, r)
	elif view.sites.size() > 1:
		_group(h, r)
	elif not building(h).is_empty():
		_structure(h, r, building(h))
	elif not view.army.is_empty():
		_army(h, r)
	elif view.targeting:
		var skirmish: bool = h.game.factions != null
		var limit := {"name": "STRIKES LEFT", "value": 1}
		if skirmish:
			limit = {"name": "RECHARGE", "value": "%d s" % (Sidebar.Roster.STRIKE_DELAY / 60)}
		_heading(h, r, "AIRSTRIKE", h.RED)
		Sidebar.gauges(h, _body(r), [limit, {"name": "BLAST RADIUS", "value": roundi(h.game.Combat.STRIKE_RADIUS)}])
		_hint(h, r, "Click visible ground to strike" if skirmish else "Click the ground to strike", h.WHITE)
	elif view.placing != "":
		_blueprint(h, r, view.placing)
	else:
		_vanguard(h, r)


static func _body(r: Rect2) -> Rect2:
	return Rect2(r.position + Vector2(9,33), Vector2(r.size.x-17, 40))


static func _hint(h, r: Rect2, text: String, tint: Color) -> void:
	Sidebar.sentence(h, text, r.position.x+9, r.position.y+88, r.size.x-17, tint, 14, CENTER)


## The rival's buildings can only be targeted once a war is on.
static func _drive(g) -> String:
	return "Right-click to move or fire" if g.factions and g.phase == "combat" else "Right-click to move"


static func _blueprint(h, r: Rect2, kind: String) -> void:
	var g = h.game
	var spec: Dictionary = g.catalog[kind]
	_heading(h, r, spec.name.to_upper(), h.GOLD, "PLACING")
	var readings := [
		{"name": "COST", "value": spec.cost, "tint": h.GOLD if g.credits >= spec.cost else h.RED},
		{"name": "POWER", "value": Sidebar.signed(-spec.power), "tint": h.RED if g.used() + spec.power > g.capacity() else (h.GREEN if spec.power < 0 else h.CYAN)},
	]
	var facts := _facts(g, kind).filter(func(fact: Array) -> bool: return fact[0] not in ["POWER", "BUILDS"])
	if not facts.is_empty():
		# Range decides where a defense belongs, so it outranks damage here.
		var lead: Array = facts[1] if facts.size() > 1 and facts[1][0] == "RANGE" else facts[0]
		readings.append({"name": lead[0], "value": lead[1]})
	Sidebar.gauges(h, _body(r), readings)
	var hint := "Explored ground only. Hold Shift for more."
	if kind == "refinery":
		hint = "Shorter trips earn more" if g.no_rush else "Ore grants +55 credits per wave"
	elif kind == "factory":
		hint = "Leave room for vehicles to exit"
	_hint(h, r, hint, h.WHITE)


static func _plan(h, r: Rect2) -> void:
	var g = h.game
	if h.view.rallying:
		_heading(h, r, "RALLY POINT", h.CYAN)
		h.paragraph("New vehicles drive to this point as soon as they leave the works.", r.position.x+12, r.position.y+34, r.size.x-24, 2, h.MUTED, 14)
		_hint(h, r, "Choose explored ground", h.CYAN)
		return
	var plans: Array = g.directives.dispatch.plans
	var cost := 0
	var grid := 0
	for site: Dictionary in plans:
		cost += g.catalog[site.kind].cost
		grid -= g.catalog[site.kind].power
	_heading(h, r, "BUILD PLAN", h.CYAN)
	Sidebar.gauges(h, _body(r), [
		{"name": "SITES", "value": plans.size(), "tint": h.CYAN},
		{"name": "TOTAL COST", "value": Sidebar.grouped(cost), "tint": h.GOLD},
		{"name": "POWER", "value": Sidebar.signed(grid)}])
	_hint(h, r, "Select a card or remove a site" if h.view.placing == "" else "Mark " + g.catalog[h.view.placing].name, h.WHITE)


static func _group(h, r: Rect2) -> void:
	var g = h.game
	var plan: Dictionary = h.orders.upgrade_plan()
	var ready: int = plan.sites.size()
	var count: int = h.view.sites.size()
	var broke: bool = ready > 0 and g.credits < plan.credits
	var dim: bool = ready > 0 and not plan.issue.is_empty() and not broke
	_heading(h, r, "%d BUILDINGS" % count, h.GOLD, "LOW CREDITS" if broke else ("LOW POWER" if dim else ""), h.RED)
	var tally := {}
	for site: int in h.view.sites:
		var kind: String = g.buildings[site].kind
		tally[kind] = tally.get(kind, 0) + 1
	var held: Array = (["hq"] + h.kinds).filter(func(kind: String) -> bool: return tally.has(kind))
	var body := _body(r)
	h.well(body)
	# Four kinds fit. Beyond that the last cell counts everything left over.
	var cells := mini(4, held.size())
	var w := body.size.x / cells
	var rest := count
	for i in cells:
		var x := body.position.x + i*w
		var c := Vector2(x + w*0.5, body.get_center().y)
		if i > 0:
			h.line(Vector2(x, body.position.y+6), Vector2(x, body.end.y-6), Sidebar.HAIRLINE)
		if i == 3 and held.size() > 4:
			h.label("+%d" % rest, x, c.y-6, 17, h.WHITE, w, CENTER)
			Sidebar.caption(h, "OTHERS", x, c.y+10, h.MUTED, w, CENTER, 11)
			break
		var number := "×%d" % tally[held[i]]
		var left := c.x - (46 + Sidebar.span(number, 17)) * 0.5
		h.artwork(h._portraits.get_icon(held[i]), Rect2(left, body.position.y+3, 43, 34))
		h.label(number, left+46, c.y, 17, h.WHITE)
		rest -= tally[held[i]]
	var row := Rect2(r.position + Vector2(9,77), Vector2(r.size.x-17, 23))
	if ready == 0:
		Sidebar.command(h, "upgrade", row, "ALL AT MAX LEVEL", "", -1, false, true)
		return
	var text := "UPGRADE %d" % ready if ready == count else "UPGRADE %d OF %d" % [ready, count]
	Sidebar.command(h, "upgrade", row, text, "U", plan.credits, plan.issue.is_empty(), false, plan.power, dim)


static func _structure(h, r: Rect2, b: Dictionary) -> void:
	var g = h.game
	var site: int = h.view.selected
	var jammed: bool = b.get("jammed", 0.0) > 0
	_heading(h, r, g.catalog[b.kind].name.to_upper(), h.GOLD, "JAMMED" if jammed else "LV %d" % b.level, h.RED if jammed else h.GOLD, true)
	if g.no_rush and b.sprite == "refinery":
		_haul(h, _body(r), g.hauling.trucks[b.pos])
	elif g.no_rush and b.sprite == "factory":
		_queue(h, _body(r), b)
	else:
		Sidebar.gauges(h, _body(r), _readings(h, b))
	var row := Rect2(r.position + Vector2(9,77), Vector2(r.size.x-17 if site == 0 else 166.0, 23))
	if b.level >= 3:
		Sidebar.command(h, "upgrade", row, "MAX LEVEL", "", -1, false, true)
	else:
		var problem: String = g.can_upgrade(site)
		Sidebar.command(h, "upgrade", row, "UPGRADE", "U", g.upgrade_cost(site), problem.is_empty(), false, 0, problem == "Insufficient power")
	if site > 0:
		Sidebar.command(h, "sell", Rect2(row.end.x+5, row.position.y, 98, 23), "SELL", "", g.refund(site), false)


## Current readings with what the next level adds. Extra draw is never a gain.
static func _readings(h, b: Dictionary) -> Array:
	var g = h.game
	var now: Dictionary = b.stats
	var next: Dictionary = g.stats(b.kind, b.level+1) if b.level < 3 else now
	var rise := func(key: String) -> String:
		var by := roundi(next[key]) - roundi(now[key])
		return "+%d" % by if by > 0 else ""
	var grid := {"name": "POWER", "value": Sidebar.signed(-now.power), "tint": h.GREEN if now.power < 0 else h.CYAN}
	if next.power < now.power:
		grid.gain = "+%d" % (now.power - next.power)
	elif next.power > now.power:
		grid.gain = Sidebar.signed(now.power - next.power)
		grid.gain_tint = h.MUTED
	match b.sprite:
		"hq", "district":
			var list := [{"name": "INCOME", "value": "+%d" % now.income, "gain": rise.call("income")}, grid]
			if g.no_rush:
				var later := {"sprite": b.sprite, "level": mini(3, b.level+1)}
				var more := Industry.crew_for(later) - Industry.crew_for(b)
				list.push_front({"name": "CREW", "value": Industry.crew_for(b), "gain": "+%d" % more if more > 0 else ""})
			return list
		"power":
			return [grid, {"name": "IN USE", "value": "%d/%d" % [g.used(), g.capacity()]}]
		"refinery":
			return [{"name": "INCOME", "value": "+%d" % now.income, "gain": rise.call("income")}, {"name": "ORE BONUS", "value": "+%d" % g.ore_bonus(b.pos)}, grid]
		"shield":
			return [{"name": "CHARGES", "value": "%d/%d" % [b.charge, now.shield], "gain": rise.call("shield")}, {"name": "COVERAGE", "value": roundi(now.range), "gain": rise.call("range")}, grid]
		"radar":
			return [{"name": "RANGE", "value": roundi(now.range), "gain": rise.call("range")}, grid]
	return [{"name": "DAMAGE", "value": roundi(now.damage), "gain": rise.call("damage")}, {"name": "RANGE", "value": roundi(now.range), "gain": rise.call("range")}, {"name": "RELOAD", "value": "%.1fs" % now.interval}]


static func _haul(h, r: Rect2, truck: Dictionary) -> void:
	var paused: bool = truck.state in ["blocked", "idle"]
	var x := r.position.x
	var y := r.position.y
	h.well(r)
	Sidebar.truck(h, Vector2(x+18, y+11), h.RED if paused else h.WHITE)
	h.label(HARVESTER_STATES[truck.state], x+34, y+10, 15, h.RED if paused else h.CYAN)
	var w := Sidebar.figure(h, "%d%%" % roundi(truck.cargo * 100), r.end.x-9, y+10, 16, h.GOLD)
	Sidebar.caption(h, "LOAD", r.end.x-49-w, y+10.5, h.MUTED, 34, RIGHT, 12)
	h.meter(Rect2(x+9, y+20, r.size.x-18, 3), truck.cargo, h.GOLD)
	if paused:
		var hint := "Scout for ore to start mining" if truck.state == "idle" else "Clear a route between ore and refinery"
		if h.Terrain.ORE.is_empty():
			hint = "No ore deposits on this map"
		h.label(hint, x+9, y+31, 13, h.WHITE, r.size.x-18, LEFT, h.BODY)
		return
	var haul: Dictionary = h.game.hauling.reward(truck.level)
	h.bullion(Vector2(x+16, y+31.5), 0.38)
	var pay := "+%d" % haul.credits
	h.label(pay, x+27, y+31, 15, h.GOLD, -1, LEFT, Sidebar.figures())
	var at := x + 36 + Sidebar.span(pay, 15, Sidebar.figures())
	Sidebar.ingots(h, Vector2(at+7, y+32), 0.66)
	h.label("+%d" % haul.alloy, at+18, y+31, 15, Sidebar.ALLOY, -1, LEFT, Sidebar.figures())
	h.label("each load", at+39, y+31, 13, h.MUTED, -1, LEFT, h.BODY)
	var total := "%s DELIVERED" % Sidebar.grouped(truck.deliveries)
	h.label(total, r.end.x-109, y+31, h.fitted(total,100,14,11), h.WHITE, 100, RIGHT)


## Five slots mirror the real queue limit, so a full line reads at a glance.
static func _queue(h, r: Rect2, b: Dictionary) -> void:
	var plant = h.game.industry
	var queue: Array = plant.queue_for(b.pos)
	var blocked: bool = plant.blocked(b.pos)
	h.well(r)
	for i in Industry.MAX_QUEUE:
		var cell := Rect2(r.position + Vector2(5+i*35, 5), Vector2(33, 30))
		var lead: Color = h.RED if blocked else h.CYAN
		h.box(cell, Color("2f383b") if i < queue.size() else Color("181d1f"), lead if i == 0 and not queue.is_empty() else Color("343b3e"), 2)
		if i < queue.size():
			h.artwork(h._portraits.get_icon("unit/"+queue[i]), cell.grow_individual(-2,-2,-2,-4))
			if i == 0:
				h.meter(Rect2(cell.position.x+3, cell.end.y-4, 27, 2), plant.progress(b.pos), lead)
	var x := r.position.x + 185
	if queue.is_empty():
		h.label("QUEUE EMPTY", x, r.position.y+13, 14, h.WHITE, 79, CENTER)
		h.label("Pick a vehicle", x, r.position.y+28, 12, h.MUTED, 79, CENTER, h.BODY)
		return
	h.label("EXIT BLOCKED" if blocked else "%d / %d QUEUED" % [queue.size(), Industry.MAX_QUEUE], x, r.position.y+9, 13, h.RED if blocked else h.MUTED, 79, CENTER)
	h.button("cancel_job", Rect2(x, r.position.y+17, 79, 19), "UNDO LAST", false, 14)


static func _army(h, r: Rect2) -> void:
	var tally := {}
	var tiers := {}
	for id: int in h.view.army:
		var unit: Dictionary = h.game.army.get_unit(id)
		tally[unit.kind] = tally.get(unit.kind, 0) + 1
		tiers[unit.kind] = maxi(tiers.get(unit.kind, 1), unit.level)
	_heading(h, r, "%d VEHICLES" % (h.view.army.size() + int(h.view.tank_selected)), h.CYAN)
	var groups := []
	if h.view.tank_selected:
		groups.append(["VANGUARD", 1, "tank", h.game.buildings[0].level])
	for kind: String in CLASSES:
		if tally.has(kind):
			groups.append([kind.to_upper(), tally[kind], kind, tiers[kind]])
	var body := _body(r)
	h.well(body)
	var w := body.size.x / groups.size()
	for i in groups.size():
		var x := body.position.x + i*w
		if i > 0:
			h.line(Vector2(x, body.position.y+6), Vector2(x, body.end.y-6), Sidebar.HAIRLINE)
		var number := "×%d" % groups[i][1]
		var px: int = h.fitted(number, w-44, 18, 12)
		var left := x + (w - 40 - Sidebar.span(number, px)) * 0.5
		h.artwork(h._portraits.get_vehicle(groups[i][2], groups[i][3]), Rect2(left, body.position.y+1, 38, 26))
		h.label(number, left+40, body.position.y+14.5, px, h.CYAN)
		Sidebar.caption(h, groups[i][0], x, body.end.y-8, h.MUTED, w, CENTER, 11)
	_hint(h, r, _drive(h.game), h.CYAN)


static func _vanguard(h, r: Rect2) -> void:
	var g = h.game
	var chosen: bool = h.view.tank_selected
	var hover: bool = r.has_point(h.pointer)
	var x := r.position.x
	var y := r.position.y
	h.plate(r, Color("566064") if hover or chosen else Color("414b4f"), Color("272e31") if hover or chosen else Color("20262a"), h.CYAN if chosen else (Color("b9c0c0") if hover else Color("0a0d0e")))
	h.area(r, "tank")
	var bay := Rect2(x+6, y+6, 114, 92)
	h.well(bay)
	h.gradient(bay.grow(-1), Color("343d40"), Color("101416"))
	h.glow(bay.grow(-4), Color(0.8,0.9,0.97,0.34))
	var tier: int = g.buildings[0].level
	var icon: Texture2D = h._portraits.get_vehicle("tank", tier)
	h.artwork(icon, Rect2(bay.position + Vector2(5,7), Vector2(108,84)), Color(0,0,0,0.55))
	h.artwork(icon, Rect2(bay.position + Vector2(3,4), Vector2(108,84)))
	h.keycap(Rect2(bay.position + Vector2(4,4), Vector2(32,16)), "MK %d" % tier)
	h.label("VANGUARD", x+130, y+45, 22)
	Sidebar.lamp(h, Vector2(x+136, y+66), h.CYAN if g.tank.moving else h.GREEN)
	h.label("MOVING" if g.tank.moving else "HOLDING", x+147, y+65.5, 14, h.CYAN if g.tank.moving else h.GREEN)
	Sidebar.sentence(h, _drive(g) if chosen else "Your scout and escort gun", x+130, y+85, r.size.x-138, h.WHITE if chosen else h.MUTED)
	if chosen:
		h.inspect_button(Rect2(x+180, y+5, 74, 23))
		h.button("cancel", Rect2(x+257, y+5, 24, 23), "×", false, 21)
	else:
		h.keycap(Rect2(x+262, y+8, 17, 17), "T")


## A single vehicle: portrait, readings, and one refit command with its price.
static func _dossier(h, r: Rect2, unit: Dictionary) -> void:
	var g = h.game
	var x := r.position.x
	_heading(h, r, unit.kind.to_upper(), h.CYAN, "MK %d" % unit.level, h.CYAN, true)
	var stage := Rect2(x+9, r.position.y+33, 269, r.size.y-145)
	h.well(stage)
	h.gradient(stage.grow(-1), Color("313a3e"), Color("0f1315"))
	h.glow(stage.grow(-4), Color(0.77,0.88,0.96,0.34))
	var art := Rect2(stage.position + Vector2(4,4), stage.size - Vector2(8,26))
	var texture: Texture2D = h._portraits.get_vehicle(unit.kind, unit.level)
	h.artwork(texture, Rect2(art.position + Vector2(2,3), art.size), Color(0,0,0,0.6))
	h.artwork(texture, art)
	var busy: bool = unit.refitting or unit.moving
	Sidebar.lamp(h, Vector2(stage.position.x+13, stage.end.y-13), h.CYAN if busy else h.GREEN)
	h.label("REFITTING" if unit.refitting else ("MOVING" if unit.moving else "READY"), stage.position.x+25, stage.end.y-13.5, 15, h.CYAN if busy else h.GREEN)
	h.label("Holds position until done" if unit.refitting else _drive(g), stage.position.x, stage.end.y-13, 13, h.MUTED, stage.size.x-9, RIGHT, h.BODY)

	var full: bool = unit.level >= Army.MAX_LEVEL
	var next: Dictionary = unit if full else Army.stats(unit.kind, unit.level+1)
	var readings := []
	for key: String in ["damage", "range", "speed"]:
		var gain := roundi(next[key]) - roundi(unit[key])
		readings.append({"name": key.to_upper(), "value": roundi(unit[key]), "gain": "+%d" % gain if gain > 0 else ""})
	Sidebar.gauges(h, Rect2(x+9, r.end.y-106, 269, 42), readings)

	var bay := Rect2(x+9, r.end.y-58, 269, 50)
	var y := bay.position.y
	if full:
		h.well(bay)
		h.label("MAXIMUM TIER", bay.position.x, y+17, 17, h.GOLD, bay.size.x, CENTER)
		h.label("This vehicle carries every upgrade", bay.position.x, y+35, 13, h.MUTED, bay.size.x, CENTER, h.BODY)
		return
	var cost: Dictionary = g.refit_cost(unit.id)
	if unit.refitting:
		h.well(bay)
		h.label("FITTING MK %d" % (unit.level+1), x+20, y+18, 18, h.CYAN)
		Sidebar.figure(h, "%.1f s" % ((1.0 - unit.refit_progress) * cost.seconds), bay.end.x-11, y+18, 18, h.WHITE)
		h.meter(Rect2(x+20, y+34, bay.size.x-22, 5), unit.refit_progress, h.CYAN)
		return
	var tint := Sidebar.face(h, "refit", bay, g.refit_problem(unit.id).is_empty())
	h.label("UPGRADE TO MK %d" % (unit.level+1), x+20, y+14.5, 18, tint)
	h.keycap(Rect2(bay.end.x-27, y+6, 17, 17), "U")
	h.draw_rect(Rect2(bay.position + Vector2(2,28), Vector2(bay.size.x-4,1)), Color(0,0,0,0.4))
	y += 38
	h.bullion(Vector2(x+28, y+0.5), 0.44)
	h.label(Sidebar.grouped(cost.credits), x+41, y, 17, h.GOLD if g.credits >= cost.credits else h.RED, -1, LEFT, Sidebar.figures())
	var stocked: bool = g.industry.alloy >= cost.alloy
	Sidebar.ingots(h, Vector2(x+126, y+1), 0.78, Sidebar.ALLOY if stocked else h.RED)
	h.label(str(cost.alloy), x+141, y, 17, h.WHITE if stocked else h.RED, -1, LEFT, Sidebar.figures())
	var seconds := "%d s" % cost.seconds
	h.label(seconds, bay.position.x, y, 16, h.WHITE, bay.size.x-11, RIGHT)
	Sidebar.clock(h, Vector2(bay.end.x - 23 - Sidebar.span(seconds, 16), y), h.WHITE)


# --- Hints ---------------------------------------------------------------------

static func tooltip(h, key: String, x: float) -> bool:
	var title := ""
	var stats := ""
	var note := ""
	var g = h.game
	if key == "refit" and vehicle(h):
		var unit: Dictionary = g.army.get_unit(h.view.army[0])
		var cost: Dictionary = g.refit_cost(unit.id)
		title = "%s    /    MK %d UPGRADE" % [unit.kind.to_upper(), unit.level+1]
		stats = "%d CREDITS     /     %d ALLOY     /     %d s" % [cost.credits,cost.alloy,cost.seconds]
		note = g.refit_problem(unit.id)
		if note.is_empty():
			note = "The green numbers show gains in damage and range. The vehicle stops moving and firing during the refit."
	elif key.begins_with("train/") and factory(h):
		var kind := key.trim_prefix("train/")
		var unit: Dictionary = Industry.UNITS[kind]
		var arms: Dictionary = Army.TYPES[kind]
		title = "TRAIN %s" % unit.name.to_upper()
		stats = "%d DAMAGE     /     %d RANGE     /     %d SPEED" % [arms.damage, arms.range, arms.speed]
		note = g.industry.can_enqueue(h.view.selected,kind,g.credits,g.buildings,g.army)
		if note.is_empty():
			note = {"scout": "Fast reconnaissance with the longest sight range.", "tank": "A mobile gun for protecting vulnerable approaches.", "siege": "Slow, long-range guns inflict splash damage on columns."}[kind]
	elif key == "upgrade" and not building(h).is_empty():
		var b: Dictionary = building(h)
		if b.level >= 3:
			return false
		title = "%s    /    LEVEL %d" % [g.catalog[b.kind].name.to_upper(), b.level+1]
		var next := b.duplicate()
		next.level += 1
		next.stats = g.stats(b.kind,next.level)
		stats = "%d CREDITS     /     %+d POWER DRAW" % [g.upgrade_cost(h.view.selected),next.stats.power-b.stats.power]
		match b.sprite:
			"district", "hq":
				note = "Crew capacity rises from %d to %d. Income rises from %d to %d credits per cycle." % [Industry.crew_for(b), Industry.crew_for(next), Industry.credits_for(b), Industry.credits_for(next)]
				if b.kind == "hq":
					note += " Vanguard gains 15 damage."
			"refinery":
				var haul: Dictionary = g.hauling.reward(next.level)
				note = "New output every %d s is %d credits and %d alloy. Each delivery adds %d credits and %d alloy." % [Industry.CYCLE_SECONDS, Industry.credits_for(next), Industry.alloy_for(next), haul.credits, haul.alloy]
			"factory":
				note = "Unlock %s. Production speed rises from %d%% to %d%%. Current orders keep their progress." % ["tanks" if b.level == 1 else "siege vehicles", 100*Industry.speed(b.level), 100*Industry.speed(next.level)]
			"shield":
				note = "Charges rise from %d to %d and coverage from %d to %d. " % [b.stats.shield, next.stats.shield, b.stats.range, next.stats.range]
				note += "Restores one charge every 30 seconds." if g.factions else "Recharges between waves."
			"radar":
				note = "Detection range rises from %d to %d. Contacts guide mortar fire through fog." % [b.stats.range, next.stats.range]
			"power":
				note = "Grid capacity rises from %d to %d." % [-b.stats.power,-next.stats.power]
			_:
				note = "Damage rises from %d to %d and range from %d to %d." % [b.stats.damage,next.stats.damage,b.stats.range,next.stats.range]
	else:
		return false
	h.card_tip(x, title, stats, note)
	return true
