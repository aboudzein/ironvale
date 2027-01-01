extends RefCounted
## Each charge absorbs one hit on a covered building.
const SPEC := {
	"name": "Shield Array", "short": "Shield", "tab": "defense", "order": 70,
	"price": 800, "power": 25, "radius": 66.0, "sight": 450.0,
	"class": "defense", "needs": ["radar"],
	"text": "Each charge absorbs one hit on a covered building.",
	"adds": ["Two charges", "Three charges", "Four charges"],
	"facts": [["SHIELD", "shield"], ["RANGE", "range"]],
	"jobs": {
		"shield": {"shield": [2, 3, 4], "range": [380, 420, 460]},
	},
}
