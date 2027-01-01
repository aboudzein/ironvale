extends RefCounted
## Repairs allies and captures badly damaged buildings.
const SPEC := {
	"name": "Engineer Squad", "from": "barracks", "level": 2, "order": 30,
	"price": 300, "alloy": 1, "crew": 1,
	"layer": "ground", "armor": "soldier", "weapon": "",
	"health": 80, "speed": 95.0, "range": 0.0, "sight": 520.0,
	"damage": 0, "interval": 0.00, "splash": 0.0, "radius": 26.0, "members": 5,
	"can": ["garrison", "mend", "capture"],
	"text": "Repairs allies and captures badly damaged buildings.",
}
