extends RefCounted
## Adds a construction crew, up to three in total.
const SPEC := {
	"name": "Engineering Yard", "short": "Yard", "tab": "city", "order": 40,
	"price": 1000, "power": 15, "radius": 92.0, "sight": 450.0,
	"class": "city", "needs": ["refinery"],
	"text": "Adds a construction crew, up to three in total.",
	"adds": ["One extra crew", "Build 25% faster", "Build 50% faster"],
	"facts": [["BUILDERS", "builders"], ["RATE", "rate"]],
	"jobs": {
		"builders": {"builders": 1, "rate": [1.0, 1.25, 1.5]},
	},
}
