# Windowed: renders the real island under a rain cloud with the switches in a few states. OUT = output prefix.
extends SceneTree

func _init():
	call_deferred("run")

func secs(t):
	yield(create_timer(t), "timeout")

func run():
	var net = root.get_node("Network")
	net.STEAM_LOBBY_ID = 0
	net.PLAYING_OFFLINE = true
	net.OWNED_ACTORS = []
	var pd = root.get_node("PlayerData")
	pd.player_options["view_distance"] = 0
	pd.player_options["water"] = 0
	ProjectSettings.load_resource_pack(OS.get_environment("PCK"))
	for n in root.get_children():
		if n.name == "SceneTransition" or n.name == "OptionsMenu":
			for c in n.get_children():
				if c is CanvasItem or c is CanvasLayer:
					c.set("visible", false)
	var world = load("res://Scenes/Map/main_map.tscn").instance()
	root.add_child(world)
	current_scene = world
	world._set_zone("main_zone")
	var cloud = load("res://Scenes/Entities/RainCloud/raincloud.tscn").instance()
	world.add_child(cloud)
	cloud.set_physics_process(false)
	cloud.global_transform.origin = Vector3(30, 26, -50)
	cloud.get_node("mesh").scale = Vector3(6, 6, 6)
	var cam = Camera.new()
	cam.far = 8192
	cam.fov = 75
	world.add_child(cam)
	cam.look_at_from_position(Vector3(30, 16, 14), Vector3(30, 17, -50), Vector3.UP)
	cam.current = true
	var mod = load("res://mods/EnvironmentalControls/main.gd").new()
	root.add_child(mod)
	yield(secs(3.5), "completed")
	OS.window_size = Vector2(1280, 720)
	var env_node = mod.world_env
	env_node._rain_env(true)
	yield(secs(9.0), "completed")
	for state in [["1_vanilla", true, true, true], ["2_rain_off", false, true, true], ["3_clouds_off", true, false, true], ["4_fog_off", true, true, false], ["5_all_off", false, false, false]]:
		mod.enabled = {"rain": state[1], "clouds": state[2], "fog": state[3]}
		yield(secs(8.0), "completed")
		var img = root.get_texture().get_data()
		img.flip_y()
		img.save_png(OS.get_environment("OUT") + state[0] + ".png")
		print("saved ", state[0])
	cam.look_at_from_position(Vector3(30, 9, -30), Vector3(30, 7, -50), Vector3.UP)
	for state in [["7_close_rain", true], ["8_close_dry", false]]:
		mod.enabled = {"rain": state[1], "clouds": true, "fog": true}
		yield(secs(6.0), "completed")
		var near = root.get_texture().get_data()
		near.flip_y()
		near.save_png(OS.get_environment("OUT") + state[0] + ".png")
		print("saved ", state[0])
	mod.button.visible = true
	mod.set_process(false)
	mod.enabled = {"rain": false, "clouds": true, "fog": true}
	mod._apply()
	mod._refresh_menu()
	mod.button.update()
	mod._toggle_menu()
	yield(secs(1.0), "completed")
	var ui = root.get_texture().get_data()
	ui.flip_y()
	ui.save_png(OS.get_environment("OUT") + "6_menu.png")
	quit()
