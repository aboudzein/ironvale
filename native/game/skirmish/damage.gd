extends RefCounted
## Percentages by armor. Only infantry launchers can shoot upward.
const ARMOR := ["soldier", "light", "heavy", "building", "air", "ship"]
const TABLE := {
	"bullet": [100, 60, 20, 15, 50, 20],
	"shell": [40, 100, 100, 70, 0, 70],
	"rocket": [30, 100, 120, 60, 100, 80],
	"siege": [80, 80, 70, 150, 0, 60],
	"tesla": [120, 100, 100, 40, 0, 100],
	"flak": [0, 0, 0, 0, 100, 0],
	"torpedo": [0, 0, 0, 0, 0, 100],
}


static func amount(weapon: String, armor: String, base: float, launcher := false) -> int:
	if weapon == "rocket" and armor == "air" and not launcher:
		return 0
	return roundi(base * TABLE[weapon][ARMOR.find(armor)] / 100.0)
