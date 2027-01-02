extends RefCounted
## What the player's side knows of strategic weapons on this frame, asked once for
## everything that draws them. Nothing here or behind it ever reads the record of a Silo,
## a station or a Projector on the other side.
##
##   missiles    in the air: {"id", "side", "to", "left", "reach", "from"}, `from` only if it is known
##   domes       shields that can be seen: {"id", "side", "pos", "radius", "left"}
##   scans       the player's own: {"id", "pos", "radius", "left"}, radius 0 for the whole map
##   clocks      every Silo: {"id", "side", "left", "runs", "pos"}
##
## `left` is in ticks.
var missiles: Array = []
var domes: Array = []
var scans: Array = []
var clocks: Array = []
var _stamp := -1.0


func read(game, events: Array) -> void:
	# Commands take effect immediately, even between simulation ticks.
	if game.time == _stamp and events.is_empty():
		return
	_stamp = game.time
	missiles = game.player.missiles()
	domes = game.player.domes()
	scans = game.player.scans()
	clocks = game.player.countdowns()


## What belongs to this id, or nothing.
static func find(list: Array, id: int) -> Dictionary:
	for record: Dictionary in list:
		if record.id == id:
			return record
	return {}
