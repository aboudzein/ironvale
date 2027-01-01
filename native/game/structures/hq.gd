extends RefCounted
## Protect this base and replace a lost Vanguard.
const SPEC := {
	"name": "Command Center", "tab": "military", "order": 0,
	"price": 0, "power": -40, "radius": 117.0, "sight": 720.0,
	"class": "military", "needs": [],
	"text": "Protect this base and replace a lost Vanguard.",
	"adds": ["One construction crew", "Six crew and stronger Vanguard", "Eight crew and stronger Vanguard"],
	"facts": [["CREW", "crew"], ["INCOME", "income"]],
	"jobs": {
		"power": {"power": [-40, -60, -80]},
		"income": {"income": [300, 400, 500]},
		"crew": {"crew": [4, 6, 8]},
		"builders": {"builders": 1},
		"recover": {"replace": "vanguard", "delay": 60},
	},
	"health": 10000, "prices": [0, 375, 550],
}
