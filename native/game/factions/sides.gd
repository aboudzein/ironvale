extends RefCounted
## Stable ownership keys are separate from vehicle IDs and display names.
## The first scenario has one local commander and one computer opponent.
const PLAYER := "player"
const RIVAL := "rival"
const NAMES := {PLAYER: "Vale Command", RIVAL: "Cinder Union"}


static func local(entity: Dictionary) -> bool:
	# Legacy city buildings predate ownership and all belong to the player.
	return entity.get("owner", PLAYER) == PLAYER


static func opponent(entity: Dictionary) -> bool:
	return entity.get("owner") == RIVAL
