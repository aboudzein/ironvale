extends RefCounted
## Mode selection belongs at the application boundary. The wave modes keep
## their original catalog and clocks.
const MODES := ["skirmish", "no_rush", "classic"]
const TICK := 1.0 / 60.0
const RATE := 30.0
const CREDITS := 850
const OUTPOST := ["hq", "cannon", "tesla", "power", "refinery"]
const CUTS := ["research", "hackers", "trade", "production", "radar", "shields", "guns"]
const LIMITS := {"small": 8, "medium": 14, "large": 22}
const IDLE := Vector2(-1, -1)

var mode: String


func _init(selected := "skirmish") -> void:
	assert(selected in MODES)
	mode = selected
