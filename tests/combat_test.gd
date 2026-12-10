extends SceneTree

## Headless combat test: rifle numbers, hitscan damage, dummy kill and respawn,
## player death and respawn, aim zoom.
## Run: godot --headless --path . --script res://tests/combat_test.gd

var _fails := 0


func _initialize() -> void:
	print("=== combat test ===")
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
	var hud := main.get_node_or_null("HUD")
	var field := main.get_node_or_null("Dummies") as DummyField
	var menu = main.get_node_or_null("TeamMenu")
	_check("player, HUD, dummies and menu exist",
			player != null and hud != null and field != null and menu != null)
	if player == null or hud == null or field == null or menu == null:
		_report()
		return

	menu.choose(0)
	for i in 5:
		await physics_frame
	(main.get_node("Match") as MatchFlow).skip_countdown()

	var rifle := player.get_rifle()
	var camera := player.get_node("Head/Camera3D") as Camera3D
	_check("rifle exists", rifle != null)
	_check("camera hip fov is 75", absf(camera.fov - 75.0) < 1.0, "%.1f" % camera.fov)
	if rifle == null:
		_report()
		return

	# --- weapon numbers -----------------------------------------------------
	_check("damage is 34", WeaponStats.DAMAGE == 34.0)
	_check("range is 300 m", WeaponStats.RANGE == 300.0)
	_check("fire rate is 600 rpm", is_equal_approx(60.0 / WeaponStats.FIRE_INTERVAL, 600.0),
			"%.0f rpm" % (60.0 / WeaponStats.FIRE_INTERVAL))
	_check("magazine holds 30", WeaponStats.MAGAZINE == 30)
	_check("reload time is 2.2 s", is_equal_approx(WeaponStats.RELOAD_TIME, 2.2))
	_check("rifle starts with full ammo",
			rifle.weapon.magazine == 30 and rifle.weapon.reserve == WeaponStats.RESERVE)
	_check("fire, aim and reload actions exist",
			InputMap.has_action("fire") and InputMap.has_action("aim")
			and InputMap.has_action("reload")
			and not InputMap.action_get_events("fire").is_empty())

	# --- ammo and reload rules ---------------------------------------------
	var stats := WeaponStats.new()
	_check("first shot fires", stats.fire())
	_check("cooldown blocks the next shot", not stats.fire())
	stats.update(0.11)
	_check("shot allowed after 0.1 s", stats.fire())
	stats.magazine = 0
	stats.update(0.2)
	_check("empty magazine cannot fire", not stats.fire())
	_check("reload starts", stats.start_reload())
	stats.update(2.0)
	_check("reload is not finished early", stats.magazine == 0 and stats.reload_left > 0.0,
			"%.1f s left" % stats.reload_left)
	stats.update(0.3)
	_check("reload fills the magazine", stats.magazine == 30)
	_check("reload takes ammo from the reserve", stats.reserve == 180, "reserve %d" % stats.reserve)

	# --- health rules -------------------------------------------------------
	var health := Health.new()
	_check("health starts at 100", health.current == 100.0)
	_check("one hit is not fatal", not health.apply_damage(34.0))
	_check("one hit leaves 66", is_equal_approx(health.current, 66.0), "%.0f" % health.current)
	health.apply_damage(34.0)
	_check("three hits kill", health.apply_damage(34.0) and health.is_dead())

	# --- dummies ------------------------------------------------------------
	_check("six dummies exist", field.targets.size() == 6, "%d" % field.targets.size())
	var all_healthy := true
	var all_near_zone := true
	for target in field.targets:
		if target.health.current != 100.0:
			all_healthy = false
		if Vector2(target.global_position.x, target.global_position.z).distance_to(
				Teams.ZONE_CENTRE) > 100.0:
			all_near_zone = false
	_check("every dummy has 100 health", all_healthy)
	_check("dummies are inside the control zone", all_near_zone)

	# --- shoot a dummy ------------------------------------------------------
	var dummy := field.targets[0]
	player.teleport_to(dummy.global_position - Vector3(0.0, 0.0, 6.0), PI)
	for i in 3:
		await physics_frame

	var pitch_before := player.pitch_degrees()
	var effects_before := main.get_child_count()
	var fired := rifle.fire_shot()
	_check("rifle fires a shot", fired)
	_check("shot makes a tracer and an impact spark",
			main.get_child_count() == effects_before + 2,
			"%d new effect nodes" % (main.get_child_count() - effects_before))
	_check("shot hits the dummy for 34", is_equal_approx(dummy.health.current, 66.0),
			"health %.0f" % dummy.health.current)
	_check("first hit does not kill", dummy.is_alive())
	_check("hit flash shows", dummy.is_flashing())
	_check("shot kicks the view up", player.pitch_degrees() > pitch_before)
	_check("muzzle flash shows", rifle.is_muzzle_flash_visible())

	dummy.update_target(0.2)
	_check("hit flash fades", not dummy.is_flashing())

	rifle.weapon.update(0.2)
	rifle.fire_shot()
	_check("second hit leaves 32", is_equal_approx(dummy.health.current, 32.0),
			"health %.0f" % dummy.health.current)
	_check("second hit does not kill", dummy.is_alive())

	rifle.weapon.update(0.2)
	rifle.fire_shot()
	_check("third hit kills the dummy", not dummy.is_alive())
	_check("dead dummy has zero health", dummy.health.current == 0.0)
	_check("rifle used three rounds", rifle.weapon.magazine == 27)
	_check("dead dummy is hidden", not dummy.visible)

	for i in 2:
		await process_frame
	_check("HUD shows the remaining ammo", hud.get_node("Ammo").text == "27 / 210",
			hud.get_node("Ammo").text)

	# --- dummy respawn ------------------------------------------------------
	dummy.update_target(4.8)
	_check("dummy waits 5 seconds", not dummy.is_alive(),
			"%.1f s left" % dummy.respawn_left())
	dummy.update_target(0.4)
	_check("dummy respawns with full health",
			dummy.is_alive() and dummy.health.current == 100.0 and dummy.visible)

	# --- player health and death -------------------------------------------
	_check("player starts at 100 health", player.health.current == 100.0)
	_check("HUD health shows 100", hud.get_node("Health/Number").text == "100")

	player.take_damage(100.0)
	_check("player dies at zero health", player.is_dead() and player.health.current == 0.0)
	_check("player controls stop on death", not player.controls_enabled)
	for i in 3:
		await process_frame
	_check("death screen shows", hud.get_node("Death").visible)
	_check("HUD health shows 0", hud.get_node("Health/Number").text == "0")

	var respawned := player.update_death(4.1)
	_check("player respawns after 4 seconds", respawned and not player.is_dead())
	_check("respawn restores health", player.health.current == 100.0)
	_check("respawn restores ammo",
			rifle.weapon.magazine == 30 and rifle.weapon.reserve == WeaponStats.RESERVE,
			"%d / %d" % [rifle.weapon.magazine, rifle.weapon.reserve])
	_check("respawn enables controls", player.controls_enabled)
	var alpha_spawn: Vector2 = Teams.SPAWNS[0]
	_check("respawn is at the team spawn",
			Vector2(player.global_position.x, player.global_position.z).distance_to(alpha_spawn) < 1.0,
			"%.1f m away" % Vector2(player.global_position.x, player.global_position.z
					).distance_to(alpha_spawn))
	for i in 3:
		await process_frame
	_check("death screen hides", not hud.get_node("Death").visible)
	_check("HUD health is full again", hud.get_node("Health/Number").text == "100")

	# --- aim zoom -----------------------------------------------------------
	Input.action_press("aim")
	for i in 45:
		await physics_frame
	_check("aiming narrows the fov to 55", absf(camera.fov - 55.0) < 1.0, "%.1f" % camera.fov)
	Input.action_release("aim")
	for i in 45:
		await physics_frame
	_check("hip fov returns to 75", absf(camera.fov - 75.0) < 1.0, "%.1f" % camera.fov)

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
