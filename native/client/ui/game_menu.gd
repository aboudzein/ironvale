extends RefCounted
## Title screen, pause panel and the five-slot save browser.
## Everything draws through the HUD, so hit regions share its logical pixels.
const SLOT_ROW := 96.0
const SLOT_GAP := 8.0
const AMBER_NOTE := Color("3a2708")


## Drawn directly over the live world. Only the left side is darkened.
static func title(h) -> void:
	h.area(Rect2(Vector2.ZERO, h.size), "block")
	_scrim(h, h.size.x * 0.5)
	var latest := _latest(h.slots) if h.has_save else {}
	var x := roundf(maxf(72.0, h.size.x * 0.05))
	var y := roundf((h.size.y - 622.0) * 0.5)
	_insignia(h, Vector2(x + 48, y + 56), 1.0)
	var brand: Font = h.BRAND
	var mark := "IRONVALE"
	var px := 146
	h.label(mark, x-3, y+185, px, Color(0,0,0,0.55), -1, HORIZONTAL_ALIGNMENT_LEFT, brand)
	h.label(mark, x-5, y+181, px, h.WHITE, -1, HORIZONTAL_ALIGNMENT_LEFT, brand)
	var motto := str(ProjectSettings.get_setting("application/config/description", ""))
	h.label(motto, x, y+272, 21, Color("c9cfcd"), -1, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)

	var items := [["survey", "NEW GAME"], ["load", "LOAD GAME"], ["extensions", "EXTENSIONS"], ["audio", "SOUND"], ["quit", "QUIT"]]
	if h.has_save:
		items.push_front(["continue", "CONTINUE"])
	var top := y + 322.0
	for i in items.size():
		var lead := i == 0
		var r := Rect2(x, top, 392, 64 if lead else 50)
		if lead:
			var note := ""
			if items[i][0] == "continue" and not latest.is_empty():
				note = "%s    •    Wave %02d" % [latest.get("map", ""), latest.get("wave", 1)]
				if latest.get("mode") == "Skirmish":
					note = "%s    •    Skirmish" % latest.get("map", "")
			h.button(items[i][0], r, "", true)
			h.label(items[i][1], x+20, r.get_center().y - (12 if note else 1), 29, h.INK)
			if note:
				h.label(note, x+20, r.end.y-17, _fit(h.BODY, note, 312, 16), AMBER_NOTE, 312, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)
			for dx in [0, 9]:
				var c := Vector2(r.end.x-34+dx, r.get_center().y-1)
				h.draw_polyline([c+Vector2(-3,-8), c+Vector2(4,0), c+Vector2(-3,8)], h.INK, 3.5, true)
		else:
			_entry(h, items[i][0], r, items[i][1])
		top = r.end.y + (10 if lead else 0)
	_display(h, Vector2(h.size.x - x - 526, h.size.y - 60))
	var version := "Version %s" % ProjectSettings.get_setting("application/config/version", "")
	h.label(version, x, h.size.y-36, 16, h.MUTED, -1, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)


static func mission_label(h) -> String:
	if h.console:
		return "%s     /     SKIRMISH     /     %s" % [h.map_title(220,18), "CEASEFIRE" if h.game.phase == "prep" else "AT WAR"]
	var mode := "NO RUSH" if h.game.no_rush else "CLASSIC"
	return "%s     /     %s     /     WAVE %02d" % [h.map_title(255,18), mode, h.game.wave]


static func _display(h, at: Vector2) -> void:
	var rate := "SMOOTH   /   DISPLAY RATE" if h.smooth else "COOL   /   60 FPS"
	var shake := "CAMERA SHAKE   /   " + ("ON" if h.camera_shake else "OFF")
	_buttons(h, at, 42, 18, [["frame_rate", rate], ["camera_shake", shake]])
	if not h.display_saved:
		h.label("Could not save display settings", at.x, at.y - 13, 15, h.RED, 526, HORIZONTAL_ALIGNMENT_CENTER, h.BODY)


static func pause(h) -> void:
	var extent := Vector2(590, 630)
	var p: Vector2 = ((h.size - extent) / 2).round()
	h.panel(Rect2(p, extent))
	var heading := mission_label(h)
	h.label(heading, p.x+32, p.y+36, h.fitted(heading, 502, 18), h.GOLD)
	h.label("GAME PAUSED", p.x+32, p.y+82, 46)
	h.button("back", Rect2(p+Vector2(32,124), Vector2(526,58)), "RESUME", true, 26)
	_buttons(h, p+Vector2(32,194), 54, 23, [["save", "SAVE GAME"], ["load", "LOAD GAME"]])
	h.line(p+Vector2(32,269), p+Vector2(558,269), h.EDGE)
	var reference := [["help", "FIELD MANUAL"], ["extensions", "EXTENSIONS"], ["audio", "SOUND"]]
	if h.console or h.game.no_rush:
		reference.insert(1, ["economy", "CITY LEDGER"])
	_buttons(h, p+Vector2(32,290), 46, 19, reference)
	_buttons(h, p+Vector2(32,346), 46, 19, [["survey", "NEW GAME"], ["restart", "RESTART MISSION"]])
	h.line(p+Vector2(32,413), p+Vector2(558,413), h.EDGE)
	_buttons(h, p+Vector2(32,496), 46, 19, [["title", "MAIN MENU"], ["quit", "QUIT TO DESKTOP"]])
	_display(h, p+Vector2(32,434))
	h.label("Godot Engine   •   godotengine.org/license", p.x+32, p.y+586, 16, h.MUTED, -1, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)


static func slots(h) -> void:
	var saving: bool = h.menu == "save"
	var extent := Vector2(880, 756)
	var p: Vector2 = ((h.size - extent) / 2).round()
	h.panel(Rect2(p, extent))
	h.label("SAVE GAME" if saving else "LOAD GAME", p.x+32, maxf(p.y+47, 48), 46)
	# Continue can land here with the same explanation already in the row.
	var in_slot: bool = not saving and h.slots.any(func(entry): return entry.get("pack_issue") == h.save_error)
	if h.save_error.is_empty() or in_slot:
		var hint := "Choose a slot. Saving over a game replaces it." if saving else "Choose a game to load."
		h.label(hint, p.x+32, p.y+100, 18, h.MUTED, 816, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)
	else:
		# The error takes the hint's place, so the slots never move under the pointer.
		var strip := Rect2(p+Vector2(32,82), Vector2(816,36))
		h.box(strip, Color("35201c"), h.RED, 3)
		h.label(h.save_error, strip.position.x+14, strip.get_center().y-1, _fit(h.BODY, h.save_error, 788, 17), h.RED, 788, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)
	var latest := _latest(h.slots)
	for i in 5:
		var entry: Dictionary = h.slots[i] if i < h.slots.size() else {}
		var r := Rect2(p+Vector2(32, 132 + i*(SLOT_ROW+SLOT_GAP)), Vector2(816, SLOT_ROW))
		_slot(h, r, i, entry, saving, not latest.is_empty() and entry == latest)
	h.button("back", Rect2(p+Vector2(32,670), Vector2(200,54)), "BACK", false, 22)


static func _slot(h, r: Rect2, index: int, entry: Dictionary, saving: bool, newest: bool) -> void:
	var occupied: bool = entry.get("occupied", false)
	var valid: bool = occupied and entry.get("valid", false)
	var issue: String = entry.get("pack_issue", "") if not saving else ""
	var enabled := saving or (valid and issue.is_empty())
	var hover: bool = enabled and r.has_point(h.pointer)
	var x := r.position.x
	var y := r.position.y
	if not enabled:
		h.box(r, Color("171b1d"), Color("2d3437"), 3)
	elif hover:
		h.plate(r, Color("566064"), Color("363e41"), h.GOLD)
	else:
		h.plate(r, Color("384145"), Color("272e31"))
	var number := Rect2(x+10, y+10, 58, r.size.y-20)
	h.well(number)
	h.label(str(index+1), number.position.x, number.get_center().y-1, 36, h.GOLD if valid else Color("7c8485"), number.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	h.area(r, "slot/%d" % entry.get("slot", index) if enabled else "block")

	var left := x + 88
	var verb := "LOAD"
	if saving:
		verb = "REPLACE" if occupied else "SAVE HERE"
	if enabled:
		h.line(Vector2(r.end.x-132, y+18), Vector2(r.end.x-132, r.end.y-18), h.EDGE)
		h.label(verb, r.end.x-132, r.get_center().y-1, 21, h.GOLD if hover else h.WHITE, 132, HORIZONTAL_ALIGNMENT_CENTER)
	if not occupied:
		h.label("EMPTY", left, r.get_center().y-1, 24, h.WHITE if enabled else Color("7c8485"))
		return
	if not valid:
		h.label("UNREADABLE SAVE", left, y+33, 24, h.RED)
		h.label("Saving here replaces this file." if saving else "This file cannot be loaded.", left, y+64, 17, h.MUTED, 380, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)
		_stamp(h, entry, r, y+33, enabled)
		return

	var name := str(entry.get("map", "")).to_upper()
	var name_px: int = h.fitted(name, 330, 27, 17)
	name = _clipped(h.DISPLAY, name, 330, name_px)
	h.label(name, left, y+31, name_px)
	if newest:
		var after: float = left + h.DISPLAY.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, name_px).x + 14
		h.label("LATEST", after, y+32, 16, h.GOLD)
	if issue:
		_stamp(h, entry, r, y+31, false)
		var width := r.end.x - left - 20
		var px := 17
		while px > 13 and h.BODY.get_multiline_string_size(issue, HORIZONTAL_ALIGNMENT_LEFT, width, px).y > 45:
			px -= 1
		h.paragraph(issue, left, y+46, width, 2, h.RED, px)
		return
	var fighting: bool = entry.get("phase", "prep") == "combat"
	var mode := str(entry.get("mode", "")).replace("_", " ").capitalize()
	var detail := "%s    •    Wave %02d    •    " % [mode, entry.get("wave", 1)]
	var state := "In combat" if fighting else "Between waves"
	if mode == "Skirmish":
		var seconds := int(entry.get("time", 0))
		detail = "Skirmish    •    "
		if entry.get("wave", 0) == 0:
			detail += "%02d:%02d    •    " % [seconds / 60, seconds % 60]
		state = "At war" if fighting else "Ceasefire"
	h.label(detail, left, y+65, 17, Color("c9cfcd"), -1, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)
	var offset: float = h.BODY.get_string_size(detail, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	h.label(state, left+offset, y+65, 17, h.RED if fighting else h.GREEN, -1, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)
	_stamp(h, entry, r, y+31, true)
	# Credits and base size share the lower right, ahead of the action.
	var count: int = entry.get("buildings", 0)
	var built := "%d %s" % [count, "building" if count == 1 else "buildings"]
	var right := r.end.x - 152
	var built_w: float = h.BODY.get_string_size(built, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	h.label(built, right-built_w, y+65, 17, Color("c9cfcd"), -1, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)
	var credits := str(entry.get("credits", 0))
	var credits_w: float = h.DISPLAY.get_string_size(credits, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	var stock := right - built_w - 22 - credits_w
	h.label(credits, stock, y+65, 20, h.GOLD)
	h.bullion(Vector2(stock-14, y+66), 0.5)


static func _stamp(h, entry: Dictionary, r: Rect2, y: float, enabled: bool) -> void:
	var right := r.end.x - (152 if enabled else 20)
	h.label(_when(entry.get("saved_at", 0)), right-220, y, 17, h.MUTED, 220, HORIZONTAL_ALIGNMENT_RIGHT, h.BODY)


static func _when(unix: int) -> String:
	if unix <= 0:
		return ""
	var shift: int = Time.get_time_zone_from_system().bias * 60
	var now := int(Time.get_unix_time_from_system()) + shift
	var then := unix + shift
	var d := Time.get_datetime_dict_from_unix_time(then)
	var clock := "%02d:%02d" % [d.hour, d.minute]
	var days := floori(now / 86400.0) - floori(then / 86400.0)
	if days == 0:
		return "Today, " + clock
	if days == 1:
		return "Yesterday, " + clock
	var months := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	return "%d %s %d, %s" % [d.day, months[d.month-1], d.year, clock]


static func _latest(entries: Array) -> Dictionary:
	var found := {}
	for entry: Dictionary in entries:
		if entry.get("occupied", false) and entry.get("valid", false):
			if found.is_empty() or entry.get("saved_usec", 0) > found.get("saved_usec", 0):
				found = entry
	return found


## Equal buttons across the 526 pixel content width of the pause panel.
static func _buttons(h, at: Vector2, height: float, px: int, items: Array) -> void:
	var width: float = (526.0 - 12.0 * (items.size()-1)) / items.size()
	for i in items.size():
		h.button(items[i][0], Rect2(at + Vector2(i*(width+12), 0), Vector2(width, height)), items[i][1], false, px)


static func _entry(h, key: String, r: Rect2, text: String) -> void:
	var hover: bool = r.has_point(h.pointer)
	if hover:
		_fade(h, r, Color(1,1,1,0.15), Color(1,1,1,0))
		h.draw_rect(Rect2(r.position, Vector2(3, r.size.y)), h.GOLD)
	h.label(text, r.position.x+20, r.get_center().y-1, 27, h.WHITE if hover else Color("d3d8d5"))
	h.area(r, key)


static func _fade(h, r: Rect2, from: Color, to: Color) -> void:
	h.draw_polygon(
		[r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)],
		[from, to, to, from]
	)


## Eased falloff, without the visible edge of a two-stop gradient.
static func _scrim(h, width: float) -> void:
	var steps := 24
	for i in steps:
		var a := float(i) / steps
		var b := float(i+1) / steps
		var strip := Rect2(width*a, 0, width*(b-a), h.size.y)
		_fade(h, strip, _shade(a), _shade(b))


static func _shade(t: float) -> Color:
	return Color(0.035, 0.047, 0.053, 0.94 * (1.0 - smoothstep(0.3, 1.0, t)))


static func _fit(font: Font, text: String, width: float, px: int) -> int:
	while px > 13 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
		px -= 1
	return px


static func _clipped(font: Font, text: String, width: float, px: int) -> String:
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= width:
		return text
	while not text.is_empty() and font.get_string_size(text + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
		text = text.left(-1)
	return text.strip_edges() + "…"


## A block of ore held between two valley walls.
static func _insignia(h, at: Vector2, k: float) -> void:
	var light := Color("ffd98c")
	var gold: Color = h.GOLD
	var dark := Color("a8701f")
	var shell := [Vector2(-34,-56), Vector2(34,-56), Vector2(48,-42), Vector2(48,14), Vector2(0,56), Vector2(-48,14), Vector2(-48,-42)]
	h.draw_set_transform(at, 0, Vector2.ONE*k)
	_facet(h, shell, gold)
	_facet(h, _scaled(shell, 0.915), Color("14191b"))
	for side: float in [-1.0, 1.0]:
		# Each wall steps down to the valley floor, lit from the upper left.
		_facet(h, [Vector2(side*37,-22), Vector2(side*23,-10), Vector2(0,13), Vector2(0,43), Vector2(side*37,11)], gold if side < 0 else dark)
		_facet(h, [Vector2(side*37,-22), Vector2(side*37,-14), Vector2(0,21), Vector2(0,13)], light if side < 0 else gold)
	var top := Vector2(0,-42)
	var core := Vector2(0,-21)
	var base := Vector2(0,0)
	_facet(h, [top, core, Vector2(-19,-11), Vector2(-19,-32)], h.WHITE)
	_facet(h, [top, Vector2(19,-32), Vector2(19,-11), core], Color("b4bdbd"))
	_facet(h, [core, Vector2(19,-11), base, Vector2(-19,-11)], Color("717c7f"))
	h.draw_set_transform(Vector2.ZERO)


static func _scaled(points: Array, k: float) -> Array:
	return points.map(func(p: Vector2): return p*k)


## Filled polygons have hard edges, so an antialiased outline smooths them.
static func _facet(h, points: Array, color: Color) -> void:
	h.poly(points, color)
	h.draw_polyline(PackedVector2Array(points + [points[0]]), color, 1.0, true)
