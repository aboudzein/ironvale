extends RefCounted
const SPEC := {
	"name": "Flak Battery", "short": "Flak", "tab": "defense", "order": 120,
	"price": 400, "power": 10, "radius": 62.0, "sight": 450.0,
	"class": "defense", "needs": ["barracks"],
	"text": "Bursts hit groups of aircraft at close range.",
	"adds": ["350 range", "Fires a third faster", "420 range"],
	"facts": [["DAMAGE", "damage"], ["RANGE", "range"]],
	"jobs": {"weapon": {"weapon": "flak", "look": "flak", "aims": ["air"], "damage": 25,
		"range": [350, 350, 420], "interval": [0.5, 0.375, 0.375], "splash": 90.0}},
}
