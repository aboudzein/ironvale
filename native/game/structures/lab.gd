extends RefCounted
const SPEC := {
	"name": "Research Lab", "short": "Lab", "tab": "military", "order": 50,
	"price": 2200, "power": 40, "radius": 96.0, "sight": 450.0,
	"class": "military", "needs": ["radar", "factory"], "group": "research",
	"text": "Develops upgrades for the whole army. Each Lab can take one project per level.",
	"adds": ["Deep Mining or Composite Armor", "Autoloaders or Ghost Protocols", "Hardened Grid or Long Barrels"],
	"facts": [["HEALTH", "health"]],
	"jobs": {
		"research": {"projects": [["mining", "armor"], ["loaders", "ghost"], ["grid", "barrels"]]},
	},
}
