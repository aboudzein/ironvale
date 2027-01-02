extends RefCounted
## Breaks buildings and guns from afar. Against other vehicles it needs tanks beside it.
const SPEC := {
	"name": "Siege Vehicle", "from": "factory", "level": 3, "order": 30,
	"price": 750, "alloy": 10, "crew": 3,
	"layer": "ground", "armor": "heavy", "weapon": "siege_vehicle",
	"health": 360, "speed": 150.0, "range": 450.0, "sight": 580.0,
	"damage": 92, "interval": 1.90, "splash": 120.0, "radius": 40.0, "members": 1,
	"can": [],
	"text": "Breaks buildings from afar. Weak against vehicles.",
}
