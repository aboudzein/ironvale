extends RefCounted
## Surveys ground and hunts trucks.
const SPEC := {
	"name": "Scout", "from": "factory", "level": 1, "order": 10,
	"price": 200, "alloy": 3, "crew": 1,
	"layer": "ground", "aims": ["ground", "air"], "armor": "light", "weapon": "bullet",
	"health": 150, "speed": 300.0, "range": 225.0, "sight": 760.0,
	"damage": 10, "interval": 0.50, "splash": 0.0, "radius": 40.0, "members": 1,
	"can": [],
	"text": "Surveys ground and hunts trucks.",
}
