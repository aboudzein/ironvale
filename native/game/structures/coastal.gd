extends RefCounted
const SPEC := {
	"name": "Coastal Battery", "short": "Coastal", "tab": "defense", "order": 140, "price": 900, "power": 20, "radius": 70.0, "sight": 450.0,
	"site": "coast", "class": "defense", "needs": ["radar"], "text": "Hits ships far out from the shore.",
	"adds": ["220 damage at 900 range", "Hears submarines", "A second barrel"], "facts": [["DAMAGE", "damage"], ["RANGE", "range"], ["HEARS", "sonar"]],
	"jobs": {"weapon": {"weapon": "shell", "look": "cannon", "aims": ["hull"],
		"sonar": [0, 600, 600], "barrels": [1, 1, 2], "damage": 220, "range": 900, "interval": 5.0}},
}
