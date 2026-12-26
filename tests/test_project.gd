extends SceneTree
func _initialize() -> void:
	var main = load("res://scenes/main.tscn")
	assert(main != null, "Main scene must load")
	var game = main.instantiate()
	root.add_child(game)
	await process_frame
	assert(game.world != null, "Terrain must exist")
	assert(game.player != null, "Player must exist")
	assert(game.menu.visible, "Start menu must be visible")
	game.start_game()
	assert(not game.menu.visible, "Play must close menu")
	game.toggle_menu()
	assert(game.menu.visible, "Escape must pause")
	print("PASS: startup, terrain, player, menu and resume")
	quit()
