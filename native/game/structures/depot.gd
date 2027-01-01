extends RefCounted
## Repairs vehicles and nearby buildings.
const SPEC := {
	"name": "Repair Depot", "short": "Depot", "tab": "city", "order": 50,
	"price": 800, "power": 15, "radius": 90.0, "sight": 450.0,
	"class": "city", "needs": ["factory"],
	"text": "Repairs vehicles and nearby buildings.",
	"adds": ["Two repair bays", "Four repair bays", "Six bays and building repairs"],
	"facts": [["BAYS", "bays"], ["REACH", "reach"]],
	"jobs": {
		"mend": {"bays": [2, 4, 6], "reach": [0, 0, 500]},
	},
}
