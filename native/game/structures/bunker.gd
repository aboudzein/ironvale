extends RefCounted
## Shelters squads and extends their range without power.
const SPEC := {
	"name": "Bunker", "tab": "defense", "order": 80,
	"price": 350, "power": 0, "radius": 62.0, "sight": 520.0,
	"class": "defense", "needs": ["barracks"],
	"text": "Shelters squads and extends their range without power.",
	"adds": ["Two squads", "Three squads", "Four squads"],
	"facts": [["SLOTS", "slots"], ["BONUS", "bonus"]],
	"jobs": {
		"garrison": {"slots": [2, 3, 4], "bonus": 50},
	},
}
