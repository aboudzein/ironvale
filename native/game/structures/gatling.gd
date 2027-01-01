extends RefCounted
## Prioritizes scouts and shreds infantry.
const SPEC := {
	"name": "Rotary Gun", "short": "Rotary", "tab": "defense", "order": 20,
	"price": 250, "power": 10, "radius": 58.0, "sight": 450.0,
	"class": "defense", "needs": [],
	"text": "Prioritizes scouts and shreds infantry.",
	"adds": ["7 damage at 225 range", "12 damage at 245 range", "19 damage at 265 range"],
	"facts": [["DAMAGE", "damage"], ["RANGE", "range"]],
	"jobs": {
		"weapon": {"weapon": "bullet", "look": "gatling", "aims": ["ground", "air"], "damage": [7, 12, 19], "range": [225, 245, 265], "interval": 0.13, "splash": 0, "priority": "scout"},
	},
}
