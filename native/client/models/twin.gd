extends MeshInstance3D
## One of many alike. Every flag, scorch mark and patch of shade on the ground is a
## node like any other: it can be moved, hidden or freed. But all twins in a world
## are drawn together, as rows of one call.
##
## Give it a mesh, a material_override if the mesh has none, and `mark` for what
## its shader reads from INSTANCE_CUSTOM. Set them before it enters the tree.
const FIRST := 16
const EVERYWHERE := AABB(Vector3(-200, -5, -200), Vector3(800, 30, 800))

static var _sets := {}

var mark := Color(0, 0, 0, 0)
var _set: Rows
var _row := -1
var _bare := false


## All twins that share a mesh, a material and a world.
class Rows:
	var key: Array
	var rows := RenderingServer.multimesh_create()
	var body: RID
	var room := 0
	var marked := false
	var twins: Array = []

	func _init(name: Array, node: GeometryInstance3D, mesh: Mesh) -> void:
		key = name
		marked = node.material_override != null
		RenderingServer.multimesh_set_mesh(rows, mesh.get_rid())
		body = RenderingServer.instance_create2(rows, node.get_world_3d().scenario)
		RenderingServer.instance_set_custom_aabb(body, EVERYWHERE)
		RenderingServer.instance_geometry_set_cast_shadows_setting(body, node.cast_shadow as RenderingServer.ShadowCastingSetting)
		if node.material_override:
			RenderingServer.instance_geometry_set_material_override(body, node.material_override.get_rid())

	func add(twin) -> int:
		if twins.size() == room:
			room = maxi(FIRST, room * 2)
			# A new size clears every row. They are written again below.
			RenderingServer.multimesh_allocate_data(rows, room, RenderingServer.MULTIMESH_TRANSFORM_3D, marked, marked)
			for i in twins.size():
				write(i)
		twins.append(twin)
		RenderingServer.multimesh_set_visible_instances(rows, twins.size())
		return twins.size() - 1

	func write(i: int) -> void:
		RenderingServer.multimesh_instance_set_transform(rows, i, twins[i].global_transform)
		if marked:
			RenderingServer.multimesh_instance_set_color(rows, i, Color.WHITE)
			RenderingServer.multimesh_instance_set_custom_data(rows, i, twins[i].mark)

	## The last row moves into the gap. True when nobody is left.
	func drop(i: int) -> bool:
		var last: Variant = twins.pop_back()
		if i < twins.size():
			twins[i] = last
			last._row = i
			write(i)
		RenderingServer.multimesh_set_visible_instances(rows, twins.size())
		return twins.is_empty()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE:
			RenderingServer.free_rid(body)
			RenderingServer.free_rid(rows)


func _init() -> void:
	# The rows draw it.
	layers = 0
	set_notify_transform(true)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_ENTER_WORLD, NOTIFICATION_VISIBILITY_CHANGED:
			_settle(is_inside_tree())
		NOTIFICATION_EXIT_WORLD:
			_settle(false)
		NOTIFICATION_TRANSFORM_CHANGED:
			if _set:
				_set.write(_row)


## Change what its shader reads.
func tell(value: Color) -> void:
	mark = value
	if _set:
		_set.write(_row)


## Hide it for a while without touching `visible`, which belongs to animation.
func strip(bare: bool) -> void:
	_bare = bare
	_settle(is_inside_tree())


func _settle(here: bool) -> void:
	here = here and not _bare and is_visible_in_tree()
	if here and _set == null:
		var key := [get_world_3d().scenario, mesh, material_override, cast_shadow]
		if not _sets.has(key):
			_sets[key] = Rows.new(key, self, mesh)
		_set = _sets[key]
		_row = _set.add(self)
		_set.write(_row)
	elif not here and _set:
		if _set.drop(_row):
			_sets.erase(_set.key)
		_set = null
		_row = -1
