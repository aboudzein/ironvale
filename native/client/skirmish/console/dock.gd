extends RefCounted
## War or peace, the strike and the clock. The command and the speed never move
## when the phase changes, so a hurried click always lands on the same thing.
const Sidebar = preload("res://client/ui/sidebar.gd")
const Radar = preload("res://client/ui/radar.gd")
const Rulebook = preload("res://client/skirmish/console/rulebook.gd")
const Wing = preload("res://client/skirmish/console/wing.gd")
const FRONT := {"prep": "CEASEFIRE", "combat": "AT WAR", "won": "VICTORY", "lost": "DEFEAT"}


static func face(c) -> Array:
	var keep := _keep(c)
	var home: Dictionary = c.game.find(c.side.hq)
	var jets := Wing.strike(c)
	return [c.game.phase, c.h.view.targeting, c.h.speed, c.army.size() < 2, c.sighted.size(), c.side.strike_ready() == "", jets.ready, jets.jets, jets.wait > 0, jets.grounded, jets.hurt,
		keep.get("hp", -1), keep.get("max_hp", 0), home.get("hp", 0), home.get("max_hp", 0)]


static func draw(c, r: Rect2) -> void:
	_front(c, r)
	_primary(c, Rect2(r.position + Vector2(0,37), Vector2(222,55)))
	Sidebar._pace(c.h, Rect2(r.position + Vector2(228,37), Vector2(58,55)))


## What is known of the enemy headquarters: live while in sight, else as last seen.
static func _keep(c) -> Dictionary:
	var keep: Dictionary = c.game.find(c.game.rival.hq)
	if not keep.is_empty() and c.game.sees(keep.pos):
		return keep
	return c.game.scouted.get(c.game.rival.hq, {})


static func _front(c, r: Rect2) -> void:
	var h = c.h
	var g = c.game
	var x := r.position.x
	var y := r.position.y
	h.label(FRONT[g.phase], x+1, y+11, 24, h.GREEN if g.phase in ["prep", "won"] else h.RED)
	var keep := _keep(c)
	var known: float = float(keep.hp) / keep.max_hp if not keep.is_empty() else -1.0
	# What was last seen of it is from before the last shot.
	var fallen: bool = g.phase == "won"
	var text := "RIVAL HQ"
	if fallen:
		known = 0.0
		text = "RIVAL HQ FALLEN"
	elif g.phase != "prep" and known >= 0:
		text += " %d%%" % clampi(ceili(100.0 * known), 0, 100)
	var w := Sidebar.span(text, 14) + 38
	var locate := Rect2(r.end.x - w, y, w, 22)
	h.button("rival", locate, "", false, 20, fallen)
	Radar.rival(h, locate.position + Vector2(14,10.5), 5.5)
	h.label(text, locate.position.x+26, y+10.5, 14, h.WHITE if not fallen else h.GREEN)
	if g.phase == "prep":
		Sidebar._restart(h, locate.position.x - 6, y)
	elif g.phase == "combat":
		var near: int = c.sighted.size()
		Sidebar.lamp(h, Vector2(x+80, y+11.5), h.RED, near > 0)
		h.label("%s CONTACT%s" % [near if near > 0 else "NO", "" if near == 1 else "S"], x+90, y+11, 15, h.WHITE if near > 0 else h.MUTED)

	var home: Dictionary = g.find(c.side.hq)
	var ours: float = 6.0 * home.hp / home.max_hp if not home.is_empty() else 0.0
	for i in 6:
		var left := Sidebar._pip(h, x + i*24, y+27)
		h.draw_rect(Rect2(left.position, Vector2(left.size.x * clampf(ours - i, 0, 1), left.size.y)), Radar.UNIT)
		var right := Sidebar._pip(h, x + (11-i)*24, y+27)
		if known >= 0:
			var fill := right.size.x * clampf(known * 6.0 - i, 0, 1)
			h.draw_rect(Rect2(right.end.x - fill, right.position.y, fill, right.size.y), Radar.HOSTILE)
		else:
			h.draw_rect(right, Sidebar.GROOVE)
			h.draw_rect(right.grow(-0.5), Color(Radar.HOSTILE, 0.5), false, 1.0)


## What an airstrike still needs, in a few words. The rest is in the hint.
static func missing(c, jets: Dictionary) -> String:
	if jets.ready >= 2:
		return c.side.strike_ready()
	if jets.grounded:
		return "Airfield offline"
	if jets.hurt:
		return "Jets need repairs"
	if jets.jets >= 2:
		return "%d of 2 jets armed" % jets.ready if jets.wait >= 0 else "Two jets must be home"
	if not c.mine.any(func(b): return b.ready and b.jobs.has("pads")):
		return "Needs an Airfield and two jets"
	return "One more jet needed" if jets.jets == 1 else "Needs two jets"


static func _primary(c, r: Rect2) -> void:
	var h = c.h
	var g = c.game
	var title := "AIRSTRIKE"
	var note := ""
	var calm := false
	var spent := false
	var jets := Wing.strike(c)
	if g.phase == "prep":
		title = "DECLARE WAR"
		# Until there is an army, war is the quieter of the two choices.
		calm = c.army.size() < 2
		note = "No timer. Build at your pace." if calm else "Build until you’re ready"
	elif g.phase != "combat":
		spent = true
		note = "The war is over"
	elif h.view.targeting:
		title = "CANCEL STRIKE"
		note = "Keep the jets on their pads"
	elif c.side.strike_ready() != "":
		spent = true
		note = missing(c, jets)
	else:
		note = "%d jets ready. Pick a place in sight." % jets.ready
	var over: bool = g.phase not in ["prep", "combat"]
	var hover: bool = r.has_point(h.pointer) and not over
	var x := r.position.x + 16
	var y := r.position.y + 19.5
	var ink: Color = h.INK
	if spent:
		Sidebar.sheared(h, r, 9, Color("2b3336") if hover else Color("1f2527"), Color("1f2528") if hover else Color("171b1d"), Color("7d8789") if hover else Color("343b3e"))
		ink = Sidebar.QUIET
	elif calm:
		Sidebar.sheared(h, r, 9, Color("566064") if hover else h.STEEL, Color("363e41") if hover else h.STEEL_LOW)
		ink = h.WHITE
	else:
		h.glow(r.grow(16), Color(1.0, 0.72, 0.25, 0.2 if hover else 0.12))
		Sidebar.sheared(h, r, 9, Color("ffdc86") if hover else Color("f8cb69"), Color("e0a43c") if hover else Color("c78722"), Color("3a2708"))
	h.label(title, x, y, 25, ink)
	h.label(note, x, y+20.5, 13, h.MUTED if calm or spent else Color("4a330c"), r.size.x-24, Sidebar.LEFT, h.BODY)
	if spent and g.phase == "combat":
		# One lamp for each of the two jets a strike takes, and the wait for the second.
		for i in 2 if Wing.based(c) else 0:
			Wing.jet(h, Vector2(r.end.x - 43 + i * 20, y + 20), h.GREEN if i < jets.ready else Color("4a5559"), 0.78)
		if jets.ready < 2 and jets.wait > 0:
			h.above.append(func():
				var now := Wing.strike(c)
				if now.ready < 2 and now.wait > 0:
					Sidebar.figure(c.h, Rulebook.seconds(now.wait), r.end.x-16, y-1, 24, c.h.WHITE))
	elif not spent:
		for dx in [0, 9]:
			var at := Vector2(r.end.x-32+dx, y)
			h.draw_polyline([at+Vector2(-3.5,-8), at+Vector2(3.5,0), at+Vector2(-3.5,8)], h.MUTED if calm else ink, 3.5, true)
	# Before two jets are ready the key leads to the Airfield, or to its card.
	h.area(r, "block" if over else "primary")
	c.zone(r, "primary")
