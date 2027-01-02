extends RefCounted
## Ground that stays burnt for the rest of a match. One small picture of the whole map
## holds every scar. The land, the plants and whatever else lies on the ground look it up
## through burns.gdshaderinc, so the number of scars costs nothing.
##
##   Burns.dress(material)            give a material the picture, once for each map
##   Burns.show(side.craters(), clock)   every frame. It does something only after a hit
##                                       or when the player learns more about one
##   Burns.clear()                    the picture of another map, or none
##
## There is one picture for the whole program, because the materials of the land are
## shared as well. A map being chosen for the next game clears it, and the match that
## comes back shows its own scars again with the next call.
const Terrain = preload("res://game/terrain.gd")
const CELLS := 512
## The ground turns black behind the flash and the dust, not before them.
const AFTER := {"missile": 0.15, "reactor": 0.65}
## Soot reaches a little further than the harm does.
const SOOT := 1.2
## Under a shield nothing burns. This far outside its rim everything does.
const RIM := 42.0

static var _bytes := PackedByteArray()
static var _sheet: ImageTexture
# The scars in the picture with the number of shields known for each, and their cells.
static var _shown := {}
static var _areas := {}
static var _revision := -1


static func sheet() -> ImageTexture:
	if _sheet == null:
		_bytes.resize(CELLS * CELLS * 4)
		_sheet = ImageTexture.create_from_image(_picture())
	return _sheet


static func dress(material: ShaderMaterial) -> void:
	material.set_shader_parameter("burns", sheet())
	material.set_shader_parameter("burn_span", Terrain.WORLD * Terrain.GROUND / 100.0)


static func show(craters: Array, clock: float) -> void:
	var due := {}
	var fresh_one := false
	for crater: Dictionary in craters:
		if clock >= crater.at + AFTER[crater.kind]:
			if not _shown.has(crater.id) and clock < crater.at + 2.0:
				# Several that go off together follow each other by a frame.
				if fresh_one:
					continue
				fresh_one = true
			due[crater.id] = crater.domes.size()
	if due == _shown and (due.is_empty() or _revision == Terrain.revision):
		return
	sheet()
	if _revision != Terrain.revision:
		_wipe()
	# The last ones go on top of what is there. Whatever else has changed is drawn again
	# from clean ground, and only there: an older scar that was just found, one that is
	# gone, or a shield that turns out to have held.
	var known := craters.filter(func(crater: Dictionary) -> bool: return due.has(crater.id))
	var fresh := []
	while not known.is_empty() and not _shown.has(known[-1 - fresh.size()].id):
		fresh.push_front(known[-1 - fresh.size()])
		if fresh.size() == known.size():
			break
	var stale: Array[Rect2i] = []
	for id: int in _shown:
		if not due.has(id):
			stale.append(_areas[id])
	for crater: Dictionary in known:
		var place := _area(crater)
		_areas[crater.id] = place
		if crater not in fresh and _shown.get(crater.id, -1) != due[crater.id]:
			stale.append(place)
	for place in stale:
		for y in range(place.position.y, place.end.y):
			for i in range((y * CELLS + place.position.x) * 4, (y * CELLS + place.end.x) * 4):
				_bytes[i] = 0
		for crater: Dictionary in known:
			_stamp(crater, place)
	for crater: Dictionary in fresh:
		_stamp(crater, _areas[crater.id])
	_shown = due
	_revision = Terrain.revision
	_sheet.update(_picture())


static func clear() -> void:
	if not _shown.is_empty():
		_wipe()
		sheet().update(_picture())


## How badly a place has burnt, from 0 to 1.
static func at(pos: Vector2) -> float:
	var cell := Vector2i((pos / Terrain.WORLD * CELLS).floor()).clamp(Vector2i.ZERO, Vector2i.ONE * (CELLS - 1))
	return 0.0 if _bytes.is_empty() else _bytes[(cell.y * CELLS + cell.x) * 4] / 255.0


static func _wipe() -> void:
	_shown = {}
	_areas = {}
	_bytes.fill(0)


static func _picture() -> Image:
	return Image.create_from_data(CELLS, CELLS, false, Image.FORMAT_RGBA8, _bytes)


# The cells a scar can reach. The outermost ones of the map stay clean, or a scar on the
# coast would run on to the horizon.
static func _area(crater: Dictionary) -> Rect2i:
	var cell: Vector2 = Terrain.WORLD / CELLS
	var wide: Vector2 = Vector2.ONE * crater.reach * SOOT / Terrain.GROUND
	var low := Vector2i(((crater.pos - wide) / cell).floor()).clamp(Vector2i.ONE, Vector2i.ONE * (CELLS - 1))
	var high := Vector2i(((crater.pos + wide) / cell).ceil()).clamp(Vector2i.ONE, Vector2i.ONE * (CELLS - 1))
	return Rect2i(low, high - low)


static func _stamp(crater: Dictionary, within: Rect2i) -> void:
	var cell: Vector2 = Terrain.WORLD / CELLS
	var pos: Vector2 = crater.pos
	var place := _area(crater).intersection(within)
	var glazed := 255 if crater.kind == "reactor" else 0
	for y in range(place.position.y, place.end.y):
		for x in range(place.position.x, place.end.x):
			var here := (Vector2(x, y) + Vector2(0.5, 0.5)) * cell
			# Round on the ground, as the rules measure it, and not on the map.
			var off := (here - pos) * Terrain.GROUND
			var far := off.length()
			var burn := clampf((SOOT - far / crater.reach) / 0.9, 0.0, 1.0)
			for dome: Dictionary in crater.domes:
				var outside: float = (Terrain.distance(here, dome.pos) - dome.radius) / RIM
				# The fire broke on the shield, and its rim is where the soot is thickest.
				if burn > 0.0:
					burn = maxf(burn, 0.75 * clampf(2.0 - outside, 0.0, 1.0))
				burn *= clampf(outside, 0.0, 1.0)
			var i := (y * CELLS + x) * 4
			var value := roundi(burn * 255.0)
			# Clean ground beside a scar needs the direction too, because the picture is filtered.
			if value >= _bytes[i]:
				var way := off / maxf(far, 1.0) * 127.0
				_bytes[i] = value
				_bytes[i + 1] = glazed
				_bytes[i + 2] = roundi(way.x + 127.5)
				_bytes[i + 3] = roundi(way.y + 127.5)
