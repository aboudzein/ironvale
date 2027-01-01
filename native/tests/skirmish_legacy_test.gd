extends SceneTree
## Both fixtures were written by the released 0.10.0 skirmish.pck, using
## an outpost, a level 2 factory, a trained scout and a collected supply.
const Legacy = preload("res://game/skirmish/legacy.gd")
const Save = preload("res://game/skirmish/save.gd")
const City = preload("res://game/city.gd")
const Terrain = preload("res://game/terrain.gd")
const FIXTURES := "res://tests/fixtures/skirmish-010/"
var passed := 0
var failed := 0


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(label)


func _initialize() -> void:
	for file in ["ceasefire.iv", "war.iv"]:
		var data: Dictionary = FileAccess.open(FIXTURES + file, FileAccess.READ).get_var(false)
		_convert(data)
	print("Skirmish conversion: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _convert(d: Dictionary) -> void:
	var old := City.restore(d, {})
	var g := Legacy.convert(d, {})
	check(old != null and g != null, "Load 0.10 " + d.phase)
	if not old or not g:
		return
	check(g.phase == old.phase and g.player.credits == old.credits and g.player.alloy == old.industry.alloy, "Phase and balances")
	check(g.outposts == old.outposts and g.claimed == old.claimed and g.claimed.size() == 1 and g.outposts == [0], "Recon objectives")
	var fog := g.intel.explored()
	var seen := true
	for i in d.explored.size():
		if d.explored[i] & ~fog[i]:
			seen = false
	check(seen, "No explored land lost")
	check(g.player.buildings.size() == old.buildings.size(), "Player sites")
	for i in old.buildings.size():
		var b: Dictionary = g.player.buildings[i]
		check([b.kind, b.pos, b.level] == d.layout[i], "Keep site %d" % i)
	check(g.rival.size == 3 and g.find(g.rival.hq).pos == old.factions.rival.sites[0].pos, "Keep Union base")
	check(g.player.units.size() == 2 and g.find(g.player.vanguard).pos == d.vanguard and
			g.player.units[1].pos == old.army.units[0].pos, "Keep army")
	check(g.rival.units.size() == old.enemies.size() + old.factions.rival.stock.size(), "Keep deployed and staged vehicles")
	check((g.units + g.structures + g.trucks).all(func(r): return r.hp == r.max_hp), "All at full health")
	var upgraded := Save.capture(g)
	var resumed := Save.restore(upgraded)
	check(resumed != null and Save.capture(resumed) == upgraded, "Converted checkpoint round trip")
	g.update(1)
	check(not g.finished(), "Playable after conversion")
	var bad := d.duplicate(true)
	bad.layout[0][2] = 4
	check(Legacy.convert(bad, {}) == null, "Apply old save validation")
