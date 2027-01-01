extends RefCounted
## Upgrade a private copy only. Version 1 is the separate wave-era conversion.
const SITE := {"project": "", "research": 0.0, "finished": [], "trade": "hold", "freight": []}
const ORDERS := {"hackers": 0, "watch": false, "guard": false, "strike": false,
	"siphon": 0, "stock": [10, 30], "projects": []}
const DERIVED := ["jobs", "stats", "max_hp", "spent", "radius", "group", "breaches", "spell"]


static func memory(b: Dictionary) -> Dictionary:
	var seen := b.duplicate()
	for key in DERIVED:
		seen.erase(key)
	return seen


static func two_to_three(d: Dictionary) -> bool:
	if not d.get("gate_walls", {}) is Dictionary:
		return false
	for group in [d.structures] + d.get("gate_walls", {}).values():
		if not group is Array:
			return false
		for row in group:
			if not row is Dictionary:
				return false
			row.merge(SITE.duplicate(true))
	for t in d.trucks:
		if not t is Dictionary:
			return false
		t.kind = "truck"
	for owner in ["player", "rival"]:
		var side: Dictionary = d[owner]
		if not side.get("orders") is Dictionary or not side.get("scouted") is Dictionary:
			return false
		side.hackers = []
		side.traced = {}
		side.researched = []
		side.flows = {"siphoned": 0, "stolen": 0, "sold": 0, "bought": 0}
		side.orders.merge(ORDERS.duplicate(true))
		for id in side.scouted:
			if not side.scouted[id] is Dictionary:
				return false
			var b := memory(side.scouted[id])
			b.merge(SITE.duplicate(true))
			side.scouted[id] = b
		# The commander still owns its optional fields and their defaults.
	d.version = 3
	return true


static func three_to_four(d: Dictionary) -> bool:
	for owner in ["player", "rival"]:
		var side: Dictionary = d[owner]
		if not side.get("orders") is Dictionary:
			return false
		side.erase("strike_ticks")
		side.orders.merge({"watch_at": Vector2(-1, -1), "marks": [], "cover": 0})
	d.version = 4
	return true


static func four_to_five(d: Dictionary) -> bool:
	for ruin in d.ruins:
		if not ruin is Dictionary:
			return false
		ruin.burn = 0
	d.version = 5
	return true


# Version 5 saved the explored cells at the old sight radii. Retain all
# of them and allow the current observers to reveal newly visible cells.
static func five_to_six(d: Dictionary) -> bool:
	for owner in ["player", "rival"]:
		if not d[owner].get("orders") is Dictionary:
			return false
		d[owner].orders.merge({"scan": "off", "dome": "off"})
	d.strategic = {"launches": [], "sweeps": [], "shields": [], "scars": [], "sticks": {}}
	d.version = 6
	return true
