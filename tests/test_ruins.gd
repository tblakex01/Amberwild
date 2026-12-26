extends SceneTree
const WORLD_SCRIPT = preload("res://scripts/voxel_world.gd")
var failures: int = 0
var checks: int = 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + message)

func _run() -> void:
	var world = WORLD_SCRIPT.new()
	root.add_child(world)
	world.generate(240619)
	check(world.WORLD_SIZE == 112, "expanded world is 112 blocks wide")
	check(world._inside(Vector3i(55, 1, 55)) and not world._inside(Vector3i(56, 1, 0)), "expanded bounds")
	if not "landmarks" in world:
		check(false, "landmark metadata available")
		quit(1)
		return
	check(world.landmarks.size() == 2, "two explorable outer ruins")
	check(world.treasures_remaining() == 4 and world.treasures_total() == 4, "four intact rare crystals")
	for site: Dictionary in world.landmarks:
		var entry: Vector3i = site["entry"]
		var center: Vector3i = site["center"]
		check(abs(center.x) >= 40, "ruin outside original world")
		check(world.get_block(entry) == 0 and world.get_block(entry + Vector3i.UP) == 0, "entrance is two blocks tall")
		for z: int in range(center.z, entry.z + 1):
			var cell := Vector3i(center.x, center.y, z)
			check(world.get_block(cell) == 0 and world.get_block(cell + Vector3i.UP) == 0, "walkable chamber centerline")
			check(world.get_block(cell + Vector3i.DOWN) != 0, "solid chamber floor")
		check(world.get_block(center + Vector3i.UP * 5) != 0, "hidden chamber has a roof")
		var status: Dictionary = world.landmark_status(Vector3(center) + Vector3(0.5, 0.1, 0.5))
		check(status["inside"] and status["name"] == site["name"] and status["position"] == Vector3(center) + Vector3(0.5, 0, 0.5), "landmark proximity detects exploration")
		for cell: Vector3i in site["treasures"]:
			check(world.get_block(cell) == 8, "real rare crystal collectible")
	var snapshot: PackedByteArray = world._blocks.duplicate()
	world.generate(240619)
	check(snapshot == world._blocks, "expansion deterministic for same seed")
	var treasure: Vector3i = world.landmarks[0]["treasures"][0]
	world.set_block(treasure, 0)
	check(world.treasures_remaining() == 3, "mining a treasure updates collection count")
	var second: Vector3i = world.landmarks[0]["treasures"][1]
	world.set_block(second, 0)
	check(world.available_landmark_status(Vector3(treasure))["name"] == world.landmarks[1]["name"], "breadcrumb skips exhausted sites")
	world.set_block(second, 8)
	var save_dir := "user://ruins-regression-%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(save_dir)
	world.save_path = save_dir + "/world.save"
	var outside := Vector3i(54, 30, 54)
	world.apply_block_batch({outside: 7, outside + Vector3i.LEFT: 8})
	check(world.get_block(outside) == 7 and world.get_block(outside + Vector3i.LEFT) == 8, "valid batch applies two edits")
	world.apply_block_batch({outside: 0, Vector3i(56, 30, 0): 7})
	check(world.get_block(outside) == 7, "invalid batch leaves previous edits unchanged")
	check(world.save_world(Vector3(48, 14, 18), Vector3.ZERO) == OK, "expanded save succeeds")
	world.generate(240619)
	var state: Dictionary = world.load_world()
	check(not state.is_empty() and world.get_block(outside) == 7, "expanded edit restores at same coordinate")
	check(world.get_block(treasure) == 0 and world.treasures_remaining() == 3, "harvest survives roundtrip")
	var legacy_cell := Vector3i(-24, 30, -20)
	var legacy_index := ((legacy_cell.x + 40) * 80 + legacy_cell.z + 40) * 40 + legacy_cell.y
	var file := FileAccess.open(world.save_path, FileAccess.WRITE)
	file.store_var({"version":1,"seed":240619,"edits":{legacy_index:8},"position":Vector3(10, 16, 9),"rotation":Vector3.ZERO})
	file.close()
	state = world.load_world()
	check(not state.is_empty() and world.get_block(legacy_cell) == 8, "legacy v1 edit index migrated to original coordinate")
	check(world.get_block(outside) != 7 and world.treasures_remaining() == 4, "legacy restore does not misapply expanded edits")
	check(world.save_world(state.position, state.rotation) == OK, "legacy save can be re-saved")
	var saved: Dictionary = world.load_world()
	check(not saved.is_empty() and world.get_block(legacy_cell) == 8, "resaved legacy data still valid")
	DirAccess.remove_absolute(world.save_path)
	DirAccess.remove_absolute(save_dir)
	world.queue_free()
	if failures == 0:
		print("PASS: %d expanded island, ruins, treasure and migration checks" % checks)
	quit(0 if failures == 0 else 1)
