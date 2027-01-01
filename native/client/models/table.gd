extends RefCounted
## Numbers that shaders read by themselves. Each thing on the field takes a line
## of texels and writes what has changed. The whole table goes to the graphics
## card once before each picture, and not at all when nothing was written.
##
##   var table := Table.new(128)
##   var line := table.take()
##   table.cells[line * table.width + i] = Vector4(...); table.dirty = true
##   table.give(line)
var width := 0
var lines := 0
var cells := PackedVector4Array()
var texture := ImageTexture.new()
var dirty := false
var _spare := PackedInt32Array()


func _init(texels: int) -> void:
	width = texels
	_grow()
	RenderingServer.frame_pre_draw.connect(flush)


func take() -> int:
	if _spare.is_empty():
		_grow()
	var line := _spare[-1]
	_spare.resize(_spare.size() - 1)
	return line


func give(line: int) -> void:
	_spare.append(line)


func used() -> int:
	return lines - _spare.size()


func flush() -> void:
	if dirty:
		dirty = false
		texture.update(_picture())


func _grow() -> void:
	var from := lines
	lines = maxi(32, lines * 2)
	cells.resize(lines * width)
	for i in range(lines - 1, from - 1, -1):
		_spare.append(i)
	# Materials keep the same texture. Only its size changes.
	texture.set_image(_picture())
	dirty = false


func _picture() -> Image:
	return Image.create_from_data(width, lines, false, Image.FORMAT_RGBAF, cells.to_byte_array())
