extends RefCounted
## One sky and one sun for every mode, so a building looks the same wherever it
## stands.
const Detail = preload("res://client/terrain/detail.gd")


static func shine(stage: Node3D) -> void:
	if Detail.light:
		stage.get_viewport().msaa_3d = Viewport.MSAA_2X
		RenderingServer.directional_shadow_atlas_set_size(2048, true)
	var sky := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("0d222b")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c2daff")
	env.ambient_light_energy = 0.62
	# Keep the horizon off the tactical board, but let it reflect in metal.
	var dome := ProceduralSkyMaterial.new()
	dome.sky_top_color = Color("6491b4")
	dome.sky_horizon_color = Color("d3d8d4")
	dome.ground_bottom_color = Color("393d32")
	dome.ground_horizon_color = Color("8e987a")
	env.sky = Sky.new()
	env.sky.sky_material = dome
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	sky.environment = env
	stage.add_child(sky)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("ffedcb")
	sun.light_energy = 1.15
	sun.rotation_degrees = Vector3(-46, -35, 0)
	sun.shadow_enabled = true
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 1.3
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 70
	stage.add_child(sun)
