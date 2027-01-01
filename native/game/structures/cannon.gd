extends RefCounted
## Stops single vehicles with rapid shell fire.
const SPEC := {
	"name": "Cannon", "tab": "defense", "order": 10,
	"price": 300, "power": 10, "radius": 58.0, "sight": 450.0,
	"class": "defense", "needs": [],
	"text": "Stops single vehicles with rapid shell fire.",
	"adds": ["18 damage at 300 range", "31 damage at 320 range", "48 damage at 340 range"],
	"facts": [["DAMAGE", "damage"], ["RANGE", "range"]],
	"jobs": {
		"weapon": {"weapon": "shell", "look": "cannon", "damage": [18, 31, 48], "range": [300, 320, 340], "interval": 0.39, "splash": 0},
	},
}
