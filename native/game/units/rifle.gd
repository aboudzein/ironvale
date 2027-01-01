extends RefCounted
## Holds ground and fills Bunkers.
const SPEC := {
	"name": "Rifle Squad", "from": "barracks", "level": 1, "order": 10,
	"price": 150, "alloy": 0, "crew": 1,
	"layer": "ground", "aims": ["ground", "air"], "armor": "soldier", "weapon": "bullet",
	"health": 150, "speed": 95.0, "range": 190.0, "sight": 520.0,
	"damage": 12, "interval": 0.50, "splash": 0.0, "radius": 26.0, "members": 5,
	"can": ["garrison"],
	"text": "Holds ground and fills Bunkers.",
}
