extends RefCounted
## Strategic weapons without their rules. It answers the four questions of the contract for
## one side and sends the events that belong to them, so the field can be drawn and tested
## before, and apart from, the simulation.
##
##   var war := Armageddon.new(stage.game)
##   field.tidings.source = war
##   war.launch("rival", from, to, seen)      war.shield("player", pos, 12.0)
##   war.scan(pos, 20.0)                       war.tick()    after every tick of the game
const FLIES := 720
var game
var reach := 350.0
var _missiles: Array[Dictionary] = []
var _domes: Array[Dictionary] = []
var _scans: Array[Dictionary] = []
var _clocks: Array[Dictionary] = []
var _next := 900001


func _init(match_) -> void:
	game = match_


func missiles() -> Array:
	return _missiles


func domes() -> Array:
	return _domes


func scans() -> Array:
	return _scans


func countdowns() -> Array:
	return _clocks


func _id() -> int:
	_next += 1
	return _next


## `seen` says whether the player saw it leave.
func launch(side: String, from: Vector2, to: Vector2, seen := true, left := FLIES) -> int:
	var missile := {"id": _id(), "side": side, "to": to, "left": left}
	if seen:
		missile.from = from
	_missiles.append(missile)
	if left == FLIES:
		game.event(game.player, "fired", {"id": missile.id, "to": to, "in": 12})
	return missile.id


## `ids` are units the shield goes along with.
func shield(side: String, pos: Vector2, lasts: float, ids := [], id := 0) -> int:
	var dome := {"id": id if id else _id(), "side": side, "pos": pos, "radius": reach, "left": roundi(lasts * 60.0), "ids": ids}
	_domes.append(dome)
	game.event(game.side(side), "dome", {"id": dome.id, "pos": pos, "lasts": lasts})
	return dome.id


func scan(pos: Vector2, lasts: float, radius := 450.0, id := 0) -> int:
	var record := {"id": id if id else _id(), "pos": pos, "radius": radius, "left": roundi(lasts * 60.0)}
	_scans.append(record)
	game.event(game.player, "scan", {"id": record.id, "pos": pos, "lasts": lasts})
	return record.id


func clock(side: String, left: float, pos := Vector2.INF, id := 0) -> int:
	var record := {"id": id if id else _id(), "side": side, "left": roundi(left * 60.0), "runs": true}
	if pos.is_finite():
		record.pos = pos
	_clocks.append(record)
	return record.id


## Something is shot down on its way.
func meet(what: String, pos: Vector2, from: Vector2, by: int, id := 0) -> void:
	game.event(game.player, "intercepted", {"what": what, "pos": pos, "from": from, "by": by})
	_missiles = _missiles.filter(func(missile: Dictionary) -> bool: return missile.id != id)


func tick() -> void:
	for list: Array in [_missiles, _domes, _scans, _clocks]:
		for record: Dictionary in list:
			if record.get("runs", true):
				record.left = maxi(0, record.left - 1)
	for dome in _domes:
		var middle := Vector2.ZERO
		for id: int in dome.ids:
			middle += game.find(id).pos / dome.ids.size()
		if not dome.ids.is_empty():
			dome.pos = middle
	for missile in _missiles:
		if missile.left == 0:
			game.event(game.player, "impact", {"id": missile.id, "pos": missile.to, "by": missile.side})
	_missiles = _missiles.filter(func(record: Dictionary) -> bool: return record.left > 0)
	_domes = _domes.filter(func(record: Dictionary) -> bool: return record.left > 0)
	_scans = _scans.filter(func(record: Dictionary) -> bool: return record.left > 0)
