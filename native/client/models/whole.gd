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
const Light = preload("res://client/models/light.gd")
const Table = preload("res://client/models/table.gd")
## Parts that somebody turns without going through Library.animate.
const WATCHED: Array[StringName] = [&"Turret"]
## Parts in one line of the table, with five texels each: the four columns of the
## move away from the baked pose, and a row that finds the height within the part.
const PARTS := 32
const EACH := 5
const SPAN := PARTS * EACH
const SPECK := 0.001
## The number of a building's line has a light behind its point, which goes up to here. From
## a half on it would be the next line.
const GLOW := 0.45
## How far past the baked pose an arm, a roof or a crane may reach, in metres.
const REACH := 0.45
const MOVES := """uniform sampler2D table : filter_nearest, repeat_disable;
instance uniform float line = -1.0;

void vertex() {
	float home = VERTEX.y;
	float lean = NORMAL.y;
	if (CUSTOM1.x > 0.5 && line > -0.5) {
		ivec2 at = ivec2(int(CUSTOM1.x - 0.5) * 5, int(line + 0.5));
		mat3 turn = mat3(texelFetch(table, at, 0).xyz, texelFetch(table, at + ivec2(1, 0), 0).xyz, texelFetch(table, at + ivec2(2, 0), 0).xyz);
		vec3 move = texelFetch(table, at + ivec2(3, 0), 0).xyz;
		vec4 from = texelFetch(table, at + ivec2(4, 0), 0);
		vec4 here = vec4(VERTEX, 1.0);
		home = dot(from, here);
		lean = dot(normalize(from.xyz), NORMAL);
		VERTEX = turn * VERTEX + move;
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
static var _followers := {}
static var _table: Table
static var _stale: Array = []

var _parts: Array[MeshInstance3D] = []
# A part that hangs from another one, or null.
var _bearers: Array = []
var _homes: Array[Transform3D] = []
# What update() saw last time, and the parts that also depend on a bearer.
var _poses: Array[Transform3D] = []
var _there: Array[bool] = []
var _hung := PackedInt32Array()
var _rode := {}
var _shown := PackedByteArray()
var _loose := PackedByteArray()
# The body turns in a few of the older buildings. Everything here is seen from it.
var _into := Transform3D.IDENTITY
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
	var free := Coat.loose(model)
	var stood: Array[Transform3D] = []
	for i in _parts.size():
		var part := _parts[i]
		var home := _place(i)
		if not _visible(i):
			home.basis = home.basis.scaled_local(Vector3.ONE * SPECK)
		_homes.append(home.affine_inverse())
		stood.append(home)
		_shown.append(0)
		_there.append(part.visible)
		_poses.append(part.transform)
		if _bearers[i]:
			_hung.append(i)
			_rode[i] = _bearers[i].transform
		_loose.append(int(Coat.is_loose(part, free)))
		var row := _homes[i]
		_table.cells[_line * SPAN + i * EACH + 4] = Vector4(row.basis.x.y, row.basis.y.y, row.basis.z.y, row.origin.y)
		_pass_on(i)
	if not _meshes.has(key):
		_meshes[key] = _merge(fixed, stood)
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


func _merge(fixed: Array[MeshInstance3D], stood: Array[Transform3D]) -> ArrayMesh:
	var pieces := []
	for part in fixed:
		pieces.append([part.mesh, Transform3D.IDENTITY])
	for i in _parts.size():
		pieces.append([_parts[i].mesh, stood[i]])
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
		_paint.shader.code = Light.lit(stock.shader.code.replace("void vertex() {", MOVES), "fract(max(line, 0.0)) / %s" % GLOW) \
			.replace("site = VERTEX;", "site = vec3(0.0, home, 0.0);").replace("up = NORMAL.y;", "up = lean;")
		_paint.set_meta(&"enamel", true)
		RenderingServer.frame_pre_draw.connect(_catch_up)
		_table = Table.new(SPAN)
		_paint.set_shader_parameter(&"table", _table.texture)
	return _paint


## A material with this shader that moves every part as the paint does. Anything laid
## over a building needs it, or it stays behind in the pose the mesh was baked in. On
## a mesh that was not joined it changes nothing.
##
## The shader must not have instance uniforms of its own. All materials of one node
## share the numbers behind them, and `line` has to come first in each.
static func follower(source: Shader) -> ShaderMaterial:
	paint()
	if not _followers.has(source):
		_followers[source] = Shader.new()
		_followers[source].code = source.code.replace("void vertex() {", MOVES)
	var laid := ShaderMaterial.new()
	laid.shader = _followers[source]
	laid.set_shader_parameter(&"table", _table.texture)
	return laid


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
	return _into * at


## Pass on every part that has moved, appeared or gone since the last time. Most
## have not, so that is the short way through.
func update() -> void:
	var cells := _table.cells
	var first := _line * SPAN
	for i in _parts.size():
		var part := _parts[i]
		var there := part.visible
		if not there and not _there[i]:
			continue
		var at := part.transform
		if there == _there[i] and at == _poses[i]:
			continue
		_there[i] = there
		_poses[i] = at
		if not there or _bare or _bearers[i]:
			_pass_on(i)
			continue
		# What _pass_on() does, without the calls. This runs for every moving part of
		# every building in view. The engine lays the matrix out faster than a script.
		var move := Projection(_into * at * _homes[i])
		var cell := first + i * EACH
		cells[cell] = move.x
		cells[cell + 1] = move.y
		cells[cell + 2] = move.z
		cells[cell + 3] = move.w
		_shown[i] = 1
		_table.dirty = true
	for i in _hung:
		var bearer: Node3D = _bearers[i]
		if bearer.transform != _rode[i] or (bearer.visible and _there[i] and not (_bare and _loose[i])) != (_shown[i] == 1):
			_rode[i] = bearer.transform
			_pass_on(i)


func _pass_on(i: int) -> void:
	var cells := _table.cells
	var at := _line * SPAN + i * EACH
	var shown := _visible(i) and not (_bare and _loose[i])
	_shown[i] = int(shown)
	_table.dirty = true
	if shown:
		var move := Projection(_place(i) * _homes[i])
		cells[at] = move.x
		cells[at + 1] = move.y
		cells[at + 2] = move.z
		cells[at + 3] = move.w
	else:
		for k in 4:
			cells[at + k] = Vector4.ZERO


## Is this part in the picture?
func shows(part: Node) -> bool:
	var i := _parts.find(part)
	return part.has_meta(&"joined") if i < 0 else _shown[i] == 1


## Where the table puts a part, seen from the model.
func stands(part: Node3D) -> Transform3D:
	var i := _parts.find(part)
	var at := _line * SPAN + i * EACH
	var move := Transform3D(Projection(_table.cells[at], _table.cells[at + 1], _table.cells[at + 2], _table.cells[at + 3]))
	return transform * move * _homes[i].affine_inverse()


## How brightly the building is lit, from 0 to 1.
func light(glow: float) -> void:
	set_instance_shader_parameter(&"line", _line + glow * GLOW)


## Something turned a part. Look again before the next picture.
func wake() -> void:
	if self not in _stale:
		_stale.append(self)


## Leave out soldiers, cargo and hooks, on a building site and in a ruin.
func strip(bare: bool) -> void:
	_bare = bare
	for i in _parts.size():
		_pass_on(i)
