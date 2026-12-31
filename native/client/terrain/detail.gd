extends RefCounted
## A launch-time choice. Shared meshes keep the same detail for every skirmish.
## Only change the number of decorative vertices, never the navigable ground.
static var light := _choose()


static func _choose() -> bool:
	var args := OS.get_cmdline_user_args()
	if "--detail=high" in args:
		return false
	if "--detail=low" in args:
		return true
	var device := RenderingServer.get_video_adapter_name().to_lower()
	return "llvmpipe" in device or ("intel" in device and "arc" not in device)
