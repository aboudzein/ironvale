extends RefCounted
## Supplies electricity to the base.
const SPEC := {
	"name": "Power Plant", "short": "Power", "tab": "city", "order": 10,
	"price": 300, "power": -60, "radius": 68.0, "sight": 450.0,
	"class": "city", "needs": [],
	"text": "Supplies electricity to the base.",
	"adds": ["60 power", "105 power", "150 power"],
	"facts": [["POWER", "power"]],
	"jobs": {
		"power": {"power": [-60, -105, -150]},
	},
}
