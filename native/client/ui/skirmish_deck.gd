extends RefCounted
## Right sidebar and objective marker. A known HQ location conveys no sight.
const Roster = preload("res://game/factions/roster.gd")


static func draw(h, x: float, y: float) -> void:
	var g = h.game
	var hq: Dictionary = g.factions.rival.sites[0]
	var peace: bool = g.phase == "prep"
	var sight: bool = g.intel.visible(hq.pos)
	var status := "CEASEFIRE" if peace else "AT WAR"
	h.label(status, x, y+9, 20, h.GREEN if peace else h.RED)
	var detail := "CINDER UNION"
	if sight and not peace:
		detail = "HQ   %d / %d" % [hq.hp, hq.max_hp]
	h.label(detail, x, y+28, 15, h.MUTED)
	h.button("rival", Rect2(x+145,y-1,141,36), "LOCATE HQ", false, 17)
	var rect := Rect2(x,y+43,286,53)
	if peace:
		h.button("primary", rect, "", true)
		h.label("DECLARE WAR", x, y+60, 24, h.INK, 286, HORIZONTAL_ALIGNMENT_CENTER)
		h.label("Build until you’re ready", x, y+82, 15, Color("3a2708"), 286, HORIZONTAL_ALIGNMENT_CENTER, h.BODY)
	elif g.strike_ready:
		h.button("primary", rect, "CANCEL STRIKE" if h.view.targeting else "AIRSTRIKE", true, 23)
	else:
		var ticks: int = g.factions.strike_ticks
		h.button("primary", rect, "AIRSTRIKE    %ds" % ceili(ticks / 60.0), false, 21, true)
		h.meter(Rect2(x+3,y+89,280,4), 1.0 - float(ticks) / Roster.STRIKE_DELAY, h.GOLD)
	if not sight and h.menu == "":
		_objective(h, hq.pos)


static func _objective(h, pos: Vector2) -> void:
	var center: Vector2 = h.camera.to_screen(pos)
	if not h.camera.field_rect().grow(-30).has_point(center):
		return
	var r := 17.0
	var points := PackedVector2Array([center+Vector2.UP*r, center+Vector2.RIGHT*r,
		center+Vector2.DOWN*r, center+Vector2.LEFT*r, center+Vector2.UP*r])
	h.draw_colored_polygon(points.slice(0, 4), Color("10171be6"))
	h.draw_polyline(points, h.RED, 2.5, true)
	h.draw_circle(center, 3.0, h.WHITE, true, -1, true)
	var text := "CINDER UNION HQ"
	var left := clampf(center.x - 76, 4, h.camera.field_rect().end.x - 156)
	var top := center.y + 26 if center.y < 65 else center.y - 54
	h.box(Rect2(left, top, 152, 26), Color("10171bf5"), h.RED, 3)
	h.label(text, left, top+13, 16, h.WHITE, 152, HORIZONTAL_ALIGNMENT_CENTER)


static func tooltip(h, key: String, x: float) -> bool:
	match key:
		"rival":
			h.card_tip(x, "CINDER UNION    /    RIVAL HQ", "LOCATE THE RED DIAMOND",
				"Select vehicles and right-click the diamond after declaring war. Scout the base to target its refinery and factory.")
		"primary":
			if h.game.phase == "prep":
				h.card_tip(x, "DECLARE WAR    /    SPACE", "DESTROY THE CINDER UNION HQ",
					"Both sides can build during the ceasefire. Once war starts, it continues until a headquarters falls.")
			else:
				h.card_tip(x, "AIRSTRIKE    /    SPACE", "RECHARGES IN 60 SECONDS",
					"Click visible ground to strike nearby vehicles and rival structures. Send a scout to reveal the target.")
		_:
			return false
	return true
