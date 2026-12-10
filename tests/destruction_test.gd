extends SceneTree

## Headless destruction test: wall damage from both rifles, crack state,
## breaking, collision loss, debris lifetime and cap, freed build slot, crates
## and barriers.
## Run: godot --headless --path . --script res://tests/destruction_test.gd

var _fails := 0


func _initialize() -> void:
	print("=== destruction test ===")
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
	var debris := main.get_node_or_null("Debris") as DebrisField
	var breakables := main.get_node_or_null("Breakables") as Breakables
	_check("player, terrain, zone, menu, debris and props exist",
			player != null and terrain != null and zone != null and team_menu != null
			and debris != null and breakables != null)
	if player == null or terrain == null or zone == null or team_menu == null \
			or debris == null or breakables == null:
		_report()
		return

	team_menu.choose(0)
	for i in 5:
		await physics_frame
	(main.get_node("Match") as MatchFlow).skip_countdown()
	zone.set_process(false)

	var build := player.build
	var cash := player.cash
	var rifle := player.get_rifle()
	cash.reset_for_round()

	# --- six props ---------------------------------------------------------
	_check("six breakable props exist", breakables.prop_count() == 6,
			"%d" % breakables.prop_count())
	var crates := 0
	var barriers := 0
	for child in breakables.get_children():
		if child is BreakableProp:
			if child.prop_type == "crate":
				crates += 1
			elif child.prop_type == "barrier":
				barriers += 1
	_check("three crates and three barriers", crates == 3 and barriers == 3,
			"%d / %d" % [crates, barriers])

	# --- build a wall ------------------------------------------------------
	player.teleport_to(Vector3(0.0, terrain.height_at(0.0, 12.0) + 0.1, 12.0), 0.0)
	build.select(BuildSystem.SAND_BAG)
	build.update_ghost()
	var built := build.place()
	var wall: BuildWall = null
	var pieces := build.piece_nodes()
	if built and pieces.size() > 0:
		wall = pieces[pieces.size() - 1]
	_check("a wall can be built", built and wall != null)
	if wall == null:
		_report()
		return
	_check("the wall starts at 600 health", wall.health == 600.0, "%.0f" % wall.health)

	# --- rifle damage ------------------------------------------------------
	player.teleport_to(wall.global_position + wall.global_basis.z * 1.2, wall.rotation.y)
	for i in 2:
		await physics_frame
	rifle.weapon.update(3.0)
	var fired := rifle.fire_shot()
	_check("the rifle hits the wall", fired and wall.health < 600.0,
			"%.0f" % wall.health)
	_check("a rifle shot does 34 to the wall", is_equal_approx(wall.health, 566.0),
			"%.0f" % wall.health)

	cash.balance = 10000
	var heavy := player.shop.buy(Shop.HEAVY_RIFLE, player)
	rifle.weapon.update(3.0)
	rifle.fire_shot()
	_check("a heavy rifle shot does 55 to the wall",
			heavy and is_equal_approx(wall.health, 511.0), "%.0f" % wall.health)

	# --- crack state -------------------------------------------------------
	wall._process(0.2)
	var colour_before := wall.colour()
	wall.take_damage(250.0)
	_check("a hit makes the wall flash", wall.is_flashing())
	wall._process(0.2)
	_check("the hit flash fades", not wall.is_flashing())
	_check("the wall cracks below half health",
			wall.is_cracked() and wall.health < 300.0, "%.0f" % wall.health)
	_check("the cracked wall turns darker",
			wall.colour().get_luminance() < colour_before.get_luminance())

	# --- break -------------------------------------------------------------
	var debris_before := debris.piece_count()
	wall.take_damage(1000.0)
	_check("the wall breaks at zero health", wall.is_broken() and wall.health == 0.0)
	_check("a broken wall loses its collision", wall.collision_layer == 0)
	_check("a broken wall is hidden", not wall.visible)
	var debris_added := debris.piece_count() - debris_before
	_check("the break throws four to six debris pieces",
			debris_added >= 4 and debris_added <= 6, "%d" % debris_added)
	await process_frame
	_check("the broken wall is freed", not is_instance_valid(wall))

	# --- debris lifetime ---------------------------------------------------
	var sample := debris.piece_nodes()[0]
	debris.advance(DebrisField.LIFETIME + 0.2)
	_check("debris stays after eight seconds", debris.piece_count() > 0,
			"%d" % debris.piece_count())
	debris.advance(DebrisField.FADE_TIME)
	_check("debris is freed after the fade", debris.piece_count() == 0,
			"%d" % debris.piece_count())
	await process_frame
	_check("the debris node is gone", not is_instance_valid(sample))

	# --- a broken wall frees its slot -------------------------------------
	cash.reset_for_round()
	var placed := 0
	for i in 5:
		var z := 56.0 - 8.0 * i
		player.teleport_to(Vector3(40.0, terrain.height_at(40.0, z) + 0.1, z), 0.0)
		build.select(BuildSystem.SAND_BAG)
		build.update_ghost()
		if build.place():
			placed += 1
	_check("five walls fill the limit", placed == 5 and build.piece_count() == 5,
			"%d pieces" % build.piece_count())

	var oldest: BuildWall = build.piece_nodes()[0]
	oldest.take_damage(1000.0)
	_check("a broken wall frees its slot", build.piece_count() == 4,
			"%d pieces" % build.piece_count())
	player.teleport_to(Vector3(40.0, terrain.height_at(40.0, 8.0) + 0.1, 8.0), 0.0)
	build.select(BuildSystem.SAND_BAG)
	build.update_ghost()
	var rebuilt := build.place()
	_check("the owner can build again after the break",
			rebuilt and build.piece_count() == 5, "%d pieces" % build.piece_count())

	# --- crates and barriers ----------------------------------------------
	var crate: BreakableProp = null
	var barrier: BreakableProp = null
	for child in breakables.get_children():
		if child is BreakableProp:
			if child.prop_type == "crate" and crate == null:
				crate = child
			elif child.prop_type == "barrier" and barrier == null:
				barrier = child
	_check("a wooden crate has 200 health", crate != null and crate.health == 200.0)
	_check("a metal barrier has 400 health", barrier != null and barrier.health == 400.0)
	if crate == null or barrier == null:
		_report()
		return

	crate.take_damage(34.0)
	barrier.take_damage(34.0)
	_check("a crate survives one shot", is_equal_approx(crate.health, 166.0)
			and not crate.is_broken(), "%.0f" % crate.health)
	_check("a barrier survives one shot", is_equal_approx(barrier.health, 366.0)
			and not barrier.is_broken(), "%.0f" % barrier.health)
	crate.take_damage(166.0)
	barrier.take_damage(366.0)
	_check("the crate breaks at zero health", crate.is_broken())
	_check("the barrier breaks at zero health", barrier.is_broken())
	await process_frame
	_check("broken props are freed",
			not is_instance_valid(crate) and not is_instance_valid(barrier))

	# --- debris cap --------------------------------------------------------
	var debris_oldest: RigidBody3D = null
	if debris.piece_count() > 0:
		debris_oldest = debris.piece_nodes()[0]
	for i in 7:
		debris.spawn(Vector3(0.0, terrain.height_at(0.0, 40.0) + 2.0, 40.0),
				Color(0.4, 0.4, 0.4), 6)
	_check("at most 30 debris pieces stay", debris.piece_count() == 30,
			"%d" % debris.piece_count())
	_check("the oldest debris is removed first",
			debris_oldest != null and not debris.piece_nodes().has(debris_oldest))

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
