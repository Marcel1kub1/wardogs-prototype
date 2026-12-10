extends SceneTree

## Headless jeep test: enter and exit, driving, steering, handbrake, no firing
## while driving, bullet damage, break and respawn, and ground clearance.
## Run: godot --headless --path . --script res://tests/jeep_test.gd

var _fails := 0


func _initialize() -> void:
	print("=== jeep test ===")
	var packed := load("res://scenes/main.tscn") as PackedScene
	_check("main scene loads", packed != null)
	if packed == null:
		_report()
		return

	var main := packed.instantiate()
	root.add_child(main)
	for i in 5:
		await physics_frame

	var player := main.get_node_or_null("Player") as Player
	var terrain := main.get_node_or_null("Terrain") as GreyboxTerrain
	var zone := main.get_node_or_null("ControlZone") as ControlZone
	var team_menu = main.get_node_or_null("TeamMenu")
	var field := main.get_node_or_null("Jeeps") as JeepField
	var debris := main.get_node_or_null("Debris") as DebrisField
	_check("player, terrain, zone, menu, jeeps and debris exist",
			player != null and terrain != null and zone != null and team_menu != null
			and field != null and debris != null)
	if player == null or terrain == null or zone == null or team_menu == null \
			or field == null or debris == null:
		_report()
		return

	team_menu.choose(0)
	for i in 5:
		await physics_frame
	(main.get_node("Match") as MatchFlow).skip_countdown()
	zone.set_process(false)

	_check("three jeeps exist", field.jeeps.size() == 3, "%d" % field.jeeps.size())
	var teams_ok := true
	for index in field.jeeps.size():
		if field.jeeps[index].team != index:
			teams_ok = false
	_check("one jeep per team", teams_ok)
	var jeep := field.jeeps[0] as Jeep
	_check("the jeep wears its team colour",
			jeep.team_colour().is_equal_approx(Teams.COLORS[0]))
	_check("the jeep is about 5 m long and 1.9 m tall",
			is_equal_approx(Jeep.LENGTH, 5.0) and is_equal_approx(Jeep.HEIGHT, 1.9))

	# Move the Alpha jeep to a clear part of the pad for the drive checks.
	var pad := Vector3(40.0, terrain.height_at(40.0, 60.0) + 0.2, 60.0)
	jeep.global_position = pad
	jeep.rotation.y = 0.0
	jeep.reset_physics_interpolation()
	for i in 5:
		await physics_frame

	var key := InputEventKey.new()
	key.physical_keycode = KEY_E
	key.pressed = true

	# --- enter -------------------------------------------------------------
	player.teleport_to(pad + Vector3(0.0, 0.1, 2.0), 0.0)
	await physics_frame
	jeep._unhandled_input(key)
	var player_cam := player.get_node("Head/Camera3D") as Camera3D
	var chase := jeep.get_node_or_null("ChaseCamera") as Camera3D
	_check("E near the jeep puts the player in", player.is_driving())
	_check("the driver is hidden", not player.visible)
	_check("the jeep takes the driver", jeep.driver() == player)
	_check("the player moves to the jeep",
			player.global_position.distance_to(jeep.global_position) < 2.0)
	_check("the chase camera is on", chase != null and chase.current)
	_check("the player camera is off while driving", not player_cam.current)

	var rifle := player.get_rifle()
	var rounds := rifle.weapon.magazine
	Input.action_press("fire")
	for i in 5:
		await process_frame
	Input.action_release("fire")
	_check("the player cannot shoot while driving", rifle.weapon.magazine == rounds,
			"%d rounds" % rifle.weapon.magazine)

	# --- drive and steer ---------------------------------------------------
	var start := jeep.global_position
	var yaw_before := jeep.rotation.y
	Input.action_press("move_forward")
	for i in 120:
		await physics_frame
	_check("driving forward moves the jeep",
			jeep.global_position.distance_to(start) > 8.0,
			"%.1f m" % jeep.global_position.distance_to(start))
	_check("the jeep reaches about 22 m/s", jeep.speed() > 20.0,
			"%.1f m/s" % jeep.speed())
	Input.action_press("move_left")
	for i in 60:
		await physics_frame
	Input.action_release("move_left")
	_check("steering turns the jeep",
			absf(wrapf(jeep.rotation.y - yaw_before, -PI, PI)) > 0.3,
			"%.2f rad" % wrapf(jeep.rotation.y - yaw_before, -PI, PI))

	# --- handbrake ---------------------------------------------------------
	Input.action_release("move_forward")
	Input.action_press("jump")
	for i in 60:
		await physics_frame
	Input.action_release("jump")
	_check("the handbrake slows the jeep", jeep.speed() < 1.0,
			"%.1f m/s" % jeep.speed())

	# --- exit --------------------------------------------------------------
	jeep._unhandled_input(key)
	_check("E again gets the player out", not player.is_driving() and player.visible)
	_check("the player leaves beside the jeep",
			player.global_position.distance_to(jeep.global_position) > 1.0
			and player.global_position.distance_to(jeep.global_position) < 6.0,
			"%.1f m" % player.global_position.distance_to(jeep.global_position))
	_check("the player camera returns", player_cam.current)
	_check("the chase camera turns off", chase != null and not chase.current)

	# --- damage and break --------------------------------------------------
	player.teleport_to(jeep.global_position + jeep.global_basis.z * 3.0, jeep.rotation.y)
	var head := player.get_node("Head") as Node3D
	head.rotation.x = -0.15
	for i in 2:
		await physics_frame
	rifle.weapon.update(3.0)
	var fired := rifle.fire_shot()
	_check("a rifle shot damages the jeep", fired and is_equal_approx(jeep.health, 766.0),
			"%.0f, fired %s" % [jeep.health, fired])

	var debris_before := debris.piece_count()
	jeep.take_damage(1000.0)
	_check("the jeep breaks at zero health", jeep.is_broken() and jeep.health == 0.0)
	_check("a broken jeep is hidden", not jeep.visible)
	_check("the break shows an orange flash", jeep.flash_visible())
	_check("the break throws debris", debris.piece_count() > debris_before,
			"%d pieces" % debris.piece_count())

	var respawned := jeep.update_respawn(15.1)
	_check("the jeep respawns after 15 seconds",
			respawned and not jeep.is_broken() and jeep.health == 800.0)
	_check("the jeep respawns at its spawn",
			Vector2(jeep.global_position.x, jeep.global_position.z).distance_to(
				Vector2(jeep.spawn_position.x, jeep.spawn_position.z)) < 1.0,
			"%.1f m" % Vector2(jeep.global_position.x, jeep.global_position.z
				).distance_to(Vector2(jeep.spawn_position.x, jeep.spawn_position.z)))
	_check("the respawned jeep is visible", jeep.visible)

	# --- five seconds of driving above the ground -------------------------
	player.teleport_to(jeep.global_position + Vector3(0.0, 0.2, 2.0), jeep.rotation.y)
	await physics_frame
	jeep._unhandled_input(key)
	_check("the player can enter the respawned jeep", player.is_driving())

	var min_clearance := 999.0
	Input.action_press("move_forward")
	for i in 300:
		await physics_frame
		var flat := Vector2(jeep.global_position.x, jeep.global_position.z)
		var ground := terrain.height_at(flat.x, flat.y)
		min_clearance = minf(min_clearance, jeep.global_position.y - ground)
	Input.action_release("move_forward")
	_check("the jeep stays above the ground for 5 seconds", min_clearance > -0.6,
			"%.2f m" % min_clearance)

	_report()


func _check(label: String, ok: bool, detail: String = "") -> void:
	var line := ("PASS  " if ok else "FAIL  ") + label
	if detail != "":
		line += "  [" + detail + "]"
	print(line)
	if not ok:
		_fails += 1


func _report() -> void:
	if _fails == 0:
		print("=== all checks passed ===")
		quit(0)
	else:
		print("=== %d check(s) failed ===" % _fails)
		quit(1)
