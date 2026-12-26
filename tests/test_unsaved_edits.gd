extends SceneTree
## Verify the real HUD and world save/load behavior in a disposable slot.
var _checks := 0
var _failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + message)

func _run() -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.player.set_physics_process(false)
	game.start_game()
	var indicator := game.hud.get_node_or_null("UnsavedBlockEdits") as Control
	_check(indicator != null, "Gameplay HUD must provide an unsaved block edits indicator")
	if indicator == null:
		game.queue_free()
		await process_frame
		quit(1)
		return
	var folder := "user://unsaved-edits-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var path := folder + "/island_world.save"
	game.world.save_path = path
	var block := Vector3i(-24, 30, -20)
	_check(not indicator.visible, "Fresh world must start with no unsaved block edit indicator")
	_check(game.world.get_block(block) == 0, "Test block must begin as air")
	game.world.set_block(block, 0)
	game.world.set_block(block, -1)
	game.world.set_block(Vector3i(56, 30, 0), 8)
	_check(not indicator.visible, "No-op and invalid edits must not turn the indicator on")
	game.world.set_block(block, 8)
	_check(game.world.get_block(block) == 8 and indicator.is_visible_in_tree(), "Successful placement must display the indicator immediately")
	game.world.set_block(block, 8)
	_check(indicator.visible, "No-op after an edit must preserve the indicator")
	_check(game.save_game() != OK and indicator.visible, "An open failure must leave the indicator visible")
	game.load_game()
	_check(indicator.visible and game.world.get_block(block) == 8, "Missing save must preserve the indicator and block")
	_check(DirAccess.make_dir_absolute(folder) == OK, "Disposable directory created")
	_check(game.save_game() == OK and not indicator.visible, "Successful save must clear the indicator")
	game.world.set_block(block, 0)
	_check(game.world.get_block(block) == 0 and indicator.visible, "Removal must turn the indicator back on")
	_check(DirAccess.make_dir_absolute(path + ".tmp") == OK, "Can block new staged save")
	_check(game.save_game() != OK and indicator.visible, "Failed replacement attempt must retain the indicator")
	_check(DirAccess.remove_absolute(path + ".tmp") == OK, "Remove staged path blocker")
	game.load_game()
	_check(game.world.get_block(block) == 8 and not indicator.visible, "Successful load must restore saved block and clear indicator")
	game.world.set_block(block, 7)
	game.toggle_menu()
	_check(not indicator.is_visible_in_tree() and indicator.visible, "Menu hides HUD without losing unsaved state")
	game.start_game()
	_check(indicator.is_visible_in_tree(), "Resume must show the pending unsaved indicator")
	_check(game.world.save_world(game.player.position, Vector3.ZERO) == OK and not indicator.visible, "Direct successful world save must clear HUD too")
	game.world.set_block(block, 0)
	_check(indicator.visible, "Further edits must mark the world unsaved again")
	_check(DirAccess.rename_absolute(path, path + ".bak") == OK, "Simulate interrupted save with a backup only")
	game.load_game()
	_check(game.world.get_block(block) == 7 and not indicator.visible, "Successful backup recovery must clear HUD")
	_check(DirAccess.remove_absolute(path + ".bak") == OK, "Remove disposable backup")
	_check(DirAccess.remove_absolute(folder) == OK, "Remove disposable directory")
	game.queue_free()
	await process_frame
	if _failures == 0:
		print("PASS: %d unsaved block-edit HUD checks" % _checks)
		quit(0)
	else:
		print("FAILED: %d of %d unsaved block-edit HUD checks" % [_failures, _checks])
		quit(1)
