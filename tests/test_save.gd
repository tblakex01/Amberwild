extends SceneTree
## Real filesystem and UI regression checks. Uses a unique disposable save slot.
## Run: godot --headless --path . --script tests/test_save.gd

var _checks: int = 0
var _failures: int = 0


class ReplacementFailureWorld extends VoxelWorld:
	var fail_restore: bool = false
	func _rename_save_file(from_path: String, to_path: String) -> Error:
		if from_path.ends_with(".tmp") or (fail_restore and from_path.ends_with(".bak")):
			return ERR_FILE_CANT_WRITE
		return super._rename_save_file(from_path, to_path)


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + message)


func _run() -> void:
	var folder: String = "user://save-regression-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var path: String = folder + "/island_world.save"
	var temporary_path: String = path + ".tmp"
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.player.set_physics_process(false)
	game.world.save_path = path
	_check(game.world.SAVE_PATH == "user://island_world.save", "Default save slot must remain unchanged")

	# A missing parent directory causes a real FileAccess.open failure.
	var expected_error: Error
	var probe: FileAccess = FileAccess.open(temporary_path, FileAccess.WRITE)
	expected_error = FileAccess.get_open_error()
	_check(probe == null and expected_error != OK, "Missing test folder must be unwritable")
	_check(game.world.save_world(Vector3.ZERO, Vector3.ZERO) == expected_error, "Open error must reach the caller")
	var save_button: Button = null
	for button: Node in game.menu.find_children("*", "Button", true, false):
		if button.text == "Save world":
			save_button = button
	_check(save_button != null, "Menu must contain the Save world action")
	if save_button == null:
		game.queue_free()
		quit(1)
		return
	save_button.pressed.emit()
	_check(game.menu.visible and not game.hud.visible, "Saving from the title menu must leave it open")
	_check(game.toast.text.begins_with("Save failed"), "Failed save must never claim success in the HUD")
	_check(game.play_button.text == "SAVE FAILED · ENTER THE WILD", "Menu must display a visible failure before play starts")
	_check(not FileAccess.file_exists(path), "Failed first save must not create a save slot")

	_check(DirAccess.make_dir_absolute(folder) == OK, "Test save folder must be created")
	game.start_game()
	var block := Vector3i(-24, 30, -20)
	var position := Vector3(9.5, 25.0, 17.5)
	var rotation := Vector3(-0.3, 0.7, 0.0)
	game.world.set_block(block, 8)
	game.player.position = position
	game.player.camera.rotation.x = rotation.x
	game.player.rotation.y = rotation.y
	var save_key := InputEventKey.new()
	save_key.physical_keycode = KEY_F5
	save_key.pressed = true
	game._unhandled_input(save_key)
	_check(game.toast.text.begins_with("World saved"), "F5 must show success after a successful save")
	_check(game.play_button.text == "SAVED · RESUME EXPLORING", "Successful save must clear earlier failure feedback")
	_check(FileAccess.file_exists(path), "Successful save must create the slot")
	_check(not FileAccess.file_exists(temporary_path), "Successful save must remove the staged file")
	var first_save: PackedByteArray = FileAccess.get_file_as_bytes(path)
	_check(not first_save.is_empty(), "Saved payload must contain bytes")
	game.world.set_block(block, 0)
	var restored: Dictionary = game.world.load_world()
	_check(game.world.get_block(block) == 8, "Placed block must survive save and load")
	_check(restored.get("position") == position, "Player position must survive save and load")
	_check(restored.get("rotation") == rotation, "View rotation must survive save and load")
	_check(restored.get("seed") == 240619, "World seed must survive save and load")

	# Failure after success must replace stale SAVED labels without damaging the slot.
	game.world.set_block(block, 7)
	_check(DirAccess.make_dir_absolute(temporary_path) == OK, "A directory must block the staged save path")
	game._unhandled_input(save_key)
	_check(game.toast.text.begins_with("Save failed") and game.hud.visible, "Failed F5 save must show failure during gameplay")
	game.toggle_menu()
	_check(game.play_button.text == "SAVE FAILED · RESUME EXPLORING", "Opening the menu after failure must not show stale success")
	_check(FileAccess.get_file_as_bytes(path) == first_save, "Open failure must preserve the previous save")
	_check(game.world.get_block(block) == 7, "Failed saving must not alter current edits")
	_check(DirAccess.remove_absolute(temporary_path) == OK, "Blocking directory must be removed")

	# The menu uses the same save result; a subsequent valid save must recover.
	save_button.pressed.emit()
	_check(game.play_button.text == "SAVED · RESUME EXPLORING", "Menu retry must recover from failure")
	_check(game.toast.text.begins_with("World saved"), "Menu retry must show success only after saving")
	_check(FileAccess.get_file_as_bytes(path) != first_save, "Successful retry must replace the old save")
	game.world.set_block(block, 0)
	game.world.load_world()
	_check(game.world.get_block(block) == 7, "Retried save must contain the newer edits")
	_check(game.world.save_world(position, rotation) == OK, "Repeated successful saves must return OK")
	_check(not FileAccess.file_exists(path + ".bak"), "Successful replacement must clean up the backup")

	# Inject a final-rename failure after the prior save has already moved aside.
	# This deterministically covers Windows' non-atomic replacement failure case.
	var failure_world := ReplacementFailureWorld.new()
	root.add_child(failure_world)
	failure_world.save_path = path
	var previous_save: PackedByteArray = FileAccess.get_file_as_bytes(path)
	_check(failure_world.save_world(position, rotation) != OK, "Installation failure must be reported")
	_check(FileAccess.get_file_as_bytes(path) == previous_save, "Failed installation must restore the previous slot")
	_check(not FileAccess.file_exists(temporary_path), "Failed installation must remove the staged file")
	failure_world.fail_restore = true
	_check(failure_world.save_world(position, rotation) != OK, "Rollback failure must still report save failure")
	_check(not FileAccess.file_exists(path), "Injected rollback failure must leave the primary slot absent")
	_check(FileAccess.get_file_as_bytes(path + ".bak") == previous_save, "Failed rollback must retain the recoverable backup")
	game.world.set_block(block, 0)
	var recovered: Dictionary = game.world.load_world()
	_check(game.world.get_block(block) == 7 and recovered.get("position") == position, "Loading must recover an interrupted replacement from backup")
	_check(game.world.save_world(position, rotation) == OK, "Saving must recover when only a backup remains")
	_check(not FileAccess.file_exists(path + ".bak"), "Recovered successful save must clear the backup")
	failure_world.queue_free()

	# A destination directory allows the write but rejects final replacement.
	_check(DirAccess.remove_absolute(path) == OK, "Disposable save must be removed")
	_check(DirAccess.make_dir_absolute(path) == OK, "Directory must block final save replacement")
	_check(game.world.save_world(position, rotation) != OK, "Final replacement failure must reach the caller")
	save_button.pressed.emit()
	_check(game.play_button.text.begins_with("SAVE FAILED"), "Replacement failure must not be reported as success")
	_check(not FileAccess.file_exists(temporary_path), "Replacement failure must clean up the staged file")
	_check(DirAccess.remove_absolute(path) == OK, "Blocking destination directory must be removed")
	_check(DirAccess.remove_absolute(folder) == OK, "Disposable test folder must be removed")
	game.queue_free()
	await process_frame
	if _failures == 0:
		print("PASS: %d save checks (success, open/replace/rollback failure, HUD/menu feedback, recovery, save preservation and round trip)" % _checks)
		quit(0)
	else:
		print("FAILED: %d of %d save checks" % [_failures, _checks])
		quit(1)
