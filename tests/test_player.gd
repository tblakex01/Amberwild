extends SceneTree
## Run: godot --headless --path . --script tests/test_player.gd
## Uses the production VoxelWorld, including real generated chunk collision.
var failures: int = 0
var checks: int = 0
func expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + message)
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	if not ResourceLoader.exists("res://scripts/player.gd"):
		expect(false, "First-person player implementation exists")
		quit(1)
		return
	var script = load("res://scripts/player.gd")
	expect(script != null and script.can_instantiate(), "Player compiles")
	if script == null or not script.can_instantiate():
		quit(1)
		return
	var player = script.new()
	player.rotation.y = 0.7
	root.add_child(player)
	await process_frame
	expect(player is CharacterBody3D, "Player is a CharacterBody3D")
	expect(player.camera is Camera3D, "Camera is created")
	expect(is_equal_approx(player.camera.position.y, 1.55), "Camera eye height is 1.55")
	expect(player.selected_block == 1, "Starts with first hotbar block")
	expect(player.controls_enabled and not player.flying, "Starts grounded with enabled controls")
	var collision: CollisionShape3D = null
	for child in player.get_children():
		if child is CollisionShape3D:
			collision = child
	expect(collision != null and collision.shape is CapsuleShape3D, "Player has capsule collision")
	if collision != null:
		expect(is_equal_approx(collision.shape.height, 1.75), "Capsule is 1.75 high")
		expect(is_equal_approx(collision.shape.radius, 0.3), "Capsule radius is 0.3")
	player.controls_enabled = false
	player.velocity = Vector3(5, 0, 5)
	await physics_frame
	await physics_frame
	expect(is_zero_approx(player.velocity.x) and is_zero_approx(player.velocity.z), "Disabled controls stop horizontal movement")
	player.set_physics_process(false)
	expect(player._outline.global_basis.is_equal_approx(Basis.IDENTITY), "Target outline stays grid-aligned when player starts rotated")
	player.rotation = Vector3.ZERO
	player.position = Vector3(0.5, 31.0, 0.5)
	player.controls_enabled = true
	var world := VoxelWorld.new()
	root.add_child(world)
	world.generate(240619)
	player.world = world
	var selections: Array[int] = [0]
	player.selection_changed.connect(func(_id: int): selections[0] += 1)
	player.select_block(4)
	expect(player.selected_block == 4 and selections[0] == 1, "Hotbar selection emits changed signal")
	player.select_block(4)
	expect(selections[0] == 1, "Unchanged hotbar selection emits no duplicate signal")
	player.select_block(99)
	expect(player.selected_block == 8, "Hotbar selection remains in available slots")
	player.velocity.y = -10.0
	player.set_flying(true)
	expect(player.flying and is_zero_approx(player.velocity.y), "Flight cancels falling momentum")
	expect(player.motion_mode == CharacterBody3D.MOTION_MODE_FLOATING, "Flight uses floating collision motion")
	player.set_flying(false)
	expect(not player.flying and player.motion_mode == CharacterBody3D.MOTION_MODE_GROUNDED, "Leaving flight restores grounded motion")
	expect(player._overlaps_player(Vector3i(0, 31, 0)), "Placement detects feet intersection")
	expect(player._overlaps_player(Vector3i(0, 32, 0)), "Placement detects head intersection")
	expect(not player._overlaps_player(Vector3i(0, 30, 0)), "Placement permits touching floor below feet")
	expect(not player._overlaps_player(Vector3i(1, 32, 0)), "Placement permits adjacent safe block")
	var target := Vector3i(0, 32, -3)
	world.set_block(target, 5)
	await physics_frame
	await physics_frame
	player._update_target(true)
	expect(player.target_valid and player.target_cell == target, "Ray selects correct negative-coordinate block using face inset")
	expect(player._target_normal == Vector3i(0, 0, 1), "Ray preserves placement face normal")
	expect(player._outline.visible, "Valid ray shows outline")
	player._pending_interaction = 3
	player._update_interaction()
	expect(player.selected_block == 5, "Middle pick selects aimed block")
	player.target_valid = true
	player.target_cell = Vector3i(4, 0, 4)
	world.set_block(player.target_cell, 3)
	player._pending_interaction = 1
	player._interaction_timer = 0.0
	player._update_interaction()
	expect(world.get_block(Vector3i(4, 0, 4)) == 3, "Foundation blocks cannot be removed")
	player.target_valid = true
	player.target_cell = target
	player._pending_interaction = 1
	player._interaction_timer = 0.0
	player._update_interaction()
	expect(world.get_block(target) == 0, "Left interaction removes target block")
	expect(is_equal_approx(player._interaction_timer, 0.16), "Interaction applies 160ms cooldown")
	player.target_valid = true
	player.target_cell = Vector3i(3, 32, 3)
	player._target_normal = Vector3i(1, 0, 0)
	player._pending_interaction = 2
	player._interaction_timer = 0.0
	player._update_interaction()
	expect(world.get_block(Vector3i(4, 32, 3)) == 5, "Right interaction places selected adjacent block")
	player.target_valid = true
	player.target_cell = Vector3i(1, 32, 0)
	player._target_normal = Vector3i(-1, 0, 0)
	player._pending_interaction = 2
	player._interaction_timer = 0.0
	player._update_interaction()
	expect(world.get_block(Vector3i(0, 32, 0)) == 0, "Placement refuses to enclose player")
	player.global_position.y = -11.0
	player._physics_process(0.016)
	expect(player.global_position.is_equal_approx(world.spawn_position()), "Falling out of world resets to spawn")
	player.world = null
	player._update_target(true)
	expect(not player.target_valid and not player._outline.visible, "Missing world safely clears target")
	print("Player tests: ", "PASS" if failures == 0 else "FAIL", " (", checks, " checks, ", failures, " failures)")
	quit(0 if failures == 0 else 1)
