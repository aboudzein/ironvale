extends ColorRect
## North-up sight data is shared by the 3D viewport and the radar.
const Recon = preload("res://game/recon.gd")
const Terrain = preload("res://game/terrain.gd")
const RUN := 96
const ShaderFog = preload("res://client/world/shroud.gdshader")
var texture: ImageTexture
var _revision := -1
var _pixels := PackedByteArray()
var _known := PackedByteArray()
var _cells := Vector2i((Terrain.WORLD / Recon.CELL).ceil())


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	material = ShaderMaterial.new()
	material.shader = ShaderFog
	material.set_shader_parameter("texel", Vector2.ONE / Vector2(_cells))
	_pixels.resize(_cells.x * _cells.y * 4)
	_pixels.fill(255)


func _refresh(intel: Recon) -> void:
	if intel.revision == _revision:
		return
	# A fast-forwarded frame can span several simulation revisions. Only
	# the latest patch is available, so resync from authoritative coverage.
	var full := texture == null or intel.full_refresh or intel.revision != _revision + 1
	_revision = intel.revision
	if full:
		_compare(intel.coverage)
	elif intel.changed_cells.is_empty():
		return
	else:
		for i in intel.changed_cells:
			_pixels[i * 4 + 3] = intel.coverage[i]
			_known[i] = intel.coverage[i]
	var bitmap := Image.create_from_data(_cells.x, _cells.y, false, Image.FORMAT_RGBA8, _pixels)
	if texture == null:
		texture = ImageTexture.create_from_image(bitmap)
		material.set_shader_parameter("sight", texture)
	else:
		texture.update(bitmap)


# Most full refreshes change a few hundred cells of a few hundred thousand, for
# example when one unit is lost. Skip the runs that are the same as before.
func _compare(coverage: PackedByteArray) -> void:
	for start in range(0, coverage.size(), RUN):
		var run := coverage.slice(start, start + RUN)
		if run == _known.slice(start, start + RUN):
			continue
		for i in run.size():
			_pixels[(start + i) * 4 + 3] = run[i]
	_known = coverage.duplicate()


func present(intel: Recon, camera) -> void:
	_refresh(intel)
	size = camera.field_rect().size
	var origin: Vector2 = camera.to_world(Vector2.ZERO) / Terrain.WORLD
	material.set_shader_parameter("origin", origin)
	material.set_shader_parameter("east", camera.to_world(Vector2(size.x, 0)) / Terrain.WORLD - origin)
	material.set_shader_parameter("south", camera.to_world(Vector2(0, size.y)) / Terrain.WORLD - origin)
