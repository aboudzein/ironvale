extends RefCounted
## Shocks and slows up to three targets.
const SPEC := {
	"name": "Tesla Coil", "short": "Tesla", "tab": "defense", "order": 40,
	"price": 700, "power": 30, "radius": 53.0, "sight": 450.0,
	"class": "defense", "needs": ["radar"],
	"text": "Shocks and slows up to three targets.",
	"adds": ["54 damage at 300 range", "92 damage at 320 range", "143 damage at 340 range"],
	"facts": [["DAMAGE", "damage"], ["RANGE", "range"]],
	"jobs": {
		"weapon": {"weapon": "tesla", "look": "tesla", "damage": [54, 92, 143], "range": [300, 320, 340], "interval": 1.28, "splash": 0},
	},
}
