extends RefCounted
## Stops armored vehicles.
const SPEC := {
	"name": "Rocket Squad", "from": "barracks", "level": 2, "order": 20,
	"price": 250, "alloy": 1, "crew": 1,
	"layer": "ground", "aims": ["air", "ground"], "armor": "soldier", "weapon": "rocket",
	"health": 110, "speed": 90.0, "range": 280.0, "sight": 520.0,
	"damage": 45, "interval": 1.60, "splash": 0.0, "radius": 26.0, "members": 5,
	"can": ["garrison"],
	"text": "Stops armored vehicles.",
}
