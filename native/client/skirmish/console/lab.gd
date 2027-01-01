extends RefCounted
## The projects of a Research Lab, two for each level and only one of them to take.
## Every plate has its price, its time and what it does in a number. One that can't
## be started says what it waits for.
const Sidebar = preload("res://client/ui/sidebar.gd")
const Rulebook = preload("res://client/skirmish/console/rulebook.gd")
const Cards = preload("res://client/skirmish/console/cards.gd")
const MOST := 92.0
## The effect in the few words a low plate has room for.
const SHORT := {
	"mining": "Trucks carry {n}% more", "armor": "Vehicles +{n}% health", "loaders": "Guns reload {n}% faster",
	"ghost": "Traced {n}% slower", "grid": "Guns never go dark", "barrels": "Siege range +{n}%",
}
const TAGS := {
	"Already researched": "DONE", "Another Lab is working on it": "IN ANOTHER LAB", "Takes a second Lab": "NEEDS A SECOND LAB", "This Lab is busy": "ONE AT A TIME",
}


static func pairs(b: Dictionary) -> Array:
	return Rulebook.spec(b.kind).jobs.research.projects


static func keys(b: Dictionary) -> Array:
	return pairs(b).reduce(func(sum, pair): return sum + pair, []).map(func(id): return "research/" + id)


static func left(c, b: Dictionary) -> float:
	return Rulebook.Projects.seconds(b.project) * (1.0 - c.now(b, "research"))


static func face(c, b: Dictionary) -> Array:
	var list := [b.id, b.level, b.project, c.now(b, "research"), b.working]
	for key in keys(b):
		list.append(c.side.researchable(b.id, key.get_slice("/", 1)))
	return list


static func draw(c, r: Rect2, b: Dictionary) -> void:
	var h = c.h
	var levels := pairs(b)
	r = Sidebar.vented(h, r, levels.size() * (MOST + 6) - 6)
	var gap := 4.0 if r.size.y < 180 else 6.0
	var size := Vector2((r.size.x - gap) * 0.5, (r.size.y + gap) / levels.size() - gap)
	var slot := 0
	for i in levels.size():
		for j in levels[i].size():
			_plate(c, Rect2(r.position + Vector2(j * (size.x + gap), i * (size.y + gap)), size), b, levels[i][j], slot)
			slot += 1
		# One or the other, as long as this Lab can still choose.
		if levels[i].size() == 2 and not levels[i].any(func(id): return id in b.finished or id == b.project):
			var middle := Vector2(r.get_center().x, r.position.y + i * (size.y + gap) + size.y * 0.5)
			h.box(Rect2(middle - Vector2(8.5, 7), Vector2(17, 14)), Color("0b0e10"), Color("5b6568"), 6)
			h.label("OR", middle.x-8.5, middle.y-0.5, 11, h.MUTED, 17, Sidebar.CENTER)


static func _plate(c, r: Rect2, b: Dictionary, id: String, slot: int) -> void:
	var h = c.h
	var rules: Dictionary = Rulebook.Projects.spec(id)
	var reason: String = c.side.researchable(b.id, id)
	var hover: bool = r.has_point(h.pointer)
	var here: bool = b.project == id
	var done: bool = id in c.side.researched
	var broke := reason == "Insufficient credits"
	var open := reason == "" or broke
	var x := r.position.x + 8
	var right := r.end.x - 8
	var deep := r.size.y >= 80
	var step := (r.size.y - 2) / 3.0
	var y := r.position.y + (step * 0.5 + 1 if not deep else 13.0)
	if here:
		h.box(r, Color("162a31"), h.CYAN, 3)
		h.draw_rect(Rect2(r.position + Vector2(1,1), Vector2((r.size.x-2) * c.now(b, "research"), r.size.y-2)), Color("2c5a66"))
	elif done:
		h.box(r, Color("1c2d22"), Color("6fa581"), 3)
	elif open:
		h.plate(r, Color("566064") if hover else h.STEEL as Color, Color("363e41") if hover else h.STEEL_LOW as Color)
	else:
		h.box(r, Color("1a1f21"), Color("b9c0c0") if hover else Color("343b3e"), 3)
	h.area(r if not here else Rect2(r.position, Vector2(r.size.x-26, r.size.y)), "block" if here or done else "research/" + id)
	c.zone(r, "project/" + id)
	var tint: Color = h.GREEN if done else (h.WHITE if open or here else Sidebar.QUIET)
	h.keycap(Rect2(x-3, y-6.5, 13, 13), str(slot+1))
	Sidebar.title(h, rules.name.to_upper(), x+14, y, right - x - 14 - (20 if here or done else 0), tint, 14, 11)
	if done:
		h.draw_polyline([Vector2(right-12, y), Vector2(right-8, y+4), Vector2(right, y-5)], h.GREEN, 2.4, true)
	# What it does takes the middle, in one line or in two.
	if deep:
		h.paragraph(rules.text, x, y+12, right-x-4, 3, h.WHITE if open or here or done else h.MUTED, 12)
	else:
		var short := str(SHORT.get(id, rules.text)).format({"n": absi(roundi((rules.get("factor", 1.0) - 1.0) * 100))})
		h.label(Sidebar.cut(short, right-x, 12, h.BODY), x, y+step, 12, h.WHITE if open or here or done else h.MUTED, -1, Sidebar.LEFT, h.BODY)
	var foot := r.end.y - (step * 0.5 + 1 if not deep else 13.0)
	if here:
		h.button("abandon", Rect2(r.end.x-23, r.position.y+3, 20, minf(20, r.size.y-6)), "×", false, 16)
		h.label("%d%%" % floori(c.now(b, "research") * 100), x, foot, 14, h.CYAN if b.working else h.RED, -1, Sidebar.LEFT, Sidebar.figures())
		h.label("%s left" % Rulebook.seconds(left(c, b)) if b.working else "Stopped", x, foot, 12, h.WHITE, right-x, Sidebar.RIGHT, h.BODY)
		return
	if not open:
		var tag: String = TAGS.get(reason, reason.to_upper().replace("REQUIRES ", ""))
		if not done:
			Cards.padlock(h, Vector2(x+3, foot), h.GOLD)
		h.label(tag, x + (0 if done else 11), foot, 12, h.GREEN if done else h.GOLD)
		return
	h.bullion(Vector2(x+6, foot+0.5), 0.34)
	h.label(Sidebar.grouped(rules.price), x+16, foot, 14, h.GOLD if not broke else h.RED, -1, Sidebar.LEFT, Sidebar.figures())
	var time := Rulebook.seconds(Rulebook.Projects.seconds(id))
	h.label(time, x, foot, 13, h.MUTED, right-x, Sidebar.RIGHT)
	Sidebar.clock(h, Vector2(right - 9 - Sidebar.span(time, 13), foot), h.MUTED)


## The running project on the building's own panel, which stays while the deck
## shows cards.
static func gauge(c, r: Rect2, b: Dictionary) -> void:
	var h = c.h
	h.well(r)
	var y := r.get_center().y - 0.5
	if b.project == "":
		var reasons := keys(b).map(func(key): return c.side.researchable(b.id, key.get_slice("/", 1)))
		var any := "" in reasons or "Insufficient credits" in reasons
		var text := "PICK A PROJECT" if any else "NOTHING LEFT FOR THIS LAB"
		if not b.working:
			text = b.why.to_upper()
		elif not any and reasons.any(func(reason): return reason.begins_with("Requires level")):
			text = "UPGRADE FOR MORE PROJECTS"
		elif not any and "Another Lab is working on it" in reasons:
			text = "RESEARCH IN ANOTHER LAB"
		h.label(text, r.position.x, y, 14, h.GOLD if any else h.MUTED, r.size.x, Sidebar.CENTER)
		return
	h.draw_rect(Rect2(r.position + Vector2(1,1), Vector2((r.size.x-2) * c.now(b, "research"), r.size.y-2)), Color("2c5a66"))
	h.draw_rect(Rect2(r.position.x+1, r.end.y-3, (r.size.x-2) * c.now(b, "research"), 2), h.CYAN)
	h.label(Rulebook.Projects.spec(b.project).name.to_upper(), r.position.x+10, y, 15, h.WHITE)
	h.label("%s left" % Rulebook.seconds(left(c, b)) if b.working else "Stopped", r.position.x, y, 13, h.CYAN if b.working else h.RED, r.size.x-10, Sidebar.RIGHT, h.BODY)
