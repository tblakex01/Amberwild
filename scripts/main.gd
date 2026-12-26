extends Node3D

var world: VoxelWorld
var player: SandboxPlayer
var day_night: AmberwildDayNight
var world_environment: Environment
var world_sky: ProceduralSkyMaterial
var world_sun: DirectionalLight3D
var cloud_material: StandardMaterial3D
var expedition_status: Label
var expedition_refresh := 0.0
var discovered_sites: Dictionary = {}
var menu: Control
var hud: Control
var info: Label
var toast: Label
var unsaved_indicator: PanelContainer
var title_label: Label
var play_button: Button
var quit_dialog: ConfirmationDialog
var _quit_controls_enabled := false
var _quit_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_VISIBLE
var started := false
var toast_time := 0.0
var elapsed := 0.0
var cloud_root: Node3D
var slots: Array[PanelContainer] = []
var selected_label: Label
const CREAM := Color("f5e9cf")
const INK := Color("18343a")

func _ready() -> void:
	get_tree().auto_accept_quit = false
	create_environment()
	world = VoxelWorld.new()
	add_child(world)
	world.generate(240619)
	player = SandboxPlayer.new()
	player.world = world
	add_child(player)
	player.position = world.spawn_position()
	player.rotation.y = 0.42
	player.camera.rotation.x = -0.20
	player.selection_changed.connect(update_selection)
	player.status_changed.connect(show_toast)
	day_night = AmberwildDayNight.new()
	day_night.name = "DayNight"
	add_child(day_night)
	day_night.setup(world_environment, world_sky, world_sun, world, player)
	create_ui()
	world.unsaved_block_edits_changed.connect(_update_unsaved_indicator)
	_update_unsaved_indicator(world.has_unsaved_block_edits)
	player.controls_enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	update_selection(1)
	hud.hide()
	if "--release-smoke-test" in OS.get_cmdline_user_args():
		call_deferred("_release_smoke_test")

# Runs only when explicitly requested by the release pipeline. No save writes.
func _release_smoke_test() -> void:
	if not is_instance_valid(world) or not is_instance_valid(player) or not is_instance_valid(day_night) or not is_instance_valid(menu):
		push_error("Release smoke: missing game components")
		get_tree().quit(1)
		return
	if world.world_seed != 240619 or world.landmarks.size() != 2 or world.treasures_remaining() != 4 or not menu.visible:
		push_error("Release smoke: terrain or menu failed startup checks")
		get_tree().quit(1)
		return
	start_game()
	if menu.visible or not player.controls_enabled:
		push_error("Release smoke: start game failed")
		get_tree().quit(1)
		return
	print("AMBERWILD_RELEASE_SMOKE_PASS")
	get_tree().quit(0)

func create_environment() -> void:
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	world_environment = env
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	world_sky = sky_material
	sky_material.sky_top_color = Color("376881")
	sky_material.sky_horizon_color = Color("b6d6cc")
	sky_material.ground_bottom_color = Color("355568")
	sky_material.ground_horizon_color = Color("b6d6cc")
	sky_material.sun_angle_max = 12.0
	sky.sky_material = sky_material
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c1d9cf")
	env.ambient_light_energy = 0.30
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.background_energy_multiplier = 0.65
	env.fog_enabled = true
	env.fog_light_color = Color("b9d9cc")
	env.fog_density = 0.004
	env_node.environment = env
	add_child(env_node)
	var sun := DirectionalLight3D.new()
	world_sun = sun
	sun.rotation_degrees = Vector3(-40,-30,0)
	sun.light_color = Color("ffe0a2")
	sun.light_energy = 0.8
	sun.shadow_enabled = true
	sun.shadow_bias = 0.08
	sun.shadow_normal_bias = 1.5
	sun.directional_shadow_max_distance = 95
	add_child(sun)
	cloud_root = Node3D.new()
	add_child(cloud_root)
	var rng := RandomNumberGenerator.new()
	rng.seed = 71
	var mat := StandardMaterial3D.new()
	cloud_material = mat
	mat.albedo_color = Color("e6e9d9")
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for i in range(26):
		var cloud := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(rng.randf_range(6,17),1.2,rng.randf_range(3,8))
		cloud.mesh = mesh
		cloud.material_override = mat
		cloud.position = Vector3(rng.randf_range(-100,100),rng.randf_range(38,44),rng.randf_range(-100,100))
		cloud_root.add_child(cloud)

func panel_style(color: Color, border: Color = Color.TRANSPARENT, width: int = 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(8)
	s.content_margin_left = 16
	s.content_margin_right = 16
	s.content_margin_top = 12
	s.content_margin_bottom = 12
	return s

func label(text: String, size: int, color: Color = CREAM) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size",size)
	l.add_theme_color_override("font_color",color)
	l.add_theme_color_override("font_shadow_color",Color(0.03,0.08,0.08,0.9))
	l.add_theme_constant_override("shadow_offset_y",2)
	l.add_theme_constant_override("shadow_offset_x",1)
	return l

func create_ui() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(root)
	var theme := Theme.new()
	theme.default_font_size = 18
	root.theme = theme
	hud = Control.new()
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hud)
	var brand := label("AMBERWILD",26)
	brand.position = Vector2(34,28)
	hud.add_child(brand)
	var subtitle := label("A SMALL WORLD.  ENDLESS POSSIBILITIES.",11,Color("d4dfd1"))
	subtitle.position = Vector2(36,62)
	hud.add_child(subtitle)
	unsaved_indicator = PanelContainer.new()
	unsaved_indicator.name = "UnsavedBlockEdits"
	unsaved_indicator.position = Vector2(35,87)
	unsaved_indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var unsaved_style := panel_style(Color(0.06,0.12,0.13,0.92),Color("e7b66a"),1)
	unsaved_style.content_margin_top = 5
	unsaved_style.content_margin_bottom = 5
	unsaved_style.content_margin_left = 10
	unsaved_style.content_margin_right = 10
	unsaved_indicator.add_theme_stylebox_override("panel",unsaved_style)
	var unsaved_text := label("UNSAVED BLOCK EDITS  •  F5 TO SAVE",12,Color("f1c77a"))
	unsaved_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	unsaved_indicator.add_child(unsaved_text)
	hud.add_child(unsaved_indicator)
	unsaved_indicator.hide()
	expedition_status = label("RELIC HUNT", 13, Color("d6efe3"))
	expedition_status.name = "ExpeditionStatus"
	expedition_status.position = Vector2(36,124)
	expedition_status.add_theme_constant_override("line_spacing", 4)
	expedition_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(expedition_status)
	info = label("",14)
	info.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	info.position = Vector2(-320,32)
	info.size.x = 286
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hud.add_child(info)
	var cross := label("+",30)
	cross.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	cross.position = Vector2(-10,-23)
	cross.add_theme_color_override("font_shadow_color",Color("203c3a"))
	cross.add_theme_constant_override("shadow_offset_x",1)
	cross.add_theme_constant_override("shadow_offset_y",1)
	hud.add_child(cross)
	var bottom := VBoxContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bottom.position = Vector2(-320,-176)
	bottom.size = Vector2(640,164)
	bottom.add_theme_constant_override("separation",10)
	hud.add_child(bottom)
	selected_label = label("MEADOW",16)
	selected_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bottom.add_child(selected_label)
	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation",7)
	bottom.add_child(bar)
	for i in range(1,9):
		var slot := PanelContainer.new()
		slot.custom_minimum_size = Vector2(64,67)
		bar.add_child(slot)
		slots.append(slot)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation",3)
		slot.add_child(v)
		var swatch := ColorRect.new()
		swatch.color = VoxelWorld.BLOCK_COLORS[i]
		swatch.custom_minimum_size = Vector2(28,26)
		swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(swatch)
		var n := label(str(i),12)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(n)
	var hints := label("LMB  Break     RMB  Build     1–8  Blocks     F  Fly     N  Time     Esc  Menu",14)
	hints.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bottom.add_child(hints)
	var build_hints := label("Ctrl+Z  Undo     Ctrl+Y  Redo     B  Blueprint corners     V  Paste",12,Color("b2c4b7"))
	build_hints.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bottom.add_child(build_hints)
	toast = label("",19)
	toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	toast.position = Vector2(-300,102)
	toast.size.x = 600
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud.add_child(toast)
	menu = Control.new()
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(menu)
	var veil := ColorRect.new()
	veil.color = Color(0.025,0.075,0.075,0.42)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu.add_child(veil)
	var card := PanelContainer.new()
	card.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	card.position = Vector2(-290,-360)
	card.size = Vector2(580,720)
	card.add_theme_stylebox_override("panel",panel_style(Color(0.045,0.11,0.12,0.95),Color("718b75"),1))
	menu.add_child(card)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation",13)
	card.add_child(content)
	var tag := label("DAWN OF THE RELICS  /  CREATIVE VOXEL SANDBOX",13,Color("e7b66a"))
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(tag)
	title_label = label("AMBERWILD",46)
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(title_label)
	var desc := label("Wander moonlit groves. Explore forgotten ruins.\nMake a little world your own.",17,Color("c1d2c3"))
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(desc)
	var spacer := Control.new()
	spacer.custom_minimum_size.y = 8
	content.add_child(spacer)
	play_button = make_button("ENTER THE WILD",start_game,true)
	content.add_child(play_button)
	content.add_child(make_button("Save world",save_game))
	content.add_child(make_button("Load saved world",load_game))
	content.add_child(make_button("Return to spawn",respawn))
	var help := label("WASD / arrows   Move     •     Mouse   Look\nSpace   Jump / ascend     •     Shift   Sprint / descend\nF   Flight     •     N   Cycle day/night     •     Middle   Pick block\nCtrl+Z/Y   Undo/redo     •     B   Copy corners     •     V   Paste\nF5   Save     •     F9   Load     •     F11   Fullscreen",14,Color("b2c4b7"))
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help.add_theme_constant_override("line_spacing",8)
	content.add_child(help)
	content.add_child(make_button("Quit",request_quit))
	var foot := label("Dawn of the Relics  /  Seed 240619",11,Color("889e91"))
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(foot)
	quit_dialog = ConfirmationDialog.new()
	quit_dialog.title = "Leave Amberwild?"
	quit_dialog.dialog_text = "Save your world before leaving?"
	quit_dialog.ok_button_text = "Save and quit"
	quit_dialog.cancel_button_text = "Cancel"
	quit_dialog.dialog_hide_on_ok = false
	quit_dialog.add_button("Quit without saving", false, "discard")
	quit_dialog.confirmed.connect(_save_and_quit)
	quit_dialog.canceled.connect(_cancel_quit)
	quit_dialog.custom_action.connect(_quit_action)
	add_child(quit_dialog)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_instance_valid(quit_dialog):
		request_quit()

func request_quit() -> void:
	if quit_dialog.visible:
		return
	_quit_controls_enabled = player.controls_enabled
	_quit_mouse_mode = Input.mouse_mode
	player.controls_enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	quit_dialog.dialog_text = "Save your world before leaving?"
	quit_dialog.popup_centered(Vector2i(520, 160))
	# Cancel is the safe keyboard default; do not accidentally discard edits.
	quit_dialog.get_cancel_button().grab_focus()

func _cancel_quit() -> void:
	quit_dialog.hide()
	player.controls_enabled = _quit_controls_enabled
	Input.mouse_mode = _quit_mouse_mode

func _save_and_quit() -> void:
	if save_game() == OK:
		get_tree().quit()
	else:
		quit_dialog.dialog_text = "Save failed. Your game is still open.\nCheck disk space or permissions, then retry or cancel."

func _quit_action(action: StringName) -> void:
	if action == &"discard":
		get_tree().quit()

func make_button(text: String, callback: Callable, primary: bool = false) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 45
	button.add_theme_color_override("font_color",INK if primary else CREAM)
	button.add_theme_color_override("font_hover_color",INK if primary else Color.WHITE)
	button.add_theme_stylebox_override("normal",panel_style(Color("e7b66a") if primary else Color("234047")))
	button.add_theme_stylebox_override("hover",panel_style(Color("f5d493") if primary else Color("34575b")))
	button.add_theme_stylebox_override("pressed",panel_style(Color("c49554") if primary else Color("152b30")))
	button.pressed.connect(callback)
	return button

func start_game() -> void:
	started = true
	menu.hide()
	hud.show()
	player.controls_enabled = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	play_button.text = "RESUME EXPLORING"
	_update_expedition_status()
	show_toast("Welcome to Amberwild · F to fly · N to cycle daylight")

func toggle_menu() -> void:
	if menu.visible:
		start_game()
	else:
		menu.show()
		hud.hide()
		player.controls_enabled = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _unhandled_input(event: InputEvent) -> void:
	if quit_dialog.visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_ESCAPE: toggle_menu()
			KEY_F5: save_game()
			KEY_F9: load_game()
			KEY_N:
				if not menu.visible:
					day_night.advance_to_next_phase()
			KEY_F12: capture_screenshot()
			KEY_F11:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN)

func save_game() -> Error:
	var error: Error = world.save_world(player.position,Vector3(player.camera.rotation.x,player.rotation.y,0))
	if error != OK:
		show_toast("Save failed · Check disk space or permissions")
		play_button.text = "SAVE FAILED · " + ("RESUME EXPLORING" if started else "ENTER THE WILD")
		return error
	show_toast("World saved · Your next adventure starts here")
	play_button.text = "SAVED · " + ("RESUME EXPLORING" if started else "ENTER THE WILD")
	return OK

func load_game() -> void:
	var state: Dictionary = world.load_world()
	if state.is_empty():
		show_toast("No saved world yet · Press F5 to save")
		play_button.text = "NO SAVE YET · ENTER THE WILD"
		return
	if state.has("position"):
		player.position = state.position
	if state.has("rotation"):
		player.camera.rotation.x = state.rotation.x
		player.rotation.y = state.rotation.y
	player.velocity = Vector3.ZERO
	player.reset_build_tools()
	discovered_sites.clear()
	start_game()
	show_toast("Saved world restored")

func respawn() -> void:
	player.position = world.spawn_position()
	player.velocity = Vector3.ZERO
	start_game()
	show_toast("Back at the beginning · A fresh perspective")

func _update_unsaved_indicator(has_unsaved_edits: bool) -> void:
	unsaved_indicator.visible = has_unsaved_edits

func update_selection(id: int) -> void:
	if selected_label == null: return
	selected_label.text = VoxelWorld.BLOCK_NAMES[id].to_upper()
	for i in range(slots.size()):
		slots[i].add_theme_stylebox_override("panel",panel_style(Color(0.08,0.17,0.18,0.9),Color("f1c77a") if i + 1 == id else Color("5d7974"),3 if i + 1 == id else 1))

func show_toast(text: String) -> void:
	if toast == null: return
	toast.text = text
	toast_time = 4.0

func _cardinal(direction: Vector3) -> String:
	var octants := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	return octants[posmod(roundi(atan2(direction.x, -direction.z) * 4.0 / PI), 8)]

func _update_expedition_status() -> void:
	var remaining: int = world.treasures_remaining()
	var lines := "RELIC HUNT · %d/%d TREASURE CRYSTALS REMAIN" % [remaining, world.treasures_total()]
	var near: Dictionary = world.landmark_status(player.position)
	var target: Dictionary = world.available_landmark_status(player.position)
	if remaining == 0:
		lines = "RELIC HUNT COMPLETE · ALL TREASURE CRYSTALS RECOVERED"
	if near.get("inside",false):
		var site_name := str(near.get("name", "Unknown Ruin"))
		lines += "\nINSIDE %s · %d CRYSTALS REMAIN" % [site_name.to_upper(), int(near.get("treasure_remaining",0))]
		if not discovered_sites.has(site_name):
			discovered_sites[site_name] = true
			show_toast("Discovered · " + site_name)
		if near.get("treasure_remaining",0) == 0 and not target.is_empty():
			lines += "\nNEXT: %s · %d m · %s" % [str(target.name).to_upper(), roundi(target.distance), _cardinal(target.position - player.position)]
	elif not target.is_empty():
		lines += "\n%s · %d m · %s" % [str(target.name).to_upper(), roundi(target.distance), _cardinal(target.position - player.position)]
	expedition_status.text = lines

func _process(delta: float) -> void:
	elapsed += delta
	if cloud_root: cloud_root.position.x = sin(elapsed * 0.014) * 5.0
	if cloud_material and world_sun:
		cloud_material.albedo_color = Color("27354d").lerp(Color("e6e9d9"), clampf(world_sun.light_energy / 1.12,0.0,1.0))
	if player and info:
		info.text = ("FREE FLIGHT" if player.flying else "ON FOOT") + "  /  CREATIVE\n%03d  %03d  %03d · %s\n%s" % [player.position.x,player.position.y,player.position.z,_cardinal(-player.camera.global_basis.z),day_night.time_label()]
	expedition_refresh -= delta
	if started and expedition_status and expedition_refresh <= 0.0:
		expedition_refresh = 0.25
		_update_expedition_status()
	if toast:
		toast_time -= delta
		toast.modulate.a = clampf(toast_time,0,1)

func capture_screenshot() -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var folder := "res://captures" if OS.has_feature("editor") else "user://captures"
	DirAccess.make_dir_recursive_absolute(folder)
	var destination := folder + "/Amberwild-screenshot.png"
	var error := image.save_png(destination)
	show_toast("Screenshot saved to the captures folder" if error == OK else "Screenshot could not be saved")
