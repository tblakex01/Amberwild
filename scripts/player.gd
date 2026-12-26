extends CharacterBody3D
class_name SandboxPlayer
## Feet-origin first-person controller. World collision belongs on physics layer 1.

signal selection_changed(id: int)
signal status_changed(text: String)

const WALK_SPEED: float = 5.5
const SPRINT_SPEED: float = 9.5
const FLY_SPEED: float = 9.5
const JUMP_SPEED: float = 7.2
const GRAVITY: float = 23.0
const BODY_HEIGHT: float = 1.75
const BODY_RADIUS: float = 0.3
const EYE_HEIGHT: float = 1.55
const REACH: float = 7.0
const INTERACTION_INTERVAL: float = 0.16
const HOTBAR_SIZE: int = 8

var world: VoxelWorld
var camera: Camera3D
var selected_block: int = 1
var flying: bool = false
var controls_enabled: bool = true
var target_cell: Vector3i = Vector3i.ZERO
var target_valid: bool = false
var mouse_sensitivity: float = 0.0023

var build_tools = preload("res://scripts/build_tools.gd").new()
var _placement_ghost: MeshInstance3D
var _ghost_material: StandardMaterial3D
var _placement_ghost_valid: bool = false
var _outline: MeshInstance3D
var _target_normal: Vector3i = Vector3i.ZERO
var _interaction_timer: float = 0.0
var _pending_interaction: int = 0
var _jump_buffer: float = 0.0
var _coyote_time: float = 0.0
var _bob_time: float = 0.0


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	floor_snap_length = 0.25
	floor_max_angle = deg_to_rad(48.0)

	var capsule := CapsuleShape3D.new()
	capsule.height = BODY_HEIGHT
	capsule.radius = BODY_RADIUS
	var collision := CollisionShape3D.new()
	collision.name = "PlayerCapsule"
	collision.shape = capsule
	collision.position.y = BODY_HEIGHT * 0.5
	add_child(collision)

	camera = Camera3D.new()
	camera.name = "PlayerCamera"
	camera.position.y = EYE_HEIGHT
	camera.near = 0.05
	camera.far = 250.0
	camera.fov = 76.0
	camera.current = true
	add_child(camera)
	_build_outline()
	_build_placement_ghost()


func _unhandled_input(event: InputEvent) -> void:
	if not _can_control():
		return
	if event is InputEventMouseMotion:
		rotate_y(-event.relative.x * mouse_sensitivity)
		camera.rotation.x = clampf(camera.rotation.x - event.relative.y * mouse_sensitivity,
			deg_to_rad(-89.0), deg_to_rad(89.0))
	elif event is InputEventKey and event.pressed and not event.echo:
		var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		if event.ctrl_pressed and key == KEY_Z:
			if is_instance_valid(world):
				var applied: bool = build_tools.redo(world, _overlaps_player) if event.shift_pressed else build_tools.undo(world, _overlaps_player)
				status_changed.emit(("Redo" if event.shift_pressed else "Undo") + (" complete" if applied else " unavailable or obstructed"))
			return
		if event.ctrl_pressed and key == KEY_Y:
			if is_instance_valid(world):
				status_changed.emit("Redo complete" if build_tools.redo(world, _overlaps_player) else "Redo unavailable or obstructed")
			return
		if key == KEY_B:
			if target_valid and is_instance_valid(world):
				status_changed.emit(build_tools.copy_corner(world, target_cell))
			else:
				status_changed.emit("Aim at a block to select a corner")
			return
		if key == KEY_V:
			if target_valid and is_instance_valid(world) and build_tools.paste(world, target_cell + _target_normal, _overlaps_player):
				status_changed.emit("Blueprint placed · Ctrl+Z to undo")
			else:
				status_changed.emit("Cannot paste · Copy with B, clear the destination")
			return
		if key >= KEY_1 and key <= KEY_8:
			select_block(key - KEY_1 + 1)
		elif key == KEY_F:
			set_flying(not flying)
		elif key == KEY_SPACE:
			_jump_buffer = 0.13
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				select_block(wrapi(selected_block - 1, 1, HOTBAR_SIZE + 1))
			MOUSE_BUTTON_WHEEL_DOWN:
				select_block(wrapi(selected_block + 1, 1, HOTBAR_SIZE + 1))
			MOUSE_BUTTON_LEFT:
				_pending_interaction = 1
			MOUSE_BUTTON_RIGHT:
				_pending_interaction = 2
			MOUSE_BUTTON_MIDDLE:
				_pending_interaction = 3


func _physics_process(delta: float) -> void:
	_interaction_timer = maxf(0.0, _interaction_timer - delta)
	_jump_buffer = maxf(0.0, _jump_buffer - delta)
	_coyote_time = 0.11 if is_on_floor() else maxf(0.0, _coyote_time - delta)
	var active: bool = _can_control()
	var input_vector := Vector2.ZERO
	var sprinting: bool = false
	if active:
		input_vector.x = float(_key(KEY_D) or _key(KEY_RIGHT)) - float(_key(KEY_A) or _key(KEY_LEFT))
		input_vector.y = float(_key(KEY_S) or _key(KEY_DOWN)) - float(_key(KEY_W) or _key(KEY_UP))
		input_vector = input_vector.limit_length()
		sprinting = not flying and (_key(KEY_SHIFT) or _key(KEY_CTRL))
	else:
		_pending_interaction = 0
		_jump_buffer = 0.0

	var direction: Vector3 = global_basis * Vector3(input_vector.x, 0.0, input_vector.y)
	var speed: float = FLY_SPEED if flying else (SPRINT_SPEED if sprinting else WALK_SPEED)
	var acceleration: float = 38.0 if is_on_floor() or flying else 16.0
	velocity.x = move_toward(velocity.x, direction.x * speed, acceleration * delta)
	velocity.z = move_toward(velocity.z, direction.z * speed, acceleration * delta)
	if not active:
		velocity.x = 0.0
		velocity.z = 0.0

	if flying:
		var vertical: float = float(_key(KEY_SPACE)) - float(_key(KEY_SHIFT)) if active else 0.0
		velocity.y = move_toward(velocity.y, vertical * FLY_SPEED, 38.0 * delta)
	else:
		if not is_on_floor():
			velocity.y = maxf(velocity.y - GRAVITY * delta, -42.0)
		elif velocity.y < 0.0:
			velocity.y = -0.1
		if active and _jump_buffer > 0.0 and _coyote_time > 0.0:
			velocity.y = JUMP_SPEED
			_jump_buffer = 0.0
			_coyote_time = 0.0
	move_and_slide()

	if global_position.y < -10.0:
		global_position = world.spawn_position() if is_instance_valid(world) else Vector3(0.5, 20.0, 0.5)
		velocity = Vector3.ZERO
		status_changed.emit("Back on solid ground")

	_update_camera(delta, active, sprinting, input_vector.length())
	_update_target(active)
	if active:
		_update_interaction()


func _can_control() -> bool:
	return controls_enabled and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


func _key(key: Key) -> bool:
	return Input.is_physical_key_pressed(key)


func select_block(id: int) -> void:
	var next: int = clampi(id, 1, HOTBAR_SIZE)
	if selected_block == next:
		return
	selected_block = next
	selection_changed.emit(selected_block)


func set_flying(enabled: bool) -> void:
	if flying == enabled:
		return
	flying = enabled
	velocity.y = 0.0
	_jump_buffer = 0.0
	_coyote_time = 0.0
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING if flying else CharacterBody3D.MOTION_MODE_GROUNDED
	status_changed.emit("Flight on · Space to rise, Shift to descend" if flying else "Flight off · Back to walking")


func _update_camera(delta: float, active: bool, sprinting: bool, movement: float) -> void:
	var bob: float = 0.0
	if active and not flying and is_on_floor() and movement > 0.1:
		_bob_time += delta * (13.0 if sprinting else 9.0)
		bob = sin(_bob_time) * (0.024 if sprinting else 0.015)
	camera.position.y = lerpf(camera.position.y, EYE_HEIGHT + bob, minf(delta * 14.0, 1.0))
	var desired_fov: float = 81.0 if active and sprinting and movement > 0.1 else 76.0
	camera.fov = lerpf(camera.fov, desired_fov, minf(delta * 7.0, 1.0))


func _update_target(active: bool) -> void:
	target_valid = false
	_outline.visible = false
	_update_placement_preview(false)
	if not active or not is_instance_valid(world):
		return
	var start: Vector3 = camera.global_position
	var finish: Vector3 = start - camera.global_basis.z * REACH
	var query := PhysicsRayQueryParameters3D.create(start, finish, 1, [get_rid()])
	query.collide_with_areas = false
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	var hit_position: Vector3 = hit["position"]
	var normal: Vector3 = hit["normal"]
	target_cell = Vector3i((hit_position - normal * 0.01).floor())
	_target_normal = Vector3i(normal.round())
	if world.get_block(target_cell) == 0:
		return
	target_valid = true
	_outline.global_position = Vector3(target_cell) + Vector3.ONE * 0.5
	_outline.visible = true
	_update_placement_preview(true)


func _update_interaction() -> void:
	if _pending_interaction == 3:
		_pending_interaction = 0
		if target_valid:
			var picked: int = world.get_block(target_cell)
			if picked >= 1 and picked <= HOTBAR_SIZE:
				select_block(picked)
		return
	if _interaction_timer > 0.0:
		return
	var action: int = _pending_interaction
	_pending_interaction = 0
	if action == 0:
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			action = 1
		elif Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			action = 2
	if action == 0 or not target_valid or not is_instance_valid(world):
		return
	_interaction_timer = INTERACTION_INTERVAL
	if action == 1:
		if target_cell.y <= 0:
			status_changed.emit("The foundation stays put")
			return
		build_tools.edit(world, target_cell, 0, _overlaps_player)
	elif action == 2:
		var place_cell: Vector3i = target_cell + _target_normal
		if not is_valid_placement(place_cell):
			return
		build_tools.edit(world, place_cell, selected_block, _overlaps_player)
	_update_target(true)


func _overlaps_player(cell: Vector3i) -> bool:
	# A slightly inset standing AABB keeps placement safe without rejecting a
	# floor block whose top merely touches the soles of the capsule.
	var body_bounds := AABB(global_position + Vector3(-BODY_RADIUS, 0.02, -BODY_RADIUS),
		Vector3(BODY_RADIUS * 2.0, BODY_HEIGHT - 0.04, BODY_RADIUS * 2.0))
	return body_bounds.intersects(AABB(Vector3(cell), Vector3.ONE))


func _build_outline() -> void:
	var mesh := ImmediateMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(1.0, 1.0, 1.0, 0.92)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.render_priority = 1
	var corners: Array[Vector3] = []
	for x in [-0.504, 0.504]:
		for y in [-0.504, 0.504]:
			for z in [-0.504, 0.504]:
				corners.append(Vector3(x, y, z))
	mesh.surface_begin(Mesh.PRIMITIVE_LINES, material)
	for index in range(8):
		for bit in [1, 2, 4]:
			var other: int = index ^ bit
			if index < other:
				mesh.surface_add_vertex(corners[index])
				mesh.surface_add_vertex(corners[other])
	mesh.surface_end()
	_outline = MeshInstance3D.new()
	_outline.name = "BlockOutline"
	_outline.mesh = mesh
	_outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_outline)
	_outline.top_level = true
	_outline.global_basis = Basis.IDENTITY
	_outline.visible = false


func reset_build_tools() -> void:
	build_tools.reset()
	_update_placement_preview(false)


func is_valid_placement(cell: Vector3i) -> bool:
	return is_instance_valid(world) and build_tools.can_place(world, cell, _overlaps_player)


func _build_placement_ghost() -> void:
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 1.018
	_ghost_material = StandardMaterial3D.new()
	_ghost_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ghost_material.albedo_color = Color(0.3, 1.0, 0.65, 0.26)
	_placement_ghost = MeshInstance3D.new()
	_placement_ghost.name = "PlacementGhost"
	_placement_ghost.mesh = box
	_placement_ghost.material_override = _ghost_material
	_placement_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_placement_ghost)
	_placement_ghost.top_level = true
	_placement_ghost.global_basis = Basis.IDENTITY
	_placement_ghost.visible = false


func _update_placement_preview(active: bool) -> void:
	if not is_instance_valid(_placement_ghost):
		return
	_placement_ghost.visible = active and target_valid and is_instance_valid(world)
	_placement_ghost_valid = false
	if not _placement_ghost.visible:
		return
	var cell := target_cell + _target_normal
	_placement_ghost_valid = is_valid_placement(cell)
	_placement_ghost.global_position = Vector3(cell) + Vector3.ONE * 0.5
	_ghost_material.albedo_color = Color(0.25, 1.0, 0.65, 0.26) if _placement_ghost_valid else Color(1.0, 0.25, 0.20, 0.38)
