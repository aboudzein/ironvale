extends RefCounted
## Provides crew and earns taxes.
const SPEC := {
	"name": "Housing", "tab": "city", "order": 30,
	"price": 300, "power": 5, "radius": 78.0, "sight": 450.0,
	"class": "city", "needs": ["power"],
	"text": "Provides crew and earns taxes.",
	"adds": ["Six crew", "Ten crew", "Fifteen crew"],
	"facts": [["CREW", "crew"], ["INCOME", "income"]],
	"jobs": {
		"crew": {"crew": [6, 10, 15]},
		"income": {"income": [60, 120, 200]},
	},
}
