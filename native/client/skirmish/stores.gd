extends MultiMeshInstance3D
## Every crate, lamp and reel in the yards of both sides, in one draw call.
##
## The pieces differ in shape, so they cannot be copies of one mesh. Here the mesh is
## only a blank patch of triangles. What each corner of a patch looks like stands in
## a texture with one row for each patch of each kind, and a piece is as many patches
## as its kind has rows. Nothing is ever joined or rebuilt: a piece that comes or
## goes is a few numbers in a list.
##
##   var rows := stores.piece(style, kind, transform)   once, kept by its lot
##   stores.show_all(all rows, area)                    when any lot has changed
const Props = preload("res://client/models/props.gd")
const CinderForge = preload("res://client/models/cinder_forge.gd")
const Forge = preload("res://client/models/forge.gd")
## Triangles in a patch. Small enough to waste little at the end of a kind.
const PATCH := 48
const CORNERS := PATCH * 3
## Texels for a corner: place and finish, normal and colour, tangent and light, the
## spot on the surface, and its panel.
const TEXELS := 5
const PATCHES := 128
## Numbers the engine keeps for an instance: a transform, a colour and custom data.
const STRIDE := 20
const READS := """uniform sampler2D shapes : filter_nearest, repeat_disable;

void vertex() {
	ivec2 at = ivec2(VERTEX_ID * 5, int(INSTANCE_CUSTOM.x + 0.5));
	vec4 place = texelFetch(shapes, at, 0);
	vec4 facing = texelFetch(shapes, at + ivec2(1, 0), 0);
	vec4 along = texelFetch(shapes, at + ivec2(2, 0), 0);
	VERTEX = place.xyz;
	UV2 = vec2(place.w, 0.0);
	NORMAL = facing.xyz;
	TANGENT = along.xyz;
	BINORMAL = cross(NORMAL, TANGENT);
	int pigment = int(facing.w);
	COLOR = vec4(float(pigment & 255), float(pigment >> 8 & 255), float(pigment >> 16 & 255), along.w) / vec4(255.0, 255.0, 255.0, 1.0);
	UV = texelFetch(shapes, at + ivec2(3, 0), 0).xy;
	panel = texelFetch(shapes, at + ivec2(4, 0), 0);
"""

static var _shader: Shader
var _paint: ShaderMaterial
var _image: Image
var _shapes: ImageTexture
# The first row of each kind and how many it has, by [style, kind].
var _kinds := {}
var _used := 0
# The texture on the graphics card is behind the image.
var _fresh := false
# The dummy renderer keeps no instances.
var _render := DisplayServer.get_name() != "headless"


func _init() -> void:
	name = "Stores"
	var blank := PackedVector3Array()
	blank.resize(CORNERS)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = blank
	var patch := ArrayMesh.new()
	patch.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = patch
	visible = false


## The numbers for one piece. Keep them, and hand them to show() with all the rest.
func piece(style: String, kind: String, pose: Transform3D) -> PackedFloat32Array:
	var key := [style, kind]
	if not _kinds.has(key):
		_learn(key)
	var b := pose.basis
	var at := pose.origin
	var rows := PackedFloat32Array()
	var span: Vector2i = _kinds[key]
	for i in range(span.x, span.x + span.y):
		rows.append_array([b.x.x, b.y.x, b.z.x, at.x, b.x.y, b.y.y, b.z.y, at.y, b.x.z, b.y.z, b.z.z, at.z, 1.0, 1.0, 1.0, 1.0, i, 0.0, 0.0, 0.0])
	return rows


## Work out one kind nobody has asked for yet. False once all of them are known. Each
## takes a millisecond or two, which a quiet frame has to spare and a busy one hasn't.
func learn_ahead() -> bool:
	for style in ["vale", "cinder"]:
		for kind: String in Props.KINDS:
			if not _kinds.has([style, kind]):
				_learn([style, kind])
				return true
	return false


func show_all(rows: PackedFloat32Array, area: AABB) -> void:
	var count := rows.size() / STRIDE
	visible = count > 0
	if _fresh:
		_fresh = false
		_shapes.update(_image)
	if not visible or not _render:
		return
	# Nobody sees the patches beyond the last piece. They save making room each time.
	if count > multimesh.instance_count or count * 4 < multimesh.instance_count:
		multimesh.instance_count = count + count / 4 + 16
	rows.resize(multimesh.instance_count * STRIDE)
	multimesh.buffer = rows
	multimesh.visible_instance_count = count
	custom_aabb = area


## Write one kind into the texture.
func _learn(key: Array) -> void:
	var mesh := Props.build(key[1], Forge.CRIMSON if key[0] == "cinder" else Forge.BLUE)
	if key[0] == "cinder":
		mesh = CinderForge.repaint(mesh)
	if _paint == null:
		_prepare(mesh.surface_get_material(0))
	var shape := mesh.surface_get_arrays(0)
	var indices: PackedInt32Array = shape[Mesh.ARRAY_INDEX]
	var points: PackedVector3Array = shape[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = shape[Mesh.ARRAY_NORMAL]
	var tangents: PackedFloat32Array = shape[Mesh.ARRAY_TANGENT]
	var colors: PackedColorArray = shape[Mesh.ARRAY_COLOR]
	var spots: PackedVector2Array = shape[Mesh.ARRAY_TEX_UV]
	var finishes: PackedVector2Array = shape[Mesh.ARRAY_TEX_UV2]
	var panels: PackedFloat32Array = shape[Mesh.ARRAY_CUSTOM0]
	var size := ceili(float(indices.size()) / CORNERS)
	# Corners left over at the end of the last patch fall together in one point.
	var texels := PackedFloat32Array()
	texels.resize(size * CORNERS * TEXELS * 4)
	var at := 0
	for k in indices:
		var p := points[k]
		var n := normals[k]
		var c := colors[k]
		var spot := spots[k]
		var four := k * 4
		texels[at] = p.x
		texels[at + 1] = p.y
		texels[at + 2] = p.z
		texels[at + 3] = finishes[k].x
		texels[at + 4] = n.x
		texels[at + 5] = n.y
		texels[at + 6] = n.z
		texels[at + 7] = c.r8 + c.g8 * 256 + c.b8 * 65536
		texels[at + 8] = tangents[four]
		texels[at + 9] = tangents[four + 1]
		texels[at + 10] = tangents[four + 2]
		texels[at + 11] = c.a
		texels[at + 12] = spot.x
		texels[at + 13] = spot.y
		texels[at + 16] = panels[four]
		texels[at + 17] = panels[four + 1]
		texels[at + 18] = panels[four + 2]
		texels[at + 19] = panels[four + 3]
		at += TEXELS * 4
	assert(_used + size <= PATCHES, "No room for another kind of prop")
	_image.blit_rect(Image.create_from_data(CORNERS * TEXELS, size, false, Image.FORMAT_RGBAF, texels.to_byte_array()),
		Rect2i(0, 0, CORNERS * TEXELS, size), Vector2i(0, _used))
	_fresh = true
	_kinds[key] = Vector2i(_used, size)
	_used += size


## The stock enamel, which takes its corners from the texture instead of the mesh.
func _prepare(enamel: ShaderMaterial) -> void:
	_image = Image.create_empty(CORNERS * TEXELS, PATCHES, false, Image.FORMAT_RGBAF)
	_shapes = ImageTexture.create_from_image(_image)
	_paint = enamel.duplicate()
	# The next match has its own shapes, and the same shader.
	if _shader == null:
		_shader = Shader.new()
		_shader.code = enamel.shader.code.replace("void vertex() {\n	panel = CUSTOM0;\n", READS)
	_paint.shader = _shader
	_paint.set_shader_parameter("shapes", _shapes)
	material_override = _paint
