extends Node3D
## The ground that turns separate buildings into one base: a poured yard that
## joins neighbours, service roads to outlying districts, cleared vegetation and
## small equipment against the walls. All of it follows what stands on the field
## and none of it blocks anything.
##
## The owner describes each building as a lot: id, pos, radius, kind, style
## ("vale" or "cinder"), paved (0 to 1, how much of the yard has been poured),
## and optionally guns, doors, dock and bare. A bare lot is only cleared, as
## ground under a wall is. Call present() every frame. Nothing is
## rebuilt until a lot changes.
const Terrain = preload("res://game/terrain.gd")
const Camera = preload("res://client/input/camera.gd")
const Arsenal = preload("res://client/models/arsenal.gd")
const Cinder = preload("res://client/models/cinder.gd")
const CinderForge = preload("res://client/models/cinder_forge.gd")
const Forge = preload("res://client/models/forge.gd")
const Props = preload("res://client/models/props.gd")
const Streets = preload("res://client/terrain/streets.gd")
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
var _streets := Streets.new()
var _props := {}
var _layout := 0
var _road_key := []


func setup(cover: Array) -> void:
	_cells = Vector2i((Vector2(Terrain.WORLD.x, Terrain.WORLD.y / Terrain.ASPECT) / Camera.UNITS * DETAIL).ceil())
	_yard.resize(_cells.x * _cells.y)
	_traffic.resize(_cells.x * _cells.y)
	_wear.resize(_cells.x * _cells.y)
	_union.resize(_cells.x * _cells.y)
	_mask = Image.create_empty(_cells.x, _cells.y, false, Image.FORMAT_RGBA8)
	_texture = ImageTexture.create_from_image(_mask)
	add_child(_streets)
	_streets.index_cover(cover)


## Show a clearing under a building that is being placed.
func preview(pos := Vector2.INF, radius := 0.0) -> void:
	_streets.preview(pos, radius)


func present(lots: Array, trucks: Dictionary = {}) -> void:
	var seen := {}
	var changed := false
	for lot: Dictionary in lots:
		seen[lot.id] = true
		# Pour in steps. A continuous fade would upload the mask every frame.
		var poured := 0.0 if lot.get("bare", false) else roundf(clampf(lot.get("paved", 1.0), 0.0, 1.0) * STEPS) / STEPS
		var key := [lot.pos, lot.radius, poured, lot.style]
		if _stamped.has(lot.id):
			if _stamped[lot.id].key == key:
				continue
			_stamp(_stamped[lot.id].lot, -_stamped[lot.id].key[2])
		_stamp(lot, poured)
		_stamped[lot.id] = {"key": key, "lot": lot.duplicate()}
		changed = true
	for id in _stamped.keys():
		if not seen.has(id):
			_stamp(_stamped[id].lot, -_stamped[id].key[2])
			_stamped.erase(id)
			changed = true
	if changed:
		_upload()
		_lay(lots)
		_equip(lots)
	_connect(lots, trucks)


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
	var c := cos(Arsenal.YAW)
	var s := sin(Arsenal.YAW)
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
	paint.set_shader_parameter("turn", Arsenal.YAW)
	paint.set_shader_parameter("cinder", style == "cinder")
	var slab := MeshInstance3D.new()
	slab.name = "Yard" + style.capitalize()
	slab.mesh = PlaneMesh.new()
	slab.material_override = paint
	slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(slab)
	return slab


# Roads ------------------------------------------------------------------------

func _connect(lots: Array, trucks: Dictionary) -> void:
	var sites := []
	var key := []
	for lot: Dictionary in lots:
		if lot.get("paved", 1.0) < 0.5:
			continue
		if lot.get("bare", false):
			key.append(lot.id)
			continue
		# The street planner links its own five kinds. A district is any of them.
		sites.append({"pos": lot.pos, "radius": lot.radius + 14.0, "sprite": "gun" if lot.get("guns", false) else "hq"})
		key.append(lot.id)
	for home in trucks:
		key.append([home, trucks[home].path])
	if key == _road_key:
		return
	_road_key = key
	_streets.rebuild(sites, true, trucks)
	# Nothing grows through the yard. Streets only clears the footprints, so clear
	# the apron around each lot and the joined ground between close neighbours.
	for i in lots.size():
		var at := Camera.ground(lots[i].pos)
		var reach: float = lots[i].radius / Camera.UNITS
		if lots[i].get("bare", false):
			_streets._clear_segment(at, at, 0.34)
			continue
		_streets._clear_segment(at, at, reach + (0.24 if lots[i].get("guns", false) else 0.48))
		for j in i:
			if lots[j].get("bare", false):
				continue
			var other := Camera.ground(lots[j].pos)
			var span: float = reach + lots[j].radius / Camera.UNITS
			if at.distance_to(other) < span + 1.15:
				_streets._clear_segment(at, other, minf(reach, span - reach) * 0.9)


# Equipment --------------------------------------------------------------------

static func _pick(id: int, salt: int) -> float:
	var h := (id * 73856093) ^ (salt * 19349663)
	h = (h ^ (h >> 13)) * 1274126177
	return float((h ^ (h >> 16)) & 0xffff) / 65536.0


## Two to four pieces against the sides and back of every finished building. The
## choice follows the building's id, so it never changes between frames or saves.
func _equip(lots: Array) -> void:
	var places := {}
	for lot: Dictionary in lots:
		if lot.get("paved", 1.0) < 1.0 or lot.get("guns", false) or lot.get("bare", false):
			continue
		var at := Camera.ground(lot.pos)
		var radius: float = lot.radius / Camera.UNITS
		var count := 2 + int(_pick(lot.id, 1) * 3.0)
		for i in count:
			# Sides and back only. The front belongs to doors and traffic.
			var side: float = [PI * 0.5, -PI * 0.5, PI, PI * 0.78][i]
			var spread := (_pick(lot.id, 10 + i) - 0.5) * 0.62
			var angle := side + spread + Arsenal.YAW
			var outward := Vector3(sin(angle), 0, cos(angle))
			var spot := at + outward * radius * INSET
			if _crowded(lot, spot, lots):
				continue
			var kind: String = Props.KINDS[int(_pick(lot.id, 20 + i) * Props.KINDS.size())]
			var face := Basis(Vector3.UP, side + Arsenal.YAW + (_pick(lot.id, 30 + i) - 0.5) * 0.22)
			var key := [lot.style, kind]
			if not places.has(key):
				places[key] = []
			places[key].append(Transform3D(face, spot))
	for key in _props.keys():
		if not places.has(key):
			_props[key].multimesh.instance_count = 0
	for key: Array in places:
		if not _props.has(key):
			_props[key] = _stock(key[0], key[1])
		var batch: MultiMesh = _props[key].multimesh
		batch.instance_count = places[key].size()
		for i in places[key].size():
			batch.set_instance_transform(i, places[key][i])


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


func _stock(style: String, kind: String) -> MultiMeshInstance3D:
	var mesh := Props.build(kind, Forge.CRIMSON if style == "cinder" else Forge.BLUE)
	if style == "cinder":
		mesh = CinderForge.repaint(mesh)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	var node := MultiMeshInstance3D.new()
	node.name = "%s%s" % [kind.capitalize(), style.capitalize()]
	node.multimesh = batch
	add_child(node)
	return node
