class_name VoxelWorld
extends Node3D
## A finite, editable island. One surface mesh and collider per 16 x 16 column chunk.
## Block coordinates identify the lower southwest corner of each unit cube.

signal unsaved_block_edits_changed(has_unsaved_edits: bool)

const WORLD_SIZE: int = 112
const WORLD_HEIGHT: int = 40
const HALF_SIZE: int = 56
const LEGACY_WORLD_SIZE: int = 80
const LEGACY_HALF_SIZE: int = 40
const CHUNK_SIZE: int = 16
const SEA_LEVEL: float = 9.2
const DEFAULT_SEED: int = 94621
const SAVE_PATH: String = "user://island_world.save"
const BLOCK_NAMES: Array[String] = [
	"Air", "Meadow", "Earth", "Slate", "Sand", "Timber", "Amber leaves", "Clay brick", "Crystal"
]
const BLOCK_COLORS: Array[Color] = [
	Color(0, 0, 0, 0), Color("719d54"), Color("91735b"), Color("73868b"),
	Color("dac898"), Color("77553e"), Color("dfa943"), Color("b96b51"), Color("85e6d3")
]
const FACE_NORMALS: Array[Vector3i] = [
	Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(1, 0, 0),
	Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)
]
# Clockwise as viewed from outside, matching Godot's front-face convention.
const FACE_CORNERS: Array = [
	[Vector3(0, 1, 0), Vector3(1, 1, 0), Vector3(1, 1, 1), Vector3(0, 1, 1)],
	[Vector3(0, 0, 1), Vector3(1, 0, 1), Vector3(1, 0, 0), Vector3(0, 0, 0)],
	[Vector3(1, 0, 0), Vector3(1, 0, 1), Vector3(1, 1, 1), Vector3(1, 1, 0)],
	[Vector3(0, 0, 1), Vector3(0, 0, 0), Vector3(0, 1, 0), Vector3(0, 1, 1)],
	[Vector3(1, 0, 1), Vector3(0, 0, 1), Vector3(0, 1, 1), Vector3(1, 1, 1)],
	[Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(0, 1, 0)]
]
const FACE_SHADE: Array[float] = [1.0, 0.63, 0.86, 0.91, 0.79, 0.96]

var world_seed: int = DEFAULT_SEED
# Keep the default single slot, while allowing isolated persistence tests.
var save_path: String = SAVE_PATH
var _blocks := PackedByteArray()
var _heights := PackedInt32Array()
var _chunks: Dictionary = {}
var _edits: Dictionary = {}
var _noise := FastNoiseLite.new()
var _detail_noise := FastNoiseLite.new()
var _block_material: StandardMaterial3D
var _water: MeshInstance3D
var _generated: bool = false
var has_unsaved_block_edits: bool = false
var landmarks: Array[Dictionary] = []


func _set_unsaved_block_edits(value: bool) -> void:
	if has_unsaved_block_edits == value:
		return
	has_unsaved_block_edits = value
	unsaved_block_edits_changed.emit(value)


func generate(seed_value: int = DEFAULT_SEED) -> void:
	world_seed = seed_value
	_generated = false
	_edits.clear()
	landmarks.clear()
	for chunk: Node3D in _chunks.values():
		remove_child(chunk)
		chunk.queue_free()
	_chunks.clear()
	if is_instance_valid(_water):
		remove_child(_water)
		_water.queue_free()
	_blocks.resize(WORLD_SIZE * WORLD_SIZE * WORLD_HEIGHT)
	_blocks.fill(0)
	_heights.resize(WORLD_SIZE * WORLD_SIZE)
	_noise.seed = world_seed
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.049
	_noise.fractal_octaves = 3
	_detail_noise.seed = world_seed + 7381
	_detail_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_detail_noise.frequency = 0.14
	_detail_noise.fractal_octaves = 2
	for x: int in range(-HALF_SIZE, HALF_SIZE):
		for z: int in range(-HALF_SIZE, HALF_SIZE):
			var height: int = _calculate_height(x, z)
			_heights[_column_index(x, z)] = height
			for y: int in range(height + 1):
				var block_id: int = 3
				if y == height:
					block_id = 4 if height <= 10 else 1
				elif y >= height - 3:
					block_id = 4 if height <= 9 else 2
				_blocks[_index(Vector3i(x, y, z))] = block_id
	_add_ruins()
	_add_trees()
	_add_crystal_outcrops()
	_add_outer_ruins()
	_prepare_material()
	for cx: int in range(WORLD_SIZE / CHUNK_SIZE):
		for cz: int in range(WORLD_SIZE / CHUNK_SIZE):
			_rebuild_chunk(Vector2i(cx, cz))
	_create_water()
	_generated = true


func get_block(block: Vector3i) -> int:
	if not _inside(block) or _blocks.is_empty():
		return 0
	return _blocks[_index(block)]


func set_block(block: Vector3i, block_id: int) -> void:
	apply_block_batch({block: block_id})


func apply_block_batch(changes: Dictionary) -> void:
	if _blocks.is_empty() or changes.is_empty():
		return
	# Reject an invalid batch without partially applying it. The player validates
	# placement collision and occupancy before submitting creative actions.
	for cell: Variant in changes:
		if not cell is Vector3i or not changes[cell] is int:
			return
		if not _inside(cell) or changes[cell] < 0 or changes[cell] >= BLOCK_NAMES.size():
			return
	var dirty: Dictionary = {}
	for cell: Vector3i in changes:
		var block_id: int = changes[cell]
		if get_block(cell) == block_id:
			continue
		_blocks[_index(cell)] = block_id
		_edits[_index(cell)] = block_id
		dirty[_chunk_for(cell)] = true
		for normal: Vector3i in FACE_NORMALS:
			var neighbor: Vector3i = cell + normal
			if _inside(neighbor):
				dirty[_chunk_for(neighbor)] = true
	if dirty.is_empty():
		return
	for chunk: Vector2i in dirty:
		_rebuild_chunk(chunk)
	_set_unsaved_block_edits(true)


func terrain_height(x: int, z: int) -> int:
	if x < -HALF_SIZE or x >= HALF_SIZE or z < -HALF_SIZE or z >= HALF_SIZE:
		return 0
	if _heights.is_empty():
		return _calculate_height(x, z)
	return _heights[_column_index(x, z)]


func spawn_position() -> Vector3:
	# This patch is kept free of trees during generation. Accommodate player edits too.
	var x: int = 9
	var z: int = 17
	for y: int in range(WORLD_HEIGHT - 1, 0, -1):
		if get_block(Vector3i(x, y, z)) != 0:
			return Vector3(x + 0.5, y + 2.1, z + 0.5)
	return Vector3(x + 0.5, 18.0, z + 0.5)


func save_world(player_position: Vector3, player_rotation: Vector3) -> Error:
	# Stage beside the save so a failed write cannot truncate the previous world.
	var temporary_path: String = save_path + ".tmp"
	var file: FileAccess = FileAccess.open(temporary_path, FileAccess.WRITE)
	if file == null:
		return _save_failed(FileAccess.get_open_error())
	# Variant storage retains Vector3 and integer dictionary keys without JSON conversion.
	var data: Dictionary = {
		"version": 2, "world_size": WORLD_SIZE, "world_height": WORLD_HEIGHT,
		"seed": world_seed, "edits": _edits,
		"position": player_position, "rotation": player_rotation
	}
	var stored: bool = file.store_var(data)
	var error: Error = file.get_error()
	if stored and error == OK:
		file.flush()
		error = file.get_error()
	file.close()
	if not stored or error != OK:
		return _save_failed(error if error != OK else ERR_FILE_CANT_WRITE, temporary_path)
	# Some platforms do not expose buffered flush errors through get_error().
	# Reopen and verify the complete payload before reporting success.
	file = FileAccess.open(temporary_path, FileAccess.READ)
	if file == null:
		return _save_failed(FileAccess.get_open_error(), temporary_path)
	if file.get_length() != var_to_bytes(data).size() + 4:
		file.close()
		return _save_failed(ERR_FILE_CANT_WRITE, temporary_path)
	var saved: Variant = file.get_var(false)
	error = file.get_error()
	file.close()
	if error != OK or saved != data:
		return _save_failed(error if error != OK else ERR_FILE_CANT_WRITE, temporary_path)
	# Windows may remove an existing destination before a rename fails. Move the
	# old slot aside first so it remains recoverable until installation succeeds.
	var backup_path: String = save_path + ".bak"
	var had_save: bool = FileAccess.file_exists(save_path)
	if had_save:
		error = _rename_save_file(save_path, backup_path)
		if error != OK:
			return _save_failed(error, temporary_path)
	error = _rename_save_file(temporary_path, save_path)
	if error != OK:
		if had_save and _rename_save_file(backup_path, save_path) != OK:
			push_warning("Previous island save remains in %s" % backup_path)
		return _save_failed(error, temporary_path)
	if FileAccess.file_exists(backup_path):
		DirAccess.remove_absolute(backup_path)
	_set_unsaved_block_edits(false)
	return OK


func _rename_save_file(from_path: String, to_path: String) -> Error:
	return DirAccess.rename_absolute(from_path, to_path)


func _save_failed(error: Error, temporary_path: String = "") -> Error:
	if not temporary_path.is_empty():
		DirAccess.remove_absolute(temporary_path)
	push_warning("Unable to save island: %s" % error_string(error))
	return error


func load_world() -> Dictionary:
	# Recover a previous save if interrupted replacement left only the backup.
	var load_path: String = save_path
	if not FileAccess.file_exists(load_path):
		load_path = save_path + ".bak"
	if not FileAccess.file_exists(load_path):
		return {}
	var file: FileAccess = FileAccess.open(load_path, FileAccess.READ)
	if file == null:
		return {}
	var data: Variant = file.get_var(false)
	file.close()
	if not data is Dictionary:
		return {}
	var saved: Dictionary = data
	var version: int = int(saved.get("version", 0))
	if version not in [1, 2] or not saved.get("edits", {}) is Dictionary:
		return {}
	if version == 2 and (saved.get("world_size") != WORLD_SIZE or saved.get("world_height") != WORLD_HEIGHT):
		return {}
	generate(int(saved.get("seed", DEFAULT_SEED)))
	var dirty: Dictionary = {}
	var saved_edits: Dictionary = saved.get("edits", {})
	for key: Variant in saved_edits:
		if not key is int or not saved_edits[key] is int:
			continue
		var index: int = int(key)
		var block_id: int = int(saved_edits[key])
		if version == 1:
			if index < 0 or index >= LEGACY_WORLD_SIZE * LEGACY_WORLD_SIZE * WORLD_HEIGHT:
				continue
			# The old linear index encodes coordinates in the 80x80 grid.
			@warning_ignore("integer_division")
			var old_column: int = index / WORLD_HEIGHT
			@warning_ignore("integer_division")
			var old_pos := Vector3i(old_column / LEGACY_WORLD_SIZE - LEGACY_HALF_SIZE, index % WORLD_HEIGHT, old_column % LEGACY_WORLD_SIZE - LEGACY_HALF_SIZE)
			index = _index(old_pos)
		if index < 0 or index >= _blocks.size() or block_id < 0 or block_id >= BLOCK_NAMES.size():
			continue
		_blocks[index] = block_id
		_edits[index] = block_id
		var block: Vector3i = _position_from_index(index)
		dirty[_chunk_for(block)] = true
		for normal: Vector3i in FACE_NORMALS:
			if _inside(block + normal):
				dirty[_chunk_for(block + normal)] = true
	for chunk: Vector2i in dirty:
		_rebuild_chunk(chunk)
	var position: Variant = saved.get("position", spawn_position())
	var rotation: Variant = saved.get("rotation", Vector3.ZERO)
	_set_unsaved_block_edits(false)
	return {
		"position": position if position is Vector3 else spawn_position(),
		"rotation": rotation if rotation is Vector3 else Vector3.ZERO,
		"seed": world_seed
	}


func _inside(block: Vector3i) -> bool:
	return block.x >= -HALF_SIZE and block.x < HALF_SIZE and block.z >= -HALF_SIZE and block.z < HALF_SIZE and block.y >= 0 and block.y < WORLD_HEIGHT


func _column_index(x: int, z: int) -> int:
	return (x + HALF_SIZE) * WORLD_SIZE + z + HALF_SIZE


func _index(block: Vector3i) -> int:
	return _column_index(block.x, block.z) * WORLD_HEIGHT + block.y


func _position_from_index(index: int) -> Vector3i:
	@warning_ignore("integer_division")
	var column: int = index / WORLD_HEIGHT
	@warning_ignore("integer_division")
	return Vector3i(column / WORLD_SIZE - HALF_SIZE, index % WORLD_HEIGHT, column % WORLD_SIZE - HALF_SIZE)


func _chunk_for(block: Vector3i) -> Vector2i:
	@warning_ignore("integer_division")
	return Vector2i((block.x + HALF_SIZE) / CHUNK_SIZE, (block.z + HALF_SIZE) / CHUNK_SIZE)


func _calculate_height(x: int, z: int) -> int:
	var p := Vector2(float(x) + 4.0, float(z) + 5.0)
	var radius: float = Vector2(p.x * 0.91, p.y * 1.03).length()
	var island: float = 1.0 - smoothstep(9.0, 37.0, radius)
	var eastern_islet: float = 1.0 - smoothstep(2.0, 12.0, Vector2(x - 27, z - 15).length())
	var height: float = 5.5 + island * 9.0 + _noise.get_noise_2d(x, z) * 4.2 + _detail_noise.get_noise_2d(x, z) * 1.2
	height = maxf(height, 5.0 + eastern_islet * 7.0)
	# Keep the starting overlook above the sea for every seed, blending into the coast.
	var overlook: float = 1.0 - smoothstep(3.0, 9.0, Vector2(x - 9, z - 17).length())
	height = maxf(height, 7.0 + overlook * 5.0)
	# Gentle central rise anchors the ancient gateway and makes it visible from spawn.
	height += (1.0 - smoothstep(2.0, 12.0, Vector2(x, z + 7).length())) * 2.2
	# Preserve every old coordinate exactly; form two additional island shelves
	# only beyond the historical 80x80 boundary.
	if x < -LEGACY_HALF_SIZE or x >= LEGACY_HALF_SIZE or z < -LEGACY_HALF_SIZE or z >= LEGACY_HALF_SIZE:
		for site: Vector2i in [Vector2i(47, 18), Vector2i(-47, -20)]:
			var distance: int = maxi(absi(x - site.x), absi(z - site.y))
			var shelf: float = 6.0 + (1.0 - smoothstep(5.0, 9.0, float(distance))) * 6.0
			var blend := clampf(float(maxi(absi(x), absi(z)) - 39) / 3.0, 0.0, 1.0)
			height = maxf(height, lerpf(height, shelf, blend))
	return clampi(roundi(height), 4, 21)


func _set_generated(block: Vector3i, block_id: int) -> void:
	if _inside(block):
		_blocks[_index(block)] = block_id


func _hash01(x: int, z: int, salt: int = 0) -> float:
	var value: int = (x * 374761393 + z * 668265263 + world_seed * 69069 + salt * 1274126177) & 0x7fffffff
	value = ((value ^ (value >> 13)) * 1274126177) & 0x7fffffff
	return float(value % 10000) / 10000.0


func _add_trees() -> void:
	for gx: int in range(-34, 35, 5):
		for gz: int in range(-34, 35, 5):
			if _hash01(gx, gz, 4) > 0.57:
				continue
			var x: int = gx + int(_hash01(gx, gz, 7) * 3.0)
			var z: int = gz + int(_hash01(gx, gz, 8) * 3.0)
			var h: int = terrain_height(x, z)
			if h <= 10 or h >= 20:
				continue
			if Vector2(x, z + 7).length() < 10.0 or Vector2(x - 9, z - 17).length() < 5.0:
				continue
			var trunk: int = 4 + int(_hash01(x, z, 6) * 3.0)
			for dy: int in range(-2, 3):
				var radius: int = 1 if abs(dy) == 2 else 2
				for dx: int in range(-radius, radius + 1):
					for dz: int in range(-radius, radius + 1):
						if abs(dx) + abs(dz) > radius + 1:
							continue
						var leaf := Vector3i(x + dx, h + trunk + dy, z + dz)
						if get_block(leaf) == 0:
							_set_generated(leaf, 6)
			for dy: int in range(1, trunk + 1):
				_set_generated(Vector3i(x, h + dy, z), 5)


func _add_ruins() -> void:
	var base: int = 0
	for x: int in range(-5, 6):
		for z: int in range(-9, -4):
			base = maxi(base, terrain_height(x, z))
	# Broken flagstone terrace follows a small levelled hill, retaining grass at the edges.
	for x: int in range(-6, 7):
		for z: int in range(-11, -2):
			if abs(x) == 6 and _hash01(x, z, 19) < 0.35:
				continue
			for y: int in range(terrain_height(x, z) + 1, base + 1):
				_set_generated(Vector3i(x, y, z), 3)
			if _hash01(x, z, 2) > 0.19:
				_set_generated(Vector3i(x, base, z), 3)
	# Two thick piers, stepped shoulders, and a lintel form a traversable square arch.
	for side: int in [-1, 1]:
		for x: int in range(3, 5):
			for z: int in range(-8, -6):
				for dy: int in range(1, 7):
					_set_generated(Vector3i(x * side, base + dy, z), 3)
		for z: int in range(-8, -6):
			_set_generated(Vector3i(2 * side, base + 5, z), 3)
			_set_generated(Vector3i(2 * side, base + 6, z), 3)
	for x: int in range(-2, 3):
		for z: int in range(-8, -6):
			_set_generated(Vector3i(x, base + 6, z), 3)
			if x != 2:
				_set_generated(Vector3i(x, base + 7, z), 3)
	# A mint keystone and weather-worn amber masonry make the silhouette distinct.
	_set_generated(Vector3i(0, base + 6, -6), 8)
	_set_generated(Vector3i(-4, base + 7, -8), 4)
	_set_generated(Vector3i(4, base + 6, -7), 4)
	for offset: Vector3i in [Vector3i(-6, 1, 1), Vector3i(-5, 1, 2), Vector3i(6, 1, -1), Vector3i(6, 2, -1)]:
		_set_generated(Vector3i(offset.x, base + offset.y, -7 + offset.z), 3)


func _add_crystal_outcrops() -> void:
	for point: Vector2i in [Vector2i(-21, -7), Vector2i(20, -14), Vector2i(-13, 21)]:
		var h: int = terrain_height(point.x, point.y)
		if h <= 9:
			continue
		_set_generated(Vector3i(point.x, h + 1, point.y), 3)
		_set_generated(Vector3i(point.x, h + 2, point.y), 8)
		_set_generated(Vector3i(point.x + 1, h + 1, point.y), 8)


func _add_outer_ruins() -> void:
	# A low, roofed sandstone archive in the east and a slate shrine in the west.
	# Their exact coordinates do not intersect the original island.
	for site_data: Array in [["The Sunken Archive", 47, 18, 4], ["The Amber Vault", -47, -20, 3]]:
		var name: String = site_data[0]
		var cx: int = site_data[1]
		var cz: int = site_data[2]
		var masonry: int = site_data[3]
		var floor_y: int = 12
		var center := Vector3i(cx, floor_y + 1, cz)
		var entry := Vector3i(cx, floor_y + 1, cz + 5)
		# Level the actual footprint and seal the roof. The front passage leads
		# from the shelf through the narrow opening into a hidden room.
		for x: int in range(cx - 4, cx + 5):
			for z: int in range(cz - 4, cz + 5):
				for y: int in range(terrain_height(x, z) + 1, floor_y):
					_set_generated(Vector3i(x, y, z), 3)
				_set_generated(Vector3i(x, floor_y, z), masonry)
				for dy: int in range(1, 6):
					var wall: bool = absi(x - cx) == 4 or absi(z - cz) == 4
					var doorway: bool = z == cz + 4 and absi(x - cx) <= 1 and dy <= 3
					var id: int = masonry if wall and not doorway else 0
					if wall and not doorway and (dy == 1 or dy == 4):
						id = 7
					_set_generated(Vector3i(x, floor_y + dy, z), id)
				_set_generated(Vector3i(x, floor_y + 6, z), 3)
		# A short terrace and column fragments frame but don't block the doorway.
		for x: int in range(cx - 2, cx + 3):
			for z: int in range(cz + 5, cz + 7):
				for y: int in range(terrain_height(x, z) + 1, floor_y):
					_set_generated(Vector3i(x, y, z), 3)
				_set_generated(Vector3i(x, floor_y, z), 3)
				for dy: int in range(1, 4):
					_set_generated(Vector3i(x, floor_y + dy, z), 0)
			if absi(x - cx) == 2:
				for dy: int in range(1, 4):
					_set_generated(Vector3i(x, floor_y + dy, cz + 5), masonry)
		# The treasure crystals sit on plinths flanking the central walking path.
		var treasures: Array[Vector3i] = [Vector3i(cx - 2, floor_y + 2, cz - 2), Vector3i(cx + 2, floor_y + 2, cz - 2)]
		for cell: Vector3i in treasures:
			_set_generated(cell + Vector3i.DOWN, 7)
			_set_generated(cell, 8)
		# Broken roof ornament and colored lintel visible from a distance.
		for x: int in range(cx - 2, cx + 3):
			_set_generated(Vector3i(x, floor_y + 7, cz - 1), 7 if x == cx else masonry)
		landmarks.append({"name": name, "center": center, "entry": entry, "treasures": treasures})


func treasures_total() -> int:
	var count: int = 0
	for site: Dictionary in landmarks:
		count += site["treasures"].size()
	return count


func treasures_remaining() -> int:
	var count: int = 0
	for site: Dictionary in landmarks:
		for cell: Vector3i in site["treasures"]:
			if get_block(cell) == 8:
				count += 1
	return count


func landmark_status(player_position: Vector3) -> Dictionary:
	return _nearest_landmark_status(player_position, false)


func available_landmark_status(player_position: Vector3) -> Dictionary:
	return _nearest_landmark_status(player_position, true)


func _nearest_landmark_status(player_position: Vector3, require_treasure: bool) -> Dictionary:
	var nearest: Dictionary = {}
	var nearest_distance: float = INF
	for site: Dictionary in landmarks:
		var center := Vector3(site["center"]) + Vector3(0.5, 0, 0.5)
		var distance := Vector2(center.x - player_position.x, center.z - player_position.z).length()
		if distance >= nearest_distance:
			continue
		var delta := player_position - center
		var inside: bool = absf(delta.x) < 3.5 and absf(delta.z) < 3.5 and delta.y >= -0.05 and delta.y < 4.5
		var remaining: int = 0
		for cell: Vector3i in site["treasures"]:
			if get_block(cell) == 8:
				remaining += 1
		if require_treasure and remaining == 0:
			continue
		nearest_distance = distance
		nearest = {"name": site["name"], "position": center, "distance": distance, "inside": inside, "treasure_remaining": remaining, "treasure_total": site["treasures"].size()}
	return nearest


func _prepare_material() -> void:
	if _block_material != null:
		return
	_block_material = StandardMaterial3D.new()
	_block_material.vertex_color_use_as_albedo = true
	_block_material.roughness = 0.91
	_block_material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED


func _face_color(block: Vector3i, block_id: int, face: int) -> Color:
	var color: Color = BLOCK_COLORS[block_id]
	if block_id == 1 and face != 0:
		color = Color("69834b") if face != 1 else BLOCK_COLORS[2]
	elif block_id == 5 and face < 2:
		color = Color("ad8a57")
	elif block_id == 3 and block.y < 7:
		color = Color("657881")
	var variation: float = 0.93 + _hash01(block.x + block.y * 31, block.z, block_id) * 0.13
	if block_id == 6:
		color = color.lerp(Color("edc366"), _hash01(block.x, block.z, block.y) * 0.3)
	return Color(color.r * variation * FACE_SHADE[face], color.g * variation * FACE_SHADE[face], color.b * variation * FACE_SHADE[face], 1.0)


func _rebuild_chunk(coord: Vector2i) -> void:
	if coord.x < 0 or coord.y < 0 or coord.x >= WORLD_SIZE / CHUNK_SIZE or coord.y >= WORLD_SIZE / CHUNK_SIZE:
		return
	if _block_material == null:
		_prepare_material()
	if _chunks.has(coord):
		var old: Node3D = _chunks[coord]
		remove_child(old)
		old.queue_free()
	var holder := Node3D.new()
	holder.name = "Chunk_%d_%d" % [coord.x, coord.y]
	add_child(holder)
	_chunks[coord] = holder
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var start_x: int = coord.x * CHUNK_SIZE - HALF_SIZE
	var start_z: int = coord.y * CHUNK_SIZE - HALF_SIZE
	for x: int in range(start_x, start_x + CHUNK_SIZE):
		for z: int in range(start_z, start_z + CHUNK_SIZE):
			for y: int in range(WORLD_HEIGHT):
				var block := Vector3i(x, y, z)
				var block_id: int = get_block(block)
				if block_id == 0:
					continue
				for face: int in range(6):
					if get_block(block + FACE_NORMALS[face]) != 0:
						continue
					var start: int = vertices.size()
					var color: Color = _face_color(block, block_id, face)
					for corner: Vector3 in FACE_CORNERS[face]:
						vertices.append(Vector3(block) + corner)
						normals.append(Vector3(FACE_NORMALS[face]))
						colors.append(color)
					indices.append_array(PackedInt32Array([start, start + 1, start + 2, start, start + 2, start + 3]))
	if vertices.is_empty():
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _block_material)
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "Surface"
	mesh_instance.mesh = mesh
	holder.add_child(mesh_instance)
	var body := StaticBody3D.new()
	body.name = "Blocks"
	body.collision_layer = 1
	body.collision_mask = 1
	var collider := CollisionShape3D.new()
	collider.shape = mesh.create_trimesh_shape()
	body.add_child(collider)
	holder.add_child(body)


func _create_water() -> void:
	_water = MeshInstance3D.new()
	_water.name = "Sea"
	var plane := PlaneMesh.new()
	plane.size = Vector2(700, 700)
	_water.mesh = plane
	_water.position.y = SEA_LEVEL
	_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;
varying vec3 world_position;
void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float ripple = sin(world_position.x * 1.9 + TIME * 0.72) * sin(world_position.z * 2.1 + TIME * 0.45);
	float swell = sin(world_position.x * 0.12 + world_position.z * 0.21 + TIME * 0.24);
	vec3 teal = mix(vec3(0.12, 0.46, 0.46), vec3(0.29, 0.65, 0.60), swell * 0.5 + 0.5);
	ALBEDO = teal + vec3(0.11, 0.14, 0.10) * pow(max(ripple, 0.0), 16.0);
	ROUGHNESS = 0.3;
	METALLIC = 0.08;
	ALPHA = 0.82;
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	_water.material_override = material
	add_child(_water)
