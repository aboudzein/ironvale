extends RefCounted
const SPEC := {
	"name": "Bastion Projector", "short": "Bastion", "tab": "military", "order": 100,
	"price": 3000, "power": 70, "radius": 86.0, "sight": 450.0,
	"class": "military", "needs": ["lab"], "group": "shields",
	"text": "Makes everything in a circle untouchable for a moment.",
	"adds": ["12 seconds", "15 seconds", "18 seconds"],
	"facts": [["SECONDS", "lasts"], ["RADIUS", "reach"]],
	"jobs": {"bastion": {"reach": 350, "away": 2400, "lasts": [12, 15, 18], "wait": 240}},
}
