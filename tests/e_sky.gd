# Sky logic on the real main map. Run windowed (xvfb, GLES3): the headless renderer drops shader values.
# Covers modes, the sweep between them, the clock, and giving the game
# its own sky back. PCK = built pck.
extends SceneTree

var fails = 0

func ok(cond, what):
	print(("ok   " if cond else "FAIL ") + what)
	if not cond: fails += 1

func _init():
	call_deferred("run")

func wait(n):
	for i in n:
		yield(self, "idle_frame")

func run():
	var net = root.get_node("Network")
	net.STEAM_LOBBY_ID = 0
	net.PLAYING_OFFLINE = true
	var pd = root.get_node("PlayerData")
	pd.player_options["view_distance"] = 0
	pd.player_options["water"] = 0
	ProjectSettings.load_resource_pack(OS.get_environment("PCK"))
	Directory.new().remove("user://environmentalcontrols.json")
	var world = load("res://Scenes/Map/main_map.tscn").instance()
	root.add_child(world)
	current_scene = world
	var mod = load("res://mods/EnvironmentalControls/main.gd").new()
	root.add_child(mod)
	yield(wait(30), "completed")
	var we = mod.world_env
	var env = we.environment
	var sky = mod.sky
	var contribution = env.ambient_light_sky_contribution
	var energy = env.ambient_light_energy
	ok(mod.sky_mode == "game" and sky.dome == null, "a fresh install leaves the game's sky")

	mod.set_sky("day")
	yield(wait(5), "completed")
	ok(sky.dome != null and sky.hour == sky.DAY_HOUR, "Day: sky appears at once")
	var day_energy = env.ambient_light_energy
	var sun_day = sky.material.get_shader_param("sun_dir")
	ok(sun_day.y > 0.5 and sky.material.get_shader_param("stars") == 0.0, "Day: sun up, no stars")

	mod.set_sky("night")
	var saw_sunset = false
	for i in 120:
		sky.advance(0.1)
		if abs(sky.hour - 18.5) < 0.4: saw_sunset = true
	sky.apply()
	ok(saw_sunset and abs(sky.hour - sky.NIGHT_HOUR) < 0.01, "Day -> Night passes through sunset and arrives")
	ok(sky.material.get_shader_param("stars") == 1.0 and sky.material.get_shader_param("moon_dir").y > 0.3 and env.ambient_light_energy < day_energy, "Night: stars, moon up, dimmer light")

	mod.set_sky("day")
	var saw_sunrise = false
	for i in 120:
		sky.advance(0.1)
		if abs(sky.hour - 6.5) < 0.4: saw_sunrise = true
	ok(saw_sunrise and abs(sky.hour - sky.DAY_HOUR) < 0.01, "Night -> Day passes through sunrise")

	sky.clock_override = 15.0
	mod.set_sky("time")
	for i in 120:
		sky.advance(0.1)
	ok(abs(sky.hour - 15.0) < 0.01, "Real time: settles on the player's clock")
	sky.clock_override = 21.25
	sky.advance(0.1)
	ok(abs(sky.hour - 21.25) < 0.01, "Real time: keeps following the clock")
	sky.clock_override = 13.0
	sky.advance(0.1)
	mod.set_sky("day")
	ok(abs(sky.sweep_by + 2.0) < 0.01, "daytime clock -> Day takes the short way back")
	mod.set_sky("time")
	var jumps = 0.0
	var last = sky.look(0.0)
	for i in range(1, 24 * 60 + 1):
		var now = sky.look(i / 60.0)
		for key in ["zenith", "horizon", "ambient"]:
			jumps = max(jumps, abs(now[key].r - last[key].r) + abs(now[key].g - last[key].g) + abs(now[key].b - last[key].b))
		last = now
	ok(jumps < 0.08, "no color jumps anywhere in a full day (largest per minute %.3f)" % jumps)

	mod.set_sky_clouds(false)
	sky.apply()
	ok(sky.material.get_shader_param("cloud_amount") == 0.0, "Sky clouds off")
	ok(sky.material.get_shader_param("aurora") == 1.0, "Aurora is on by default")
	mod.set_sky_aurora(false)
	sky.apply()
	ok(sky.material.get_shader_param("aurora") == 0.0, "Aurora off")
	we._rain_env(true)
	sky.apply()
	ok(sky.material.get_shader_param("overcast") == 1.0, "a rain cloud overhead grays the mod's sky")
	mod.set_enabled("clouds", false)
	yield(wait(3), "completed")
	ok(sky.material.get_shader_param("overcast") == 0.0, "Clouds switch off: no gray")
	mod.set_enabled("clouds", true)

	var again = load("res://mods/EnvironmentalControls/main.gd").new()
	root.add_child(again)
	ok(again.sky_mode == "time" and again.sky_clouds == false and again.sky_aurora == false, "sky choice is saved and loaded")
	ok(again.sky.aurora == false, "saved aurora choice reaches the sky")
	again.sky.set_mode("game")
	again.queue_free()
	yield(wait(3), "completed")

	mod.set_sky("game")
	yield(wait(5), "completed")
	ok(sky.dome == null and env.ambient_light_sky_contribution == contribution and env.ambient_light_energy == energy, "Game: dome removed, lighting settings restored")
	ok(we.des_color == Color("#ffeed5") or we.des_color == Color("#778688"), "Game: the game's own colors are back in charge")
	mod.set_sky("night")
	yield(wait(3), "completed")
	mod.queue_free()
	yield(wait(3), "completed")
	ok(env.ambient_light_sky_contribution == contribution and we.get_node_or_null("EnvironmentalControlsSky") == null, "removing the mod removes its sky")
	Directory.new().remove("user://environmentalcontrols.json")
	print("SUMMARY fails=", fails)
	quit()
