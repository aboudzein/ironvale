extends ColorRect
## North-up sight data is shared by the 3D viewport and the radar.
const Recon = preload("res://game/recon.gd")
const Terrain = preload("res://game/terrain.gd")
const RUN := 96
## How far up the screen a lid of fog goes, in map units.
const LIFTS := 260.0
const ShaderFog = preload("res://client/world/shroud.gdshader")
var texture: ImageTexture
var _revision := -1
var _pixels := PackedByteArray()
var _known := PackedByteArray()
var _cells := Vector2i((Terrain.WORLD / Recon.CELL).ceil())
## Lids are patches of fog on their way off, as [middle, radius, how far], all in map units
## and the last from 0 to 1. A radius below zero is a ring that has run so far. Name them on
## the frame on which the game uncovers the ground, or there is nothing to lift any more.
var lids: Array = []
var _before: ImageTexture
var _lifting := false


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


func _lift() -> void:
	if lids.is_empty():
		if _lifting:
			_lifting = false
			material.set_shader_parameter("lids", 0)
		return
	if not _lifting and texture:
		# The fog as it was on the last frame.
		_before = ImageTexture.create_from_image(Image.create_from_data(_cells.x, _cells.y, false, Image.FORMAT_RGBA8, _pixels))
		material.set_shader_parameter("before", _before)
		_lifting = true
	var rows: Array[Vector4] = []
	for patch: Array in lids.slice(0, 4):
		rows.append(Vector4(patch[0].x / Recon.CELL, patch[0].y / Recon.CELL, patch[1] / Recon.CELL, patch[2] / Recon.CELL if patch[1] < 0.0 else patch[2]))
	material.set_shader_parameter("lids", rows.size() if _lifting else 0)
	while rows.size() < 4:
		rows.append(Vector4.ZERO)
	material.set_shader_parameter("lid", rows)


func present(intel: Recon, camera) -> void:
	_lift()
	_refresh(intel)
	size = camera.field_rect().size
	var origin: Vector2 = camera.to_world(Vector2.ZERO) / Terrain.WORLD
	material.set_shader_parameter("origin", origin)
	material.set_shader_parameter("east", camera.to_world(Vector2(size.x, 0)) / Terrain.WORLD - origin)
	material.set_shader_parameter("south", camera.to_world(Vector2(0, size.y)) / Terrain.WORLD - origin)
	if _lifting:
		# A lid goes up by as much on every zoom.
		material.set_shader_parameter("lift", (camera.to_world(Vector2(0, -LIFTS * camera.zoom)) - camera.to_world(Vector2.ZERO)) / Recon.CELL)
