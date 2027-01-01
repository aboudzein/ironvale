extends RefCounted
## Hits groups at long range.
const SPEC := {
	"name": "Missiles", "short": "Missiles", "tab": "defense", "order": 30,
	"price": 500, "power": 20, "radius": 59.0, "sight": 540.0,
	"class": "defense", "needs": ["radar"],
	"text": "Hits groups at long range.",
	"adds": ["76 damage at 430 range", "129 damage at 450 range", "201 damage at 470 range"],
	"facts": [["DAMAGE", "damage"], ["RANGE", "range"]],
	"jobs": {
		"weapon": {"weapon": "rocket", "look": "missile", "damage": [76, 129, 201], "range": [430, 450, 470], "interval": 1.8, "splash": 125, "flight": 0.32},
	},
}
