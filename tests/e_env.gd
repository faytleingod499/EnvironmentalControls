# Run inside the decompiled game project: godot --path <decomp> -s <this file>
# Loads the packed mod, the real main map and the real rain cloud scene. PCK = absolute path of the built pck.
extends SceneTree

class StandInPlayer extends Spatial:
	var in_rain = true
	var hud = null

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
	net.OWNED_ACTORS = []
	var pd = root.get_node("PlayerData")
	pd.player_options["view_distance"] = 0
	pd.player_options["water"] = 0
	var dir = Directory.new()
	dir.remove("user://environmentalcontrols.json")
	ok(ProjectSettings.load_resource_pack(OS.get_environment("PCK")), "pck loads")
	var world = load("res://Scenes/Map/main_map.tscn").instance()
	root.add_child(world)
	current_scene = world
	var cloud = load("res://Scenes/Entities/RainCloud/raincloud.tscn").instance()
	var tiny = load("res://Scenes/Entities/RainCloud/raincloud_tiny.tscn").instance()
	world.add_child(cloud)
	world.add_child(tiny)
	var mod = load("res://mods/EnvironmentalControls/main.gd").new()
	root.add_child(mod)
	yield(wait(30), "completed")
	var env_node = mod.world_env
	ok(env_node != null, "finds the game's WorldEnvironment")
	var env = env_node.environment
	var parts = [cloud.get_node("Particles"), cloud.get_node("Particles_sheet")]
	var mesh = cloud.get_node("mesh")
	var audio = cloud.get_node("AudioStreamPlayer3D")
	ok(parts[0].visible and mesh.visible and env.fog_enabled and not audio.stream_paused, "defaults change nothing")

	mod.set_enabled("rain", false)
	ok(not parts[0].visible and not parts[1].visible and audio.stream_paused, "rain off: no drops, sound paused")
	ok(not tiny.get_node("Particles").visible and tiny.get_node("AudioStreamPlayer3D").stream_paused, "rain off: tiny cloud too")
	ok(mesh.visible and env.fog_enabled and cloud.get_node("Particles_fog").visible, "rain off leaves clouds and fog")

	mod.set_enabled("fog", false)
	ok(not env.fog_enabled and not cloud.get_node("Particles_fog").visible, "fog off: haze and mist gone")

	var me = StandInPlayer.new()
	me.add_to_group("controlled_player")
	world.add_child(me)
	env_node._rain_env(true)
	mod.set_enabled("clouds", false)
	yield(wait(5), "completed")
	ok(not mesh.visible and not tiny.get_node("mesh").visible, "clouds off: cloud models hidden")
	ok(env_node.des_color == Color("#ffeed5") and env_node.des_light == 0.12, "clouds off under rain: clear light")
	ok(env_node.des_fog == env_node.default_fog and env_node.des_fog_end == env_node.default_fog_end, "clouds off under rain: clear-day distance")
	ok(me.in_rain and not env_node.rain, "player still counts as in the rain, sky is in its clear state")
	# what the HUD's winter sky does each frame
	if not env_node.rain:
		env_node.des_color = Color("#e9eef2")
	yield(wait(5), "completed")
	ok(env_node.des_color == Color("#e9eef2"), "another mod's clear-sky color is left alone")
	env_node._rain_env(true)
	yield(wait(5), "completed")
	ok(not env_node.rain and env_node.des_fog == env_node.default_fog, "walking under a new cloud stays clear")

	var late = load("res://Scenes/Entities/RainCloud/raincloud.tscn").instance()
	world.add_child(late)
	yield(wait(5), "completed")
	ok(not late.get_node("Particles").visible and not late.get_node("mesh").visible and late.get_node("AudioStreamPlayer3D").stream_paused, "a cloud that spawns later is covered")

	mod.set_enabled("clouds", true)
	ok(mesh.visible and env_node.des_color == Color("#778688") and env_node.des_light == 0.06 and env_node.des_fog == 25 and env_node.des_fog_end == 75, "clouds on: rain gloom back")
	mod.set_enabled("rain", true)
	mod.set_enabled("fog", true)
	ok(parts[0].visible and env.fog_enabled and not audio.stream_paused and cloud.get_node("Particles_fog").visible, "everything restored")

	me.in_rain = false
	mod.set_enabled("clouds", false)
	mod.set_enabled("clouds", true)
	ok(not env_node.rain and env_node.des_light == 0.12, "clouds on after leaving the rain: clear")
	mod.set_enabled("rain", false)
	var second = load("res://mods/EnvironmentalControls/main.gd").new()
	root.add_child(second)
	ok(second.enabled.rain == false and second.enabled.fog == true, "choices are saved and loaded")
	second.queue_free()
	yield(wait(2), "completed")
	mod.queue_free()
	yield(wait(2), "completed")
	ok(parts[0].visible and not audio.stream_paused, "removing the mod restores the weather")
	dir.remove("user://environmentalcontrols.json")
	print("SUMMARY fails=", fails)
	quit()
