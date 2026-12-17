extends Node
# Environmental Controls: turn rain, clouds and fog off, on your own game only.
# Nothing is sent to anyone. Weather still happens (rain fish, quests), you just do not see or hear it.

const VERSION = "1.2.0"
const CONFIG_PATH = "user://environmentalcontrols.json"
const HID = "envc_hid"                # marks what this mod changed, so only that is put back
const OPTIONS = [
	["rain", "Rain", "Falling rain and the rain sound"],
	["clouds", "Clouds", "Rain clouds and the gloom under them"],
	["fog", "Fog", "Distance haze and the mist under rain clouds"],
]

var enabled = {"rain": true, "clouds": true, "fog": true}
var button_pos = Vector2(56, 380)

const SKIES = [
	["game", "Game", "The game's own sky (and any other sky mod)"],
	["day", "Day", "Deep blue sky, sun and a few clouds"],
	["night", "Night", "Stars, the Milky Way and the moon"],
	["time", "Real time", "Follows your own clock, with sunrise and sunset"],
]

var sky_mode = "game"
var sky_clouds = true
var sky_aurora = true
var sky
var sky_buttons = {}
var sky_clouds_button
var sky_aurora_button

var world_env = null
var search_wait = 0.0
var overcast_cleared = false

var layer
var button
var menu
var toggles = {}
var pressed = false
var dragging = false
var btn_hover = false
var press_pos = Vector2()
var drag_offset = Vector2()


func _ready():
	_load_config()
	sky = load("res://mods/EnvironmentalControls/sky.gd").new()
	add_child(sky)
	sky.clouds = sky_clouds
	sky.aurora = sky_aurora
	sky.set_mode(sky_mode, true)
	_build_ui()
	print("[EnvironmentalControls] version ", VERSION, " loaded")


func _exit_tree():
	enabled = {"rain": true, "clouds": true, "fog": true}
	sky.set_mode("game")
	_apply()


func _process(delta):
	search_wait -= delta
	if (world_env == null or not is_instance_valid(world_env)) and search_wait <= 0.0:
		search_wait = 1.0
		world_env = _find_world_env()
	sky.advance(delta)
	_apply()
	sky.world_env = world_env
	sky.apply()
	_update_button()


func set_enabled(key, on):
	enabled[key] = on
	_apply()
	_refresh_menu()
	_save_config()


func set_sky(mode):
	sky_mode = mode
	sky.world_env = world_env
	sky.set_mode(mode)
	_refresh_menu()
	_save_config()


func set_sky_aurora(on):
	sky_aurora = on
	sky.aurora = on
	_refresh_menu()
	_save_config()


func set_sky_clouds(on):
	sky_clouds = on
	sky.clouds = on
	_refresh_menu()
	_save_config()


# --- the weather ---

func _apply():
	for cloud in get_tree().get_nodes_in_group("raincloud"):
		_show(cloud.get_node_or_null("Particles"), enabled.rain)
		_show(cloud.get_node_or_null("Particles_sheet"), enabled.rain)
		_show(cloud.get_node_or_null("Particles_fog"), enabled.fog)
		_show(cloud.get_node_or_null("mesh"), enabled.clouds)
		_hear(cloud.get_node_or_null("AudioStreamPlayer3D"), enabled.rain)
	_apply_env()


func _show(node, on):
	if node == null:
		return
	if not on and node.visible:
		node.visible = false
		node.set_meta(HID, true)
	elif on and node.has_meta(HID):
		node.visible = true
		node.remove_meta(HID)


func _hear(player, on):
	if player == null:
		return
	if not on and not player.stream_paused:
		player.stream_paused = true
		player.set_meta(HID, true)
	elif on and player.has_meta(HID):
		player.stream_paused = false
		player.remove_meta(HID)


func _apply_env():
	if world_env == null or not is_instance_valid(world_env) or world_env.environment == null:
		return
	var env = world_env.environment
	if not enabled.fog and env.fog_enabled:
		env.fog_enabled = false
		env.set_meta(HID, true)
	elif enabled.fog and env.has_meta(HID):
		env.fog_enabled = true
		env.remove_meta(HID)

	# the game dims and grays everything while you stand under a rain cloud. Put its sky into the
	# clear-weather state instead, so mods that only color a clear sky (snow themes) still can.
	if not enabled.clouds and world_env.rain:
		world_env._rain_env(false, true)
		overcast_cleared = true
	elif enabled.clouds and overcast_cleared:
		overcast_cleared = false
		world_env._rain_env(_player_in_rain(), true)


func _player_in_rain():
	var list = get_tree().get_nodes_in_group("controlled_player")
	return not list.empty() and list[0].get("in_rain") == true


func _find_world_env():
	var scene = get_tree().current_scene
	if scene == null:
		return null
	var found = scene.find_node("WorldEnvironment", true, false)
	if found != null and found.get("des_color") != null and found.has_method("_rain_env"):
		return found
	return null


# --- the button and the menu ---

func _get_hud():
	var list = get_tree().get_nodes_in_group("controlled_player")
	if list.empty():
		return null
	var hud = list[0].get("hud")
	if hud == null or not is_instance_valid(hud):
		return null
	return hud


func _build_ui():
	layer = CanvasLayer.new()
	layer.layer = 3
	add_child(layer)

	button = Control.new()
	button.rect_size = Vector2(34, 34)
	button.rect_position = button_pos
	button.visible = false
	button.connect("draw", self, "_draw_button")
	button.connect("gui_input", self, "_on_button_input")
	button.connect("mouse_entered", self, "_on_button_hover", [true])
	button.connect("mouse_exited", self, "_on_button_hover", [false])
	layer.add_child(button)
	_add_tooltip(button, "Environment", "Click (or press F8) for weather and sky. Drag to move this button")

	menu = PanelContainer.new()
	menu.visible = false
	menu.add_stylebox_override("panel", _glass(Color(0.06, 0.12, 0.18, 0.85), Color(0.55, 1.0, 1.0, 0.45), 10))
	layer.add_child(menu)
	var column = VBoxContainer.new()
	column.add_constant_override("separation", 6)
	column.rect_min_size = Vector2(230, 0)
	menu.add_child(column)

	var head = HBoxContainer.new()
	column.add_child(head)
	var title = Label.new()
	title.text = "Environmental Controls"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_color_override("font_color", Color(0.75, 0.95, 1.0))
	head.add_child(title)
	var close = _button("x")
	close.connect("pressed", self, "_close_menu")
	head.add_child(close)

	for option in OPTIONS:
		var b = _button("")
		_add_tooltip(b, option[1], option[2])
		b.connect("pressed", self, "_on_toggle", [option[0]])
		column.add_child(b)
		toggles[option[0]] = b
	column.add_child(HSeparator.new())
	var sky_title = Label.new()
	sky_title.text = "Sky"
	sky_title.add_color_override("font_color", Color(0.75, 0.95, 1.0))
	column.add_child(sky_title)
	var grid = GridContainer.new()
	grid.columns = 2
	grid.add_constant_override("hseparation", 6)
	grid.add_constant_override("vseparation", 6)
	column.add_child(grid)
	for choice in SKIES:
		var b = _button(choice[1])
		_add_tooltip(b, choice[1], choice[2])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.connect("pressed", self, "set_sky", [choice[0]])
		grid.add_child(b)
		sky_buttons[choice[0]] = b
	sky_clouds_button = _button("")
	_add_tooltip(sky_clouds_button, "Sky clouds", "The white clouds painted on the Day, Night and Real time skies")
	sky_clouds_button.connect("pressed", self, "_on_sky_clouds")
	column.add_child(sky_clouds_button)
	sky_aurora_button = _button("")
	_add_tooltip(sky_aurora_button, "Aurora", "Northern lights in the night sky, on Night and after dark on Real time")
	sky_aurora_button.connect("pressed", self, "_on_sky_aurora")
	column.add_child(sky_aurora_button)
	_refresh_menu()


func _on_sky_aurora():
	set_sky_aurora(not sky_aurora)


func _on_sky_clouds():
	set_sky_clouds(not sky_clouds)


# the game's own hover box (the one the backpack uses), like the other mods
func _add_tooltip(control, header, body):
	var path = "res://Scenes/Singletons/Tooltips/tooltip_node.tscn"
	var box = get_node_or_null("/root/Tooltip")
	var scene = load(path) if ResourceLoader.exists(path) else null
	if scene == null or box == null:
		control.hint_tooltip = body    # no game hover box here, the plain one will do
		return
	var tip = scene.instance()
	tip.header = "[color=#6a4420]" + header + "[/color]"
	tip.body = body
	control.add_child(tip)
	# let the button itself take the mouse, so it still lights up, clicks and drags
	tip.disconnect("mouse_entered", box, "_hover_enter")
	tip.disconnect("mouse_exited", box, "_hover_exit")
	tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	control.connect("mouse_entered", box, "_hover_enter", [tip])
	control.connect("mouse_exited", box, "_hover_exit", [tip])


func _button(text):
	var b = Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	var edge = Color(0.55, 1.0, 1.0, 0.5)
	b.add_stylebox_override("normal", _glass(Color(0.2, 0.9, 0.95, 0.16), edge, 8))
	b.add_stylebox_override("hover", _glass(Color(0.3, 1.0, 1.0, 0.30), edge, 8))
	b.add_stylebox_override("pressed", _glass(Color(0.3, 1.0, 1.0, 0.45), edge, 8))
	for state in ["font_color", "font_color_hover", "font_color_pressed"]:
		b.add_color_override(state, Color(1, 1, 1))
	return b


func _glass(fill, edge, radius):
	var box = StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(1)
	box.set_corner_radius_all(radius)
	for side in [MARGIN_LEFT, MARGIN_RIGHT]:
		box.set_default_margin(side, 8)
	for side in [MARGIN_TOP, MARGIN_BOTTOM]:
		box.set_default_margin(side, 5)
	return box


func _refresh_menu():
	for option in OPTIONS:
		if toggles.has(option[0]):
			toggles[option[0]].text = option[1] + ": " + ("On" if enabled[option[0]] else "Off")
	var edge = Color(0.55, 1.0, 1.0, 0.5)
	for key in sky_buttons.keys():
		var chosen = key == sky_mode
		var fill = Color(0.1, 0.75, 0.85, 0.75) if chosen else Color(0.2, 0.9, 0.95, 0.10)
		sky_buttons[key].add_stylebox_override("normal", _glass(fill, Color(1, 1, 1, 0.9) if chosen else edge, 8))
	if sky_clouds_button != null:
		sky_clouds_button.text = "Sky clouds: " + ("On" if sky_clouds else "Off")
		sky_clouds_button.disabled = sky_mode == "game"
	if sky_aurora_button != null:
		sky_aurora_button.text = "Aurora: " + ("On" if sky_aurora else "Off")
		sky_aurora_button.disabled = sky_mode == "game"


func _on_toggle(key):
	set_enabled(key, not enabled[key])


func _close_menu():
	menu.visible = false


func _toggle_menu():
	menu.visible = not menu.visible
	if menu.visible:
		var screen = get_viewport().get_visible_rect().size
		var size = menu.get_combined_minimum_size()
		var pos = button.rect_position + Vector2(42, 0)
		if pos.x + size.x > screen.x:
			pos.x = button.rect_position.x - size.x - 8
		pos.y = clamp(pos.y, 0, max(0, screen.y - size.y))
		menu.rect_position = pos


func _update_button():
	var hud = _get_hud()
	var show = hud != null and hud.get("menu") == 0 and hud.get("hud_hidden") != true
	if show:
		var popups = hud.get("popups")
		show = typeof(popups) != TYPE_ARRAY or popups.empty()
	button.visible = show
	if not show:
		menu.visible = false
	button.update()


# same glass look as the EtherPets paw, the Plushie bear and the Magic Rods button
func _draw_button():
	var box = button.rect_size
	var fill = Color(0.3, 1.0, 1.0, 0.30 if btn_hover else 0.16)
	if menu.visible:
		fill = Color(0.3, 1.0, 1.0, 0.45)
	var edge = Color(0.55, 1.0, 1.0, 0.8 if btn_hover else 0.5)
	var style = _glass(fill, edge, 8)
	button.draw_style_box(style, Rect2(Vector2(), box))
	var white = Color(1, 1, 1, 0.95)
	var soft = Color(0.75, 0.95, 1.0, 0.95)
	button.draw_circle(Vector2(21, 13), 6.5, soft)     # sun
	button.draw_circle(Vector2(11, 21), 5.0, white)    # cloud
	button.draw_circle(Vector2(17, 18), 6.5, white)
	button.draw_circle(Vector2(23, 22), 4.5, white)
	button.draw_rect(Rect2(11, 21, 12, 5.5), white)
	if not (enabled.rain and enabled.clouds and enabled.fog):
		button.draw_line(Vector2(7, 28), Vector2(28, 7), Color(1.0, 0.35, 0.35, 0.95), 2.2, true)


func _on_button_hover(inside):
	btn_hover = inside
	button.update()


func _on_button_input(event):
	if event is InputEventMouseButton and event.button_index == BUTTON_LEFT and event.pressed:
		pressed = true
		dragging = false
		# the viewport's mouse position, not the event's: that one is in window pixels, which
		# differ from screen positions whenever the window is not 1920x1080
		press_pos = button.get_global_mouse_position()
		drag_offset = button.rect_position - press_pos
		button.accept_event()


func _input(event):
	if not pressed:
		return
	if event is InputEventMouseMotion:
		var mouse = button.get_global_mouse_position()
		if mouse.distance_to(press_pos) > 6:
			dragging = true
		if dragging:
			var screen = get_viewport().get_visible_rect().size
			var pos = mouse + drag_offset
			button.rect_position = Vector2(clamp(pos.x, 0, screen.x - 34), clamp(pos.y, 0, screen.y - 34))
			menu.visible = false
	elif event is InputEventMouseButton and event.button_index == BUTTON_LEFT and not event.pressed:
		pressed = false
		if dragging:
			button_pos = button.rect_position
			_save_config()
		else:
			_toggle_menu()


func _unhandled_key_input(event):
	if event.pressed and not event.echo and event.scancode == KEY_F8 and button.visible:
		var hud = _get_hud()
		if hud != null and hud.get("using_chat") != true:
			_toggle_menu()


# --- settings ---

func _load_config():
	var file = File.new()
	if file.open(CONFIG_PATH, File.READ) != OK:
		return
	var parsed = JSON.parse(file.get_as_text())
	file.close()
	if parsed.error != OK or typeof(parsed.result) != TYPE_DICTIONARY:
		return
	var data = parsed.result
	for key in enabled.keys():
		if typeof(data.get(key)) == TYPE_BOOL:
			enabled[key] = data[key]
	if typeof(data.get("sky")) == TYPE_STRING and data.sky in ["game", "day", "night", "time"]:
		sky_mode = data.sky
	if typeof(data.get("sky_clouds")) == TYPE_BOOL:
		sky_clouds = data.sky_clouds
	if typeof(data.get("sky_aurora")) == TYPE_BOOL:
		sky_aurora = data.sky_aurora
	if typeof(data.get("x")) == TYPE_REAL and typeof(data.get("y")) == TYPE_REAL:
		button_pos = Vector2(data.x, data.y)


func _save_config():
	button.update()
	var file = File.new()
	if file.open(CONFIG_PATH, File.WRITE) != OK:
		return
	var data = enabled.duplicate()
	data["sky"] = sky_mode
	data["sky_clouds"] = sky_clouds
	data["sky_aurora"] = sky_aurora
	data["x"] = button_pos.x
	data["y"] = button_pos.y
	file.store_string(to_json(data))
	file.close()
