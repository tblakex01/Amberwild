extends SceneTree
## Launched by test_write_failure.py with a real per-process file-size limit.


func _initialize() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	if arguments.size() != 2:
		printerr("Run this test using python3 tests/test_write_failure.py")
		quit(1)
		return
	var world := VoxelWorld.new()
	world.save_path = arguments[0]
	if arguments[1] == "large":
		for i: int in range(4096):
			world._edits[i] = 3
	var previous_save: PackedByteArray = FileAccess.get_file_as_bytes(world.save_path)
	var result: Error = world.save_world(Vector3.ONE, Vector3.ZERO)
	var passed: bool = result != OK
	passed = passed and FileAccess.get_file_as_bytes(world.save_path) == previous_save
	passed = passed and not FileAccess.file_exists(world.save_path + ".tmp")
	world.free()
	if passed:
		print("PASS: %s write failure is reported and preserves the previous save" % arguments[1])
		quit(0)
	else:
		printerr("FAIL: %s write failure must return an error, preserve the slot and remove the staged file" % arguments[1])
		quit(1)
