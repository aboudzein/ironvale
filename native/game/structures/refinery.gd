extends RefCounted
## Sends a truck to known ore and pays on unloading.
const SPEC := {
	"name": "Refinery", "tab": "city", "order": 20,
	"price": 1000, "power": 10, "radius": 77.0, "sight": 450.0,
	"class": "city", "needs": ["power"],
	"text": "Sends a truck to known ore and pays on unloading.",
	"adds": ["90 credits per load", "35% larger load", "75% larger load"],
	"facts": [["LOAD", "load"], ["ALLOY", "alloy"]],
	"jobs": {
		"truck": {"load": [90, 122, 158], "alloy": [3, 4, 5]},
	},
}
