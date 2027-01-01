extends RefCounted
## Opens for friendly units across three wall slots.
const SPEC := {
	"name": "Gate", "tab": "defense", "order": 100,
	"price": 150, "power": 0, "radius": 30.0, "sight": 260.0,
	"class": "defense", "needs": ["barracks"],
	"text": "Opens for friendly units across three wall slots.",
	"adds": ["1200 health", "1800 health", "2600 health"],
	"facts": [["HEALTH", "health"]],
	"jobs": {
		"gate": {"health": [1200, 1800, 2600]},
	},
}
