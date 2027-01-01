extends RefCounted
## Fires three rockets, prioritizing heavy vehicles.
const SPEC := {
	"name": "Rocket Rack", "short": "Rockets", "tab": "defense", "order": 50,
	"price": 650, "power": 25, "radius": 65.0, "sight": 620.0,
	"class": "defense", "needs": ["radar"],
	"text": "Fires three rockets, prioritizing heavy vehicles.",
	"adds": ["48 damage at 510 range", "82 damage at 530 range", "127 damage at 550 range"],
	"facts": [["DAMAGE", "damage"], ["RANGE", "range"]],
	"jobs": {
		"weapon": {"weapon": "rocket", "look": "barrage", "damage": [48, 82, 127], "range": [510, 530, 550], "interval": 2.65, "splash": 82, "flight": 0.32, "salvo": 3, "priority": "heavy"},
	},
}
