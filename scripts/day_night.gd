class_name AmberwildDayNight
extends Node3D
## Curved sunlight, midnight-blue skies, and a bounded pool of crystal lights.
## Time advances while the island is open; it is intentionally not persisted.

const MAX_LIGHTS := 8
const SEARCH_RADIUS := 12
const REFRESH_SECONDS := 0.65
const CRYSTAL_ID := 8

@export_range(30.0, 3600.0, 10.0) var day_length_seconds := 480.0
var hours: float = 10.0
var _environment: Environment
var _sky: ProceduralSkyMaterial
var _sun: DirectionalLight3D
var _moon: DirectionalLight3D
var _world: VoxelWorld
var _player: SandboxPlayer
var _lights: Array[OmniLight3D] = []
var _glints: Array[MeshInstance3D] = []
var _active_cells: Array[Vector3i] = []
var _active_count := 0
var _refresh_timer := 0.0
var _configured := false

func setup(environment: Environment, sky_material: ProceduralSkyMaterial, sun: DirectionalLight3D, world: VoxelWorld, player: SandboxPlayer) -> void:
	_environment = environment
	_sky = sky_material
	_sun = sun
	_world = world
	_player = player
	_moon = DirectionalLight3D.new()
	_moon.name = "Moonlight"
	_moon.light_color = Color("839bdf")
	_moon.shadow_enabled = false
	_moon.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(_moon)
	var glow_material := StandardMaterial3D.new()
	glow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_material.albedo_color = Color("b9fff1")
	var gem := BoxMesh.new()
	gem.size = Vector3(0.46, 0.46, 0.018)
	for i in range(MAX_LIGHTS):
		var light := OmniLight3D.new()
		light.name = "CrystalLight%d" % i
		light.light_color = Color("73f3dc")
		light.omni_range = 5.5
		light.omni_attenuation = 1.7
		light.shadow_enabled = false
		add_child(light)
		light.hide()
		_lights.append(light)
		var glint := MeshInstance3D.new()
		glint.name = "CrystalGlint%d" % i
		glint.mesh = gem
		glint.material_override = glow_material
		glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(glint)
		glint.hide()
		_glints.append(glint)
	_configured = true
	_apply_sky()
	refresh_crystals()

func set_time_hours(value: float) -> void:
	hours = fposmod(value, 24.0)
	if _configured:
		_apply_sky()

func time_label() -> String:
	var minute_of_day := int(floor(hours * 60.0)) % 1440
	var hour := minute_of_day / 60
	var minute := minute_of_day % 60
	var phase := "NIGHT"
	if hours >= 5.0 and hours < 8.0:
		phase = "DAWN"
	elif hours >= 8.0 and hours < 17.0:
		phase = "DAY"
	elif hours >= 17.0 and hours < 20.0:
		phase = "DUSK"
	return "%02d:%02d · %s" % [hour, minute, phase]

func advance_to_next_phase() -> void:
	for boundary: float in [6.0, 12.0, 18.0, 24.0]:
		if boundary > hours + 0.0001:
			set_time_hours(boundary)
			return
	set_time_hours(0.0)

func _process(delta: float) -> void:
	if not _configured:
		return
	hours = fposmod(hours + delta * 24.0 / maxf(day_length_seconds, 1.0), 24.0)
	# Continuously interpolate colors and sun angle; crystal searches run on a timer.
	_apply_sky()
	_refresh_timer += delta
	if _refresh_timer >= REFRESH_SECONDS:
		_refresh_timer = 0.0
		refresh_crystals()

func _apply_sky() -> void:
	var angle := (hours - 6.0) * TAU / 24.0
	var height := sin(angle)
	var daylight := smoothstep(-0.12, 0.65, height)
	var twilight := (1.0 - smoothstep(0.0, 0.55, absf(height))) * smoothstep(-0.26, 0.03, height)
	_sun.rotation_degrees = Vector3(-rad_to_deg(angle), -45.0, 0.0)
	_sun.light_energy = 1.12 * smoothstep(0.0, 0.75, height)
	_sun.light_color = Color("fff2ce").lerp(Color("ff9f5e"), twilight)
	_moon.rotation_degrees = _sun.rotation_degrees + Vector3(180.0, 0.0, 0.0)
	_moon.light_energy = 0.22 * (1.0 - smoothstep(-0.35, 0.10, height))
	_sky.sky_top_color = Color("07142d").lerp(Color("397ca5"), daylight).lerp(Color("56437b"), twilight * 0.56)
	_sky.sky_horizon_color = Color("253652").lerp(Color("c1dfd7"), daylight).lerp(Color("ed905e"), twilight)
	_sky.ground_horizon_color = _sky.sky_horizon_color
	_sky.ground_bottom_color = Color("101d38").lerp(Color("3f6372"), daylight)
	_environment.ambient_light_color = Color("8493d4").lerp(Color("c1d9cf"), daylight).lerp(Color("f3b27c"), twilight * 0.45)
	_environment.ambient_light_energy = lerpf(0.14, 0.36, daylight)
	_environment.background_energy_multiplier = lerpf(0.78, 0.9, daylight)
	_environment.fog_light_color = Color("162b50").lerp(Color("b9d9cc"), daylight).lerp(Color("d99272"), twilight * 0.75)
	_environment.fog_density = lerpf(0.006, 0.0035, daylight)
	for i in range(_active_count):
		_lights[i].light_energy = lerpf(2.3, 0.32, daylight)

func active_crystal_count() -> int:
	return _active_count

func has_crystal_light(cell: Vector3i) -> bool:
	return _active_cells.has(cell)

func refresh_crystals() -> void:
	_active_count = 0
	_active_cells.clear()
	for light in _lights:
		light.hide()
	for glint in _glints:
		glint.hide()
	if not is_instance_valid(_world) or not is_instance_valid(_player):
		return
	var observer := _player.global_position
	var center := Vector3i(observer.floor())
	var candidates: Array[Dictionary] = []
	for x in range(center.x - SEARCH_RADIUS, center.x + SEARCH_RADIUS + 1):
		for y in range(maxi(0, center.y - SEARCH_RADIUS), mini(VoxelWorld.WORLD_HEIGHT - 1, center.y + SEARCH_RADIUS) + 1):
			for z in range(center.z - SEARCH_RADIUS, center.z + SEARCH_RADIUS + 1):
				var cell := Vector3i(x, y, z)
				var dist := observer.distance_squared_to(Vector3(cell) + Vector3.ONE * 0.5)
				if dist > SEARCH_RADIUS * SEARCH_RADIUS or _world.get_block(cell) != CRYSTAL_ID:
					continue
				var face := Vector3.ZERO
				var best := -INF
				for normal: Vector3i in VoxelWorld.FACE_NORMALS:
					if _world.get_block(cell + normal) != 0:
						continue
					var facing := Vector3(normal).dot(observer - Vector3(cell) - Vector3.ONE * 0.5)
					if facing > best:
						best = facing
						face = Vector3(normal)
				if face != Vector3.ZERO:
					candidates.append({"cell": cell, "face": face, "distance": dist})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.distance < b.distance)
	_active_count = mini(MAX_LIGHTS, candidates.size())
	for i in range(_active_count):
		var cell: Vector3i = candidates[i].cell
		var normal: Vector3 = candidates[i].face
		var origin := Vector3(cell) + Vector3.ONE * 0.5
		_active_cells.append(cell)
		_lights[i].position = origin + normal * 0.65
		_lights[i].show()
		var glint := _glints[i]
		glint.position = origin + normal * 0.515
		glint.look_at(glint.global_position + normal, Vector3.FORWARD if absf(normal.y) > 0.9 else Vector3.UP)
		glint.rotate_object_local(Vector3.BACK, PI * 0.25)
		glint.show()
	_apply_sky()
