extends RefCounted
## Bounded, session-only edit transactions. Blueprint coordinates are relative
## to the component-wise minimum selection corner, regardless of click order.
const HISTORY_LIMIT: int = 64
const MAX_SIDE: int = 8
const MAX_VOLUME: int = 512
var blueprint: Dictionary = {}
var corner_pending := false
var first_corner := Vector3i.ZERO
var _undo: Array = []
var _redo: Array = []

func reset() -> void:
	_undo.clear()
	_redo.clear()
	blueprint.clear()
	corner_pending = false

func can_place(world: VoxelWorld, cell: Vector3i, overlaps: Callable) -> bool:
	return world._inside(cell) and cell.y > 0 and world.get_block(cell) == 0 and not overlaps.call(cell)

func edit(world: VoxelWorld, cell: Vector3i, block_id: int, overlaps: Callable) -> bool:
	if not world._inside(cell) or cell.y <= 0 or block_id < 0 or block_id >= VoxelWorld.BLOCK_NAMES.size():
		return false
	var before := world.get_block(cell)
	if before == block_id or (block_id != 0 and not can_place(world, cell, overlaps)):
		return false
	return _commit(world, [{ "cell": cell, "before": before, "after": block_id }], overlaps)

func copy_corner(world: VoxelWorld, cell: Vector3i) -> String:
	if not world._inside(cell) or cell.y <= 0:
		return "Choose a block above the foundation"
	if not corner_pending:
		first_corner = cell
		corner_pending = true
		return "Corner 1 selected · B to choose corner 2"
	corner_pending = false
	var lo := Vector3i(mini(first_corner.x, cell.x), mini(first_corner.y, cell.y), mini(first_corner.z, cell.z))
	var hi := Vector3i(maxi(first_corner.x, cell.x), maxi(first_corner.y, cell.y), maxi(first_corner.z, cell.z))
	var extent := hi - lo + Vector3i.ONE
	if extent.x > MAX_SIDE or extent.y > MAX_SIDE or extent.z > MAX_SIDE or extent.x * extent.y * extent.z > MAX_VOLUME:
		return "Selection too large · Maximum 8 × 8 × 8"
	var copied: Dictionary = {}
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1):
				var block := Vector3i(x, y, z)
				var id := world.get_block(block)
				if id != 0:
					copied[block - lo] = id
	if copied.is_empty():
		return "No solid blocks selected"
	blueprint = copied
	return "Blueprint copied · %d blocks · V to paste" % blueprint.size()

func paste(world: VoxelWorld, anchor: Vector3i, overlaps: Callable) -> bool:
	if blueprint.is_empty():
		return false
	var changes: Array = []
	for offset in blueprint:
		var cell: Vector3i = anchor + offset
		if not can_place(world, cell, overlaps):
			return false
		changes.append({"cell": cell, "before": 0, "after": blueprint[offset]})
	return _commit(world, changes, overlaps)

func _commit(world: VoxelWorld, changes: Array, overlaps: Callable) -> bool:
	if not _apply(world, changes, false, overlaps):
		return false
	_undo.append(changes)
	if _undo.size() > HISTORY_LIMIT:
		_undo.pop_front()
	_redo.clear()
	return true

func _apply(world: VoxelWorld, changes: Array, reverse: bool, overlaps: Callable) -> bool:
	# Preflight ALL cells before mutating. Reject stale history, bedrock, bounds,
	# and collisions, leaving both the terrain and transaction stacks untouched.
	var from: String = "after" if reverse else "before"
	var to: String = "before" if reverse else "after"
	for change: Dictionary in changes:
		var cell: Vector3i = change.cell
		if not world._inside(cell) or cell.y <= 0 or world.get_block(cell) != change[from]:
			return false
		if change[to] != 0 and overlaps.call(cell):
			return false
	var batch: Dictionary = {}
	for change: Dictionary in changes:
		batch[change.cell] = change[to]
	world.apply_block_batch(batch)
	return true

func undo(world: VoxelWorld, overlaps: Callable) -> bool:
	if _undo.is_empty():
		return false
	var changes: Array = _undo.back()
	if not _apply(world, changes, true, overlaps):
		return false
	_undo.pop_back()
	_redo.append(changes)
	return true

func redo(world: VoxelWorld, overlaps: Callable) -> bool:
	if _redo.is_empty():
		return false
	var changes: Array = _redo.back()
	if not _apply(world, changes, false, overlaps):
		return false
	_redo.pop_back()
	_undo.append(changes)
	return true
