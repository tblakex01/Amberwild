extends SceneTree
## Integration test: real UI signals, filesystem, and actual SceneTree quit.
## Run with --script tests/test_quit.gd -- <menu_cancel|window_cancel|save|discard|failure|retry>
var game
var mode: String
var path: String
var armed := false
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + message)

func _run() -> void:
	mode = OS.get_cmdline_user_args()[0]
	path = "user://quit-test-%s-%d.save" % [mode, OS.get_process_id()]
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.tree_exiting.connect(_on_exit)
	await process_frame
	game.player.set_physics_process(false)
	game.world.save_path = path
	game.world.set_block(Vector3i(-24, 30, -20), 8)
	game.player.position = Vector3(9.5, 25.0, 17.5)
	var button: Button
	for child in game.menu.find_children("*", "Button", true, false):
		if child.text == "Quit": button = child
	check(button != null, "Quit button exists")
	if button == null: quit(1); return
	if mode != "menu_cancel": game.start_game()
	if mode == "window_cancel":
		game.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	else:
		button.pressed.emit()
	await process_frame
	var dialog = game.get("quit_dialog")
	check(dialog != null and dialog.visible, "Quit opens a visible confirmation instead of exiting")
	if dialog == null: quit(1); return
	check(not game.player.controls_enabled, "Dialog disables world input")
	check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "Dialog releases mouse")
	check(not auto_accept_quit, "Window close must not automatically exit")
	if mode.ends_with("cancel"):
		dialog.get_cancel_button().pressed.emit()
		await process_frame
		check(not dialog.visible, "Cancel dismisses dialog")
		check(game.player.controls_enabled == (mode == "window_cancel"), "Cancel restores prior controls")
		check(game.menu.visible == (mode == "menu_cancel"), "Cancel preserves prior menu")
		check(not FileAccess.file_exists(path), "Cancel does not save")
		armed = true
		quit(failures)
	elif mode == "discard":
		armed = true
		dialog.custom_action.emit("discard")
	elif mode == "save":
		armed = true
		dialog.confirmed.emit()
	elif mode in ["failure", "retry"]:
		# Existing save plus an actual blocked staging path, not a mocked error.
		check(game.world.save_world(Vector3.ZERO, Vector3.ZERO) == OK, "Fixture saves")
		var before: PackedByteArray = FileAccess.get_file_as_bytes(path)
		check(DirAccess.make_dir_absolute(path + ".tmp") == OK, "Stage blocker created")
		dialog.confirmed.emit()
		await process_frame
		check(dialog.visible, "Save failure keeps dialog and game open")
		check(dialog.dialog_text.contains("failed"), "Save failure is visible in dialog")
		check(not game.player.controls_enabled, "Failure retains modal input lock")
		check(FileAccess.get_file_as_bytes(path) == before, "Failed quit-save preserves previous save")
		DirAccess.remove_absolute(path + ".tmp")
		armed = true
		if mode == "retry": dialog.confirmed.emit()
		else:
			dialog.get_cancel_button().pressed.emit()
			await process_frame
			check(game.player.controls_enabled, "Cancel after failure restores gameplay")
			quit(failures)
	# Reaching another frame means save/discard did not really quit.
	if mode in ["save", "discard", "retry"]:
		await process_frame
		check(false, "Chosen exit action must terminate the game")
		quit(1)

func _on_exit() -> void:
	check(armed, "Game must not exit before the chosen confirmation")
	if mode in ["save", "retry"]:
		check(FileAccess.file_exists(path), "Save-and-quit writes a file before exit")
		if FileAccess.file_exists(path):
			var file = FileAccess.open(path, FileAccess.READ)
			var data = file.get_var(false)
			file.close()
			check(data.position == Vector3(9.5, 25.0, 17.5), "Saved player position is current")
			check(data.edits.values().has(8), "Saved placed block survives")
	if mode == "discard": check(not FileAccess.file_exists(path), "Discard must not write a save")
	for suffix in ["", ".tmp", ".bak"]:
		if FileAccess.file_exists(path + suffix): DirAccess.remove_absolute(path + suffix)
	if failures == 0: print("PASS: quit " + mode)
