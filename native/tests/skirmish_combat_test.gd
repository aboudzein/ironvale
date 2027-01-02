extends SceneTree
## Controlled deployments isolate fire, losses, visibility and recovery.
const Game = preload("res://game/skirmish/skirmish.gd")
const Terrain = preload("res://game/terrain.gd")
const Weapon = preload("res://game/skirmish/jobs/weapon.gd")
const Routes = preload("res://game/skirmish/routes.gd")
var passed := 0
var failed := 0


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(label)


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	_preferred()
	_losses()
	_truck_threat()
	_fire()
	_salvo()
	_support()
	_mortars(2, 1)
	_mortars(3, 3)
	_mortars(2, 1, true)
	_duel()
	_wall()
	_spacing()
	_finish()
	print("Skirmish combat: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _losses() -> void:
	var g := Game.new({"commander": false})
	var s := g.player
	var truck: Dictionary = s.trucks[0]
	while truck.state != "returning" and g.tick < 1200:
		g.update(Game.TICK)
	_check(truck.cargo == 1.0, "Loaded truck")
	s.orders.change("auto/enabled/on")
	s.orders.change("auto/reserve/2000")
	s.credits = 600
	var bank := s.credits
	var id := s.vanguard
	Weapon.hit(g, truck, 200, g.rival.hq)
	Weapon.hit(g, g.find(id), 900, g.rival.hq)
	Weapon.resolve(g)
	_check(not g.find(id) and not g.find(truck.id) and s.trucks.is_empty(), "Permanent losses")
	g.update(Game.TICK)
	_check(s.trucks.size() == 1 and s.trucks[0].id > truck.id and s.credits == bank - 250 \
			and s.trucks[0].cargo == 0 and s.alloy == 12, "Replace lost truck, forfeit cargo")
	g.update(3598 * Game.TICK)
	_check(not s.vanguard, "Replacement clock")
	g.update(Game.TICK)
	_check(s.vanguard > id and g.find(s.vanguard).hp == 900, "Free Vanguard")
	_check(g.events.any(func(e): return e.type == "truck_lost" and e.id == truck.id), "Loss event")
	var plant: Dictionary = s.buildings[3]
	Weapon.hit(g, plant, 1600, g.rival.hq)
	Weapon.resolve(g)
	_check(not s.dark.is_empty() and g.ruins[0].id == plant.id, "Plant collapse and cut")
	_check(s.place("power", plant.pos) == "", "Replace a plant")
	g.update(10)
	_check(s.dark.is_empty() and s.supply == 100, "Power restored")
	g.update(50)
	_check(g.ruins.is_empty(), "Rubble expires")


func _truck_threat() -> void:
	for owner in ["player", "rival"]:
		var g := Game.new({"commander": false})
		var s := g.side(owner)
		var t: Dictionary = s.trucks[0]
		var b: Dictionary = g.find(t.home)
		var direction: Vector2 = ((t.mine - t.dock) * Terrain.GROUND).normalized()
		var enemy := g.spawn(g.enemy(owner), "rifle", t.mine + direction * 100 / Terrain.GROUND)
		_check(Terrain.distance(enemy.pos, t.dock) > enemy.range, "Only the outbound route is threatened")
		g.player.declare_war()
		var bank := s.credits - s.earned
		Weapon.hit(g, t, 200, enemy.id)
		Weapon.resolve(g)
		# Keep the threat in place for longer than the original loss loop.
		enemy.cooldown = 10
		enemy.hp = 10000
		g.index_field(g.enemy(owner))
		for i in 5:
			g.update(1)
			_check(not b.truck and "under fire" in b.why and s.credits - s.earned == bank, "Unsafe replacement held")
		g.remove(enemy)
		g.index_field(g.enemy(owner))
		g.update(1)
		_check(b.truck > t.id and b.why == "" and s.credits - s.earned == bank - 250, "One safe replacement")


func _fire() -> void:
	var g := Game.new({"commander": false})
	var center := Vector2(8000, 3700)
	var a := g.spawn(g.player, "tank", center)
	var b := g.spawn(g.rival, "tank", center + Vector2(250, 0))
	for s in g.sides:
		g.refresh(s, true)
	g.update(1)
	_check(a.hp == 285 and b.hp == 285 and g.player.attack([a.id], b.id) != "", "Ceasefire")
	_check(g.rival.declare_war() == "", "Union declares war")
	g.update(Game.TICK)
	_check(a.hp == 247 and b.hp == 247, "Both fire")
	g.update(7 * 0.8)
	_check(not g.find(b.id) and a.hp == 19, "Eight tank rounds and id priority")
	var shots := g.events.filter(func(e): return e.type == "shot")
	_check(shots.size() == 15 and shots.all(func(e): return e.has_all(["from", "to", "kind", "id", "flight", "side"])), "Shot payload")
	var attacked := g.events.filter(func(e): return e.type == "alert" and e.kind == "attack")
	_check(attacked.size() == 2, "Local alert cooldown")
	_check(g.player.strike(center) != "" and not g.player.aircraft, "No strike without aircraft")
	_check(g.rival.strike(Terrain.START[0]) != "", "No blind strike")
	var target := g.spawn(g.rival, "engineer", center + Vector2(415, 0))
	g.refresh(g.rival, true)
	g.update(2)
	_check(Terrain.distance(a.pos, a.post) <= 250 and target.hp < 80, "Pursuit inside leash")
	g.update(10)
	_check(a.pos == a.post and not a.moving, "Return to post")


func _salvo() -> void:
	var g := Game.new({"commander": false})
	var at := Vector2(8000, 3700)
	var s := g.rival
	g.structure(s, "power", at - Vector2(510, 0))
	var rack := g.structure(s, "barrage", at - Vector2(310, 0))
	var missile := g.structure(s, "missile", at - Vector2(220, 120))
	var rotary := g.structure(s, "gatling", at - Vector2(145, 0))
	var scout := g.spawn(g.player, "scout", at)
	var tank := g.spawn(g.player, "tank", at + Vector2(105, 0))
	for side in g.sides:
		g.refresh(side, true)
	s.declare_war()
	g.update(Game.TICK)
	_check(g.shots.size() == 4 and g.shots[0].target == tank.id and g.shots.back().target == scout.id,
			"Rack prefers heavy armor and fires three rockets")
	_check(scout.hp == 146 and rotary.cooldown > 0, "Rotary targets a scout")
	_check(s.sell(rack.id) == "" and s.sell(missile.id) == "", "Sell launchers in flight")
	g.update(0.6)
	_check(g.shots.is_empty() and tank.hp == 47, "Splash and salvo survive launcher sale")


func _mortars(gun_level: int, siege_level: int, by_radar := false) -> void:
	var g := Game.new({}, Game.Rules.IDLE, true)
	var at := Vector2(5700, 3850)
	# From farther back the HQ doesn't see what comes, and only the radar knows.
	var base := g.structure(g.player, "hq", at + Vector2(800 if by_radar else 310, 0))
	g.structure(g.player, "power", at + Vector2(420, 175))
	g.structure(g.player, "radar", at + Vector2(575, 180 if by_radar else 0))
	g.structure(g.rival, "hq", at - Vector2(1800, 0))
	for y in [-76, 76]:
		var gun := g.structure(g.player, "mortar", at + Vector2(0, y))
		for level in range(2, gun_level + 1):
			gun.raising = level
			g.finish_site(gun)
	# Two abreast, starting outside mortar range, with the HQ already scouted.
	var ids := []
	for i in 8:
		var pos := at - Vector2(960 + (i / 2) * 88, 32 if i % 2 else -32)
		var u := g.spawn(g.rival, "siege", pos)
		for j in siege_level - 1:
			Game.Refit.finish(g, u)
		ids.append(u.id)
	for s in g.sides:
		s.orders.enabled = false
		g.refresh(s, true)
	g.rival.intel.remember(g.rival, base)
	g.rival.declare_war()
	g.update(Game.TICK)
	var rear: Vector2 = g.find(ids.back()).pos
	_check(g.player.detected(rear) and not g.player.sees(rear), "Radar spots the approaching column")
	_check(not g.rival.attack(ids, base.id), "Send eight Siege Vehicles against the HQ")
	var shot := {}
	while by_radar and not shot and g.tick < 600:
		g.events.clear()
		g.update(Game.TICK)
		for e in g.events:
			if e.type == "shot" and e.structure_kind == "mortar":
				shot = e
				break
	_check(not by_radar or (shot and g.player.detected(shot.to) and not g.player.sees(shot.to)), "The first shell flies at a column nobody sees")
	g.update(45)
	_check(base.hp > 0 and g.rival.units.is_empty(),
			"Two L%d Mortars stop eight L%d Siege Vehicles" % [gun_level, siege_level])


# The same money on both sides. Siege Vehicles break buildings, and tanks are the answer to them.
func _duel() -> void:
	var price := func(kind: String, count: int) -> int: return Game.Units.spec(kind).price * count
	_check(price.call("tank", 10) == price.call("siege", 6), "Ten tanks cost as much as six Siege Vehicles")
	for first in ["tank", "siege"]:
		var g := Game.new({}, Game.Rules.IDLE, true)
		var at := Vector2(5700, 3850)
		g.structure(g.player, "hq", at - Vector2(2600, 0))
		g.structure(g.rival, "hq", at + Vector2(2600, 0))
		var ids := {"tank": [], "siege": []}
		for kind in ids:
			var ours: bool = kind == first
			for i in (10 if kind == "tank" else 6):
				var x := (700 + i / 5 * 110) * (-1 if ours else 1)
				ids[kind].append(g.spawn(g.player if ours else g.rival, kind, at + Vector2(x, (i % 5 - 2) * 100)).id)
		for s in g.sides:
			s.orders.enabled = false
			g.refresh(s, true)
		g.player.declare_war()
		g.update(Game.TICK)
		for kind in ids:
			_check((g.player if kind == first else g.rival).guard(ids[kind], at) == "", "Send both to the middle of the field")
		var left := func(kind: String) -> int: return ids[kind].filter(func(id): return not g.find(id).is_empty()).size()
		for second in 90:
			g.update(1)
			if left.call("siege") == 0:
				break
		_check(left.call("siege") == 0 and left.call("tank") >= 7, "Tanks beat Siege Vehicles in the open, %d of ten are left" % left.call("tank"))


func _support() -> void:
	var g := Game.new({"commander": false})
	var p := g.player
	var at := Vector2(8000, 3700)
	var mortar := g.structure(p, "mortar", at)
	var shield := g.structure(p, "shield", at - Vector2(200, 0))
	g.structure(p, "power", at - Vector2(400, 0))
	var radar := g.structure(p, "radar", at - Vector2(600, 0))
	var target := g.spawn(g.rival, "tank", at + Vector2(680, 0))
	for s in g.sides:
		g.refresh(s, true)
	p.declare_war()
	p.switch(radar.id)
	g.update(1)
	_check(g.shots.is_empty() and not p.detected(target.pos), "Mortar needs a spotter")
	p.switch(radar.id)
	g.update(Game.TICK)
	_check(not p.sees(target.pos) and p.detected(target.pos) and g.shots.size() == 1, "Radar spots without vision")
	p.switch(radar.id)
	g.update(1)
	_check(target.hp == 195, "Shell resolves after radar cut")
	Weapon.hit(g, mortar, 999, target.id)
	Weapon.hit(g, mortar, 1, target.id)
	Weapon.hit(g, mortar, 50, target.id)
	_check(shield.charge == 0 and mortar.hp == 1950, "One entire hit per charge")
	g.update(28)
	_check(shield.charge == 1, "Thirty second recharge")
	var coil := g.structure(p, "tesla", at + Vector2(500, 0))
	var other := g.spawn(g.rival, "rifle", target.pos + Vector2(75, 0))
	for s in g.sides:
		g.refresh(s, true)
	g.update(Game.TICK)
	_check(coil.cooldown > 0 and target.slow > 0 and other.slow > 0, "Chain and slow")
	_check(g.rival.scouted.has(coil.id) and not is_same(g.rival.scouted[coil.id], coil), "Last seen copy")
	g.remove(target)
	g.remove(other)
	g.refresh(g.rival, true)
	coil.hp -= 1
	g.update(Game.TICK)
	_check(g.rival.scouted[coil.id].hp != coil.hp, "No hidden updates")


func _wall() -> void:
	var h := Terrain.START[0]
	var g := Game.new({"commander": false}, h)
	var s := g.player
	_check(s.place("power", h + Vector2(0, 420)) == "", "Plant site")
	g.update(10)
	_check(s.place("barracks", h - Vector2(0, 410)) == "", "Barracks site")
	g.update(14)
	var corners := [Vector2(-260,-260), Vector2(260,-260), Vector2(260,260), Vector2(-260,260)]
	for i in 4:
		var start: Vector2 = h + corners[i] / Terrain.GROUND
		var end: Vector2 = h + corners[(i+1)%4] / Terrain.GROUND
		_check(s.place_wall(start, end) == "" and s.builders_used == 1, "Line uses one crew")
		g.update(9)
	_check(s.forts.size() == 40 and s.forts.all(func(b): return b.links.size() == 2), "Closed corners")
	var gate := h + Vector2(260, 0)
	_check(s.place("gate", gate, PI / 2) == "", "Replace three slots")
	g.update(5)
	var inside := h + Vector2(175, 0)
	var outside := h + Vector2(550, 0)
	var own := Routes.new(Routes.obstacles(g, s.id), 40)
	var foreign := Routes.new(Routes.obstacles(g, g.rival.id), 40)
	_check(not own.route(inside, outside).is_empty() and foreign.route(inside, outside).is_empty(), "Friendly gate only")
	var scout := g.spawn(s, "scout", inside)
	g.refresh(s, true)
	g.update(0.3)
	_check(s.forts.back().open == 1, "Gate opens")
	g.remove(scout)
	g.refresh(s, true)
	var u := g.spawn(g.rival, "siege", outside)
	g.refresh(g.rival, true)
	g.update(Game.TICK)
	s.declare_war()
	_check(g.rival.attack([u.id], s.hq) == "" and u.breach != 0, "Assault finds a breach")
	var blocker := g.find(u.breach)
	g.update(5)
	_check(g.find(s.hq).hp == 10000 and blocker.hp < blocker.max_hp, "Wall stops the order")
	g.update(35)
	_check(not g.find(blocker.id) and g.find(s.hq).hp < 10000, "Resume after breaking through")


func _finish() -> void:
	var game := Game.new({"commander": false})
	game.player.declare_war()
	for side in game.sides:
		Weapon.hit(game, game.find(side.hq), 10000, game.enemy(side.id).hq)
	Weapon.resolve(game)
	_check(game.phase == "won" and game.events.back().type == "victory", "Both headquarters fall together")
	for win in [true, false]:
		var g := Game.new({"commander": false})
		var s := g.rival if win else g.player
		Weapon.hit(g, g.find(s.hq), 10000, g.enemy(s.id).hq)
		Weapon.resolve(g)
		g.update(30)
		_check(g.phase == ("won" if win else "lost") and g.tick == 0, "Terminal phase")


func _preferred() -> void:
	var field := preload("res://game/skirmish/field.gd")
	var center := Vector2(8000, 3700)
	var records := []
	for i in 48:
		var offset := Vector2(140 if i % 2 == 0 else -140, 0)
		# The second site is a rig: a building that takes damage like a ship.
		records.append({"id": i + 1, "hp": 10, "armor": ["building", "ship"][i] if i < 2 else "heavy", "pos": center + offset})
		if i < 2:
			records[i].ready = true
	for n in [4, 48]:
		var index = field.new(records.slice(0, n))
		_check(index.preferred(center, 150).id == 3, "Mobile first across buckets")
		records[2].hp = 0
		_check(index.preferred(center, 150).id == 4, "Ignore casualties in the same tick")
		for i in range(2, n):
			records[i].hp = 0
		_check(index.preferred(center, 150).id == 1 and not index.preferred(center, 100), "First site inside true reach")
		var start: Vector2 = records[2].pos
		records[2].pos = center + Vector2(1800, 0)
		records[2].hp = 10
		index.moved(start, records[2].pos)
		_check(index.preferred(records[2].pos, 50).id == 3, "Follow mobiles across bucket boundaries")
		records[2].pos = start
		for r in records:
			r.hp = 10


func _post(id: int, p: Vector2) -> Dictionary:
	return {"id": id, "pos": p, "slots": [p], "links": [], "kind": "wall", "radius": 30.0}


func _spacing() -> void:
	const Wall = preload("res://game/skirmish/jobs/wall.gd")
	var start := Vector2(8000, 3700)
	var broken := []
	for gap in range(60, 420, 2):
		var end := start + Vector2(gap, 0)
		var side := {"forts": [_post(1, start), _post(2, end)]}
		var points := Wall.line(side, start, end)
		var last: Dictionary = side.forts.pop_back()
		for p in points:
			side.forts.append(_post(side.forts.size() + 2, p))
		side.forts.append(last)
		Wall.links(side)
		var step := float(gap) / (points.size() + 1)
		for i in range(1, side.forts.size()):
			var a: Dictionary = side.forts[i - 1]
			var b: Dictionary = side.forts[i]
			if absf(Terrain.distance(a.pos, b.pos) - step) > 0.01 or step < 39.99 or step >= 80 \
					or a.id not in b.links or b.id not in a.links:
				broken.append(gap)
				break
	_check(broken.is_empty(), "Even, linked drags across 180 gaps: " + str(broken))
	for gap in [78, 104, 111, 112, 113]:
		var side := {"forts": [_post(1, start), _post(2, start + Vector2(gap, 0))]}
		Wall.links(side)
		var mid := start + Vector2(gap * 0.5, 0)
		var passable := Routes.new(side.forts, 26)._visible(mid - Vector2(0, 120), mid + Vector2(0, 120))
		_check(passable == side.forts[0].links.is_empty(), "Wall link agrees with infantry clearance at %d" % gap)
