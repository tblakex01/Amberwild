extends SceneTree
## Run: godot --headless --path . --script tests/test_world.gd
## Runs against the real production script and restores any pre-existing save file.

const WORLD_SCRIPT: Script = preload("res://scripts/voxel_world.gd")
const MAIN_SEED: int = 240619
var _failures: Array[String] = []
var _save_existed: bool = false
var _save_backup := PackedByteArray()


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
		push_error("FAIL: " + message)


func _run() -> void:
	var world: VoxelWorld = WORLD_SCRIPT.new()
	root.add_child(world)
	var began: int = Time.get_ticks_msec()
	world.generate(MAIN_SEED)
	var generation_ms: int = Time.get_ticks_msec() - began
	_check(world.world_seed == MAIN_SEED, "Requested seed must be used")
	_check(world._chunks.size() == 49, "The 112 x 112 island must have 49 chunk columns")
	_check(world.get_block(Vector3i(0, 0, 0)) == 3, "Bedrock must be solid stone")
	for outside: Vector3i in [Vector3i(56, 0, 0), Vector3i(-57, 0, 0), Vector3i(0, 0, 56), Vector3i(0, 0, -57), Vector3i(0, 40, 0), Vector3i(0, -1, 0)]:
		_check(world.get_block(outside) == 0, "Out-of-bounds positions must return air: " + str(outside))
	_check(world.terrain_height(0, 0) > 9, "Central island must rise above water")
	_check(world.BLOCK_NAMES.size() == 9 and world.BLOCK_COLORS.size() == 9, "Every block must have a palette name and color")
	var spawn: Vector3 = world.spawn_position()
	_check_spawn(world, spawn)
	var triangles: int = _check_geometry(world)

	await physics_frame
	await physics_frame
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(spawn + Vector3.UP * 15, spawn + Vector3.DOWN * 15, 1)
	var hit: Dictionary = space.intersect_ray(ray)
	_check(not hit.is_empty(), "Ground collision must be hit from above")
	if not hit.is_empty():
		_check(hit["normal"].dot(Vector3.UP) > 0.99, "Ground collision normal must point up")

	# x = -24 is a chunk edge; z = -20 is inside the same chunk row.
	var block := Vector3i(-24, 30, -20)
	var neighbor_before: int = world._chunks[Vector2i(1, 2)].get_instance_id()
	var untouched_before: int = world._chunks[Vector2i(3, 2)].get_instance_id()
	world.set_block(block, 8)
	_check(world.get_block(block) == 8, "Placed block must persist")
	_check(world._chunks[Vector2i(1, 2)].get_instance_id() != neighbor_before, "Boundary edit must rebuild its neighbor")
	_check(world._chunks[Vector2i(3, 2)].get_instance_id() == untouched_before, "Boundary edit must leave unrelated chunks alone")
	world.set_block(block, -1)
	world.set_block(block, 9)
	_check(world.get_block(block) == 8, "Invalid block identifiers must be ignored")
	world.set_block(Vector3i(56, 30, -20), 3)
	_check(world.get_block(Vector3i(56, 30, -20)) == 0, "Outside edits must be ignored")
	await physics_frame
	await physics_frame
	var cube_center: Vector3 = Vector3(block) + Vector3.ONE * 0.5
	for normal: Vector3i in world.FACE_NORMALS:
		var direction := Vector3(normal)
		var cube_ray := PhysicsRayQueryParameters3D.create(cube_center + direction * 2.0, cube_center, 1)
		var cube_hit: Dictionary = space.intersect_ray(cube_ray)
		_check(not cube_hit.is_empty(), "Cube must collide on outside face " + str(normal))
		if not cube_hit.is_empty():
			_check(cube_hit["normal"].dot(direction) > 0.99, "Cube collision normal must point outward " + str(normal))
	world.set_block(block, 0)
	_check(world.get_block(block) == 0, "Removed block must become air")

	var initial_blocks: PackedByteArray = world._blocks.duplicate()
	world.generate(MAIN_SEED)
	_check(world._blocks == initial_blocks, "The same seed must reproduce every terrain, tree, and ruin block")
	# A second seed protects the seed-independent dry starting overlook contract.
	world.generate(94621)
	_check_spawn(world, world.spawn_position())
	_check(world._blocks != initial_blocks, "Different seeds must produce different worlds")
	world.generate(MAIN_SEED)

	_save_existed = FileAccess.file_exists(world.SAVE_PATH)
	if _save_existed:
		_save_backup = FileAccess.get_file_as_bytes(world.SAVE_PATH)
	var saved_rotation := Vector3(0.1, 0.2, 0.0)
	world.set_block(block, 7)
	_check(world.save_world(spawn, saved_rotation) == OK, "Saving must report success")
	world.set_block(block, 0)
	var saved: Dictionary = world.load_world()
	_check(world.get_block(block) == 7, "Loading must restore edited blocks")
	_check(saved.get("position") == spawn, "Loading must return player position")
	_check(saved.get("rotation") == saved_rotation, "Loading must return player rotation")
	_check(saved.get("seed") == MAIN_SEED, "Loading must restore world seed")
	_restore_save(world.SAVE_PATH)
	world.queue_free()
	if _failures.is_empty():
		print("PASS: world generation, bounds, deterministic seeds, dry spawn, block edits, exposed meshes, winding/normals, six-face collision, boundary rebuilds, save/load")
		print("Seed %d: %d triangles, %d ms generation, spawn %s" % [MAIN_SEED, triangles, generation_ms, spawn])
		quit(0)
	else:
		print("FAILED: %d world checks" % _failures.size())
		quit(1)


func _check_spawn(world: VoxelWorld, spawn: Vector3) -> void:
	_check(world.terrain_height(floori(spawn.x), floori(spawn.z)) > world.SEA_LEVEL, "Spawn must be dry for seed %d" % world.world_seed)
	_check(world.get_block(Vector3i(floori(spawn.x), floori(spawn.y), floori(spawn.z))) == 0, "Spawn feet must be clear")
	_check(world.get_block(Vector3i(floori(spawn.x), floori(spawn.y + 1.6), floori(spawn.z))) == 0, "Spawn head must be clear")


func _check_geometry(world: VoxelWorld) -> int:
	var triangles: int = 0
	var winding_ok: bool = true
	var normals_ok: bool = true
	var faces_exposed: bool = true
	var flat_colors: bool = true
	for coord: Vector2i in world._chunks:
		var chunk: Node3D = world._chunks[coord]
		var instance: MeshInstance3D = chunk.get_node("Surface")
		var arrays: Array = instance.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i: int in range(0, indices.size(), 3):
			var v0: Vector3 = vertices[indices[i]]
			var v1: Vector3 = vertices[indices[i + 1]]
			var v2: Vector3 = vertices[indices[i + 2]]
			var normal: Vector3 = normals[indices[i]]
			winding_ok = winding_ok and (v1 - v0).cross(v2 - v0).dot(normal) < -0.99
			normals_ok = normals_ok and normal.length_squared() > 0.99 and normal.length_squared() < 1.01
			normals_ok = normals_ok and normal.is_equal_approx(normals[indices[i + 1]]) and normal.is_equal_approx(normals[indices[i + 2]])
			var center: Vector3 = (v0 + v1 + v2) / 3.0
			faces_exposed = faces_exposed and world.get_block(Vector3i((center - normal * 0.01).floor())) != 0
			faces_exposed = faces_exposed and world.get_block(Vector3i((center + normal * 0.01).floor())) == 0
		for i: int in range(0, colors.size(), 4):
			flat_colors = flat_colors and colors[i] == colors[i + 1] and colors[i] == colors[i + 2] and colors[i] == colors[i + 3]
		@warning_ignore("integer_division")
		triangles += indices.size() / 3
	_check(winding_ok, "Every triangle must wind clockwise as viewed from outside")
	_check(normals_ok, "Every face must have consistent, normalized outward vertex normals")
	_check(faces_exposed, "Every mesh triangle must separate a solid block from air")
	_check(flat_colors, "Every quad must use one flat color without a triangle seam")
	return triangles


func _restore_save(path: String) -> void:
	if _save_existed:
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		if file != null:
			file.store_buffer(_save_backup)
			file.close()
		else:
			_check(false, "Could not restore the pre-existing save file")
	else:
		var result: Error = DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		_check(result == OK, "Temporary test save must be removed")
