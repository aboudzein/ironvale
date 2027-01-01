extends RefCounted
const SPEC := {
	"name": "Interceptor Battery", "short": "Interceptor", "tab": "defense", "order": 150,
	"price": 1500, "power": 35, "radius": 68.0, "sight": 450.0,
	"class": "defense", "needs": ["lab"], "group": "guns",
	"text": "Shoots down missiles, rockets and bombs.",
	"adds": ["Three rounds", "Four rounds", "Five rounds"],
	"facts": [["ROUNDS", "rounds"], ["RANGE", "reach"]],
	"jobs": {"intercept": {"rounds": [3, 4, 5], "reload": 20, "reach": 500}},
}
