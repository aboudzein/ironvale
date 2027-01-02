extends RefCounted
## Visual state belongs to a single site. An existing job can be presented
## directly at its saved progress without replaying events from the old game.
const Arsenal = preload("res://client/models/arsenal.gd")
const Installation = preload("res://client/world/installation.gd")
const Camera = preload("res://client/input/camera.gd")
const BUILD_SECONDS := 2.1
const UPGRADE_SECONDS := 2.6
const ROLLOUT_SECONDS := 0.80
const SIZES := {"scout": Vector2(0.39,0.295), "tank": Vector2(0.51,0.37), "siege": Vector2(0.585,0.43)}


static func construction(actor: Dictionary, site: Dictionary, old: Node3D, clock: float) -> void:
	var radius: float = site.radius / Camera.UNITS
	var span := Vector2(radius, radius * 0.94)
	var rig := Installation.new()
	actor.node.add_child(rig)
	if old:
		old.name = "Previous"
		actor.node.add_child(old)
	rig.setup(actor.node, old, span, Arsenal.YAW)
	actor.assembly = rig
	actor.started = clock
	actor.duration = UPGRADE_SECONDS if old else BUILD_SECONDS


static func present(actor: Dictionary, site: Dictionary, industry, clock: float, dt: float) -> void:
	var working := false
	if site.kind == "factory":
		var jobs: Array = industry.queue_for(site.pos)
		working = not jobs.is_empty()
		var kind: String = jobs.front() if working else ""
		if kind != actor.get("job", ""):
			if actor.has("product"):
				actor.product.free()
				actor.erase("product")
			actor.job = kind
			if working:
				actor.product = Arsenal.vehicle(kind, true)
				actor.product.name = "Workpiece"
				actor.node.add_child(actor.product)
		Arsenal.production(actor.node, industry.progress(site.pos), kind, clock, actor.get("product"))
	else:
		Arsenal.animate(actor.node, clock, clock - actor.get("shot", -100.0))
	for emitter in actor.vents:
		emitter.emitting = site.kind != "factory" or working
		emitter.speed_scale = 1.0 if dt > 0 else 0.0
	if actor.has("assembly"):
		var u: float = (clock - actor.started) / actor.duration
		if u >= 1.0:
			actor.assembly.finish()
			actor.assembly.free()
			actor.erase("assembly")
		else:
			actor.assembly.advance(u, clock)


static func field_service(actor: Dictionary, unit: Dictionary, clock: float) -> void:
	if not actor.has("service"):
		var new_armor := Arsenal.vehicle(unit.kind, true, unit.level + 1)
		var rig := Installation.new()
		new_armor.name = "NextMark"
		actor.node.add_child(new_armor)
		actor.node.add_child(rig)
		rig.setup(new_armor, actor.node, SIZES[unit.kind], 0)
		actor.service = rig
		actor.aim = 0.0
	actor.service.advance(unit.refit_progress, clock)


## The simulation reserves a free spot at completion. Turn out of the bay
## along the apron before parking there, yielding immediately to player orders.
static func rollout(actor: Dictionary, destination: Vector3, time: float, course := INF) -> void:
	var u := clampf((time - actor.released) / ROLLOUT_SECONDS, 0.0, 1.0)
	actor.node.transform = leaving(actor.gate, destination, u, course)
	if u >= 1.0:
		actor.erase("gate")


## Where a vehicle stands on its way from the assembly line to its first spot. `facing`
## is the way the front of the hall looks.
static func leaving(gate: Vector3, destination: Vector3, u: float, course := INF, facing := Arsenal.YAW) -> Transform3D:
	var cradle := Vector3(-0.149,0,0.52).rotated(Vector3.UP, facing)
	var outward := cradle.normalized()
	var offset := destination - gate
	var heading := -atan2(offset.z, offset.x)
	var turn := outward.signed_angle_to(offset.normalized(), Vector3.UP)
	var arc := smoothstep(0.34, 1.0, u)
	var direction := outward.rotated(Vector3.UP, turn * arc)
	var radius := lerpf(cradle.length(), offset.length(), smoothstep(0.0, 0.65, u))
	var at := gate + direction * radius
	at.y += 0.181 * (1.0 - smoothstep(0.20,0.52,u))
	var yaw := lerp_angle(facing - PI * 0.5, heading, arc)
	if is_finite(course):
		yaw = lerp_angle(yaw, course, smoothstep(0.55, 1.0, u))
	return Transform3D(Basis(Vector3.UP, yaw), at)
