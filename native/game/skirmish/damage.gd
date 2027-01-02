extends RefCounted
## Percentages by armor. The weapon selects its layers before applying armor.
const ARMOR := ["soldier", "light", "heavy", "building", "air", "ship"]
const TABLE := {
	"bullet": [100, 60, 20, 15, 50, 20],
	"shell": [40, 100, 100, 70, 0, 70],
	"rocket": [30, 100, 120, 60, 100, 80],
	"siege": [80, 80, 70, 150, 0, 60],
	"siege_vehicle": [80, 80, 70, 250, 0, 60],
	"tesla": [120, 100, 100, 40, 0, 100],
	"flak": [0, 0, 0, 0, 100, 0],
	"bomb": [80, 100, 100, 100, 0, 100],
	"torpedo": [0, 0, 0, 0, 0, 100],
}


static func valid_aims(spec: Dictionary) -> bool:
	var aims: Variant = spec.get("aims", ["ground"])
	return aims is Array and aims in [["hull"], ["ground"], ["air"], ["ground", "air"], ["air", "ground"]]


static func amount(weapon: String, armor: String, base: float) -> int:
	return roundi(base * TABLE[weapon][ARMOR.find(armor)] / 100.0)


static func aims_at(aims: Array, target: Dictionary) -> bool:
	if target.get("hidden", false):
		return false
	if target.get("armor") == "air":
		return "air" in aims
	return "ground" in aims or ("hull" in aims and target.get("armor") == "ship")
