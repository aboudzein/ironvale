extends RefCounted
## Full-screen pages of a Skirmish. Orders, ledger, manual and results are its
## own. Pausing, saving and extensions are the same pages the wave modes use.
const Screens = preload("res://client/ui/screens.gd")
const Sidebar = preload("res://client/ui/sidebar.gd")
const GameMenu = preload("res://client/ui/game_menu.gd")
const Standing = preload("res://client/skirmish/console/standing.gd")
const Ledger = preload("res://client/skirmish/console/ledger.gd")
const Rulebook = preload("res://client/skirmish/console/rulebook.gd")
const TOPICS := [
	["BUILD", "Pick a card, then click scouted ground. A crew raises it, and the card counts down. Yards add crews, up to three."],
	["POWER", "When demand passes supply, buildings go dark one after another. You choose the order under standing orders."],
	["MONEY", "Trucks earn most of it. Keep the way to the ore short and safe. A refinery earns nothing until its truck unloads."],
	["UNITS", "Select a Barracks or Vehicle Works and pick a unit. B jumps from one to the next. Every unit needs crew."],
	["ORDERS", "Right-click to move or attack. X holds. A and a click fights along the way. Ctrl and a number saves a group, Alt and the number recalls it."],
	["REPAIRS", "Damaged buildings burn and work on. Engineers, a Repair Depot or the headquarters’ crew restore them. Engineers also capture."],
	["WALLS", "Drag to draw a line of wall. A gate lets your own units through. Right-click a Bunker to send squads inside."],
	["ALERTS", "Trouble shows at the left edge. Click an alert, or press Backspace, to go there."],
	["CAMERA", "Arrow keys or the edges of the map move it. Scroll to zoom, Q and R rotate, Home returns to the headquarters."],
	["WAR", "Nothing attacks during the ceasefire. Press Space to declare war, and again to aim an airstrike."],
]


static func draw(c) -> void:
	var h = c.h
	if h.menu not in ["directives", "economy", "help", "won", "lost"]:
		Screens.draw(h)
		return
	var screen := Rect2(Vector2.ZERO, h.size)
	h.draw_rect(screen, Color("030a11ad"))
	h.area(screen, "block")
	match h.menu:
		"directives": Standing.draw(c)
		"economy": Ledger.draw(c)
		"help": _manual(c)
		_: _results(c)


static func _manual(c) -> void:
	var h = c.h
	var size := Vector2(980, 690)
	var p: Vector2 = ((h.size - size) / 2).floor()
	h.panel(Rect2(p, size))
	h.label("SKIRMISH    /    FIELD MANUAL", p.x+32, p.y+32, 18, h.GOLD)
	h.label("Destroy the %s HQ" % c.game.rival.name, p.x+32, p.y+74, 38)
	for i in TOPICS.size():
		var at := p + Vector2(32 + (i % 2) * 470, 112 + i / 2 * 98)
		h.draw_rect(Rect2(at, Vector2(446, 1)), h.EDGE)
		h.label(TOPICS[i][0], at.x, at.y+19, 18, h.CYAN)
		h.paragraph(TOPICS[i][1], at.x, at.y+32, 446, 3, h.WHITE, 16)
	h.button("back", Rect2(p + Vector2(32, size.y-72), Vector2(size.x-64, 48)), "BACK", true, 22)


static func _results(c) -> void:
	var h = c.h
	var won: bool = h.menu == "won"
	var size := Vector2(620, 400)
	var p: Vector2 = ((h.size - size) / 2).floor()
	h.panel(Rect2(p, size))
	h.label(GameMenu.mission_label(h), p.x+32, p.y+34, 17, h.GOLD)
	h.label("VICTORY" if won else "HEADQUARTERS LOST", p.x+32, p.y+84, 46, h.GREEN if won else h.RED)
	h.label("The %s HQ has fallen." % c.game.rival.name if won else "The %s holds the valley." % c.game.rival.name, p.x+32, p.y+124, 18, h.WHITE, -1, Sidebar.LEFT, h.BODY)
	var total := func(tally: Dictionary) -> int:
		return tally.values().reduce(func(sum, n): return sum + n, 0)
	var rows := [["TIME", Rulebook.seconds(c.game.time)], ["EARNED", Sidebar.grouped(c.side.earned)], ["DESTROYED", str(total.call(c.tolls(c.game.rival.id)))], ["LOST", str(total.call(c.tolls(c.side.id)))]]
	var w := (size.x - 64 + 10) / rows.size() - 10
	for i in rows.size():
		var box := Rect2(p.x + 32 + i * (w + 10), p.y+158, w, 84)
		h.box(box, h.INK, h.EDGE, 4)
		h.label(rows[i][0], box.position.x, box.position.y+22, 15, h.MUTED, w, Sidebar.CENTER)
		h.label(rows[i][1], box.position.x, box.position.y+53, h.fitted(rows[i][1], w-16, 30, 18), [h.WHITE, h.GOLD, h.GREEN, h.RED][i], w, Sidebar.CENTER, Sidebar.figures())
	h.button("leave_ok", Rect2(p + Vector2(32, 304), Vector2(240, 60)), "MAIN MENU", false, 21)
	h.button("new", Rect2(p + Vector2(284, 304), Vector2(304, 60)), "PLAY AGAIN", true, 23)
