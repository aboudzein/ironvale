extends RefCounted
const SPEC := {
	"name": "Airfield", "short": "Airfield", "tab": "military", "order": 60,
	"price": 1400, "power": 35, "radius": 135.0, "sight": 450.0,
	"class": "military", "needs": ["radar", "factory"],
	"text": "Builds, arms and repairs aircraft.",
	"adds": ["Two pads for drones and jets", "Four pads and Gunships", "Six pads"],
	"facts": [["PADS", "pads"], ["ARM", "arm"]],
	"jobs": {
		"produce": {"units": ["drone", "jet", "gunship"], "lines": 1},
		"pads": {"pads": [2, 4, 6], "arm": 12, "mend": 8,
			"spots": [[-22, 48], [-22, -48], [30, 48], [30, -48], [82, 48], [82, -48]]},
	},
}
