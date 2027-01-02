extends Node3D
## The ground that turns separate buildings into one base: a poured yard that
## joins neighbours, service roads to outlying districts, cleared vegetation and
## small equipment against the walls. All of it follows what stands on the field
## and none of it blocks anything.
##
## The owner describes each building as a lot: id, pos, radius, kind, style
## ("vale" or "cinder"), paved (0 to 1, how much of the yard has been poured),
## and optionally turn, guns, doors, dock and bare. `turn` is the angle of its record. A
## bare lot is only cleared, as ground under a wall is. Call present() when something may have changed, with the
## road each truck of the player keeps, and advance() on every frame. One building
## is poured, cleared and connected over a few frames, so that a collapse in the
## middle of a battle never holds up the picture.
const Terrain = preload("res://game/terrain.gd")
const Burns = preload("res://client/terrain/burns.gd")
const Camera = preload("res://client/input/camera.gd")
const Arsenal = preload("res://client/models/arsenal.gd")
const Cinder = preload("res://client/models/cinder.gd")
const CinderForge = preload("res://client/models/cinder_forge.gd")
const Props = preload("res://client/models/props.gd")
const Roads = preload("roads.gd")
const Stores = preload("stores.gd")
const APRON = preload("res://client/skirmish/apron.gdshader")
# Mask cells per metre. Filtering rounds the corners between them.
const DETAIL := 8.0
# How far a yard's influence reaches past the walls, in metres. Two halves meet
# across a gap of a little more than one metre.
const REACH := 0.98
const STEPS := 8
# A vehicle's centre stays this far outside a footprint, so equipment just
# inside the circle is never driven over.
const INSET := 0.88
## How much to do on one frame, in rough tenths of a millisecond.
const SHARE := 22
const STAMP := 18

var _mask: Image
var _texture: ImageTexture
var _cells := Vector2i.ONE
var _yard := PackedFloat32Array()
var _traffic := PackedFloat32Array()
var _wear := PackedFloat32Array()
# The Union's share of the yard, so each side's slab only covers its own.
var _union := PackedFloat32Array()
var _stamped := {}
var _dirty := Rect2i()
var _slabs := {}
var _streets := Roads.new()
var _stores := Stores.new()
var _ready_to_furnish := false
var _lots := {}
# Lots to pour or lift, and lots whose equipment has to be placed again.
var _pouring := {}
var _moving := {}
# The equipment of each lot, as [[style, kind], transform], and in the numbers that
# draw it.
var _pieces := {}
var _rows := {}


func setup(cover: Array) -> void:
	_cells = Vector2i((Vector2(Terrain.WORLD.x, Terrain.WORLD.y / Terrain.ASPECT) / Camera.UNITS * DETAIL).ceil())
	_yard.resize(_cells.x * _cells.y)
	_traffic.resize(_cells.x * _cells.y)
	_wear.resize(_cells.x * _cells.y)
	_union.resize(_cells.x * _cells.y)
	_mask = Image.create_empty(_cells.x, _cells.y, false, Image.FORMAT_RGBA8)
	_texture = ImageTexture.create_from_image(_mask)
	add_child(_streets)
	add_child(_stores)
	_streets.index_cover(cover)


## A slab, a road and a crate without a base around them, for rehearsal.gd.
func sample() -> void:
	_cells = Vector2i(8, 8)
	_mask = Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	_texture = ImageTexture.create_from_image(_mask)
	add_child(_streets)
	add_child(_stores)
	_slab("vale")
	_streets.sample()
	_stores.show_all(_stores.piece("vale", Props.KINDS[0], Transform3D.IDENTITY), AABB(Vector3.ZERO, Vector3.ONE))


## Show a clearing under a building that is being placed, or under a line of them.
func preview(pos := Vector2.INF, radius := 0.0, end := pos) -> void:
	_streets.preview(pos, radius, end)


## `at_once` finishes the whole job, for a map that is being loaded.
func present(lots: Array, trucks: Dictionary = {}, at_once := true) -> void:
	var seen := {}
	for lot: Dictionary in lots:
		seen[lot.id] = true
		if _lots.get(lot.id) != lot:
			_lots[lot.id] = lot.duplicate()
			_pouring[lot.id] = true
	for id in _lots.keys():
		if not seen.has(id):
			_lots.erase(id)
			_pouring[id] = true
	for home in trucks:
		_streets.haul(home, [home] + (trucks[home].path as Array))
	for home in _streets.haulers():
		if not trucks.has(home):
			_streets.haul(home, [])
	advance(at_once)


## Nothing is left to do.
func settled() -> bool:
	return _pouring.is_empty() and _moving.is_empty() and not _streets.busy()


func advance(at_once := false) -> void:
	var spent := 0
	var poured := false
	while at_once or spent < SHARE:
		if not _pouring.is_empty() and (at_once or spent == 0):
			var id: Variant = _pouring.keys()[0]
			_pouring.erase(id)
			if _settle(id):
				poured = true
				spent += STAMP
			spent += 1
		elif _streets.busy():
			spent += _streets.step()
		elif not _moving.is_empty() and _pouring.is_empty():
			var id: Variant = _moving.keys()[0]
			_moving.erase(id)
			_equip(id)
			spent += 2
			if _moving.is_empty():
				_stock_up()
				spent += 4
		else:
			break
	if spent == 0 and not at_once and not _ready_to_furnish:
		_ready_to_furnish = not _stores.learn_ahead()
	if poured:
		_upload()
		_lay(_lots.values())


## Bring the ground under one lot in line with how it looks now. True when that
## took new concrete.
func _settle(id: Variant) -> bool:
	var lot: Dictionary = _lots.get(id, {})
	var old: Dictionary = _stamped.get(id, {})
	# It came and went while it waited for its turn.
	if lot.is_empty() and old.is_empty():
		return false
	# Pour in steps. A continuous fade would upload the mask every frame.
	var poured := 0.0
	var key := []
	if not lot.is_empty():
		poured = 0.0 if lot.get("bare", false) else roundf(clampf(lot.get("paved", 1.0), 0.0, 1.0) * STEPS) / STEPS
		key = [lot.pos, lot.radius, poured, lot.style, lot.get("turn", 0.0)]
	var paves: bool = old.get("key", []) != key
	if paves:
		if not old.is_empty():
			_stamp(old.lot, -old.key[2])
			_stamped.erase(id)
		if not lot.is_empty():
			_stamp(lot, poured)
			_stamped[id] = {"key": key, "lot": lot.duplicate()}
	# A site is cleared and connected once half of its yard is there.
	var stands: bool = not lot.is_empty() and lot.get("paved", 1.0) >= 0.5
	var road := [lot.pos, lot.radius, lot.get("guns", false), lot.get("bare", false)] if stands else []
	if old.get("road", []) != road:
		if stands:
			_streets.add(lot)
		else:
			_streets.remove(id)
	if _stamped.has(id):
		_stamped[id].road = road
	# Its equipment, and that of any neighbour whose walls it crowds.
	_moving[id] = true
	var at: Vector2 = lot.pos if not lot.is_empty() else old.lot.pos
	var reach: float = (lot.radius if not lot.is_empty() else old.lot.radius) + 32.0
	for other: Variant in _lots:
		if Terrain.distance(_lots[other].pos, at) < reach + _lots[other].radius:
			_moving[other] = true
	return paves


## Which way the front of the building on a lot looks, as rotation.y.
static func _facing(lot: Dictionary) -> float:
	return Arsenal.YAW - lot.get("turn", 0.0)


# The yard ---------------------------------------------------------------------

## Add or remove one lot's share of each field. Equal and opposite stamps cancel,
## so a sold building leaves its neighbours' yard exactly as it was.
func _stamp(lot: Dictionary, amount: float) -> void:
	if amount == 0.0:
		return
	var at := Camera.ground(lot.pos)
	var gun: bool = lot.get("guns", false)
	var half: float = lot.radius / Camera.UNITS * (0.94 if gun else 0.90)
	var reach := REACH * (0.62 if gun else 1.0)
	var span := (half + reach) * (1.0 if gun else 1.36) + 0.2
	var low := Vector2i(((Vector2(at.x, at.z) - Vector2.ONE * span) * DETAIL).floor()).max(Vector2i.ZERO)
	var high := Vector2i(((Vector2(at.x, at.z) + Vector2.ONE * span) * DETAIL).ceil()).min(_cells - Vector2i.ONE)
	var c := cos(_facing(lot))
	var s := sin(_facing(lot))
	var doors: bool = lot.get("doors", false)
	var union: bool = lot.style == "cinder"
	for y in range(low.y, high.y + 1):
		var dz := (y + 0.5) / DETAIL - at.z
		for x in range(low.x, high.x + 1):
			var dx := (x + 0.5) / DETAIL - at.x
			# Into the building's own frame, front at positive v.
			var u := c * dx - s * dz
			var v := s * dx + c * dz
			var d := sqrt(u * u + v * v) - half if gun else Vector2(maxf(absf(u) - half, 0.0), maxf(absf(v) - half * 0.94, 0.0)).length()
			if d >= reach:
				continue
			var i := y * _cells.x + x
			var near := 1.0 - smoothstep(0.0, reach, d)
			_yard[i] += amount * near
			if union:
				_union[i] += amount * near
			_wear[i] += amount * near * 0.5
			if doors:
				# A fan of traffic opens out from the working side.
				var ahead := v - half * 0.3
				var lane := 1.0 - smoothstep(half * 0.45, half * 0.75 + maxf(ahead, 0.0) * 0.5, absf(u))
				_traffic[i] += amount * lane * smoothstep(-0.2, 0.3, ahead) * (1.0 - smoothstep(half + 0.1, half + reach, ahead + half * 0.3))
	var area := Rect2i(low, high - low + Vector2i.ONE)
	_dirty = area if not _dirty.has_area() else _dirty.merge(area)


func _upload() -> void:
	if not _dirty.has_area():
		return
	var patch := PackedByteArray()
	patch.resize(_dirty.size.x * _dirty.size.y * 4)
	var slot := 0
	for y in range(_dirty.position.y, _dirty.end.y):
		for x in range(_dirty.position.x, _dirty.end.x):
			var i := y * _cells.x + x
			patch[slot] = clampi(roundi(_yard[i] * 255.0), 0, 255)
			patch[slot + 1] = clampi(roundi(_traffic[i] * 255.0), 0, 255)
			patch[slot + 2] = clampi(roundi(_wear[i] * 255.0), 0, 255)
			patch[slot + 3] = clampi(roundi(_union[i] / maxf(_yard[i], 0.001) * 255.0), 0, 255)
			slot += 4
	var tile := Image.create_from_data(_dirty.size.x, _dirty.size.y, false, Image.FORMAT_RGBA8, patch)
	_mask.blit_rect(tile, Rect2i(Vector2i.ZERO, _dirty.size), _dirty.position)
	_texture.update(_mask)
	_dirty = Rect2i()


## One plane for each side's base, only as large as the base.
func _lay(lots: Array) -> void:
	for style in ["vale", "cinder"]:
		var area := Rect2()
		for lot: Dictionary in lots:
			if lot.style != style or lot.get("bare", false):
				continue
			var at := Camera.ground(lot.pos)
			var reach: float = lot.radius / Camera.UNITS + REACH + 0.6
			var tile := Rect2(at.x, at.z, 0, 0).grow(reach)
			area = area.merge(tile) if area.has_area() else tile
		if not _slabs.has(style):
			if not area.has_area():
				continue
			_slabs[style] = _slab(style)
		var slab: MeshInstance3D = _slabs[style]
		slab.visible = area.has_area()
		if slab.visible:
			slab.mesh.size = area.size
			slab.position = Vector3(area.get_center().x, 0.0045, area.get_center().y)


func _slab(style: String) -> MeshInstance3D:
	var paint := ShaderMaterial.new()
	paint.shader = APRON
	# Tracks and contact shadows belong on top of the concrete.
	paint.render_priority = -1
	# The shared staining texture exists once any model has been built.
	if CinderForge.enamel() == null:
		Arsenal.building("cannon").free()
	paint.set_shader_parameter("grain", Cinder.grain())
	paint.set_shader_parameter("mask", _texture)
	paint.set_shader_parameter("extent", Vector2(_cells) / DETAIL)
	Burns.dress(paint)
	paint.set_shader_parameter("turn", Arsenal.YAW)
	paint.set_shader_parameter("cinder", style == "cinder")
	var slab := MeshInstance3D.new()
	slab.name = "Yard" + style.capitalize()
	slab.mesh = PlaneMesh.new()
	slab.material_override = paint
	slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(slab)
	return slab


# Equipment --------------------------------------------------------------------

static func _pick(id: int, salt: int) -> float:
	var h := (id * 73856093) ^ (salt * 19349663)
	h = (h ^ (h >> 13)) * 1274126177
	return float((h ^ (h >> 16)) & 0xffff) / 65536.0


## Two to four pieces against the sides and back of every finished building. The
## choice follows the building's id, so it never changes between frames or saves.
func _equip(id: Variant) -> void:
	_pieces.erase(id)
	_rows.erase(id)
	var lot: Dictionary = _lots.get(id, {})
	if lot.is_empty() or lot.get("paved", 1.0) < 1.0 or lot.get("guns", false) or lot.get("bare", false):
		return
	var at := Camera.ground(lot.pos)
	var radius: float = lot.radius / Camera.UNITS
	var near := _lots.values().filter(func(other: Dictionary) -> bool:
		return Terrain.distance(other.pos, lot.pos) < lot.radius + other.radius + 32.0)
	var places := []
	for i in 2 + int(_pick(lot.id, 1) * 3.0):
		# Sides and back only. The front belongs to doors and traffic.
		var side: float = [PI * 0.5, -PI * 0.5, PI, PI * 0.78][i]
		var spread := (_pick(lot.id, 10 + i) - 0.5) * 0.62
		var angle := side + spread + _facing(lot)
		var spot := at + Vector3(sin(angle), 0, cos(angle)) * radius * INSET
		if _crowded(lot, spot, near):
			continue
		var kind: String = Props.KINDS[int(_pick(lot.id, 20 + i) * Props.KINDS.size())]
		var face := Basis(Vector3.UP, side + _facing(lot) + (_pick(lot.id, 30 + i) - 0.5) * 0.22)
		places.append([[lot.style, kind], Transform3D(face, spot)])
	_pieces[id] = places
	var rows := PackedFloat32Array()
	for place: Array in places:
		rows.append_array(_stores.piece(place[0][0], place[0][1], place[1]))
	_rows[id] = rows


## Hand every piece to the draw call they share.
func _stock_up() -> void:
	var all := PackedFloat32Array()
	var area := AABB()
	for id: Variant in _rows:
		all.append_array(_rows[id])
		for piece: Array in _pieces[id]:
			var spot := AABB(piece[1].origin, Vector3.ZERO).grow(0.7)
			area = area.merge(spot) if area.has_volume() else spot
	_stores.show_all(all, area)


func _crowded(own: Dictionary, spot: Vector3, lots: Array) -> bool:
	var flat := Vector2(spot.x, spot.z)
	for lot: Dictionary in lots:
		if lot.id == own.id:
			continue
		var at := Camera.ground(lot.pos)
		if flat.distance_to(Vector2(at.x, at.z)) < lot.radius / Camera.UNITS + 0.16:
			return true
	if own.has("dock") and own.dock is Vector2 and Terrain.inside(own.dock):
		var dock := Camera.ground(own.dock)
		return flat.distance_to(Vector2(dock.x, dock.z)) < 0.62
	return false
