extends SceneTree
## Package the engine's own copyright and third-party license data with the export.

func _initialize() -> void:
	var out := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	if not out:
		push_error("Failed to create the engine notices file")
		quit(1)
		return
	out.store_line("Godot Engine " + Engine.get_version_info().string + "\n")
	out.store_line(Engine.get_license_text())
	for component in Engine.get_copyright_info():
		out.store_line("\n" + component.name)
		for part in component.parts:
			out.store_line("\n".join(part.files))
			out.store_line("\n".join(part.copyright))
			out.store_line(part.license)
	var licenses := Engine.get_license_info()
	for name in licenses:
		out.store_line("\n" + name + "\n")
		out.store_line(licenses[name])
	out.close()
	quit()
