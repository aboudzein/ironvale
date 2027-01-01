extends RefCounted
## Trouble and good news, stacked at the left edge of the battlefield. Each one
## remembers where it happened, so a click or a key takes the camera there.
const Sidebar = preload("res://client/ui/sidebar.gd")
const Rulebook = preload("res://client/skirmish/console/rulebook.gd")
const MOST := 5
const LIFE := 14.0
const FADE := 2.0
const SLIDE := 0.25
const FRESH := 6.0
const ROW := Vector2(252, 38)
const TOP := 66.0
const TINTS := {
	"attack": Color("f5775a"), "power": Color("f3a14a"), "ready": Color("93d49b"),
	"lost": Color("f5775a"), "blocked": Color("efb84a"),
}
var notes := []
var _clock := 0.0
var _count := 0
var _last := 0


## Battle time. It stops with the game, so nothing fades behind a menu.
func tick(c) -> void:
	# A loss still points to the battlefield. Other reports need a live subject.
	notes = notes.filter(func(note):
		if note.kind == "power":
			return not c.side.dark.is_empty()
		return note.kind == "lost" or not note.id or c.game.find(note.id).get("owner") == c.side.id)
	var now := Time.get_ticks_msec()
	if c.h.menu == "" and _last > 0:
		advance(minf((now - _last) / 1000.0, 0.1))
	_last = now
	# An alert the commander is reading must not vanish under the pointer.
	for i in notes.size() if c.h.menu == "" else 0:
		if _place(i).has_point(c.h.pointer):
			notes[i].at = maxf(notes[i].at, _clock - LIFE + FADE + 1.0)


func clock() -> float:
	return _clock


func advance(dt: float) -> void:
	_clock += dt
	notes = notes.filter(func(note): return age(note) < LIFE)


func age(note: Dictionary) -> float:
	return _clock - note.at


func fresh() -> Array:
	return notes.filter(func(note): return age(note) < FRESH)


## Call once a frame with the events the simulation just produced.
func hear(c, events: Array) -> void:
	# A dead unit is gone by now, but the event of its death still has its kind.
	var fallen := {}
	var reported := {}
	for event: Dictionary in events:
		if event.type == "alert" and event.kind == "lost":
			reported[event.get("id", 0)] = true
		if event.type in ["destroy", "collapse", "truck_lost"]:
			fallen[event.get("id", 0)] = event.get("kind", "truck")
	for event: Dictionary in events:
		# Nearby losses share one warning in the simulation. Each fallen
		# building still needs its own button to rebuild that particular site.
		if event.type == "collapse" and not reported.has(event.id):
			event = event.merged({"type": "alert", "kind": "lost"}, true)
		if event.type != "alert" or event.get("side", c.side.id) != c.side.id:
			continue
		var id: int = event.get("id", 0)
		if fallen.has(id):
			event = event.merged({"what": fallen[id]})
		notes = notes.filter(func(note): return note.kind != event.kind or note.id != id or id == 0)
		_count += 1
		notes.push_front({
			"key": "alert/%d" % _count, "kind": event.kind, "id": id, "pos": event.pos, "at": _clock,
			"tint": TINTS.get(event.kind, TINTS.blocked), "text": _wording(c, event), "detail": _detail(c, event),
		})
	if notes.size() > MOST:
		notes.resize(MOST)


## Buildings that fell are gone from the lists, but their ruins still know.
static func _subject(c, event: Dictionary) -> Dictionary:
	var thing: Dictionary = c.game.find(event.get("id", 0))
	if thing.is_empty():
		for ruin: Dictionary in c.game.ruins:
			if ruin.id == event.get("id", 0):
				return ruin
	if thing.is_empty() and event.has("what"):
		return {"kind": event.what}
	return thing


static func _wording(c, event: Dictionary) -> String:
	var thing := _subject(c, event)
	var title := Rulebook.name(thing.kind) if thing.has("kind") else ""
	match event.kind:
		"attack": return "%s under attack" % (title if title else "Base")
		"power": return "Low power"
		"ready": return "%s ready" % (title if title else "Work")
		"lost": return "%s lost" % (title if title else "Unit")
		"blocked": return "%s is waiting" % (title if title else "Work")
	return title if title else str(event.kind).capitalize()


static func _detail(c, event: Dictionary) -> String:
	var thing := _subject(c, event)
	match event.kind:
		"power":
			var dark: int = c.side.dark.size()
			return "%d building%s switched off" % [dark, "" if dark == 1 else "s"] if dark > 0 else "Demand is above supply"
		"attack":
			if thing.get("max_hp", 0) > 0:
				return "%d%% health left" % ceili(100.0 * thing.hp / thing.max_hp)
		"blocked":
			return str(thing.get("why", "")) if str(thing.get("why", "")) != "" else "Check exit and rally point"
		"ready":
			if thing.get("level", 1) > 1 and thing.has("stats"):
				return "Now at level %d" % thing.level
			return "Construction finished" if thing.has("stats") else "Waiting for orders"
	return ""


## Rebuilding needs an Engineering Yard, not only the headquarters' own crew. The
## Yard counts in a power cut too, or a lost plant could never come back.
static func _yard(c) -> bool:
	return c.mine.any(func(b: Dictionary) -> bool: return b.ready and b.id != c.side.hq and b.stats.has("builders"))


static func _place(i: int) -> Rect2:
	return Rect2(14, TOP + i * (ROW.y + 6), ROW.x, ROW.y)


## Where each alert leads, for clicks and keys.
func point(positions: Dictionary) -> void:
	for note: Dictionary in notes:
		positions[note.key] = note.pos


## A row moves while it slides in and changes while it fades. In between it only
## matters which rows there are and what they offer.
func face(c) -> Array:
	var list := [c.h.menu]
	for note: Dictionary in notes:
		var old := age(note)
		var left := LIFE - old
		var moving := old if old < SLIDE else (ceilf(left * 20) if left < FADE else 0.0)
		var ruin := _ruin(c, note)
		list.append([note.key, moving, ruin.get("id", 0), ruin and c.side.credits >= Rulebook.structures.price(ruin.kind)])
	return list


func draw(c) -> void:
	var h = c.h
	if h.menu != "":
		return
	for i in notes.size():
		var note: Dictionary = notes[i]
		var left := LIFE - age(note)
		var ruin := _ruin(c, note)
		if note.kind == "lost":
			note.detail = "Can be rebuilt" if ruin else "Destroyed"
		var r := _place(i)
		var hover: bool = r.has_point(h.pointer)
		# The row slides in, but it can be clicked where it will stop.
		var slide := 1.0 - ease(clampf(age(note) / SLIDE, 0, 1), 0.3)
		var alpha := clampf(left / FADE, 0, 1) * (1.0 - slide)
		_row(h, Rect2(r.position - Vector2(slide * 60, 0), r.size), note, alpha, hover, i == 0)
		h.area(r, note.key)
		if not ruin.is_empty():
			var again := Rect2(r.end.x + 5, r.position.y, 82, ROW.y)
			h.button("rebuild/%d" % ruin.id, again, "")
			h.label("REBUILD", again.position.x, again.position.y+13, 15, h.WHITE, again.size.x, Sidebar.CENTER)
			var price: int = Rulebook.structures.price(ruin.kind)
			var w := Sidebar.span(Sidebar.grouped(price), 14, Sidebar.figures())
			h.bullion(Vector2(again.get_center().x - w * 0.5 - 4, again.position.y+27), 0.34)
			h.label(Sidebar.grouped(price), again.get_center().x - w * 0.5 + 6, again.position.y+27, 14, h.GOLD if c.side.credits >= price else h.RED, -1, Sidebar.LEFT, Sidebar.figures())


static func _ruin(c, note: Dictionary) -> Dictionary:
	if note.kind != "lost":
		return {}
	for ruin: Dictionary in c.game.ruins:
		if ruin.id == note.id and ruin.owner == c.side.id:
			return ruin if _yard(c) else {}
	return {}


static func _row(h, r: Rect2, note: Dictionary, alpha: float, hover: bool, newest: bool) -> void:
	var tint: Color = note.tint
	h.draw_rect(Rect2(r.position + Vector2(0,3), r.size).grow(1), Color(0,0,0,0.28 * alpha))
	h.draw_rect(r, Color(Color("1d2528") if hover else Color("12181b"), 0.94 * alpha))
	h.draw_rect(r, Color(tint if hover else Color("475256"), alpha), false, 1.0)
	h.draw_rect(Rect2(r.position, Vector2(38, r.size.y)), Color(tint.darkened(0.62), 0.9 * alpha))
	h.draw_rect(Rect2(r.position, Vector2(3, r.size.y)), Color(tint, alpha))
	_glyph(h, note.kind, r.position + Vector2(21, r.size.y * 0.5), Color(tint.lightened(0.2), alpha))
	var room := r.size.x - 50 - (36 if newest else 0)
	var px: int = h.fitted(note.text, room, 18, 14)
	var single: bool = note.detail == ""
	h.label(Sidebar.cut(note.text, room, px), r.position.x+47, r.position.y + (19 if single else 12), px, Color(h.WHITE, alpha))
	if not single:
		h.label(Sidebar.cut(note.detail, r.size.x-56, 13, h.BODY), r.position.x+47, r.position.y+28, 13, Color(h.MUTED, alpha), -1, Sidebar.LEFT, h.BODY)
	if newest and alpha > 0.5:
		h.keycap(Rect2(r.end.x-36, r.position.y+5, 31, 14), "BKSP", hover)


static func _glyph(h, kind: String, at: Vector2, tint: Color) -> void:
	match kind:
		"attack":
			h.draw_arc(at, 7.5, 0, TAU, 24, tint, 1.8, true)
			for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				h.line(at + d * 4.5, at + d * 11, tint, 1.8)
		"power":
			h.bolt(at, 11, tint)
		"ready":
			h.draw_polyline([at + Vector2(-8,0), at + Vector2(-2.5,6), at + Vector2(8.5,-6)], tint, 3.0, true)
		"lost":
			for d in [Vector2(1,1), Vector2(1,-1)]:
				h.line(at - d * 6.5, at + d * 6.5, tint, 3.0)
		_:
			h.draw_polyline([at + Vector2(0,-9), at + Vector2(10,8), at + Vector2(-10,8), at + Vector2(0,-9)], tint, 1.8, true)
			h.draw_rect(Rect2(at + Vector2(-1,-3), Vector2(2,6)), tint)
			h.draw_rect(Rect2(at + Vector2(-1,4.5), Vector2(2,2)), tint)
