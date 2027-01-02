extends RefCounted
## Trouble and good news, stacked at the left edge of the battlefield. Each one
## remembers where it happened, so a click or a key takes the camera there. A
## break-in stays on top until the intruder is out, with both ways to end it. So do
## aircraft without a pad, until they have one or are lost.
const Sidebar = preload("res://client/ui/sidebar.gd")
const Rulebook = preload("res://client/skirmish/console/rulebook.gd")
const Hacks = preload("res://client/skirmish/console/hacks.gd")
const Tray = preload("res://client/skirmish/console/tray.gd")
const Wing = preload("res://client/skirmish/console/wing.gd")
const Fleet = preload("res://client/skirmish/console/fleet.gd")
const Arsenal = preload("res://client/skirmish/console/arsenal.gd")
## What stays until it is over, above everything that only happened.
const URGENT := ["breach", "fuel", "fired"]
const MOST := 5
const LIFE := 14.0
const FADE := 2.0
const SLIDE := 0.25
const FRESH := 6.0
const ROW := Vector2(252, 38)
const BREACH := Vector2(286, 56)
## A loss that took others with it names them in two lines.
const WRECK := Vector2(286, 54)
const GAP := 6.0
## Frames between two looks at how far an intruder is.
const BEAT := 4
const TOP := 66.0
const TINTS := {
	"attack": Color("f5775a"), "power": Color("f3a14a"), "ready": Color("93d49b"),
	"lost": Color("f5775a"), "blocked": Color("efb84a"), "breach": Color("ff5c48"), "traced": Color("86cbd8"), "shut": Color("efb84a"),
	"air": Color("ff6f9c"), "fuel": Color("ffe066"), "sea": Color("5fb4ff"),
	"silo": Color("ff8f5a"), "fired": Color("ff4a3d"), "stopped": Color("7ee6b8"), "armed": Color("a9e4ff"),
}
var notes := []
var _clock := 0.0
var _count := 0
var _last := 0
var _beat := 0
# Where each note is drawn. Those without room are left out.
var _rows := []
# Whether somebody is on defense, and if not, why nobody can be.
var _guard := []


## Battle time. It stops with the game, so nothing fades behind a menu.
func tick(c) -> void:
	# A loss still points to the battlefield. Other reports need a live subject.
	notes = notes.filter(func(note):
		if note.kind == "power":
			return not c.side.dark.is_empty()
		if note.kind == "shut" and c.game.find(note.id).get("on", true):
			return false
		if note.kind == "traced":
			return not c.game.find(note.id).is_empty()
		if note.kind == "fuel":
			return _stranded(c, note)
		# The other side's Silo is none of our buildings, and a missile isn't one at all.
		if note.kind in ["silo", "armed"]:
			return c.side.countdowns().any(func(row):
				return row.id == note.id and (row.left <= 0) == note.ready and (row.side == c.side.id) == (note.kind == "armed"))
		if note.kind == "fired":
			return c.side.missiles().any(func(row): return row.id == note.id)
		return note.kind in ["lost", "stopped"] or not note.id or c.game.find(note.id).get("owner") == c.side.id)
	_beat = (_beat + 1) % BEAT
	if _beat == 0 or _rows.is_empty() or notes.any(func(note):
			return note.kind == "breach" and c.game.find(note.id).get("breaches", []).size() != note.count):
		_watch(c)
		if not notes.any(func(note): return note.kind == "fuel"):
			_stranded(c)
	var now := Time.get_ticks_msec()
	if c.h.menu == "" and _last > 0:
		advance(minf((now - _last) / 1000.0, 0.1))
	_last = now
	# An alert the commander is reading must not vanish under the pointer.
	for i in mini(_rows.size(), notes.size()) if c.h.menu == "" else 0:
		if _rows[i].has_point(c.h.pointer):
			notes[i].at = maxf(notes[i].at, _clock - LIFE + FADE + 1.0)


## Follow every intruder, and notice those that were there before this screen was.
func _watch(c) -> void:
	for b: Dictionary in c.mine:
		if b.owner == c.side.id and not b.get("breaches", []).is_empty() and c.game.find(b.id) and not notes.any(func(note): return note.kind == "breach" and note.id == b.id):
			_add(c, {"type": "alert", "kind": "breach", "id": b.id, "pos": b.pos})
	for note: Dictionary in notes.duplicate():
		if note.kind == "fired":
			# The same words as on the banner, also when something falls or is built there.
			note.detail = Arsenal.whereabouts(c, note.pos)
		if note.kind != "breach":
			continue
		var b: Dictionary = c.game.find(note.id)
		if b.get("breaches", []).is_empty():
			notes.erase(note)
			# Whoever pulled the plug should not forget to put it back.
			if b and not b.on and b.ready:
				_add(c, {"type": "alert", "kind": "shut", "id": b.id, "pos": b.pos})
			continue
		note.inside = Hacks.foremost(b.breaches).duplicate()
		note.count = b.breaches.size()
		note.text = _wording(c, note)
		note.detail = Hacks.harm(note.inside.op)
	_guard = [c.hackers().any(func(each): return each.op == "defend"), c.defenseless()] if notes.any(func(note): return note.kind == "breach") else []


## One row for all of them. Follow the shortest clock on the very frame a
## plane falls or finds a pad, even before the next count of the army.
func _stranded(c, note := {}) -> bool:
	var first := {}
	var count := 0
	for u: Dictionary in c.game.units:
		if u.get("left", 0) <= 0 or u.hp <= 0 or u.owner != c.side.id:
			continue
		count += 1
		if not first or u.left < first.left or u.left == first.left and u.id < first.id:
			first = u
	if not first:
		return false
	if not note:
		_add(c, {"type": "alert", "kind": "fuel", "id": first.id, "pos": first.pos, "count": count})
		return true
	note.merge({"id": first.id, "pos": first.pos, "count": count}, true)
	note.text = _wording(c, note)
	return true


## Hand out the places from the top, as far as the tray below leaves room.
func _settle(c) -> void:
	_rows = []
	var y := TOP
	var floor_y: float = c.h.size.y - 20 - Tray.height(c)
	for note: Dictionary in notes:
		var size := BREACH if note.kind == "breach" else (Vector2(BREACH.x, ROW.y) if note.kind == "fuel" else (WRECK if note.wreck else ROW))
		if y + size.y > floor_y:
			return
		_rows.append(Rect2(Vector2(14, y), size))
		y += size.y + GAP


## All of the left edge that the rows and their buttons take.
func place() -> Rect2:
	return Rect2(0, TOP - 4, 422, (_rows.back().end.y if not _rows.is_empty() else TOP) - TOP + 12)


func clock() -> float:
	return _clock


func advance(dt: float) -> void:
	_clock += dt
	notes = notes.filter(func(note): return note.kind in URGENT or age(note) < LIFE)


func age(note: Dictionary) -> float:
	return _clock - note.at


func fresh() -> Array:
	return notes.filter(func(note): return age(note) < FRESH)


## Call once a frame with the events the simulation just produced.
func hear(c, events: Array) -> void:
	# A dead unit is gone by now, but the event of its death still has its kind.
	var fallen := {}
	var dry := {}
	var reported := {}
	var found := {}
	for event: Dictionary in events:
		if event.type == "alert" and event.kind == "lost":
			reported[event.get("id", 0)] = true
		if event.type in ["destroy", "sunk", "collapse", "truck_lost"]:
			fallen[event.get("id", 0)] = event.get("kind", "truck")
			if event.get("layer", "") == "sea":
				dry[event.id] = "Sunk"
			if event.get("layer", "") == "air":
				dry[event.id] = "Ran out of fuel" if event.get("why", "") == "fuel" else "Shot down"
		if event.type == "hack" and event.state == "cut" and event.get("side", c.side.id) == c.side.id:
			for each: Dictionary in c.hackers():
				if each.id == event.id:
					var origin: int = each.seat if each.seat else each.unit
					if not found.has(origin):
						found[origin] = []
					found[origin].append(Hacks.callsign(c, event.id))
					break
	for event: Dictionary in events:
		# Nearby losses share one warning in the simulation. Each fallen
		# building still needs its own button to rebuild that particular site.
		if event.type == "collapse" and not reported.has(event.id):
			event = event.merged({"type": "alert", "kind": "lost"}, true)
		if event.type == "intercepted" and event.get("what") == "missile" and event.get("side", c.side.id) == c.side.id:
			event = event.merged({"type": "alert", "kind": "stopped", "id": event.get("by", 0)}, true)
		if event.type == "silo" and event.get("left", 1) <= 0 and c.game.find(event.get("id", 0)).get("owner") == c.side.id:
			event = event.merged({"type": "alert", "kind": "armed", "side": c.side.id}, true)
		if event.type != "alert" or event.get("side", c.side.id) != c.side.id:
			continue
		var id: int = event.get("id", 0)
		if fallen.has(id):
			event = event.merged({"what": fallen[id], "end": dry.get(id, "Destroyed")})
		if event.kind == "traced":
			event = event.merged({"signs": found.get(id, [])})
		if event.kind == "breach" and c.game.find(id).get("breaches", []).is_empty():
			continue
		if event.kind == "fuel":
			_stranded(c)
			continue
		_add(c, event)
		if event.kind == "breach":
			_watch(c)


func _add(c, event: Dictionary) -> void:
	var id: int = event.get("id", 0)
	notes = notes.filter(func(note): return note.kind != event.kind or event.kind != "fuel" and (note.id != id or id == 0))
	_count += 1
	var note := {
		"key": "alert/%d" % _count, "kind": event.kind, "id": id, "pos": event.get("pos", c.NOWHERE), "at": _clock,
		"tint": TINTS.get(event.kind, TINTS.blocked), "text": _wording(c, event), "detail": _detail(c, event), "end": event.get("end", "Destroyed"), "wreck": not event.get("aboard", []).is_empty(),
	}
	if event.kind in ["silo", "armed"]:
		note.ready = event.get("left", 0) <= 0
	# Break-ins and lost pads stand above everything that only happened.
	var urgent := notes.filter(func(other): return other.kind in URGENT).size()
	if event.kind == "breach":
		note.merge({"inside": Hacks.foremost(c.game.find(id).breaches).duplicate(), "count": 1})
		notes.push_front(note)
		return
	if event.kind == "fired":
		notes.push_front(note)
		return
	if event.kind == "fuel":
		notes.insert(notes.filter(func(other): return other.kind in ["breach", "fired"]).size(), note)
		return
	notes.insert(urgent, note)
	if notes.size() > MOST + urgent:
		notes.resize(MOST + urgent)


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
		"breach": return "Break-in at %s" % title if event.get("count", 1) < 2 else "%d hackers in %s" % [event.count, title]
		"shut": return "%s is off" % title
		"sea": return "Ship near %s" % (title if title else "your base")
		"air": return "Aircraft near %s" % (title if title else "your base")
		"silo": return "Their missile is ready" if event.get("left", 0) <= 0 else "They build a missile"
		"fired": return "Our missile is in the air" if _ours(c, event) else "Missile on its way"
		"stopped": return "Their missile was shot down" if c.game.find(event.id).get("owner") == c.side.id else "Our missile was shot down"
		"armed": return "Our missile is ready"
		"fuel": return "%s has no pad" % title if event.get("count", 1) < 2 else "%d aircraft have no pad" % event.count
		"traced":
			if thing.get("owner") == c.side.id:
				var signs: Array = event.get("signs", [])
				if signs.size() > 1:
					return "%d hackers were traced" % signs.size()
				return "%s was traced" % signs[0] if signs else "We were traced"
			return "%s found" % title
	return title if title else str(event.kind).capitalize()


static func _detail(c, event: Dictionary) -> String:
	var thing := _subject(c, event)
	match event.kind:
		"lost":
			if event.get("aboard", []):
				return "Down with it: " + Fleet.manifest(event.aboard)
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
		"shut": return "The intruders are out"
		"silo": return "It can hit any place now" if event.get("left", 0) <= 0 else "Ready in %s" % Rulebook.seconds(event.left)
		"fired": return Arsenal.whereabouts(c, event.pos)
		"stopped": return Rulebook.name(thing.kind) if thing.get("owner") == c.side.id else "Interceptors stand near"
		"armed": return "Click to go to the Silo"
		"fuel": return "A free pad saves it"
		"traced":
			if thing.get("owner") != c.side.id:
				return "Their hacker sat here"
			return "They know this building now" if thing.has("stats") and thing.has("ready") else "They can see this squad now"
	return ""


static func _ours(c, event: Dictionary) -> bool:
	return c.side.missiles().any(func(row): return row.id == event.id and row.side == c.side.id)


## Rebuilding needs an Engineering Yard, not only the headquarters' own crew. The
## Yard counts in a power cut too, or a lost plant could never come back.
static func _yard(c) -> bool:
	return c.mine.any(func(b: Dictionary) -> bool: return b.ready and b.id != c.side.hq and b.stats.has("builders"))


## Where each alert leads, for clicks and keys.
func point(positions: Dictionary) -> void:
	for note: Dictionary in notes:
		if note.pos != Vector2(-1, -1):
			positions[note.key] = note.pos


## A row moves while it slides in and changes while it fades. In between it only
## matters which rows there are and what they offer.
func face(c) -> Array:
	# The tray has been looked at by now, so its height is the one of this frame.
	_settle(c)
	var list := [c.h.menu]
	for note: Dictionary in notes:
		var old := age(note)
		var left := LIFE - old
		# A row that has arrived must not look like one that is about to.
		var moving := old if old < SLIDE else (ceilf(left * 20) if left < FADE else SLIDE)
		if note.kind == "breach":
			list.append([note.key, minf(old, SLIDE), note.text, note.detail, note.inside.op, _guard])
			continue
		if note.kind == "fuel":
			list.append([note.key, minf(old, SLIDE), note.text, note.id])
			continue
		if note.kind == "fired":
			list.append([note.key, minf(old, SLIDE), note.text, note.detail])
			continue
		var ruin := _ruin(c, note)
		list.append([note.key, moving, ruin.get("id", 0), ruin.get("burn", 0) > 0, ruin and c.side.credits >= Rulebook.structures.price(ruin.kind)])
	return list + _rows


func draw(c) -> void:
	var h = c.h
	if h.menu != "":
		return
	var newest := notes.find_custom(func(note): return note.pos != c.NOWHERE)
	for i in mini(_rows.size(), notes.size()):
		var note: Dictionary = notes[i]
		var left := LIFE - age(note) if note.kind not in URGENT else LIFE
		var ruin := _ruin(c, note)
		var burns: bool = ruin.get("burn", 0) > 0
		if note.kind == "lost" and not note.wreck:
			note.detail = ("Still burning" if burns else "Can be rebuilt") if ruin else str(note.end)
		var r: Rect2 = _rows[i]
		var hover: bool = r.has_point(h.pointer)
		# The row slides in, but it can be clicked where it will stop.
		var slide := 1.0 - ease(clampf(age(note) / SLIDE, 0, 1), 0.3)
		var alpha := clampf(left / FADE, 0, 1) * (1.0 - slide)
		_row(h, Rect2(r.position - Vector2(slide * 60, 0), r.size), note, alpha, hover, i == newest)
		h.area(r, note.key if note.pos != c.NOWHERE else "block")
		if note.kind == "breach":
			# It comes in with its row, and runs by itself from then on.
			if slide > 0:
				_countdown(c, Rect2(r.position - Vector2(slide * 60, 0), r.size), note.id, alpha)
			else:
				h.above.append(func(): _countdown(c, r, note.id, 1.0))
			_answers(c, Rect2(r.end.x + 5, r.position.y, 104, r.size.y), note)
		elif note.kind == "fuel":
			if slide > 0:
				_fuel(c, Rect2(r.position - Vector2(slide * 60, 0), r.size), note.id, alpha)
			else:
				h.above.append(func(): _fuel(c, r, note.id, 1.0))
		elif note.kind == "shut":
			h.button("wake/%d" % note.id, Rect2(r.end.x + 5, r.position.y, 104, ROW.y), "SWITCH ON", false, 15)
		if not ruin.is_empty():
			var again := Rect2(r.end.x + 5, r.position.y, 82, ROW.y)
			h.button("rebuild/%d" % ruin.id, again, "", false, 20, burns)
			h.label("REBUILD", again.position.x, again.position.y+13, 15, h.WHITE if not burns else Color("7c8485"), again.size.x, Sidebar.CENTER)
			if burns:
				h.above.append(func(): if ruin.burn > 0: c.h.label("in %s" % Rulebook.seconds(ruin.burn / 60.0), again.position.x, again.position.y+27, 13, c.h.GOLD, again.size.x, Sidebar.CENTER, Sidebar.figures()))
				continue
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
	var room := r.size.x - 50 - (36 if newest else 0) - (50 if note.kind == "fuel" else 0)
	var px: int = h.fitted(note.text, room, 18, 14)
	var single: bool = note.detail == ""
	h.label(Sidebar.cut(note.text, room, px), r.position.x+47, r.position.y + (19 if single else 12), px, Color(h.WHITE, alpha))
	if note.wreck:
		h.paragraph(note.detail, r.position.x+47, r.position.y+20, r.size.x-54, 2, Color(h.MUTED, alpha), 12)
	elif not single:
		h.label(Sidebar.cut(note.detail, r.size.x-56, 13, h.BODY), r.position.x+47, r.position.y+28, 13, Color(h.MUTED, alpha), -1, Sidebar.LEFT, h.BODY)
	if newest and alpha > 0.5:
		h.keycap(Rect2(r.end.x - (36 if note.kind != "fuel" else 90), r.position.y+5, 31, 14), "BKSP", hover)


## How long until it happens: first that they are inside, then that they are found.
static func _countdown(c, r: Rect2, id: int, alpha: float) -> void:
	var h = c.h
	var b: Dictionary = c.game.find(id)
	if b.get("breaches", []).is_empty():
		return
	var now := Hacks.foremost(b.breaches)
	var inside: bool = now.op != ""
	var text := Hacks.countdown(now)
	var w := Sidebar.span(text, 13)
	h.label(text, r.position.x, r.position.y+45, 13, Color(h.WHITE, alpha), r.size.x-9, Sidebar.RIGHT)
	h.meter(Rect2(r.position.x+48, r.position.y+44, r.size.x-66-w, 3), now.trace if inside else now.work, Color(h.GREEN if inside else TINTS.breach, alpha))


## The seconds that the first of them has left.
static func _fuel(c, r: Rect2, id: int, alpha: float) -> void:
	var left: float = c.game.find(id).get("left", 0) / 60.0
	if left > 0:
		Sidebar.figure(c.h, Rulebook.seconds(left), r.end.x-10, r.get_center().y-0.5, 21, Color(TINTS.fuel, alpha))


func _answers(c, r: Rect2, note: Dictionary) -> void:
	var h = c.h
	var high := (r.size.y - 4) * 0.5
	var fixed: bool = note.id == c.side.hq
	var off := Rect2(r.position, Vector2(r.size.x, high))
	h.button("shut/%d" % note.id, off, "SWITCH OFF", false, 15, fixed)
	c.zone(off, "shut")
	var guard := Rect2(r.position + Vector2(0, high + 4), Vector2(r.size.x, high))
	c.zone(guard, "defend")
	if _guard.is_empty() or _guard[0]:
		h.box(guard, Color("1c2d22"), Color("6fa581"), 3)
		h.area(guard, "block")
		h.label("DEFENDING", guard.position.x, guard.get_center().y-1, 15, h.GREEN, guard.size.x, Sidebar.CENTER)
		return
	# Without a free hacker the key still goes through, so that it can say why.
	h.button("defend", guard, "")
	h.label("DEFEND", guard.position.x, guard.get_center().y-1, 15, h.WHITE if _guard[1] == "" else Sidebar.QUIET, guard.size.x, Sidebar.CENTER)


static func _glyph(h, kind: String, at: Vector2, tint: Color) -> void:
	match kind:
		"breach":
			Hacks.prompt(h, at, tint)
		"traced":
			Hacks.glyph(h, "takeover", at, tint, 1.2)
		"shut":
			h.draw_arc(at + Vector2(0,1), 7, -PI * 0.5 + 0.7, PI * 1.5 - 0.7, 18, tint, 2.0, true)
			h.line(at - Vector2(0,8), at, tint, 2.0)
		"attack":
			h.draw_arc(at, 7.5, 0, TAU, 24, tint, 1.8, true)
			for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				h.line(at + d * 4.5, at + d * 11, tint, 1.8)
		"power":
			h.bolt(at, 11, tint)
		"sea":
			Fleet.hull(h, at - Vector2(0, 1), tint, 1.05)
			for dx in [-7.0, 1.0]:
				h.draw_arc(at + Vector2(dx + 3, 9), 3.6, PI * 1.1, PI * 1.9, 8, Color(tint, tint.a * 0.8), 1.5, true)
		"air":
			# A jet coming down through the rings of a siren.
			Wing.jet(h, at + Vector2(0, 3), tint, 0.85, PI)
			for radius in [9.5, 13.5]:
				h.draw_arc(at + Vector2(0, 4), radius, PI * 1.22, PI * 1.78, 12, Color(tint, tint.a * (0.95 if radius < 10 else 0.5)), 1.7, true)
		"fuel":
			h.draw_arc(at, 10.5, -PI * 0.5, PI, 24, tint, 2.2, true)
			Wing.jet(h, at + Vector2(0, 0.5), tint, 0.68)
		"silo", "armed":
			Arsenal.rocket(h, at, tint, 1.15)
		"fired":
			Arsenal.rocket(h, at, tint, 1.25, PI)
		"stopped":
			Arsenal.rocket(h, at, Color(tint, tint.a * 0.75), 1.05, PI * 0.75)
			h.line(at + Vector2(-9, 9), at + Vector2(9, -9), tint, 2.4)
		"ready":
			h.draw_polyline([at + Vector2(-8,0), at + Vector2(-2.5,6), at + Vector2(8.5,-6)], tint, 3.0, true)
		"lost":
			for d in [Vector2(1,1), Vector2(1,-1)]:
				h.line(at - d * 6.5, at + d * 6.5, tint, 3.0)
		_:
			h.draw_polyline([at + Vector2(0,-9), at + Vector2(10,8), at + Vector2(-10,8), at + Vector2(0,-9)], tint, 1.8, true)
			h.draw_rect(Rect2(at + Vector2(-1,-3), Vector2(2,6)), tint)
			h.draw_rect(Rect2(at + Vector2(-1,4.5), Vector2(2,2)), tint)
