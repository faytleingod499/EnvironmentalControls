# Windowed renders of the sky at several hours on the real island. OUT = output prefix, PCK = built pck.
extends SceneTree

func _init():
	call_deferred("run")

func secs(t):
	yield(create_timer(t), "timeout")

func run():
	var net = root.get_node("Network")
	net.STEAM_LOBBY_ID = 0
	net.PLAYING_OFFLINE = true
	var pd = root.get_node("PlayerData")
	pd.player_options["view_distance"] = 0
	pd.player_options["water"] = 0
	ProjectSettings.load_resource_pack(OS.get_environment("PCK"))
	for n in root.get_children():
		if n.name == "SceneTransition" or n.name == "OptionsMenu":
			for c in n.get_children():
				if c is CanvasItem or c is CanvasLayer:
					c.set("visible", false)
	Directory.new().remove("user://environmentalcontrols.json")
	var world = load("res://Scenes/Map/main_map.tscn").instance()
	root.add_child(world)
	current_scene = world
	world._set_zone("main_zone")
	var cam = Camera.new()
	cam.far = 8192
	cam.fov = 75
	world.add_child(cam)
	cam.current = true
	var mod = load("res://mods/EnvironmentalControls/main.gd").new()
	root.add_child(mod)
	yield(secs(3.5), "completed")
	OS.window_size = Vector2(1280, 720)
	# [name, hour, camera position, look at]
	var ground = [Vector3(30, 9, 6), Vector3(30, 13, -40)]
	var shots = [
		["vanilla", -1, ground],
		["day", 11.0, ground], ["sunset", 18.4, [Vector3(20, 10, -30), Vector3(-30, 14, -46)]],
		["sunrise", 6.6, [Vector3(20, 10, -30), Vector3(70, 14, -46)]],
		["dusk", 19.2, ground], ["night", 0.5, ground],
		["day_high", 11.0, [Vector3(30, 40, 20), Vector3(62, 62, -40)]],
		["sunset_high", 18.45, [Vector3(20, 40, -30), Vector3(-30, 45, -46)]],
		["night_moon", 0.5, [Vector3(30, 40, 20), Vector3(5, 62, -40)]],
		["milky", 0.5, [Vector3(30, 40, 20), Vector3(75, 75, -5)]],
		["aurora", 0.5, [Vector3(30, 40, 20), Vector3(30, 75, -60)]],
		["aurora_low", 0.5, [Vector3(30, 9, 6), Vector3(30, 22, -40)]],
		["aurora_up", 0.5, [Vector3(30, 9, 6), Vector3(31, 60, -2)]],
		["aurora_later", 0.5, [Vector3(30, 40, 20), Vector3(30, 75, -60)]],
	]
	for shot in shots:
		mod.sky.aurora = shot.size() < 4
		if shot[1] >= 0:
			mod.sky.clock_override = shot[1]
			mod.sky_mode = "time"
			mod.sky.world_env = mod.world_env
			mod.sky.set_mode("time", true)
			mod.sky.hour = shot[1]
			mod.sky.sweep_t = 1.0
		cam.look_at_from_position(shot[2][0], shot[2][1], Vector3.UP)
		yield(secs(1.0 if shot[1] >= 0 else 4.0), "completed")
		var img = root.get_texture().get_data()
		img.flip_y()
		img.save_png(OS.get_environment("OUT") + shot[0] + ".png")
		print("saved ", shot[0], " fps ", Engine.get_frames_per_second())
	cam.look_at_from_position(Vector3(30, 9, 6), Vector3(30, 13, -40), Vector3.UP)
	mod.set_process(false)
	mod.button.visible = true
	mod.button.rect_position = Vector2(56, 300)
	mod.sky_mode = "night"
	mod._refresh_menu()
	mod._toggle_menu()
	yield(secs(1.0), "completed")
	var ui = root.get_texture().get_data()
	ui.flip_y()
	ui.save_png(OS.get_environment("OUT") + "menu.png")
	Directory.new().remove("user://environmentalcontrols.json")
	quit()
