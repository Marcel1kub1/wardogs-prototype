extends SceneTree

## Headless build test: G menu, pick, ghost grid and wheel turn, valid and
## invalid placement, cash, the five piece limit and wall collision.
## Run: godot --headless --path . --script res://tests/build_test.gd

var _fails := 0


func _initialize() -> void:
	print("=== build test ===")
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
	var build_menu := main.get_node_or_null("BuildMenu") as BuildMenu
	var hud := main.get_node_or_null("HUD")
	_check("player, terrain, zone, menus and HUD exist",
			player != null and terrain != null and zone != null and team_menu != null
			and build_menu != null and hud != null)
	if player == null or terrain == null or zone == null or team_menu == null \
			or build_menu == null or hud == null:
		_report()
		return

	team_menu.choose(0)
	for i in 5:
		await physics_frame
	(main.get_node("Match") as MatchFlow).skip_countdown()
	zone.set_process(false)

	var build := player.build
	var cash := player.cash
	_check("the player has a build system", build != null)
	if build == null:
		_report()
		return
	cash.reset_for_round()
	build.cancel()

	# --- G menu ------------------------------------------------------------
	_check("build menu starts closed", not build_menu.is_open())
	var key := InputEventKey.new()
	key.physical_keycode = KEY_G
	key.pressed = true
	build_menu._unhandled_input(key)
	_check("G opens the build menu", build_menu.is_open())
	_check("the menu lists two walls", build_menu.row_count() == 2)
	_check("the menu shows names and prices",
			build_menu.name_for(BuildSystem.SAND_BAG) == "Sandbag wall"
			and build_menu.price_for(BuildSystem.SAND_BAG) == "$300"
			and build_menu.name_for(BuildSystem.CONCRETE) == "Concrete wall"
			and build_menu.price_for(BuildSystem.CONCRETE) == "$600")

	cash.balance = 100
	build_menu.refresh()
	_check("Build buttons are disabled when cash is too low",
			build_menu.button_for(BuildSystem.SAND_BAG).disabled
			and build_menu.button_for(BuildSystem.CONCRETE).disabled)
	cash.balance = 10000
	build_menu.refresh()
	_check("a Build button is enabled when cash is enough",
			not build_menu.button_for(BuildSystem.SAND_BAG).disabled)

	build_menu.button_for(BuildSystem.SAND_BAG).pressed.emit()
	_check("a pick opens the ghost",
			build.is_active() and build.ghost_visible() and not build_menu.is_open())

	var rifle := player.get_rifle()
	rifle.weapon.update(3.0)
	var rounds := rifle.weapon.magazine
	Input.action_press("fire")
	for i in 4:
		await process_frame
	Input.action_release("fire")
	_check("the ghost blocks firing", rifle.weapon.magazine == rounds,
			"%d rounds" % rifle.weapon.magazine)

	# --- ghost -------------------------------------------------------------
	player.teleport_to(Vector3(0.0, terrain.height_at(0.0, 12.0) + 0.1, 12.0), 0.0)
	build.update_ghost()
	var spot := build.ghost_position()
	_check("the ghost snaps to the 4 m grid",
			is_equal_approx(spot.x, 0.0) and is_equal_approx(spot.z, 8.0),
			"%.1f, %.1f" % [spot.x, spot.z])
	_check("a clear pad spot can be built on", build.can_place())
	_check("the ghost is green on a valid spot",
			build.ghost_colour().g > build.ghost_colour().r)

	var yaw_before := build.ghost_yaw()
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	build._unhandled_input(wheel)
	_check("the mouse wheel turns the ghost",
			absf(wrapf(build.ghost_yaw() - yaw_before, -PI, PI)) > 1.0,
			"%.2f rad" % build.ghost_yaw())

	# --- build a wall ------------------------------------------------------
	var cash_before := cash.balance
	_check("a valid spot builds the wall", build.place() and build.piece_count() == 1,
			"%d pieces" % build.piece_count())
	_check("building takes $300", cash.balance == cash_before - 300,
			"$%d" % cash.balance)
	var pieces := build.piece_nodes()
	var first_wall: BuildWall = pieces[0] if pieces.size() > 0 else null
	_check("the wall stands at the ghost spot",
			first_wall != null and Vector2(first_wall.global_position.x,
			first_wall.global_position.z).distance_to(Vector2(spot.x, spot.z)) < 0.1)
	_check("the wall has 600 health", first_wall != null and first_wall.health == 600.0)
	_check("the wall is 4 m wide and 2.5 m tall",
			is_equal_approx(BuildWall.WIDTH, 4.0) and is_equal_approx(BuildWall.HEIGHT, 2.5))

	# --- invalid spot ------------------------------------------------------
	await physics_frame
	build.update_ghost()
	_check("a wall on the same spot is invalid", not build.can_place())
	_check("the ghost is red on an invalid spot",
			build.ghost_colour().r > build.ghost_colour().g)
	var cash_held := cash.balance
	_check("an invalid spot refuses the build",
			not build.place() and build.piece_count() == 1 and cash.balance == cash_held)

	# --- cancel ------------------------------------------------------------
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	build._unhandled_input(right)
	_check("right click cancels the ghost",
			not build.is_active() and not build.ghost_visible())

	# --- wall blocks walking ----------------------------------------------
	player.teleport_to(Vector3(0.0, terrain.height_at(0.0, 5.5) + 0.1, 5.5), PI)
	for i in 3:
		await physics_frame
	Input.action_press("move_forward")
	for i in 60:
		await physics_frame
	Input.action_release("move_forward")
	var stop_z := player.global_position.z
	var wall_hit := player.get_slide_collision_count() > 0 \
			and player.get_slide_collision(0).get_collider() is BuildWall
	_check("the wall stops the player walking through it",
			stop_z < 5.95 and wall_hit, "z %.2f" % stop_z)

	# --- five piece limit --------------------------------------------------
	cash.reset_for_round()
	build.select(BuildSystem.SAND_BAG)
	for i in 5:
		var z_pos := 60.0 - 8.0 * i
		player.teleport_to(Vector3(40.0, terrain.height_at(40.0, z_pos) + 0.1, z_pos), 0.0)
		build.update_ghost()
		if not build.place():
			_check("extra wall %d can be placed" % (i + 1), false,
					"cash $%d" % cash.balance)
	_check("six pieces leave five", build.piece_count() == 5, "%d" % build.piece_count())
	for i in 2:
		await process_frame
	_check("the sixth piece removes the oldest", not is_instance_valid(first_wall))

	# --- cash floor --------------------------------------------------------
	build.cancel()
	cash.balance = 200
	player.teleport_to(Vector3(0.0, terrain.height_at(0.0, 80.0) + 0.1, 80.0), 0.0)
	build.select(BuildSystem.SAND_BAG)
	build.update_ghost()
	_check("too little cash makes the spot invalid", not build.can_place())
	var cash_low := cash.balance
	_check("too little cash refuses the build",
			not build.place() and cash.balance == cash_low and cash.balance >= 0,
			"$%d" % cash.balance)

	# --- concrete wall -----------------------------------------------------
	cash.balance = 10000
	build.cancel()
	build.select(BuildSystem.CONCRETE)
	player.teleport_to(Vector3(0.0, terrain.height_at(0.0, 88.0) + 0.1, 88.0), 0.0)
	build.update_ghost()
	var concrete_ok := build.place()
	_check("a concrete wall costs $600", concrete_ok and cash.balance == 9400,
			"$%d" % cash.balance)
	var nodes := build.piece_nodes()
	var concrete: BuildWall = nodes[nodes.size() - 1]
	_check("the concrete wall keeps its type", concrete.wall_type == BuildSystem.CONCRETE)

	# --- G closes the menu -------------------------------------------------
	build.cancel()
	build_menu._unhandled_input(key)
	_check("G reopens the build menu", build_menu.is_open())
	build_menu._unhandled_input(key)
	_check("G closes the build menu", not build_menu.is_open())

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
