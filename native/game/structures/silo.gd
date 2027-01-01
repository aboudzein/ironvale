extends RefCounted
const SPEC := {
	"name": "Missile Silo", "short": "Silo", "tab": "military", "order": 90,
	"price": 5000, "power": 80, "radius": 100.0, "sight": 450.0,
	"class": "military", "needs": ["satellite"], "group": "production",
	"text": "Hits any place once, after a countdown both sides can see.",
	"adds": ["A missile every 5 minutes", "A missile every 4 minutes", "A missile every 3 minutes"],
	"facts": [["DAMAGE", "damage"], ["BLAST", "reach"]],
	"jobs": {"silo": {"build": [300, 240, 180], "damage": 3000, "edge": 600, "reach": 350, "price": 1500, "alloy": 12}},
}
