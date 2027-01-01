extends SceneTree
const Game = preload("res://game/skirmish/skirmish.gd")
const Terrain = preload("res://game/terrain.gd")
const Weapon = preload("res://game/skirmish/jobs/weapon.gd")
const AT := Vector2(8000, 3700)
var passed := 0
var failed := 0


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(label)


func _initialize() -> void:
	Terrain.use_map(Terrain.decode(preload("res://maps/highland-reach.json").data))
	for owner in ["player", "rival"]:
		_bunker(owner)
	print("Skirmish service: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _bunker(owner: String) -> void:
	var g := Game.new()
	var s := g.side(owner)
	var b := g.structure(s, "bunker", AT)
	var a := g.spawn(s, "rifle", AT - Vector2(220, 0))
	var c := g.spawn(s, "rocket", AT + Vector2(0, 120))
	var d := g.spawn(s, "rifle", AT + Vector2(0, -300))
	var foe := g.spawn(g.enemy(owner), "tank", AT + Vector2(230, 0))
	for side in g.sides:
		g.refresh(side, true)
	check(s.enter([a.id, c.id], b.id) == "" and s.enter([d.id], b.id) != "", "Reserve two seats")
	check(s.enter([s.vanguard], b.id) != "", "No armored passengers")
	g.update(2)
	check(b.garrison == [a.id, c.id] and a.inside == b.id and not a.moving, "Arrive inside")
	check(s.move([a.id], AT) != "", "No orders through walls")
	s.declare_war()
	g.update(Game.TICK)
	check(foe.hp == 229 and b.hp == 1973 and a.hp == a.max_hp, "Squad weapons, range bonus and cover")
	check(s.leave(b.id) == "" and not c.inside and a.pos != c.pos, "Disembark")
	s.orders.change("auto/toggle")
	s.orders.change("auto/fill")
	g.update(3)
	check(b.garrison.size() == 2, "Automatic occupancy")
	Weapon.hit(g, b, b.hp, foe.id)
	Weapon.resolve(g)
	check(not a.inside and not c.inside and a.hp > 0 and c.hp > 0, "Survivors escape")
