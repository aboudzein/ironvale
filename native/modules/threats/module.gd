extends Node
## Optional off-screen shortcuts. The client owns projection, placement and input.

func _ready() -> void:
	add_to_group("ironvale_markers")


func map_markers(state: Dictionary) -> Array:
	var markers := [{"pos": state.hq, "label": "HQ", "color": Color("63dcf2")}]
	for pos in state.hostiles:
		markers.append({"pos": pos, "icon": "armor", "color": Color("ff9075")})
	return markers
