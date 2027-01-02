extends RefCounted
## The clocks of every Silo on the map, at the upper right of the field for as long as
## one runs, and above the middle of it the missiles that are in the air. Both sides see
## the same numbers. In the last half minute a clock is twice as large and its frame
## beats, and a missile on its way says where it lands.
const Sidebar = preload("res://client/ui/sidebar.gd")
const Arsenal = preload("res://client/skirmish/console/arsenal.gd")
const ROW := Vector2(214, 38)
const LARGE := Vector2(304, 66)
const FLIGHT := Vector2(420, 66)
const TOP := 18.0
const GAP := 6.0
## Ticks from which on nobody should overlook it.
const LAST := 30 * 60
const ROOMY := 5
const AIR := 720.0


## The soonest first. A clock that stands still comes after those that run.
static func clocks(c) -> Array:
	var list: Array = c.side.countdowns()
	var rank := func(row: Dictionary) -> Array: return [int(row.left > 0 and not row.runs), row.left, row.id]
	list.sort_custom(func(a, b): return rank.call(a) < rank.call(b))
	# Keep the soonest opposing clock even if our own fill the field.
	var limit := maxi(ROOMY, floori((c.h.size.y - TOP - 24) / (ROW.y + GAP)))
	if list.size() <= limit:
		return list
	var shown := list.slice(0, limit)
	var other := list.find_custom(func(row): return row.side != shown[0].side)
	if other >= limit:
		shown[-1] = list[other]
	return shown


static func urgent(row: Dictionary) -> bool:
	return row.runs and row.left > 0 and row.left <= LAST


static func _size(row: Dictionary, count: int) -> Vector2:
	return LARGE if count <= ROOMY and urgent(row) else ROW


static func place(c) -> Rect2:
	var right: float = c.h.size.x - c.h.WIDTH - 20
	var y := TOP
	var list := clocks(c)
	for row in list:
		y += _size(row, list.size()).y + GAP
	return Rect2(right - LARGE.x - 6, TOP - 6, LARGE.x + 12, maxf(0, y - TOP + 6))


static func _capacity(c) -> int:
	return maxi(3, floori((c.h.size.y - 90) / (FLIGHT.y + GAP)))


## A loaded match has no launch alerts. Give incoming missiles first claim
## on the banners and never reorder the side's own list.
static func _flights(c) -> Array:
	var list: Array = c.side.missiles()
	if list.size() <= _capacity(c):
		return list
	var incoming := list.filter(func(row): return row.side != c.side.id)
	var own := list.filter(func(row): return row.side == c.side.id)
	return (incoming + own).slice(0, _capacity(c))


static func sky(c) -> Rect2:
	var count: int = mini(_capacity(c), c.side.missiles().size())
	var middle: float = (c.h.size.x - c.h.WIDTH) * 0.5
	return Rect2(middle - FLIGHT.x * 0.5 - 6, 74 - 6, FLIGHT.x + 12, count * (FLIGHT.y + GAP) + 6)


static func face(c) -> Array:
	return [c.h.menu] + clocks(c).map(func(row): return [row.id, row.side, row.runs, row.left > 0, urgent(row), row.has("pos"), Arsenal.clock(row.left).length()])


static func sky_face(c) -> Array:
	return [c.h.menu] + _flights(c).map(func(row): return [row.id, row.side, Arsenal.whereabouts(c, row.to)])


## The record of the moment, because the answer to a question doesn't grow older.
static func _now(list: Array, id: int) -> Dictionary:
	for row: Dictionary in list:
		if row.id == id:
			return row
	return {}


static func draw(c) -> void:
	var h = c.h
	if h.menu != "":
		return
	var right: float = h.size.x - h.WIDTH - 20
	var y := TOP
	var rows := []
	var list := clocks(c)
	for row: Dictionary in list:
		var size := _size(row, list.size())
		var r := Rect2(Vector2(right - size.x, y), size)
		_plate(c, r, row)
		rows.append([r, row.id])
		y += size.y + GAP
	if not rows.is_empty():
		# One question answers for all of them.
		h.above.append(func():
			var live: Array = c.side.countdowns()
			for pair in rows:
				var now := _now(live, pair[1])
				if not now.is_empty():
					_tick(c, pair[0], now))


static func _tint(c, row: Dictionary) -> Color:
	return c.h.CYAN if row.side == c.side.id else c.h.RED


static func _back(h, r: Rect2, tint: Color, hover: bool) -> void:
	h.draw_rect(Rect2(r.position + Vector2(0,3), r.size).grow(1), Color(0, 0, 0, 0.3))
	h.draw_rect(r, Color(Color("1d2528") if hover else Color("12181b"), 0.95))
	h.draw_rect(Rect2(r.position, Vector2(r.size.y if r.size.y < 50 else 46.0, r.size.y)), Color(tint.darkened(0.62), 0.95))
	h.draw_rect(r, Color(tint, 0.85), false, 1.0)


static func _plate(c, r: Rect2, row: Dictionary) -> void:
	var h = c.h
	var tint := _tint(c, row)
	var mine: bool = row.side == c.side.id
	var large := r.size.y > ROW.y
	_back(h, r, tint, row.has("pos") and r.has_point(h.pointer))
	# Nobody is told where a Silo stands that they haven't found.
	h.area(r, "silo/%d" % row.id if row.has("pos") else "block")
	c.zone(r, "countdown/%d" % row.id)
	var lid: float = 46.0 if large else r.size.y
	Arsenal.rocket(h, Vector2(r.position.x + lid * 0.5, r.get_center().y), tint.lightened(0.15), 1.7 if large else 1.1)
	var x := r.position.x + lid + 9
	var title := "YOUR MISSILE" if mine else "THEIR MISSILE"
	if large:
		h.label(title, x, r.position.y + 20, 20, h.WHITE)
		h.label("is ready in", x, r.position.y + 41, 14, h.MUTED, -1, Sidebar.LEFT, h.BODY)
	else:
		h.label(title, x, r.get_center().y - 2.5, 15, h.WHITE)


## What moves: the time, the bar, and the frame in the last half minute.
static func _tick(c, r: Rect2, row: Dictionary) -> void:
	var h = c.h
	var tint := _tint(c, row)
	var large := r.size.y > ROW.y
	var right := r.end.x - 10
	if large and row.left > 0:
		var beat := 0.5 + 0.5 * cos(row.left / 60.0 * TAU)
		h.draw_rect(r.grow(1.5), Color(tint, 0.25 + 0.75 * beat), false, 3.0)
		h.label("%d" % ceili(row.left / 60.0), r.position.x, r.get_center().y - 2, 44, tint.lightened(0.2 * beat), right - r.position.x, Sidebar.RIGHT, Sidebar.figures())
	elif row.left <= 0:
		h.label("READY", r.position.x, r.get_center().y - 2.5, 19, h.GREEN if row.side == c.side.id else tint, right - r.position.x, Sidebar.RIGHT)
	else:
		h.label(Arsenal.clock(row.left), r.position.x, r.get_center().y - 2.5, 19, h.WHITE if row.runs else h.MUTED, right - r.position.x, Sidebar.RIGHT, Sidebar.figures())
		if not row.runs:
			for dx in [0, 5]:
				h.draw_rect(Rect2(right - Sidebar.span(Arsenal.clock(row.left), 19, Sidebar.figures()) - 16 + dx, r.get_center().y - 8, 3, 11), h.MUTED)


# --- In the air --------------------------------------------------------------------

static func flights(c) -> void:
	var h = c.h
	if h.menu != "":
		return
	var at := sky(c).position + Vector2(6, 6)
	var rows := []
	for row: Dictionary in _flights(c):
		var r := Rect2(at, FLIGHT)
		var mine: bool = row.side == c.side.id
		var tint: Color = h.GOLD if mine else h.RED
		_back(h, r, tint, r.has_point(h.pointer))
		h.area(r, "missile/%d" % row.id)
		c.zone(r, "incoming_missile")
		Arsenal.rocket(h, Vector2(r.position.x + 23, r.get_center().y), tint.lightened(0.2), 1.8, PI)
		h.label("YOUR MISSILE LANDS" if mine else "THEIR MISSILE LANDS", r.position.x + 57, r.position.y + 21, 22, h.WHITE)
		h.label(Arsenal.whereabouts(c, row.to), r.position.x + 57, r.position.y + 45, 17, tint.lightened(0.25), FLIGHT.x - 150, Sidebar.LEFT, h.BODY)
		rows.append([r, row.id, tint])
		at.y += FLIGHT.y + GAP
	if rows.is_empty():
		return
	h.above.append(func():
		var live: Array = c.side.missiles()
		for each in rows:
			var now := _now(live, each[1])
			if now.is_empty():
				continue
			var r: Rect2 = each[0]
			var beat := 0.5 + 0.5 * cos(now.left / 30.0 * TAU)
			c.h.draw_rect(r.grow(1.5), Color(each[2], 0.35 + 0.65 * beat), false, 3.0)
			c.h.label("%d" % ceili(now.left / 60.0), r.position.x, r.get_center().y - 3, 46, each[2].lightened(0.25 * beat), r.size.x - 14, Sidebar.RIGHT, Sidebar.figures())
			c.h.meter(Rect2(r.position.x + 57, r.end.y - 9, r.size.x - 150, 3), 1.0 - now.left / AIR, each[2]))


## A page pauses the match and takes all clicks. Keep the times along its top
## edge, grouped by side so a long row of our own never hides an incoming missile.
static func paused(c) -> void:
	var h = c.h
	if h.menu in ["won", "lost"]:
		return
	var groups := []
	for air in [true, false]:
		var list: Array = c.side.missiles() if air else c.side.countdowns()
		for mine in [false, true]:
			var times := []
			for row: Dictionary in list:
				if (row.side == c.side.id) == mine:
					times.append(row)
			if times.is_empty():
				continue
			times.sort_custom(func(a, b): return a.left < b.left)
			var words := []
			for row: Dictionary in times:
				var time := Arsenal.clock(row.left) if row.left else "READY"
				words.append(time if air or not row.left or row.runs else time + " STOPPED")
			var title := "YOUR MISSILE" if mine else "THEIR MISSILE"
			if air:
				title += " LANDS IN" if times.size() == 1 else "S LAND IN"
			elif times.size() > 1:
				title += "S"
			groups.append([title, words, h.CYAN if mine else h.RED])
	if groups.is_empty():
		return
	var width: float = h.size.x - (h.WIDTH if h.menu == "survey" else 0)
	h.draw_rect(Rect2(0, 0, width, 22), h.INK)
	if h.menu == "survey":
		h.area(Rect2(0, 0, width, 22), "block")
	var cell := width / groups.size()
	for i in groups.size():
		var words: Array = groups[i][1]
		var text: String = groups[i][0] + " " + " · ".join(words)
		var count := words.size()
		while words.size() > 1 and Sidebar.span(text, 14) > cell - 16:
			words.pop_back()
			text = "%s  %s  +%d" % [groups[i][0], " · ".join(words), count - words.size()]
		h.label(text, i * cell, 10, h.fitted(text, cell - 16, 17), groups[i][2], cell, Sidebar.CENTER)
