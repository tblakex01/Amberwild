extends SceneTree
## Entire production scene must wire the expansion systems, not merely compile independent scripts.
var failures := 0
var checks := 0
func _initialize() -> void:
	call_deferred("_run")
func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + message)
func _run() -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.player.set_physics_process(false)
	var daylight = game.get_node_or_null("DayNight")
	check(daylight != null, "Production scene must host a day/night controller")
	var expedition = game.hud.get_node_or_null("ExpeditionStatus")
	check(expedition != null, "Production HUD must host exploration status")
	check(game.player.has_method("reset_build_tools"), "Production player must host advanced building controls")
	if daylight == null or expedition == null or not game.player.has_method("reset_build_tools"):
		game.queue_free()
		await process_frame
		quit(1)
		return
	game.start_game()
	var before: String = daylight.time_label()
	var key := InputEventKey.new()
	key.physical_keycode = KEY_N
	key.pressed = true
	game._unhandled_input(key)
	check(daylight.time_label() != before, "N advances to the next daylight phase")
	game._process(0.0)
	check(game.info.text.contains(daylight.time_label()), "HUD displays the time of day")
	check(expedition.visible and not expedition.text.is_empty(), "Exploration status is visible and informative")
	game.toggle_menu()
	check(not game.hud.visible, "Escape hides the gameplay HUD")
	game.start_game()
	check(game.hud.visible, "Resuming restores gameplay HUD")
	var block := Vector3i(-24,30,-20)
	var folder := "user://expansion-integration-%d" % OS.get_process_id()
	check(DirAccess.make_dir_absolute(folder) == OK, "Disposable save folder created")
	game.world.save_path = folder + "/world.save"
	check(game.player.build_tools.edit(game.world, block, 8, game.player._overlaps_player), "Creative tool writes through the world")
	check(game.unsaved_indicator.visible, "New placements still activate the saved-edits indicator")
	check(game.save_game() == OK, "Expansion saves through the production Save action")
	check(not game.unsaved_indicator.visible, "Successful save clears dirty state")
	check(game.player.build_tools.edit(game.world, block, 0, game.player._overlaps_player), "Creative tool removes placed crystal")
	var site: Dictionary = game.world.landmarks[0]
	var treasure: Vector3i = site.treasures[0]
	var remaining: int = game.world.treasures_remaining()
	game.player.position = Vector3(site.center) + Vector3(0.5,0.0,0.5)
	game._update_expedition_status()
	check(expedition.text.contains("INSIDE"), "HUD recognizes entry into a real generated chamber")
	check(game.player.build_tools.edit(game.world, treasure, 0, game.player._overlaps_player), "Chamber treasure is a real removable block")
	check(game.world.treasures_remaining() == remaining - 1, "Exploration progress responds to actual mining")
	game.load_game()
	check(game.world.get_block(block)==8 and not game.unsaved_indicator.visible, "Load restores edited blocks and resets dirty state")
	check(game.world.treasures_remaining() == remaining, "Load restores saved treasure state")
	check(not game.player.build_tools.undo(game.world, game.player._overlaps_player), "Load clears obsolete creative history")
	DirAccess.remove_absolute(game.world.save_path)
	DirAccess.remove_absolute(folder)
	game.queue_free()
	await process_frame
	if failures == 0:
		print("PASS: %d expansion scene integration checks" % checks)
		quit(0)
	else:
		quit(1)
