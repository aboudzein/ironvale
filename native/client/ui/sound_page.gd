extends RefCounted
## How loud the music and the effects are, and who made the music.
## Each row is ten steps. A click on a step sets it, and the ends go one up or down.
const STEPS := 10
const ROWS := [["music", "MUSIC", "music_available"], ["effects", "EFFECTS", "sound_available"]]


static func draw(h) -> void:
	var rows := ROWS.filter(func(row: Array) -> bool: return h.get(row[2]))
	var extent := Vector2(640, 290 + rows.size() * 84)
	var p: Vector2 = ((h.size - extent) / 2).round()
	h.panel(Rect2(p, extent))
	h.label("FIELD COMMAND   /   AUDIO", p.x+32, p.y+35, 17, h.CYAN)
	h.label("SOUND", p.x+32, p.y+78, 44)
	var y := p.y + 128
	for row: Array in rows:
		_slider(h, Vector2(p.x+32, y), row[0], row[1])
		y += 84
	h.label("M turns everything off and on while you play." if rows else "This copy of the game has no sound.", p.x+32, y+12, 17, h.MUTED, 576, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)
	h.line(Vector2(p.x+32, y+42), Vector2(p.x+608, y+42), h.EDGE)
	h.button("back", Rect2(p.x+32, y+68, 200, 54), "BACK", true, 22)
	h.button("mute", Rect2(p.x+244, y+68, 176, 54), "TURN ON" if h.muted else "TURN OFF", false, 20, rows.is_empty())
	if h.music_available:
		h.button("credits", Rect2(p.x+432, y+68, 176, 54), "CREDITS", false, 20)


static func _slider(h, at: Vector2, key: String, title: String) -> void:
	var step := roundi(h.volumes.get(key, 1.0) * STEPS)
	h.label(title, at.x, at.y+12, 23, h.MUTED if h.muted else h.WHITE)
	h.label("OFF" if step == 0 or h.muted else "%d%%" % (step * 100 / STEPS), at.x+476, at.y+12, 21, h.MUTED if h.muted else h.GOLD, 100, HORIZONTAL_ALIGNMENT_RIGHT)
	h.button("volume/%s/%d" % [key, step-1], Rect2(at.x, at.y+30, 46, 38), "−", false, 26, step == 0)
	h.button("volume/%s/%d" % [key, step+1], Rect2(at.x+530, at.y+30, 46, 38), "+", false, 26, step == STEPS)
	for i in STEPS:
		var slot := Rect2(at.x+56 + i*46.6, at.y+30, 44.6, 38)
		h.well(slot)
		if i < step:
			h.draw_rect(slot.grow(-4), h.MUTED if h.muted else h.GOLD)
		if slot.has_point(h.pointer):
			h.draw_rect(slot.grow(-4), Color(1,1,1,0.18))
		h.area(slot, "volume/%s/%d" % [key, i+1])


## The tracks that were mixed each get a line, because their license asks for it. Single
## recorded notes are free of that, and the pieces they play share one sentence.
static func credits(h) -> void:
	var lines := []
	var written := []
	var players := []
	for source: Node in h.get_tree().get_nodes_in_group("ironvale_music"):
		for line: Dictionary in source.credits():
			if line.license != "CC0":
				lines.append(line)
				continue
			for title: String in line.get("pieces", []):
				if "“%s”" % title not in written:
					written.append("“%s”" % title)
			if line.author not in players:
				players.append(line.author)
	var rows := ceili(lines.size() / 2.0)
	var extent := Vector2(840, 320 + rows * 62 + (58 if written else 0))
	var p: Vector2 = ((h.size - extent) / 2).round()
	h.panel(Rect2(p, extent))
	h.label("FIELD COMMAND   /   AUDIO", p.x+32, p.y+35, 17, h.CYAN)
	h.label("MUSIC CREDITS", p.x+32, p.y+78, 44)
	h.paragraph("Ironvale’s music is mixed from the tracks below. They were cut, changed and joined, and drums, machines and voices were added.", p.x+32, p.y+112, 776, 2, h.WHITE, 18)
	for i in lines.size():
		var at := p + Vector2(32 + (i % 2) * 396, 190 + floori(i / 2.0) * 62)
		h.label(lines[i].title, at.x, at.y, h.fitted(lines[i].title, 376, 22), h.GOLD)
		h.label("%s    •    %s    •    %s" % [lines[i].author, lines[i].site, lines[i].license], at.x, at.y+24, 16, h.MUTED, 380, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)
	var y := p.y + 184 + rows * 62
	if written:
		h.paragraph("%s %s written for Ironvale. Notes recorded by %s play %s, and everybody may use them (CC0)." % [_list(written),
			"were" if written.size() > 1 else "was", _list(players), "them" if written.size() > 1 else "it"], p.x+32, y-2, 776, 2, h.WHITE, 18)
		y += 58
	h.label("CC BY 4.0 is the Creative Commons Attribution license: creativecommons.org/licenses/by/4.0", p.x+32, y+10, 16, h.MUTED, 776, HORIZONTAL_ALIGNMENT_LEFT, h.BODY)
	h.line(Vector2(p.x+32, y+36), Vector2(p.x+808, y+36), h.EDGE)
	h.button("back", Rect2(p.x+32, y+58, 200, 54), "BACK", true, 22)


static func _list(names: Array) -> String:
	return names[0] if names.size() == 1 else "%s and %s" % [", ".join(names.slice(0, -1)), names[-1]]
