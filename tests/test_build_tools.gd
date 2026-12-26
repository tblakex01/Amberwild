extends SceneTree
var failures := 0
var checks := 0
func expect(result: bool, message: String) -> void:
	checks += 1
	if not result:
		failures += 1
		push_error("FAIL: " + message)
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var p = scene.player
	var w = scene.world
	p.set_physics_process(false)
	p.position = Vector3(0.5, 31, 0.5)
	expect(p.has_method("reset_build_tools"), "Player exposes advanced building")
	if not p.has_method("reset_build_tools"):
		quit(1)
		return
	var t = p.build_tools
	var a := Vector3i(4, 30, 4)
	var b := a + Vector3i.RIGHT
	var anchor := Vector3i(8, 30, 4)
	expect(not p.is_valid_placement(Vector3i(0,31,0)), "No player overlap")
	expect(not p.is_valid_placement(Vector3i(400,30,0)), "No out of bounds placement")
	expect(t.edit(w,a,5,p._overlaps_player), "Place")
	expect(t.edit(w,b,7,p._overlaps_player), "Place second material")
	expect(not t.edit(w,b,7,p._overlaps_player), "No-op ignored")
	expect(t.undo(w,p._overlaps_player) and w.get_block(b)==0, "Undo restores exact prior block")
	expect(t.redo(w,p._overlaps_player) and w.get_block(b)==7, "Redo restores exact next block")
	expect(t.copy_corner(w,b).begins_with("Corner 1"), "First corner")
	expect(t.copy_corner(w,a).begins_with("Blueprint"), "Second corner normalizes minimum")
	expect(t.blueprint.size()==2, "Both materials copied")
	expect(t.copy_corner(w,a).begins_with("Corner 1"), "Start new selection")
	expect(t.copy_corner(w,a+Vector3i(8,0,0)).begins_with("Selection too large") and t.blueprint.size()==2, "Oversized copy is bounded and preserves prior valid blueprint")
	var blocked_anchor := Vector3i(12,30,6)
	w.set_block(blocked_anchor+Vector3i.RIGHT,3)
	expect(not t.paste(w,blocked_anchor,p._overlaps_player) and w.get_block(blocked_anchor)==0, "Blocked second cell causes atomic paste refusal")
	expect(t.paste(w,anchor,p._overlaps_player), "Blueprint paste")
	expect(w.get_block(anchor)==5 and w.get_block(anchor+Vector3i.RIGHT)==7, "Predictable offsets")
	expect(not t.paste(w,anchor,p._overlaps_player), "Occupied destination refused")
	expect(t.undo(w,p._overlaps_player) and w.get_block(anchor)==0 and w.get_block(anchor+Vector3i.RIGHT)==0, "Whole paste undone together")
	expect(t.redo(w,p._overlaps_player) and w.get_block(anchor)==5 and w.get_block(anchor+Vector3i.RIGHT)==7, "Whole paste redone together")
	expect(not t.paste(w,Vector3i(0,31,0),p._overlaps_player), "Paste cannot enclose player")
	expect(not t.paste(w,Vector3i(w.HALF_SIZE-1,30,0),p._overlaps_player), "Paste cannot cross boundary")
	expect(w.get_block(Vector3i(w.HALF_SIZE-1,30,0))==0, "Boundary rejection is atomic")
	expect(t.undo(w,p._overlaps_player), "Undo again")
	expect(t.edit(w,anchor,8,p._overlaps_player), "New edit after undo")
	expect(not t.redo(w,p._overlaps_player), "New edit clears redo")
	p.target_valid = true
	p.target_cell = anchor
	p._target_normal = Vector3i.UP
	p._update_placement_preview(true)
	expect(p._placement_ghost.visible and p._placement_ghost_valid, "Preview visible and valid")
	p.target_cell = Vector3i(0,30,0)
	p._update_placement_preview(true)
	expect(p._placement_ghost.visible and not p._placement_ghost_valid, "Preview marks overlap invalid")
	p._update_placement_preview(false)
	expect(not p._placement_ghost.visible, "Inactive preview hides")
	# A stale undo may not overwrite a cell altered outside the history.
	w.set_block(anchor, 3)
	expect(not t.undo(w,p._overlaps_player) and w.get_block(anchor)==3, "Stale history refuses to overwrite")
	p.reset_build_tools()
	expect(not t.undo(w,p._overlaps_player) and t.blueprint.is_empty(), "Reset clears history and blueprint")
	scene.queue_free()
	await process_frame
	print("Build tools: ",checks," checks, ",failures," failures")
	quit(0 if failures==0 else 1)
