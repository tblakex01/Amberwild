extends SceneTree
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, msg: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + msg)

func _run() -> void:
	if not ResourceLoader.exists("res://scripts/day_night.gd"):
		check(false, "Day/night controller exists")
		quit(1)
		return
	var scene := Node3D.new()
	root.add_child(scene)
	var world := VoxelWorld.new()
	scene.add_child(world)
	world.generate(240619)
	var player := SandboxPlayer.new()
	player.world = world
	scene.add_child(player)
	player.position = world.spawn_position()
	player.set_physics_process(false)
	var env := Environment.new()
	var sky := ProceduralSkyMaterial.new()
	var sun := DirectionalLight3D.new()
	scene.add_child(sun)
	await process_frame
	var cycle = load("res://scripts/day_night.gd").new()
	scene.add_child(cycle)
	cycle.setup(env, sky, sun, world, player)
	cycle.set_process(false)
	cycle.set_time_hours(12.0)
	check(cycle.time_label().contains("12:00"), "time label formats noon")
	var daylight: float = sun.light_energy
	var day_sky := sky.sky_top_color
	var day_ambient := env.ambient_light_energy
	var noon_rotation := sun.rotation
	cycle.set_time_hours(18.0)
	check(daylight > sun.light_energy and sky.sky_horizon_color.r > sky.sky_horizon_color.b, "sunset reduces direct light and warms horizon")
	cycle.set_time_hours(0.0)
	check(sun.light_energy < daylight * 0.1 and env.ambient_light_energy < day_ambient and sky.sky_top_color.get_luminance() < day_sky.get_luminance(), "night is visually darker")
	check(sun.rotation != noon_rotation and cycle.time_label().contains("00:00"), "solar angle and midnight label")
	cycle.advance_to_next_phase()
	check(cycle.time_label().contains("06:00"), "advance from midnight to sunrise")
	cycle.set_time_hours(23.99)
	cycle._process(1.0)
	check(cycle.time_label().contains("00:"), "clock wraps after midnight")
	var pos := Vector3i(2, 30, 2)
	player.position = Vector3(pos) + Vector3(0, 0, 3)
	world.set_block(pos, 8)
	cycle.set_time_hours(0.0)
	cycle.refresh_crystals()
	check(cycle.has_crystal_light(pos) and cycle.active_crystal_count() >= 1 and cycle.active_crystal_count() <= 8, "nearby exposed crystal lights refresh within capped pool")
	world.set_block(pos, 0)
	cycle.refresh_crystals()
	check(cycle.has_crystal_light(pos) == false, "removed crystal does not retain a ghost light")
	for x in range(-2, 3):
		for z in range(-2, 3):
			world.set_block(Vector3i(x * 2, 30, z * 2), 8)
	cycle.refresh_crystals()
	check(cycle.active_crystal_count() == 8, "many nearby crystals use at most eight lights")
	player.position = Vector3(10000, 35, 10000)
	cycle.refresh_crystals()
	check(cycle.active_crystal_count() == 0, "far-off crystal lights absent")
	scene.queue_free()
	await process_frame
	print("Day/night tests: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
