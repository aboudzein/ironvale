extends RefCounted
const SPEC := {
	"name": "Offshore Rig", "tab": "city", "order": 70, "price": 1200, "power": 10, "radius": 80.0, "sight": 450.0,
	"site": "deposit", "class": "city", "needs": ["shipyard"], "text": "Earns from a deposit under the sea without a truck.",
	"adds": ["400 credits a minute", "520 credits a minute", "660 credits a minute"], "facts": [["INCOME", "income"]],
	"hull": "ship",
	"jobs": {"rig": {"burn": 40}, "income": {"income": [400, 520, 660]}},
}
