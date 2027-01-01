extends RefCounted
## Tracks contacts in fog and spots for mortars.
const SPEC := {
	"name": "Radar Station", "tab": "military", "order": 30,
	"price": 700, "power": 15, "radius": 65.0, "sight": 450.0,
	"class": "military", "needs": ["refinery"],
	"text": "Tracks contacts in fog and spots for mortars.",
	"adds": ["2100 detection", "2450 detection", "2800 detection"],
	"facts": [["RANGE", "range"]],
	"jobs": {
		"radar": {"range": [2100, 2450, 2800]},
	},
}
