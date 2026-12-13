# Windowed, run inside the decompiled project: drags the button with real input events at several window sizes
# and checks that it stays under the cursor. PCK = absolute path of the built pck.
extends SceneTree

var fails = 0

func _init():
	call_deferred("run")

func secs(t):
	yield(create_timer(t), "timeout")

func mouse(type, at, down = false):
	var e
	if type == "motion":
		e = InputEventMouseMotion.new()
		e.button_mask = BUTTON_MASK_LEFT
	else:
		e = InputEventMouseButton.new()
		e.button_index = BUTTON_LEFT
		e.pressed = down
	e.position = at
	e.global_position = at
	Input.parse_input_event(e)

func run():
	ProjectSettings.load_resource_pack(OS.get_environment("PCK"))
	for n in root.get_children():
		if n.name == "SceneTransition" or n.name == "OptionsMenu":
			for c in n.get_children():
				if c is CanvasItem or c is CanvasLayer:
					c.set("visible", false)
	Directory.new().remove("user://environmentalcontrols.json")
	var mod = load("res://mods/EnvironmentalControls/main.gd").new()
	root.add_child(mod)
	yield(secs(3.5), "completed")
	mod.set_process(false)
	for size in [Vector2(1920, 1080), Vector2(1280, 720), Vector2(2560, 1440), Vector2(1600, 1000)]:
		OS.window_size = size
		yield(secs(0.7), "completed")
		mod.button.visible = true
		mod.button.rect_position = Vector2(56, 380)
		yield(secs(0.2), "completed")
		var to_window = root.get_final_transform()
		var start = to_window.xform(mod.button.rect_position + Vector2(17, 17))
		mouse("button", start, true)
		yield(secs(0.1), "completed")
		var end = start
		for i in range(1, 11):
			end = start + Vector2(30, 12) * i
			mouse("motion", end)
			yield(secs(0.03), "completed")
		var under = to_window.xform(mod.button.rect_position + Vector2(17, 17))
		var good = under.distance_to(end) < 3
		if not good: fails += 1
		print(("ok   " if good else "FAIL ") + str(size) + ": cursor " + str(end) + ", button " + str(under))
		mouse("button", end, false)
		yield(secs(0.2), "completed")
		if mod.menu.visible:
			fails += 1
			print("FAIL a drag opened the menu")
		var at = to_window.xform(mod.button.rect_position + Vector2(17, 17))
		mouse("button", at, true)
		yield(secs(0.1), "completed")
		mouse("button", at, false)
		yield(secs(0.2), "completed")
		var clicked = mod.menu.visible
		if not clicked: fails += 1
		print(("ok   " if clicked else "FAIL ") + str(size) + ": a click opens the menu")
		mod.menu.visible = false
	Directory.new().remove("user://environmentalcontrols.json")
	print("SUMMARY fails=", fails)
	quit()
