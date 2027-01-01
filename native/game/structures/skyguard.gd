extends RefCounted
const SPEC := {
	"name": "Skyguard Battery", "short": "Skyguard", "tab": "defense", "order": 130,
	"price": 900, "power": 25, "radius": 66.0, "sight": 450.0,
	"class": "defense", "needs": ["radar"],
	"text": "Guided missiles follow aircraft in sight or on radar.",
	"adds": ["Four missiles", "Six missiles", "Eight missiles"],
	"facts": [["ROUNDS", "rounds"], ["RANGE", "range"]],
	"jobs": {"weapon": {"weapon": "flak", "look": "skyguard", "aims": ["air"], "damage": 180,
		"range": 800, "interval": 0.8, "rounds": [4, 6, 8], "reload": 10}},
}
