extends RefCounted
## Identify a visible vehicle under the pointer and explain its current order.
## Radar echoes stay anonymous. This view never changes the simulation.
const Behavior = preload("res://game/behavior.gd")
const Camera = preload("res://client/input/camera.gd")
const Terrain = preload("res://game/terrain.gd")
const FONT = preload("res://assets/fonts/BarlowCondensed-Bold.ttf")
const BODY = preload("res://assets/fonts/Barlow-SemiBold.ttf")
const RED := Color("ff8c73")
const MUTED := Color("b5c5cc")
const SIZE := Vector2(248, 63)


## A vehicle leaving the factory is still on the ramp. Use the same projected
## position for its health bar, hover target and readout until it joins the road.
static func screen_at(camera, view: Dictionary, unit: Dictionary, height := 0.0) -> Vector2:
	if view.has("departures") and view.departures.has(unit.id):
		var model: Vector3 = view.departures[unit.id]
		var ground := Vector2(model.x, model.z) * Camera.UNITS / Terrain.GROUND
		return camera.to_screen(ground, model.y + height)
	return camera.to_screen(unit.pos, height)


static func pick(g, camera, view: Dictionary) -> Dictionary:
	if camera.inspecting or view.targeting or view.planning or view.rallying or view.placing != "":
		return {}
	if not Terrain.inside(view.pointer) or view.marquee.has_area():
		return {}
	var pointer: Vector2 = camera.to_screen(view.pointer)
	var nearest := clampf(39 * camera.zoom, 14, 76)
	var found := {}
	for unit: Dictionary in g.enemies:
		var d := pointer.distance_to(screen_at(camera, view, unit, 0.29))
		if d <= nearest and g.intel.visible(unit.pos):
			nearest = d
			found = unit
	return found


static func describe(g, unit: Dictionary) -> String:
	match unit.get("action", "advance"):
		"deploy": return "Deploying siege gun"
		"aim":
			if unit.kind == "siege":
				return "Aiming at HQ  ·  %d / %d" % [unit.shots + 1, Behavior.ROLES.siege.rounds]
			for b: Dictionary in g.buildings:
				if b.pos == unit.target:
					return "Targeting " + g.catalog[b.kind].name
			return "Target lost"
		"fire": return "Firing at HQ" if unit.kind == "siege" else "Disabling defense"
		"recover": return "Reloading" if unit.shots < Behavior.ROLES[unit.kind].rounds else "Resuming advance"
	if unit.kind == "tank" and unit.shots == 0:
		return "Seeking a defense to disable"
	if unit.kind == "siege" and unit.shots == 0:
		return "Moving into firing range"
	return "Advancing on HQ"


static func draw(canvas: Node2D, g, camera, view: Dictionary) -> void:
	var unit := pick(g, camera, view)
	if unit.is_empty():
		return
	var limit: Vector2 = camera.field_rect().end - SIZE - Vector2(8, 8)
	var pos := screen_at(camera, view, unit, 0.65) - Vector2(SIZE.x * 0.5, SIZE.y + 24)
	if pos.y < 8:
		pos.y = screen_at(camera, view, unit).y + 36
	pos = pos.clamp(Vector2(8, 8), limit).round()
	canvas.draw_rect(Rect2(pos, SIZE), Color("0d151cf5"))
	canvas.draw_rect(Rect2(pos, Vector2(3, SIZE.y)), RED)
	canvas.draw_string(FONT, pos + Vector2(13, 24), unit.kind.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, 100, 21, RED)
	var health := "%d / %d HP" % [unit.hp, unit.max_hp]
	canvas.draw_string(FONT, pos + Vector2(100, 24), health, HORIZONTAL_ALIGNMENT_RIGHT, 135, 17, MUTED)
	var text := describe(g, unit)
	var px := 16
	while px > 12 and BODY.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > 223:
		px -= 1
	canvas.draw_string(BODY, pos + Vector2(13, 49), text, HORIZONTAL_ALIGNMENT_LEFT, 223, px, Color.WHITE)
	if unit.get("action", "advance") != "advance":
		var width := (SIZE.x - 3) * Behavior.progress(unit)
		canvas.draw_rect(Rect2(pos + Vector2(3, SIZE.y - 3), Vector2(width, 3)), RED)
