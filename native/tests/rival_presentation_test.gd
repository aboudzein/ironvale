extends SceneTree
## Fog, order picking, production, and the lifecycle of a Cinder Union base.
const Mission = preload("res://game/mission.gd")
const Terrain = preload("res://game/terrain.gd")
const ThreatReadout = preload("res://client/world/threat_readout.gd")
const Battlefield = preload("res://client/world/battlefield.gd")
const Marks = preload("res://client/world/rival_marks.gd")
const Camera = preload("res://client/input/camera.gd")
const Orders = preload("res://client/input/orders.gd")
const Cinder = preload("res://client/models/cinder.gd")
const Workshop = preload("res://client/world/workshop.gd")
var passed := 0
var failed := 0


func _check(ok: bool, why: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(why)


func _initialize() -> void:
	_run.call_deferred()


func _state(g) -> String:
	return var_to_str([g.factions.snapshot(), g.factions.rival.sites, g.buildings, g.enemies,
			g.army.units, g.credits, g.hp, g.phase, g.tank, g.intel.coverage])


func _meshes() -> void:
	for sprite in ["hq", "refinery", "factory", "cannon", "tesla", "missile", "power", "radar", "shield", "gatling", "district"]:
		for level in range(1, 4):
			var model: Node3D = Cinder.building(sprite, level)
			var twin: Node3D = Cinder.building(sprite, level)
			_check(model.has_node("Flag") and model.has_node("Mast"), sprite + " flies no flag")
			for part in model.find_children("*", "MeshInstance3D", true, false):
				var bounds: AABB = part.mesh.get_aabb()
				_check(bounds.is_finite() and (bounds.has_volume() or part.mesh is PlaneMesh), "%s %s has no silhouette" % [sprite, part.name])
				var other = twin.get_node(model.get_path_to(part))
				_check(other.mesh == part.mesh, "%s %s rebuilt a cached mesh" % [sprite, part.name])
				if part.mesh is PlaneMesh:
					continue
				var points: PackedVector3Array = part.mesh.get_faces()
				var valid := not points.is_empty()
				for i in range(0, points.size(), 3):
					var n := (points[i + 1] - points[i]).cross(points[i + 2] - points[i])
					if not n.is_finite() or n.length_squared() < 1e-16:
						valid = false
				_check(valid, "%s %d %s has degenerate faces" % [sprite, level, part.name])
			model.free()
			twin.free()
	var heap := Cinder.wreckage(1.0)
	_check(heap.mesh.get_aabb().has_volume(), "Empty wreckage")
	heap.free()


func _run() -> void:
	_meshes()
	for map in [Terrain.DEFAULT, preload("res://maps/highland-reach.json")]:
		Terrain.use_map(Terrain.decode(map.data))
		await _match(Terrain.current.id)
		await _legacy(Terrain.current.id)
	print("Rival presentation: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _legacy(id: String) -> void:
	for no_rush in [true, false]:
		var g := Mission.new({}, Mission.IDLE, no_rush)
		var camera := Camera.new()
		var orders := Orders.new(g, camera)
		var world := Battlefield.new()
		root.add_child(world)
		world.setup(g, camera)
		g.start_wave()
		for i in 30:
			g.update(0.1)
			var events := g.events.duplicate()
			g.events.clear()
			world.present(orders.view, events, 0.1)
		_check(world._rival.get_child_count() == 0 and world._rival.lots().is_empty(), id + " legacy match built a rival")
		_check(world.model_for_pick(g.buildings[0].pos) != null and world.model_for_pick("hq") == null, id + " player picking changed")
		await process_frame
		world.free()


func _match(id: String) -> void:
	var g := Mission.new({}, Mission.IDLE, true, true)
	_check(g.deployment_error == "", id + " has no skirmish")
	var rival = g.factions.rival
	var camera := Camera.new()
	camera.size = Vector2(1600, 900)
	var orders := Orders.new(g, camera)
	var world := Battlefield.new()
	root.add_child(world)
	world.setup(g, camera)
	orders.model_for_pick = world.model_for_pick
	var yard = world._rival
	var marks = world._overlay._rival
	var view: Dictionary = orders.view
	var before := _state(g)
	for i in 3:
		world.present(view, [], 0.05)
	_check(_state(g) == before, id + " drawing the match changed it")
	# In fog: no model, ground, label, lot, card or blast.
	_check(yard._actors.is_empty() and not yard._ground.visible and yard.lots().is_empty(), id + " built a base in the fog")
	_check(marks._sites().is_empty() and marks._hulls.is_empty(), id + " labelled a base in the fog")
	for site in rival.sites:
		camera.center = site.pos
		view.pointer = site.pos
		_check(world.model_for_pick(site.pos) == null and Marks.pick(g, camera, view).is_empty(), id + " exposed %s in the fog" % site.id)
	marks.present(view, [{"type": "rival_destroyed", "pos": rival.sites[1].pos, "kind": "factory"}], 99.0)
	_check(marks._falls.is_empty(), id + " showed an unseen explosion")
	# One site in sight reveals only itself.
	var scout: Dictionary = g.army._make("scout", 0, rival.sites[2].pos, 0.0)
	scout.sight = 90.0
	g.army.units.append(scout)
	g.intel.rebuild(g.buildings, g.outposts, g.tank.pos, g.army.units)
	world.present(view, [], 0.05)
	_check(yard._actors.keys() == [rival.sites[2].pos], id + " sight of the refinery revealed more")
	_check(yard.lots().size() == 1 and yard.lots()[0].pos == rival.sites[2].pos, id + " cleared ground at an unseen site")
	var rows: PackedVector4Array = yard._ground.material_override.get_shader_parameter("lots")
	_check(rows.size() == 4 and rows[0].w == 1.0 and rows[1] == Vector4.ZERO, id + " outlined an unseen site")
	# The whole base in sight.
	scout.sight = 900.0
	g.intel.rebuild(g.buildings, g.outposts, g.tank.pos, g.army.units)
	g.update(1.0)
	before = _state(g)
	for i in 5:
		world.present(view, [], 0.05)
	_check(_state(g) == before, id + " drawing the base changed the match")
	_check(yard._actors.size() == 3 and yard._ground.visible and yard.lots().size() == 3, id + " base is missing")
	for site in rival.sites:
		camera.center = site.pos
		view.pointer = site.pos
		_check(world.model_for_pick(site.pos) == yard._actors[site.pos].node, id + " no pick model for " + site.id)
		_check(is_same(Marks.pick(g, camera, view), site), id + " hover missed " + site.id)
		_check(orders._rival_site(site.pos) == site.id, id + " click missed " + site.id)
	for mode in [["targeting", true], ["planning", true], ["rallying", true], ["placing", "cannon"], ["hover", 0]]:
		var old = view[mode[0]]
		view[mode[0]] = mode[1]
		_check(Marks.pick(g, camera, view).is_empty(), id + " card covered " + mode[0])
		view[mode[0]] = old
	view.pointer = camera.to_world(Vector2(-1, -1))
	_check(Marks.pick(g, camera, view).is_empty(), id + " pointer outside the window opened a card")
	# The Union builds its own vehicles on the stock line.
	var factory: Dictionary = rival.sites[1]
	_check(rival.producing == "scout", id + " rival did not start production")
	world.present(view, [], 0.05)
	var actor: Dictionary = yard._actors[factory.pos]
	_check(actor.has("product") and actor.product.name == "Workpiece", id + " empty assembly line")
	# Player selection never lands on a rival.
	orders.click(factory.pos, false)
	_check(view.selected == -1 and view.sites.is_empty() and view.army.is_empty(), id + " selected a rival building")
	view.marquee = camera.field_rect()
	orders.select_area(false)
	_check(view.sites.is_empty(), id + " boxed a rival building")
	orders.cancel()
	_launch(g, world, camera, view)
	# Damage, repair and collapse.
	factory.hp = 200
	world.present(view, [], 0.05)
	_check(actor.fires[1][1].emitting and actor.hurt > 0.7, id + " damaged factory does not burn")
	factory.hp = factory.max_hp
	world.present(view, [], 0.05)
	_check(not actor.fires[0][0].emitting and actor.node.get_node("Body").material_override == null, id + " repaired factory still burns")
	rival.damage("factory", 99999)
	world.present(view, [{"type": "rival_destroyed", "pos": factory.pos, "kind": "factory"}], 0.05)
	_check(actor.has("fell") and actor.has("rubble") and not actor.has("product") and marks._falls.size() == 1, id + " factory did not fall")
	for i in 60:
		world.present(view, [], 0.05)
	_check(actor.down == 1.0 and not actor.node.get_node("Flag").visible and marks._falls.is_empty(), id + " collapse never finished")
	_check(Marks.pick(g, camera, view).is_empty() or Marks.pick(g, camera, view).id != "factory", id + " a ruin opened a card")
	# Out of sight, then back: a cold ruin, no replay.
	g.army.units.clear()
	g.intel.rebuild(g.buildings, g.outposts, g.tank.pos, g.army.units)
	world.present(view, [], 0.05)
	_check(yard._actors.is_empty() and not yard._ground.visible and marks._sites().is_empty(), id + " base stayed after sight was lost")
	_check(yard.lots().size() == 3, id + " forgot charted ground")
	g.army.units.append(scout)
	g.intel.rebuild(g.buildings, g.outposts, g.tank.pos, g.army.units)
	world.present(view, [], 0.05)
	actor = yard._actors[factory.pos]
	_check(actor.down == 1.0 and not actor.fires[0][1].emitting and actor.fires[0][0].emitting, id + " ruin replayed its fall")
	# Pause holds the scene. Survey hides it.
	world.present(view, [], 0.0)
	var fan: Node3D = yard._actors[rival.sites[0].pos].node.get_node("Fan")
	var pose := fan.transform
	world.present(view, [], 0.0)
	_check(fan.transform == pose and yard._actors[rival.sites[0].pos].emitters[0].speed_scale == 0.0, id + " a paused base moved")
	world.survey({"camera": camera, "preview": Vector2(-1, -1), "problem": "x"})
	_check(not yard.visible, id + " survey shows the base")
	world.present(view, [], 0.05)
	_check(yard.visible, id + " base lost after survey")
	await process_frame
	world.free()


func _launch(g, world, camera, view: Dictionary) -> void:
	# The scout is ready while the next vehicle is on the line.
	g.update(4.0)
	g.declare_war()
	g.update(g.TICK)
	_check(g.enemies.size() == 1, "No scout deployed")
	if g.enemies.is_empty():
		return
	var unit: Dictionary = g.enemies[0]
	camera.center = unit.pos
	camera.yaw = PI / 4
	world.present(view, [], g.TICK)
	var overlay: Dictionary = world._overlay._view
	var body: Node3D = world.model_for_pick(unit.id)
	_check(body != null and overlay.has("departures") and not view.has("departures"), "Rollout leaked into orders or did not start")
	if not body:
		return
	var ramp := Vector2(body.position.x, body.position.z) * Camera.UNITS / Terrain.GROUND
	var bar: Vector2 = camera.to_screen(ramp, body.position.y + 0.72)
	_check(ThreatReadout.screen_at(camera, overlay, unit, 0.72).is_equal_approx(bar), "Health bar left the ramp before the vehicle")
	overlay.pointer = camera.to_world(camera.to_screen(ramp, body.position.y + 0.29))
	_check(ThreatReadout.pick(g, camera, overlay) == unit, "Hover missed the departing scout")
	overlay.pointer = camera.to_world(camera.to_screen(unit.pos, 0.29))
	_check(ThreatReadout.pick(g, camera, overlay).is_empty(), "Hover found the scout ahead of its model")
	world.present(view, [], Workshop.ROLLOUT_SECONDS + 0.01)
	_check(not world._overlay._view.has("departures") and body.position.is_equal_approx(Camera.ground(unit.pos)),
			"The scout did not join the road")
	camera.yaw = 0.0
