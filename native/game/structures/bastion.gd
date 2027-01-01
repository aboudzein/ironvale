extends RefCounted
const SPEC := {
	"name": "Bastion Projector", "short": "Bastion", "tab": "military", "order": 100,
	"price": 3000, "power": 70, "radius": 86.0, "sight": 450.0,
	"class": "military", "needs": ["lab"], "group": "shields",
	"text": "Makes everything in a circle untouchable for a moment.",
	"adds": ["Holds for 12 seconds", "Holds for 15 seconds", "Holds for 18 seconds"],
	"facts": [["LASTS", "lasts"], ["RADIUS", "reach"]],
	"jobs": {"bastion": {"reach": 350, "away": 2400, "lasts": [12, 15, 18], "wait": 240}},
}
