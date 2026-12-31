extends RefCounted
## Translates a player's selection into mission orders. Never spends resources directly.
const Terrain = preload("res://game/terrain.gd")
const Routes = preload("res://game/navigation.gd")
const Army = preload("res://game/army.gd")
const Assault = preload("res://game/factions/assault.gd")
const HEIGHT := {"hq": 1.42, "cannon": 0.65, "tesla": 1.28, "missile": 0.83, "power": 1.22, "refinery": 1.13, "radar": 1.55, "shield": 1.05, "barrage": 0.94, "mortar": 0.98, "gatling": 0.76, "district": 0.74, "factory": 0.95}
const VEHICLE_ZOOM := {"scout": 7.8, "tank": 6.1, "siege": 5.2}
signal message(text: String, bad: bool)
var game
var camera
var model_for_pick: Callable
var view := {
	"selected": -1, "tank_selected": false, "harvester": false, "placing": "", "targeting": false,
	"planning": false, "rallying": false, "site_issue": "",
	"pointer": Vector2(-1,-1), "valid": false, "hover": -1,
	"army": [], "sites": [], "marquee": Rect2()
}

func _init(mission, viewport) -> void:
	game = mission
	camera = viewport

func cancel() -> void:
	camera.release_inspection()
	view.selected = -1
	view.tank_selected = false
	view.harvester = false
	view.placing = ""
	view.targeting = false
	view.planning = false
	view.rallying = false
	view.site_issue = ""
	view.valid = false
	view.army.clear()
	view.sites.clear()
	view.marquee = Rect2()

func busy() -> bool:
	return not view.sites.is_empty() or not view.army.is_empty() or view.tank_selected or aiming()


func aiming() -> bool:
	return view.placing != "" or view.targeting or view.planning or view.rallying


func plan_mode() -> void:
	if not game.no_rush:
		return
	var enter: bool = not view.planning
	var kind: String = view.placing
	cancel()
	if enter:
		view.planning = true
		view.placing = kind


func rally_mode() -> void:
	if game.no_rush:
		cancel()
		view.rallying = true

func _distance(pos: Vector2, point: Vector2, radius: float, height: float) -> float:
	# Project a vertical capsule for picking from any angle, including roof clicks.
	var top: Vector2 = camera.to_screen(point, height)
	var bottom: Vector2 = camera.to_screen(point)
	var cursor: Vector2 = camera.to_screen(pos)
	var nearest := Geometry2D.get_closest_point_to_segment(cursor, bottom, top)
	var offset: Vector2 = (cursor - nearest) * Terrain.GROUND / (radius * camera.zoom)
	return offset.length_squared()


func _height(b: Dictionary) -> float:
	if b.sprite == "district":
		return [0.66, 1.03, 1.65][b.level - 1]
	if b.sprite == "factory":
		return [0.95, 1.22, 1.49][b.level - 1]
	return HEIGHT[b.sprite]


func hit(pos: Vector2, pick_roof := false) -> int:
	var best := INF if pick_roof else 1.0
	var index := -1
	var pointer: Vector2 = camera.to_screen(pos)
	for i in game.buildings.size():
		var b: Dictionary = game.buildings[i]
		var height := _height(b)
		var score := _distance(pos, b.pos, b.radius * 0.95, height * 0.75)
		if pick_roof and score >= 1.0 and not _overlaps(Rect2(pointer - Vector2.ONE, Vector2(2,2)), b.pos, b.pos, b.radius, height):
			continue
		if score < best:
			best = score
			index = i
	return index


func track(pos: Vector2) -> void:
	if camera.inspecting:
		if view.tank_selected:
			camera.follow_inspection(game.tank.pos)
		elif view.army.size() == 1:
			camera.follow_inspection(game.army.get_unit(view.army[0]).pos)
		elif view.harvester:
			var truck: Dictionary = game.hauling.trucks[game.buildings[view.selected].pos]
			if Terrain.inside(truck.pos):
				camera.follow_inspection(truck.pos)
			else:
				camera.release_inspection()
				view.harvester = false
		elif view.selected < 0:
			camera.release_inspection()
	view.pointer = pos
	view.hover = -1
	view.valid = false
	view.site_issue = ""
	if pos.x < 0 or pos.y < 0:
		return
	if view.rallying:
		view.site_issue = game.directives.dispatch.rally_problem(game, pos)
		view.valid = view.site_issue.is_empty()
	elif view.planning:
		if view.placing != "":
			view.site_issue = game.directives.dispatch.problem(game, view.placing, pos)
			view.valid = view.site_issue.is_empty()
	elif view.placing != "":
		view.valid = game.can_build(view.placing, pos).is_empty()
	elif not view.targeting and not view.marquee.has_area():
		view.hover = hit(pos)

func choose(kind: String) -> void:
	if view.planning:
		# Unarm a card without leaving the plan, so a marked site can be removed.
		view.placing = "" if view.placing == kind else kind
		return
	if view.rallying:
		cancel()
	if view.placing == kind:
		cancel()
		return
	var spec: Dictionary = game.catalog[kind]
	if game.credits < spec.cost:
		message.emit("Insufficient credits", true)
	elif game.used() + spec.power > game.capacity():
		message.emit("Add power capacity first", true)
	else:
		cancel()
		view.placing = kind

func tank() -> void:
	cancel()
	view.tank_selected = true
	camera.focus(game.tank.pos)


func inspect() -> void:
	if view.selected >= 0 and view.selected < game.buildings.size():
		var b: Dictionary = game.buildings[view.selected]
		if view.harvester and Terrain.inside(game.hauling.trucks[b.pos].pos):
			camera.inspect(game.hauling.trucks[b.pos].pos, 5.4, 0.27)
		else:
			camera.inspect(b.pos, 2.85 if b.sprite == "hq" else 3.05, 0.43)
	elif view.tank_selected and view.army.is_empty():
		camera.inspect(game.tank.pos, VEHICLE_ZOOM.tank, 0.26)
	elif view.army.size() == 1 and not view.tank_selected:
		var unit: Dictionary = game.army.get_unit(view.army[0])
		camera.inspect(unit.pos, VEHICLE_ZOOM[unit.kind], 0.26)
	else:
		message.emit("Select one vehicle or building to inspect", false)


func refit() -> void:
	if view.army.size() != 1 or view.tank_selected:
		message.emit("Upgrade HQ to improve Vanguard" if view.tank_selected and view.army.is_empty() else "Select one trained vehicle to upgrade", false)
		return
	var error: String = game.refit(view.army[0])
	if not error.is_empty():
		message.emit(error, true)


func _supply(pos: Vector2) -> int:
	for i in Terrain.SUPPLIES.size():
		if not game.claimed.has(i) and game.intel.known(Terrain.SUPPLIES[i]) and _distance(pos, Terrain.SUPPLIES[i], 47, 0.65) < 1.0:
			return i
	return -1

func _lookout(pos: Vector2) -> int:
	for i in Terrain.CAMPS.size():
		var site: Vector2 = Terrain.CAMPS[i]
		if game.intel.known(site) and _distance(pos, site, 50, 0.87) < 1.0:
			return i
	return -1


func _rival_site(pos: Vector2) -> String:
	var cursor: Vector2 = camera.to_screen(pos)
	var rect := Rect2(cursor - Vector2.ONE, Vector2(2,2))
	var best := INF
	var id := ""
	for site: Dictionary in game.factions.rival.sites:
		if not Assault.targetable(game, site):
			continue
		# The public HQ marker is on the ground. Only a scouted base has a
		# model to click, including the roofs of multistorey production sites.
		var height := _height(site) if game.intel.visible(site.pos) else 0.0
		var score := _distance(pos, site.pos, site.radius, height)
		if score >= best:
			continue
		if score < 1.0 or (height > 0 and _overlaps(rect, site.pos, site.pos, site.radius, height)):
			best = score
			id = site.id
	return id


func move(pos: Vector2) -> void:
	if game.factions != null:
		if aiming():
			return
		var site := _rival_site(pos)
		if not site.is_empty():
			var issue: String = game.attack(view.army, view.tank_selected, site)
			if not issue.is_empty():
				message.emit(issue, true)
			return
	if not view.army.is_empty():
		var result: String = game.command(view.army, pos)
		if result.is_empty() and view.tank_selected:
			result = _move_vanguard_with_group(pos)
		if not result.is_empty():
			message.emit(result, true)
		return
	var post := _lookout(pos)
	if post >= 0:
		pos = Terrain.CAMPS[post]
	var cache := _supply(pos)
	var error: String = game.order(Terrain.SUPPLIES[cache] if cache >= 0 else pos)
	if error != "":
		message.emit(error, true)


func _move_vanguard_with_group(target: Vector2) -> String:
	# Army reserves Vanguard's current position first. Fit it into a free
	# neighboring slot only after the trained formation accepted its orders.
	var occupied: Array[Vector2] = []
	for unit: Dictionary in game.army.units:
		occupied.append(unit.destination if unit.moving else unit.pos)
	var planner := Routes.new(game.player_obstacles(), Routes.TANK_RADIUS)
	for ring in ceili(sqrt(float(occupied.size()))) + 4:
		var count := maxi(1, ring * 6)
		for j in count:
			var offset := Vector2.from_angle(j * TAU / count) * ring * Army.SPACING
			var slot := target + offset / Terrain.GROUND
			if not Terrain.inside(slot) or occupied.any(func(p: Vector2) -> bool: return Terrain.distance(p,slot) < 92):
				continue
			if not planner.route(game.tank.pos, slot).is_empty():
				return game.order(slot)
	return "Formation moving. No open route for Vanguard."


func _select_sites(sites: Array) -> void:
	cancel()
	view.sites.assign(sites)
	view.selected = sites.front() if sites.size() == 1 else -1


func _select_mobile(id: int, append: bool) -> void:
	var sole: bool = (view.tank_selected and view.army.is_empty()) if id == -1 else (not view.tank_selected and view.army == [id])
	if not append or not view.sites.is_empty():
		cancel()
		if sole:
			return
	else:
		camera.release_inspection()
	if id == -1:
		view.tank_selected = not view.tank_selected
	elif view.army.has(id):
		view.army.erase(id)
	else:
		view.army.append(id)


func click(pos: Vector2, repeat: bool) -> void:
	var error := ""
	var id := 0 if aiming() else _ally(pos)
	if view.rallying:
		# The out-of-bounds idle sentinel is reserved for the console's Clear action.
		error = game.directives.dispatch.set_rally(game, pos) if Terrain.inside(pos) else "Outside the map"
		if error.is_empty():
			cancel()
			message.emit("Rally point set for new vehicles", false)
	elif view.planning:
		if view.placing == "":
			error = game.directives.cancel_plan(game, pos)
			if error.is_empty():
				message.emit("Blueprint removed", false)
		else:
			error = game.directives.plan(game, view.placing, pos)
			if error.is_empty() and not game.directives.enabled:
				message.emit("Site marked    •    Press O to enable automated spending", false)
	elif view.targeting:
		error = game.strike(pos)
		if error == "":
			cancel()
	elif view.placing != "":
		var kind: String = view.placing
		error = game.build(kind, pos)
		if error == "":
			if game.catalog[kind].sprite == "refinery":
				_refinery_built(pos)
			if not repeat or game.credits < game.catalog[kind].cost:
				if game.no_rush:
					_select_sites([game.buildings.size() - 1])
				else:
					cancel()
	elif id != 0:
		_select_mobile(id, repeat)
	else:
		var refinery := _harvester(pos)
		var site := refinery if refinery >= 0 else hit(pos, true)
		if repeat:
			if site >= 0:
				var sites: Array = view.sites.duplicate()
				if sites.has(site):
					sites.erase(site)
				else:
					sites.append(site)
				_select_sites(sites)
			return
		var same: bool = view.selected == site and view.harvester == (refinery >= 0)
		_select_sites([site] if site >= 0 and not same else [])
		view.harvester = refinery >= 0 and not same
	if error != "":
		message.emit(error, true)


func _refinery_built(pos: Vector2) -> void:
	if not game.no_rush:
		if game.ore_bonus(pos) > 0:
			message.emit("Ore connected   +%d credits per wave" % game.ore_bonus(pos), false)
		return
	match game.hauling.trucks[pos].state:
		"idle":
			message.emit("No ore on this map" if Terrain.ORE.is_empty() else "Scout for ore to put this harvester to work", false)
		"blocked":
			message.emit("Harvester blocked    •    Clear a route to the ore", true)
		_:
			message.emit("Harvester dispatched    •    Click the truck and press I to follow", false)


# Clicking a truck opens its refinery controls. It never joins the army or a
# drag selection, and a direct click on the building still inspects the plant.
func _harvester(pos: Vector2) -> int:
	if not game.no_rush:
		return -1
	var cursor: Vector2 = camera.to_screen(pos)
	var rect := Rect2(cursor - Vector2.ONE, Vector2(2,2))
	for i in game.buildings.size():
		var b: Dictionary = game.buildings[i]
		if b.sprite != "refinery":
			continue
		var truck: Dictionary = game.hauling.trucks[b.pos]
		var key := Vector3(b.pos.x, b.pos.y, -1)
		if Terrain.inside(truck.pos) and _overlaps(rect, key, truck.pos, 40, 0.5):
			return i
	return -1


func primary() -> void:
	if game.phase == "prep":
		if game.factions != null:
			var error: String = game.declare_war()
			if not error.is_empty():
				message.emit(error, true)
				return
			cancel()
		else:
			cancel()
			game.start_wave()
	elif game.phase == "combat" and game.strike_ready:
		var armed: bool = not view.targeting
		cancel()
		view.targeting = armed

func alter(selling: bool) -> void:
	if view.sites.size() > 1:
		if not selling:
			_upgrade_group()
		return
	var i: int = view.selected
	if i < 0 or i >= game.buildings.size():
		return
	var error: String = game.sell(i) if selling else game.upgrade(i)
	if error != "":
		message.emit(error, true)
	elif selling:
		cancel()


## One quote for the whole selection. Never buy a partial batch when credits
## or net grid capacity are short. Producers must go online before consumers.
func upgrade_plan() -> Dictionary:
	var producers := []
	var consumers := []
	var credits := 0
	var power := 0
	for site: int in view.sites:
		var b: Dictionary = game.buildings[site]
		if b.level >= 3:
			continue
		var change: int = game.stats(b.kind, b.level + 1).power - b.stats.power
		if change < 0:
			producers.append(site)
		else:
			consumers.append(site)
		credits += game.upgrade_cost(site)
		power += change
	var sites := producers + consumers
	var issue := ""
	if sites.is_empty():
		issue = "All buildings at maximum level"
	elif game.credits < credits:
		issue = "Need %d more credits for the group" % (credits - game.credits)
	elif game.used() + power > game.capacity():
		issue = "Need %d more power for the group" % (game.used() + power - game.capacity())
	return {"sites": sites, "credits": credits, "power": power, "issue": issue}


func _upgrade_group() -> void:
	var plan := upgrade_plan()
	if not plan.issue.is_empty():
		message.emit(plan.issue, true)
		return
	for site: int in plan.sites:
		var error: String = game.upgrade(site)
		if not error.is_empty():
			message.emit(error, true)
			return
	var noun := "building" if plan.sites.size() == 1 else "buildings"
	message.emit("Upgraded %d %s for %d credits" % [plan.sites.size(), noun, plan.credits], false)


func _ally(pos: Vector2) -> int:
	var cursor: Vector2 = camera.to_screen(pos)
	var rect := Rect2(cursor - Vector2.ONE, Vector2(2,2))
	for unit in game.army.units:
		if _overlaps(rect, unit.id, unit.pos, 45, 0.45):
			return unit.id
	if _overlaps(rect, -1, game.tank.pos, 47, 0.44):
		return -1
	return 0


## Only resolve the visible mesh parts on a click or release near a silhouette.
## Hover and units well inside a large selection need no mesh queries.
func _overlaps(rect: Rect2, key: Variant, pos: Vector2, radius: float, height: float) -> bool:
	var base: Vector2 = camera.to_screen(pos)
	if rect.has_point(base) or rect.has_point(camera.to_screen(pos, height * 0.5)):
		return true
	var reach: float = maxf(radius * 2.0 + height * camera.UNITS, 260.0) * camera.zoom
	if not rect.grow(reach).has_point(base):
		return false
	var model: Node3D = model_for_pick.call(key) if model_for_pick.is_valid() else null
	if not model:
		# A fresh order can arrive before the first rendered frame.
		var roof: Vector2 = camera.to_screen(pos, height)
		var closest := Vector2(base.x, clampf(rect.get_center().y, roof.y, base.y))
		var delta := (closest - closest.clamp(rect.position,rect.end)) * Terrain.GROUND
		return delta.length() <= radius * camera.zoom
	var corners := PackedVector2Array([rect.position, Vector2(rect.end.x,rect.position.y),
		rect.end, Vector2(rect.position.x,rect.end.y)])
	for part in model.get_children():
		if not part is MeshInstance3D or not part.visible or part.name == "Contact":
			continue
		var bounds: AABB = part.get_aabb()
		var transform: Transform3D = model.transform * part.transform
		var projected := PackedVector2Array()
		for i in 8:
			var point := transform * bounds.get_endpoint(i)
			var ground: Vector2 = Vector2(point.x, point.z * Terrain.ASPECT) * camera.UNITS
			projected.append(camera.to_screen(ground, point.y))
		var hull := Geometry2D.convex_hull(projected)
		if not Geometry2D.intersect_polygons(hull, corners).is_empty():
			return true
	return false


func select_area(append: bool) -> void:
	var rect: Rect2 = view.marquee.abs().intersection(camera.field_rect())
	view.marquee = Rect2()
	if not rect.has_area():
		return
	var tank := _overlaps(rect, -1, game.tank.pos, 47, 0.44)
	var ids := {}
	for unit in game.army.units:
		if _overlaps(rect, unit.id, unit.pos, 45, 0.45):
			ids[unit.id] = true
	# Vehicles take precedence over buildings when a box touches both.
	if tank or not ids.is_empty():
		if not append or not view.sites.is_empty():
			cancel()
		else:
			camera.release_inspection()
		view.tank_selected = view.tank_selected or tank
		for id in view.army:
			ids.erase(id)
		view.army.append_array(ids.keys())
		return
	var sites := {}
	if append:
		for site in view.sites:
			sites[site] = true
	for i in game.buildings.size():
		var b: Dictionary = game.buildings[i]
		if not sites.has(i) and _overlaps(rect, b.pos, b.pos, b.radius, _height(b)):
			sites[i] = true
	if not append or not sites.is_empty():
		_select_sites(sites.keys())


func select_army() -> void:
	if not game.no_rush:
		return
	if game.army.units.is_empty():
		message.emit("Build a Vehicle Works and train a scout first", false)
		return
	cancel()
	for unit in game.army.units:
		view.army.append(unit.id)


func factory() -> void:
	if not game.no_rush:
		return
	if view.planning:
		choose("factory")
		return
	var start: int = view.selected
	for step in game.buildings.size():
		var i := posmod(start + step + 1, game.buildings.size())
		if game.buildings[i].kind == "factory":
			_select_sites([i])
			camera.focus(game.buildings[i].pos)
			return
	choose("factory")


func produce(kind: String) -> void:
	var error: String = game.cancel_training(view.selected) if kind.is_empty() else game.train(view.selected, kind)
	if error != "":
		message.emit(error, true)
	elif kind.is_empty():
		message.emit("Last order refunded", false)
