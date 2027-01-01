extends RefCounted
## Full-screen pages of a Skirmish. Orders, ledger, manual and results are its
## own. Pausing, saving and extensions are the same pages the wave modes use.
const Screens = preload("res://client/ui/screens.gd")
const Sidebar = preload("res://client/ui/sidebar.gd")
const GameMenu = preload("res://client/ui/game_menu.gd")
const Standing = preload("res://client/skirmish/console/standing.gd")
const Ledger = preload("res://client/skirmish/console/ledger.gd")
const Rulebook = preload("res://client/skirmish/console/rulebook.gd")
const Manual = preload("res://client/skirmish/console/manual.gd")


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
		"help": Manual.draw(c)
		_: _results(c)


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
