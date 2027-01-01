extends RefCounted
## Trains soldiers and engineers.
const SPEC := {
	"name": "Barracks", "tab": "military", "order": 10,
	"price": 400, "power": 10, "radius": 82.0, "sight": 450.0,
	"class": "military", "needs": ["power"],
	"text": "Trains soldiers and engineers.",
	"adds": ["Rifle Squad", "Rocket and Engineer Squads", "Two squads at a time"],
	"facts": [["LINES", "lines"]],
	"jobs": {
		"produce": {"units": ["rifle", "rocket", "engineer"], "lines": [1, 1, 2]},
		"recover": {"reach": 200},
	},
}
