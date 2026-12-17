# Films the night sky with the aurora: one frame per rendered frame, for SECS seconds. OUT = frame prefix.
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
	mod.set_process(false)
	mod.button.visible = false
	mod.set_process(true)
	mod.sky.clock_override = 0.5
	mod.sky.world_env = mod.world_env
	mod.sky.set_mode("time", true)
	mod.sky.hour = 0.5
	mod.sky.sweep_t = 1.0
	mod.sky_mode = "time"
	cam.look_at_from_position(Vector3(30, 15, 10), Vector3(30, 32, -60), Vector3.UP)
	yield(secs(1.0), "completed")
	var start = OS.get_ticks_msec()
	var i = 0
	while OS.get_ticks_msec() - start < float(OS.get_environment("SECS")) * 1000.0:
		yield(self, "idle_frame")
		var img = root.get_texture().get_data()
		img.flip_y()
		img.save_jpg(OS.get_environment("OUT") + "%04d.jpg" % i) if img.has_method("save_jpg") else img.save_png(OS.get_environment("OUT") + "%04d.png" % i)
		print("t ", (OS.get_ticks_msec() - start) / 1000.0)
		i += 1
	quit()
