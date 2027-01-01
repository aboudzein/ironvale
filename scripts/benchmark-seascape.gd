extends SceneTree
## What the land and the sea of a map cost a frame, without a match on top: an inland map
## beside Kestrel Sound, each from as far out as the survey goes, at a strategic view and
## at normal zoom. The last rows take the sea apart: the same picture without its water,
## and with the water of the lakes instead.
##
##   godot --path native --resolution 1600x900 --script "$PWD/scripts/benchmark-seascape.gd" -- --detail=high
##
## Every frame is read back, which waits for the graphics card. That adds the same few
## milliseconds to every row, so compare rows with each other. On Linux a second column
## counts processor time over all threads. With a software renderer that is what the
## drawing costs, however busy the machine is. Add frames=10 for a quick try.
const Camera = preload("res://client/input/camera.gd")
const Daylight = preload("res://client/world/daylight.gd")
const Definition = preload("res://contracts/map_definition.gd")
const Land = preload("res://game/terrain.gd")
const Valley = preload("res://client/terrain/valley.gd")
var _frames := 120
var _stage: Node3D
var _lens := Camera3D.new()


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("frames="):
			_frames = maxi(1, argument.trim_prefix("frames=").to_int())
	_run.call_deferred()


func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	RenderingServer.render_loop_enabled = false
	print("%s, %s, %d x %d" % [RenderingServer.get_video_adapter_name(), OS.get_processor_name(), root.size.x, root.size.y])
	print("%-46s %8s %8s %9s %7s %10s" % ["", "median", "best", "processor", "draws", "triangles"])
	var valley := await _raise("highland-reach")
	await _row("Highland Reach, all of it", Land.WORLD * 0.5, 0.0)
	await _row("Highland Reach, strategic", Land.WORLD * 0.5, 0.3)
	await _row("Highland Reach, normal, a lake", Vector2(3900, 2700), 0.97)
	_stage.free()
	valley = await _raise("kestrel-sound")
	await _row("Kestrel Sound, all of it", Land.WORLD * 0.5, 0.0)
	await _row("Kestrel Sound, strategic", Land.WORLD * 0.5, 0.3)
	await _row("Kestrel Sound, normal, a beach", Vector2(6700, 2000), 0.97)
	await _row("Kestrel Sound, normal, cliffs", Vector2(4200, 2500), 0.97)
	await _row("Kestrel Sound, normal, nothing but sea", Vector2(7300, 3800), 0.97)
	var water: MeshInstance3D = valley.get_node("Water")
	water.visible = false
	await _row("  all of it without water", Land.WORLD * 0.5, 0.0)
	await _row("  the beach without water", Vector2(6700, 2000), 0.97)
	await _row("  the open sea without water", Vector2(7300, 3800), 0.97)
	water.visible = true
	var lake := ShaderMaterial.new()
	lake.shader = Valley.LAKE
	for name in ["surface", "bumps", "macro", "ripples", "cells", "padding", "region"]:
		lake.set_shader_parameter(name, water.mesh.material.get_shader_parameter(name))
	lake.set_shader_parameter("depth_map", water.mesh.material.get_shader_parameter("soundings"))
	water.material_override = lake
	await _row("  the open sea with the water of a lake", Vector2(7300, 3800), 0.97)
	_stage.free()
	RenderingServer.render_loop_enabled = true
	quit()


func _raise(id: String) -> Valley:
	Land.use_map(Definition.parse(FileAccess.get_file_as_string("res://maps/%s.json" % id)))
	_stage = Node3D.new()
	root.add_child(_stage)
	Daylight.shine(_stage)
	_lens = Camera3D.new()
	_lens.projection = Camera3D.PROJECTION_ORTHOGONAL
	_lens.keep_aspect = Camera3D.KEEP_HEIGHT
	_stage.add_child(_lens)
	_lens.make_current()
	var start := Time.get_ticks_usec()
	var valley := Valley.new()
	_stage.add_child(valley)
	var built := Time.get_ticks_usec()
	_look(Land.WORLD * 0.5, 0.0)
	await _draw()
	print("%s: %.0f ms to make, %.0f ms for the first picture" % [id, (built - start) / 1000.0, (Time.get_ticks_usec() - built) / 1000.0])
	return valley


func _look(at: Vector2, zoom: float) -> void:
	var camera := Camera.new()
	camera.size = root.get_visible_rect().size
	camera.center = at
	camera.zoom = zoom if zoom > 0.0 else camera.scale_min()
	camera.apply_to(_lens)


func _draw() -> void:
	await process_frame
	RenderingServer.force_draw(false)
	root.get_texture().get_image()


func _row(label: String, at: Vector2, zoom: float) -> void:
	_look(at, zoom)
	for i in 3:
		await _draw()
	var times := []
	var used := _processor()
	for i in _frames:
		var start := Time.get_ticks_usec()
		await _draw()
		times.append((Time.get_ticks_usec() - start) / 1000.0)
	used = (_processor() - used) / _frames
	times.sort()
	print("%-46s %8.1f %8.1f %9s %7d %10d" % [label, times[_frames / 2], times[0], "%.0f" % used if used > 0 else "-",
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])


## Milliseconds of processor time this program has used, or 0 where nobody says.
static func _processor() -> float:
	if not FileAccess.file_exists("/proc/self/stat"):
		return 0.0
	var fields := FileAccess.open("/proc/self/stat", FileAccess.READ).get_line().get_slice(") ", 1).split(" ")
	return (fields[11].to_float() + fields[12].to_float()) * 10.0
