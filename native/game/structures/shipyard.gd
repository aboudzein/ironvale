extends RefCounted
const SPEC := {
	"name": "Shipyard", "tab": "military", "order": 70, "price": 1400, "power": 30, "radius": 110.0, "sight": 450.0,
	"site": "shore", "class": "military", "needs": ["radar", "factory"], "text": "Launches boats, submarines and landing craft.",
	"adds": ["Patrol Boats and Landing Craft", "Submarines", "Missile Frigates"], "facts": [["LINES", "lines"]],
	"jobs": {"dock": {"repair": 50}, "produce": {"units": ["boat", "lander", "submarine", "frigate"], "lines": 1}},
}
