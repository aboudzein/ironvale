extends RefCounted
## Builds armored vehicles.
const SPEC := {
	"name": "Vehicle Works", "short": "Works", "tab": "military", "order": 20,
	"price": 1000, "power": 20, "radius": 94.0, "sight": 450.0,
	"class": "military", "needs": ["refinery"],
	"text": "Builds armored vehicles.",
	"adds": ["Scouts", "Tanks and Flak Tracks", "Siege vehicles"],
	"facts": [["LINES", "lines"]],
	"jobs": {
		"produce": {"units": ["scout", "tank", "flaktrack", "siege"], "lines": 1},
	},
}
