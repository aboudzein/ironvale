extends RefCounted
const SPEC := {
	"name": "Satellite Station", "short": "Satellite", "tab": "military", "order": 80,
	"price": 2000, "power": 60, "radius": 90.0, "sight": 450.0,
	"class": "military", "needs": ["lab"], "group": "radar",
	"text": "Looks at any place on the map.",
	"adds": ["Scans every 90 seconds", "Scans every 60 seconds", "Shows the entire map"],
	"facts": [["RADIUS", "width"], ["WAIT", "wait"]],
	"jobs": {"scan": {"width": 450, "lasts": [20, 20, 10], "wait": [90, 60, 60], "all": [false, false, true]}},
}
