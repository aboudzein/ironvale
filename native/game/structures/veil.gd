extends RefCounted
const SPEC := {
	"name": "Veil Tower", "tab": "defense", "order": 110,
	"price": 800, "power": 25, "radius": 60.0, "sight": 450.0,
	"class": "defense", "needs": ["radar"], "group": "shields",
	"text": "Hides an area from radar and satellites. Break-ins there take twice as long.",
	"adds": ["450 radius", "550 radius", "650 radius"],
	"facts": [["RADIUS", "cover"]],
	"jobs": {"veil": {"cover": [450, 550, 650]}},
}
