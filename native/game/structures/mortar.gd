extends RefCounted
## Shells distant groups spotted by allies or radar.
const SPEC := {
	"name": "Heavy Mortar", "tab": "defense", "order": 60,
	"price": 800, "power": 30, "radius": 66.0, "sight": 450.0,
	"class": "defense", "needs": ["radar"],
	"text": "Shells distant groups spotted by allies or radar.",
	"adds": ["128 damage at 760 range", "218 damage at 780 range", "339 damage at 800 range"],
	"facts": [["DAMAGE", "damage"], ["RANGE", "range"]],
	"jobs": {
		"weapon": {"weapon": "siege", "look": "mortar", "damage": [128, 218, 339], "range": [760, 780, 800], "interval": 3.3, "splash": 168, "minimum": 220, "spot": true, "flight": 0.83},
	},
}
