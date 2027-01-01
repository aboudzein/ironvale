extends Node
## Optional off-screen shortcuts. The client owns projection, placement and input.
const WARNING_MS := 8000
var _warning := {}
var _until := 0


func _ready() -> void:
	add_to_group("ironvale_markers")


func on_event(event: String, payload: Dictionary) -> void:
	if event == "start":
		_warning.clear()
	elif event == "combat":
		for change in payload.events:
			if change.type == "alert" and change.side == "player" and change.kind in ["attack", "lost"]:
				_warning = {"pos": change.pos, "label": "!", "color": Color("ff9278")}
				_until = Time.get_ticks_msec() + WARNING_MS


func map_markers(state: Dictionary, now := Time.get_ticks_msec()) -> Array:
	var markers := []
	if _warning and now < _until:
		markers.append(_warning.duplicate())
	markers.append({"pos": state.hq, "label": "HQ", "color": Color("63dcf2")})
	for pos in state.hostiles:
		markers.append({"pos": pos, "icon": "armor", "color": Color("ff9075")})
	return markers
