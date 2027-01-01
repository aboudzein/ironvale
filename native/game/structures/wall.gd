extends RefCounted
## Drag to build a continuous barrier.
const SPEC := {
	"name": "Wall", "tab": "defense", "order": 90,
	"price": 20, "power": 0, "radius": 30.0, "sight": 0.0,
	"class": "defense", "needs": ["barracks"],
	"text": "Drag to build a continuous barrier.",
	"adds": ["600 health", "900 health", "1300 health"],
	"facts": [["HEALTH", "health"]],
	"jobs": {
		"wall": {"health": [600, 900, 1300]},
	},
}
