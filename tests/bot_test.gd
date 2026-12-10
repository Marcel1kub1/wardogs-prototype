extends SceneTree

## Headless bot test: walking, shooting, death and respawn, zone scoring and
## damage to the player.
## Run: godot --headless --path . --script res://tests/bot_test.gd

var _fails := 0


func _initialize() -> void:
	print("=== bot test ===")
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
	var field := main.get_node_or_null("Bots") as BotField
	var zone := main.get_node_or_null("ControlZone") as ControlZone
	var menu = main.get_node_or_null("TeamMenu")
	_check("player, terrain, bots, zone and menu exist",
			player != null and terrain != null and field != null and zone != null and menu != null)
	if player == null or terrain == null or field == null or zone == null or menu == null:
		_report()
		return

	menu.choose(0)
	for i in 5:
		await physics_frame
	(main.get_node("Match") as MatchFlow).skip_countdown()

	# --- bots exist and look right ----------------------------------------
	_check("nine bots exist", field.bots.size() == 9, "%d" % field.bots.size())
	var per_team: Array[int] = [0, 0, 0]
	var heights_ok := true
	var colours_ok := true
	var spawns_ok := true
	for bot in field.bots:
		per_team[bot.team] += 1
		var shape := bot.get_node("CollisionShape3D") as CollisionShape3D
		var capsule := shape.shape as CapsuleShape3D if shape != null else null
		if capsule == null or not is_equal_approx(capsule.height, 1.8):
			heights_ok = false
		var wanted: Color = Teams.COLORS[bot.team]
		if not bot.team_colour().is_equal_approx(wanted):
			colours_ok = false
		var spawn: Vector2 = Teams.SPAWNS[bot.team]
		if _flat(bot.global_position).distance_to(spawn) > 8.0:
			spawns_ok = false
	_check("three bots per team",
			per_team[0] == 3 and per_team[1] == 3 and per_team[2] == 3)
	_check("bots are 1.8 m tall", heights_ok)
	_check("bots wear their team colour", colours_ok)
	_check("bots spawn at their team spawn", spawns_ok)
	_check("bots use a 0.6 s fire interval",
			is_equal_approx(field.bots[0].weapon.fire_interval, 0.6),
			"%.1f s" % field.bots[0].weapon.fire_interval)
	_check("bots scan four times per second", is_equal_approx(Bot.SCAN_INTERVAL, 0.25))

	# --- walking -----------------------------------------------------------
	var walker := field.bots[0]
	var start_distance := _flat(walker.global_position).distance_to(Teams.ZONE_CENTRE)
	for i in 90:
		await physics_frame
	var end_distance := _flat(walker.global_position).distance_to(Teams.ZONE_CENTRE)
	_check("bot walks towards the zone", start_distance - end_distance > 3.0,
			"moved %.1f m" % (start_distance - end_distance))
	_check("bot stays on the ground", walker.is_on_floor())

	# --- scoring -----------------------------------------------------------
	zone.set_process(false)
	zone.scoring.reset()
	var scorer := field.bots[0]
	scorer.global_position = zone.global_position
	zone.advance(0.5)
	zone.advance(0.5)
	var alpha_colour: Color = Teams.COLORS[0]
	_check("a bot alone takes the zone", zone.scoring.owner_team == 0,
			"owner %d" % zone.scoring.owner_team)
	_check("a bot scores for its team", zone.scoring.scores[0] == 1,
			"score %d" % zone.scoring.scores[0])
	_check("zone takes the bot's team colour",
			zone.display_colour().is_equal_approx(alpha_colour))

	# --- shooting ----------------------------------------------------------
	var shooter := field.bots[3]
	var target := field.bots[6]
	shooter.spread = 0.0
	shooter.global_position = Vector3(40.0, terrain.height_at(40.0, -60.0) + 0.2, -60.0)
	target.global_position = Vector3(40.0, terrain.height_at(40.0, -40.0) + 0.2, -40.0)
	for i in 120:
		await physics_frame
	_check("bot in range fires its rifle",
			shooter.weapon.magazine < WeaponStats.MAGAZINE or not shooter.is_alive(),
			"%d rounds left" % shooter.weapon.magazine)
	_check("bot fire lowers enemy health",
			target.health.current < 100.0 or not target.is_alive(),
			"health %.0f" % target.health.current)

	# --- death and respawn -------------------------------------------------
	var victim := field.bots[7]
	victim.take_damage(100.0)
	_check("bot dies at zero health", not victim.is_alive() and victim.health.current == 0.0)
	_check("dead bot is hidden", not victim.body_visible())
	var respawned := victim.update_respawn(5.1)
	_check("bot respawns after 5 seconds",
			respawned and victim.is_alive() and victim.health.current == 100.0)
	var spawn_point := _flat(victim.spawn_position)
	_check("bot respawns at its team spawn",
			_flat(victim.global_position).distance_to(spawn_point) < 0.5,
			"%.1f m from spawn" % _flat(victim.global_position).distance_to(spawn_point))

	# --- bots damage the player -------------------------------------------
	player.set_team(1)  # Bravo, so the Alpha bots are enemies.
	var ground := terrain.height_at(0.0, -300.0)
	for index in [1, 2]:
		var attacker := field.bots[index]
		attacker.spread = 0.0
		attacker.global_position = Vector3(-0.8 + 1.6 * float(index - 1), ground + 0.2, -300.0)
		attacker.rotation.y = PI
	player.teleport_to(Vector3(0.0, ground + 0.1, -288.0), 0.0)
	for i in 60:
		await physics_frame
	_check("bot fire damages the player",
			player.health.current < 100.0 or player.is_dead(),
			"health %.0f" % player.health.current)
	for i in 240:
		await physics_frame
		if player.is_dead():
			break
	_check("bot fire can kill the player", player.is_dead())
	if player.is_dead():
		player.update_death(4.1)
		_check("player respawns after bot fire",
				not player.is_dead() and player.health.current == 100.0)

	_report()


func _flat(position: Vector3) -> Vector2:
	return Vector2(position.x, position.z)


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
