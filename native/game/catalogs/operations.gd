extends RefCounted
const PRICE := 300
const REST := 60
const DRAIN := 45
const TABLE := {
	"investigate": {"name": "Investigate", "text": "Read production, stock, power and the next attack. Reveal a building every 10 seconds.",
		"on": [], "break_in": 8, "trace": 90, "peace": true, "period": 10},
	"siphon": {"name": "Siphon", "text": "Take 60 credits every 10 seconds from a Refinery, Freight Terminal or Offshore Rig.",
		"on": ["truck", "trade", "rig"], "break_in": 10, "trace": 45, "peace": false, "amount": 60, "period": 10},
	"blackout": {"name": "Blackout", "text": "Cut power from a plant or reactor.",
		"on": ["power"], "break_in": 12, "trace": 20, "peace": false},
	"lock": {"name": "Lock", "text": "Stop production, launches and recharging.",
		"on": ["produce", "scan", "silo", "bastion"], "break_in": 12, "trace": 30, "peace": false},
	"takeover": {"name": "Take over", "text": "Turn a gun on its owner or disable interception.",
		"on": ["weapon", "intercept"], "break_in": 15, "trace": 12, "peace": false},
	"open": {"name": "Open", "text": "Hold a gate open for both sides.",
		"on": ["gate"], "break_in": 10, "trace": 20, "peace": false},
	"defend": {"name": "Defend", "text": "Double enemy break-in time and trace intruders twice as fast.",
		"on": [], "break_in": 0, "trace": 0, "peace": true},
}


static func ids() -> Array:
	return TABLE.keys()


static func spec(id: String) -> Dictionary:
	return TABLE.get(id, {})
