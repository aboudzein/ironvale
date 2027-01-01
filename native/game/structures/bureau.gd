extends RefCounted
const SPEC := {
	"name": "Signals Bureau", "short": "Bureau", "tab": "military", "order": 40,
	"price": 1200, "power": 30, "radius": 84.0, "sight": 450.0,
	"class": "military", "needs": ["radar"], "group": "hackers",
	"text": "Sends hackers to investigate, steal, black out and take over.",
	"adds": ["Two seats and Field Operators", "Three seats", "Four seats"],
	"facts": [["SEATS", "seats"], ["REACH", "reach"]],
	"jobs": {
		"hack": {"seats": [2, 3, 4], "reach": 2400},
		"produce": {"units": ["operator"], "lines": 1},
	},
}
