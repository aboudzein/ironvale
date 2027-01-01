extends RefCounted
const SPEC := {
	"name": "Fusion Reactor", "short": "Reactor", "tab": "city", "order": 80,
	"price": 2000, "power": -400, "radius": 100.0, "sight": 450.0,
	"class": "city", "needs": ["lab"],
	"text": "Powers a huge base. Deals 1,500 damage around it when it is destroyed.",
	"adds": ["400 power", "550 power", "700 power"],
	"facts": [["POWER", "power"], ["BLAST", "blast_reach"]],
	"jobs": {"power": {"power": [-400, -550, -700], "blast": 1500, "blast_reach": 300}},
}
