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
	["BUILD", "Pick a card or press 1–9, then click scouted ground. Shift repeats, Esc cancels. [ and ] turn pages. U upgrades a building or refits a vehicle."],
	["POWER AND CREWS", "Keep power above demand. O sets the order of cuts. Yards add builders. Housing provides crew. C opens the ledger."],
	["INCOME", "Keep a short, safe route to ore. The refinery pays when a truck unloads. L marks future building sites for standing orders."],
	["HACKERS", "Hire them at a Signals Bureau. Pick one, an operation and a building you have scouted. Leave before the trace is full, or they find you."],
	["WHEN THEY HACK YOU", "A red alert names the building. Switch it off and they are out at once, or put a hacker on Defend to slow them and find them sooner."],
	["RESEARCH AND FREIGHT", "A Lab takes one of two projects at each level. A Freight Terminal trades alloy and credits by road. The goods are lost if its truck is."],
	["TRAIN", "B cycles through everything that trains units. Pick a unit card to train. Right-click a place to set the rally point."],
	["SELECT", "Click or drag a box. Shift toggles members. Double-click a unit for its kind in view. G selects the army, T selects Vanguard."],
	["GROUPS", "Ctrl + 1–9 saves a selection. Alt + the number recalls it. Recall twice to go there. I inspects your selection and returns."],
	["ORDERS", "Right-click the field or map to move or attack. V, then click to fight along the way. X holds position. J sends squads into a Bunker."],
	["SUPPORT", "With Engineers, press K and click to repair or Y and click to capture a weak enemy building. Send damaged vehicles to a Repair Depot."],
	["WALLS AND ALERTS", "Drag a wall, then place a gate on it for your units. Click an alert to go there. Backspace jumps to the newest alert."],
	["AIRCRAFT", "Each needs a pad on an Airfield. They fight, fly home to arm and go out again. Z patrols between two clicks. The comma key lands them."],
	["GUNS AND AIRCRAFT", "A blue arrow marks what hits aircraft. Flak works close by, Skyguard far out. A siren names the building that aircraft are near."],
	["WAR", "Space ends the ceasefire. Press it again and click a place in sight: two armed jets bomb it. F changes speed. P pauses and opens Save and Load."],
	["TARGETS FOR JETS", "Select jets or an Airfield, press the period key and click scouted buildings. Turn on automation (O) to send jets in pairs."],
	["CAMERA", "Pan with arrows, WASD or middle-drag. Scroll or use + and − to zoom. Q and R rotate. Home returns to headquarters."],
	["SHORTCUTS", "N opens New Game. H opens this manual. E manages extensions. M mutes sound. F11 switches fullscreen. Esc goes back."],
]

## On a map with a sea it has a place of its own, and the last two share one.
const SEA := ["SEA", "Build a Shipyard on the shore. Patrol Boats find submarines with sonar. Press J and click a Landing Craft to board. At a beach, select the craft and press J to unload."]
const SHORT := ["CAMERA AND SHORTCUTS", "Arrows or WASD pan, the wheel zooms, Q and R rotate, Home returns. N new game, H manual, M sound, F11 fullscreen, Esc back."]


static func topics() -> Array:
	return TOPICS.slice(0, -2) + [SEA, SHORT] if Rulebook.coastal() else TOPICS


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
	var size := Vector2(1450, minf(h.size.y - 20, 760))
	var list := topics()
	var lines := ceili(list.size() / 3.0)
	var p: Vector2 = ((h.size - size) / 2).floor()
	h.panel(Rect2(p, size))
	h.label("SKIRMISH    /    FIELD MANUAL", p.x+32, p.y+32, 18, h.GOLD)
	h.label("Destroy the %s HQ" % c.game.rival.name, p.x+32, p.y+74, 38)
	for i in list.size():
		var at := p + Vector2(32 + (i % 3) * 470, 100 + i / 3 * floorf((size.y - 176) / lines))
		h.draw_rect(Rect2(at, Vector2(446, 1)), h.EDGE)
		h.label(list[i][0], at.x, at.y+17, 18, h.CYAN)
		h.paragraph(list[i][1], at.x, at.y+28, 446, 3, h.WHITE, 16)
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
