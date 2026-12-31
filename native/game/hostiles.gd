extends RefCounted
## Shared vehicle specifications. Scenario rules supply health and deployment.
const UNITS := {
	"S": {"kind": "scout", "armor": 1.0, "speed": 113.0, "damage": 1, "bounty": 9, "spacing": 63.0},
	"T": {"kind": "tank", "armor": 1.9, "speed": 96.0, "damage": 2, "bounty": 16, "spacing": 73.0},
	"H": {"kind": "siege", "armor": 4.8, "speed": 79.0, "damage": 5, "bounty": 30, "spacing": 86.0},
}
