extends MeshInstance3D
## Draws every painted part of one building in a single call.
##
## A building is modelled as a fixed body and up to thirty parts that move. Drawn
## one by one, each costs a call in the picture and another in the shadow. Here
## they share one mesh. Each vertex knows its part, and a small table tells the
## graphics card where every part of every building stands. A building at rest
## never touches its line of the table.
##
## The parts stay in the model as nodes, so whoever poses, measures or looks them
## up by name sees no difference. They only stop drawing themselves. Once posed,
## update() passes on what moved. Parts with a look of their own, such as screens,
## glass, sparks, slag and cloth, keep their own call.
##
## The mesh is baked in the pose a model is born in, and parts hidden at that
## moment shrink to a speck. So it also looks right under a foreign material that
## knows nothing of the table, such as the ghost of a building to be placed.
const Forge = preload("res://client/models/forge.gd")
const Coat = preload("res://client/models/coat.gd")
const Table = preload("res://client/models/table.gd")
## Parts that somebody turns without going through Library.animate.
const WATCHED: Array[StringName] = [&"Turret"]
## Parts in one line of the table, with four texels each: three rows of the move
## away from the baked pose, and one that finds the height within the part.
const PARTS := 32
const SPAN := PARTS * 4
const SPECK := 0.001
## How far past the baked pose an arm, a roof or a crane may reach, in metres.
const REACH := 0.45
const MOVES := """uniform sampler2D table : filter_nearest, repeat_disable;
instance uniform float line = -1.0;

void vertex() {
	float home = VERTEX.y;
	float lean = NORMAL.y;
	if (CUSTOM1.x > 0.5 && line > -0.5) {
		ivec2 at = ivec2(int(CUSTOM1.x - 0.5) * 4, int(line + 0.5));
		vec4 a = texelFetch(table, at, 0);
		vec4 b = texelFetch(table, at + ivec2(1, 0), 0);
		vec4 c = texelFetch(table, at + ivec2(2, 0), 0);
		vec4 from = texelFetch(table, at + ivec2(3, 0), 0);
		vec4 here = vec4(VERTEX, 1.0);
		home = dot(from, here);
		lean = dot(normalize(from.xyz), NORMAL);
		VERTEX = vec3(dot(a, here), dot(b, here), dot(c, here));
		mat3 turn = transpose(mat3(a.xyz, b.xyz, c.xyz));
		if (abs(determinant(turn)) > 0.0) {
			// Lamps breathe, cables stretch and legs shear, so normals need the cofactors.
			NORMAL = normalize(mat3(cross(turn[1], turn[2]), cross(turn[2], turn[0]), cross(turn[0], turn[1])) * NORMAL);
			TANGENT = normalize(turn * TANGENT);
			BINORMAL = normalize(turn * BINORMAL);
		}
	}
	// standing"""

static var _meshes := {}
static var _paint: ShaderMaterial
static var _table: Table
static var _stale: Array = []

var _parts: Array[MeshInstance3D] = []
# A part that hangs from another one, or null.
var _bearers: Array = []
var _homes: Array[Transform3D] = []
var _poses: Array[Transform3D] = []
var _shown := PackedByteArray()
var _loose := PackedByteArray()
# The body turns in a few of the older buildings. Everything here is seen from it.
var _into := Transform3D.IDENTITY
var _turned := false
var _line := -1
var _bare := false


## Tells its building when somebody turns it directly.
class Watched extends MeshInstance3D:
	var whole: WeakRef

	func _notification(what: int) -> void:
		if what == NOTIFICATION_LOCAL_TRANSFORM_CHANGED and whole:
			var joined = whole.get_ref()
			if joined:
				joined.wake()


## Join what can be joined. `key` names the model, so copies share one mesh.
static func join(model: Node3D, key: Array) -> void:
	var fixed: Array[MeshInstance3D] = []
	var parts: Array[MeshInstance3D] = []
	var bearers := []
	for child in model.get_children():
		if _plain(child):
			if child.name == &"Body" and child.visible:
				fixed.append(child)
			elif parts.size() < PARTS:
				parts.append(child)
				bearers.append(null)
		for below in child.get_children():
			if _plain(below) and parts.size() < PARTS:
				parts.append(below)
				bearers.append(child)
	if fixed.size() + parts.size() < 2:
		return
	var whole = load("res://client/models/whole.gd").new()
	whole.name = "Whole"
	whole._parts = parts
	whole._bearers = bearers
	whole._adopt(model, fixed, key)
	model.add_child(whole)
	model.set_meta(&"whole", whole)


## Painted in the stock enamel and nothing else.
static func _plain(part: Node) -> bool:
	return part is MeshInstance3D and part.mesh is ArrayMesh and not part.material_override \
		and part.mesh.get_surface_count() == 1 and part.mesh.surface_get_material(0) == Coat.stock()


func _adopt(model: Node3D, fixed: Array[MeshInstance3D], key: Array) -> void:
	paint()
	_line = _table.take()
	if not fixed.is_empty() and fixed[0].transform != Transform3D.IDENTITY:
		transform = fixed[0].transform
		_into = transform.affine_inverse()
		_turned = true
	var free := Coat.loose(model)
	for i in _parts.size():
		var part := _parts[i]
		var home := _place(i)
		if not _visible(i):
			home.basis = home.basis.scaled_local(Vector3.ONE * SPECK)
		_homes.append(home.affine_inverse())
		_poses.append(home)
		_shown.append(int(_visible(i)))
		_loose.append(int(Coat.is_loose(part, free)))
		var row := _homes[i]
		_table.cells[_line * SPAN + i * 4 + 3] = Vector4(row.basis.x.y, row.basis.y.y, row.basis.z.y, row.origin.y)
		if _shown[i]:
			_write(i, Transform3D.IDENTITY)
		else:
			_shown[i] = 1
	if not _meshes.has(key):
		_meshes[key] = _merge(fixed)
	mesh = _meshes[key]
	custom_aabb = mesh.get_aabb().grow(REACH)
	set_instance_shader_parameter(&"line", float(_line))
	for part in fixed + _parts:
		part.layers = 0
		part.set_meta(&"joined", true)
	for part in _parts:
		if part.name in WATCHED:
			part.set_script(Watched)
			part.whole = weakref(self)
			part.set_notify_local_transform(true)
	update()


func _merge(fixed: Array[MeshInstance3D]) -> ArrayMesh:
	var pieces := []
	for part in fixed:
		pieces.append([part.mesh, Transform3D.IDENTITY])
	for i in _parts.size():
		pieces.append([_parts[i].mesh, _poses[i]])
	return merge(pieces, fixed.size())


## One mesh of many, each [mesh, where it stands]. From the one numbered `first` on
## they also remember which part they are, so that the table can move them.
##
## Whole arrays move at once. Touching vertices one by one would take seconds over
## all the buildings of a match.
static func merge(pieces: Array, first_part := -1) -> ArrayMesh:
	var all := []
	all.resize(Mesh.ARRAY_MAX)
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var colors := PackedColorArray()
	var uv := PackedVector2Array()
	var finish := PackedVector2Array()
	var panels := PackedFloat32Array()
	var whose := PackedFloat32Array()
	var indices := PackedInt32Array()
	for i in pieces.size():
		var at: Transform3D = pieces[i][1]
		var turn := Transform3D(at.basis.orthonormalized())
		var arrays: Array = pieces[i][0].surface_get_arrays(0)
		var first := points.size()
		points.append_array(at * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array))
		normals.append_array(turn * (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array))
		tangents.append_array(_turned_tangents(arrays[Mesh.ARRAY_TANGENT], turn))
		colors.append_array(arrays[Mesh.ARRAY_COLOR])
		uv.append_array(arrays[Mesh.ARRAY_TEX_UV])
		finish.append_array(arrays[Mesh.ARRAY_TEX_UV2])
		panels.append_array(arrays[Mesh.ARRAY_CUSTOM0])
		if first_part >= 0:
			var tags := PackedFloat32Array()
			tags.resize(points.size() - first)
			tags.fill(maxf(0.0, i - first_part + 1.0))
			whose.append_array(tags)
		indices.append_array(_shifted(arrays[Mesh.ARRAY_INDEX], first))
	all[Mesh.ARRAY_VERTEX] = points
	all[Mesh.ARRAY_NORMAL] = normals
	all[Mesh.ARRAY_TANGENT] = tangents
	all[Mesh.ARRAY_COLOR] = colors
	all[Mesh.ARRAY_TEX_UV] = uv
	all[Mesh.ARRAY_TEX_UV2] = finish
	all[Mesh.ARRAY_CUSTOM0] = panels
	all[Mesh.ARRAY_INDEX] = indices
	var format := Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	if first_part >= 0:
		all[Mesh.ARRAY_CUSTOM1] = whose
		format |= Mesh.ARRAY_CUSTOM_R_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT
	var joined := ArrayMesh.new()
	joined.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, all, [], {}, format)
	joined.surface_set_material(0, paint() if first_part >= 0 else Coat.stock())
	return joined


static func _shifted(indices: PackedInt32Array, by: int) -> PackedInt32Array:
	if by > 0:
		for i in indices.size():
			indices[i] += by
	return indices


# Most parts only stand somewhere else. Those that are turned as well are small.
static func _turned_tangents(tangents: PackedFloat32Array, turn: Transform3D) -> PackedFloat32Array:
	if not turn.basis.is_equal_approx(Basis.IDENTITY):
		for i in range(0, tangents.size(), 4):
			var way := turn.basis * Vector3(tangents[i], tangents[i + 1], tangents[i + 2])
			tangents[i] = way.x
			tangents[i + 1] = way.y
			tangents[i + 2] = way.z
	return tangents


## The stock enamel, with one step in front that moves each vertex with its part.
static func paint() -> ShaderMaterial:
	if _paint == null:
		var stock := Coat.stock()
		_paint = stock.duplicate()
		_paint.shader = Shader.new()
		_paint.shader.code = stock.shader.code.replace("void vertex() {", MOVES) \
			.replace("site = VERTEX;", "site = vec3(0.0, home, 0.0);").replace("up = NORMAL.y;", "up = lean;")
		_paint.set_meta(&"enamel", true)
		RenderingServer.frame_pre_draw.connect(_catch_up)
		_table = Table.new(SPAN)
		_paint.set_shader_parameter(&"table", _table.texture)
	return _paint


# Posing --------------------------------------------------------------------------

## Parts turned directly since the last picture. The table follows right after.
static func _catch_up() -> void:
	for whole in _stale:
		if is_instance_valid(whole):
			whole.update()
	_stale.clear()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _line >= 0:
		_table.give(_line)

func _visible(i: int) -> bool:
	return _parts[i].visible and (_bearers[i] == null or _bearers[i].visible)


## Where a part stands, seen from the body.
func _place(i: int) -> Transform3D:
	var at := _parts[i].transform
	if _bearers[i]:
		at = _bearers[i].transform * at
	return _into * at if _turned else at


## Pass on every part that has moved, appeared or gone since the last time.
func update() -> void:
	for i in _parts.size():
		var part := _parts[i]
		var shown := part.visible and not (_bare and _loose[i])
		if _bearers[i]:
			shown = shown and _bearers[i].visible
		if not shown:
			if _shown[i]:
				_shown[i] = 0
				var at := _line * SPAN + i * 4
				_table.cells[at] = Vector4.ZERO
				_table.cells[at + 1] = Vector4.ZERO
				_table.cells[at + 2] = Vector4.ZERO
				_table.dirty = true
			continue
		var pose := part.transform if not _turned and not _bearers[i] else _place(i)
		if not _shown[i] or pose != _poses[i]:
			_shown[i] = 1
			_poses[i] = pose
			_write(i, pose * _homes[i])


func _write(i: int, move: Transform3D) -> void:
	var at := _line * SPAN + i * 4
	var x := move.basis.x
	var y := move.basis.y
	var z := move.basis.z
	_table.cells[at] = Vector4(x.x, y.x, z.x, move.origin.x)
	_table.cells[at + 1] = Vector4(x.y, y.y, z.y, move.origin.y)
	_table.cells[at + 2] = Vector4(x.z, y.z, z.z, move.origin.z)
	_table.dirty = true


## Is this part in the picture?
func shows(part: Node) -> bool:
	var i := _parts.find(part)
	return part.has_meta(&"joined") if i < 0 else _shown[i] == 1


## Where the table puts a part, seen from the model.
func stands(part: Node3D) -> Transform3D:
	var i := _parts.find(part)
	var at := _line * SPAN + i * 4
	var a := _table.cells[at]
	var b := _table.cells[at + 1]
	var c := _table.cells[at + 2]
	var move := Transform3D(Vector3(a.x, b.x, c.x), Vector3(a.y, b.y, c.y), Vector3(a.z, b.z, c.z), Vector3(a.w, b.w, c.w))
	return transform * move * _homes[i].affine_inverse()


## Something turned a part. Look again before the next picture.
func wake() -> void:
	if self not in _stale:
		_stale.append(self)


## Leave out soldiers, cargo and hooks, on a building site and in a ruin.
func strip(bare: bool) -> void:
	_bare = bare
	update()
