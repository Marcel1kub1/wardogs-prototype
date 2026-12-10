extends SceneTree

## Headless sound test: WAV files, pooled players, own and enemy shots, hit
## marker, reload, footsteps, jeep engine, break rumble, round beeps and the
## master volume slider.
## Run: godot --headless --path . --script res://tests/sound_test.gd

var _fails := 0


func _initialize() -> void:
	print("=== sound test ===")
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
	var menu = main.get_node_or_null("TeamMenu")
	var audio := main.get_node_or_null("Audio") as AudioManager
	var bots := main.get_node_or_null("Bots") as BotField
	var jeeps := main.get_node_or_null("Jeeps") as JeepField
	var breakables := main.get_node_or_null("Breakables") as Breakables
	var flow := main.get_node_or_null("Match") as MatchFlow
	var buy := main.get_node_or_null("BuyMenu") as BuyMenu
	_check("player, terrain, zone, menu, audio, bots, jeeps, props, match and shop exist",
			player != null and terrain != null and zone != null and menu != null
			and audio != null and bots != null and jeeps != null
			and breakables != null and flow != null and buy != null)
	if player == null or terrain == null or zone == null or menu == null \
			or audio == null or bots == null or jeeps == null \
			or breakables == null or flow == null or buy == null:
		_report()
		return

	# --- WAV files ---------------------------------------------------------
	var all_files := true
	var all_small := true
	var all_peaks_ok := true
	var all_streams := true
	for name in AudioManager.SOUNDS:
		var path := "res://audio/%s.wav" % name
		var file := FileAccess.open(path, FileAccess.READ)
		var size := file.get_length() if file != null else 0
		if file == null or size < 1000:
			all_files = false
		if size >= 120000:
			all_small = false
		var stream := load(path) as AudioStreamWAV
		if stream == null or stream.data.is_empty() or stream.get_length() < 0.02:
			all_streams = false
		else:
			var peak := _peak(stream)
			if peak < 0.01 or peak > 0.9:
				all_peaks_ok = false
	_check("every WAV exists and is not empty", all_files)
	_check("every WAV imports as a sound", all_streams)
	_check("the WAV files stay small", all_small)
	_check("no WAV clips", all_peaks_ok)
	_check("the engine loop is set to loop",
			(audio.stream("engine_loop") as AudioStreamWAV).loop_mode
				== AudioStreamWAV.LOOP_FORWARD)

	# --- fixed pools -------------------------------------------------------
	var created := audio.created_total()
	var count_2d := audio.player_count_2d()
	var count_3d := audio.player_count_3d()
	for i in 12:
		audio.play_2d("hit_click", -12.0)
		audio.play_3d("rifle_shot", Vector3(10.0, 1.0, 10.0), -12.0)
	_check("the pools have a fixed size",
			audio.player_count_2d() == count_2d and audio.player_count_3d() == count_3d,
			"%d + %d" % [count_2d, count_3d])
	_check("no player node is created per sound", audio.created_total() == created)

	# --- own rifles --------------------------------------------------------
	menu.choose(0)
	for i in 5:
		await physics_frame
	flow.skip_countdown()
	flow.set_process(false)
	zone.set_process(false)

	var rifle := player.get_rifle()
	var ground := terrain.height_at(40.0, 60.0)
	player.teleport_to(Vector3(40.0, ground + 0.1, 60.0), 0.0)
	rifle.weapon.update(3.0)
	rifle.fire_shot()
	_check("the rifle plays its own 2D crack",
			audio.last_2d == "rifle_shot" and is_equal_approx(audio.last_2d_pitch, 1.0),
			"%s %.2f" % [audio.last_2d, audio.last_2d_pitch])

	player.cash.balance = 5000
	player.shop.buy(Shop.HEAVY_RIFLE, player)
	rifle.weapon.update(3.0)
	rifle.fire_shot()
	_check("the heavy rifle plays a deeper, slower crack",
			audio.last_2d == "heavy_shot" and audio.last_2d_pitch < 0.9,
			"%s %.2f" % [audio.last_2d, audio.last_2d_pitch])

	rifle.weapon.magazine = 3
	var reloaded := rifle.reload()
	_check("a reload plays its clicks", reloaded and audio.last_2d == "reload_click",
			audio.last_2d)

	# --- hit marker and kill thud -----------------------------------------
	var victim := bots.bots[3]
	victim.locked = true
	victim.health.current = 100.0
	victim.global_position = Vector3(40.0, terrain.height_at(40.0, 40.0) + 0.2, 40.0)
	player.teleport_to(Vector3(40.0, terrain.height_at(40.0, 46.0) + 0.1, 46.0), 0.0)
	for i in 3:
		await physics_frame
	rifle.weapon.update(3.0)
	rifle.fire_shot()
	_check("a hit on an enemy plays the click", audio.last_2d == "hit_click",
			audio.last_2d)
	victim.health.current = 10.0
	rifle.weapon.update(3.0)
	rifle.fire_shot()
	_check("a kill plays the low thud",
			victim.is_dead() and audio.last_2d == "kill_thud", audio.last_2d)

	# --- enemy shot in 3D --------------------------------------------------
	var shooter := bots.bots[5]
	var target := bots.bots[6]
	shooter.spread = 0.0
	shooter.locked = false
	target.locked = true
	shooter.global_position = Vector3(40.0, terrain.height_at(40.0, -60.0) + 0.2, -60.0)
	shooter.rotation.y = PI
	target.global_position = Vector3(40.0, terrain.height_at(40.0, -40.0) + 0.2, -40.0)
	var shots_before := audio.count("rifle_shot")
	var enemy_fired := false
	for i in 120:
		await physics_frame
		if audio.count("rifle_shot") > shots_before:
			enemy_fired = true
			break
	_check("a bot shot plays in 3D", enemy_fired)
	var expected := shooter.global_position + Vector3(0.0, 1.35, 0.0)
	_check("the enemy shot is at the shooter",
			audio.last_3d_position.distance_to(expected) < 0.2,
			"%.2f m" % audio.last_3d_position.distance_to(expected))
	_check("enemy shots are quieter than own sounds", audio.last_3d_db <= -10.0,
			"%.0f dB" % audio.last_3d_db)

	# --- footsteps ---------------------------------------------------------
	player.teleport_to(Vector3(0.0, terrain.height_at(0.0, 10.0) + 0.1, 10.0), 0.0)
	for i in 3:
		await physics_frame
	var step_start := Vector2(player.global_position.x, player.global_position.z)
	Input.action_press("move_forward")
	for i in 45:
		await physics_frame
	var walked := Vector2(player.global_position.x, player.global_position.z
		).distance_to(step_start)
	_check("walking plays a soft step",
			audio.last_2d == "step_soft" and not player.last_step_loud()
			and walked > 1.0,
			"%s %.1f m/s walked %.1f m" % [audio.last_2d, player.horizontal_speed(),
				walked])
	var sprint_start := Vector2(player.global_position.x, player.global_position.z)
	Input.action_press("sprint")
	for i in 50:
		await physics_frame
	Input.action_release("sprint")
	Input.action_release("move_forward")
	var sprinted := Vector2(player.global_position.x, player.global_position.z
		).distance_to(sprint_start)
	_check("sprinting plays a louder, faster step",
			audio.last_2d == "step_loud" and player.last_step_loud() and sprinted > 2.0,
			"%s %.1f m/s sprinted %.1f m soft %d loud %d" % [audio.last_2d,
				player.horizontal_speed(), sprinted,
				audio.count("step_soft"), audio.count("step_loud")])
	_check("sprint steps come sooner than walk steps",
			Player.SPRINT_STEP_INTERVAL < Player.WALK_STEP_INTERVAL,
			"%.2f / %.2f s" % [Player.SPRINT_STEP_INTERVAL, Player.WALK_STEP_INTERVAL])

	# --- jeep engine -------------------------------------------------------
	var jeep := jeeps.jeeps[0] as Jeep
	player.teleport_to(jeep.global_position + Vector3(0.0, 0.2, 2.5), 0.0)
	await physics_frame
	var key := InputEventKey.new()
	key.physical_keycode = KEY_E
	key.pressed = true
	jeep._unhandled_input(key)
	for i in 3:
		await physics_frame
	_check("the jeep engine idles when the player gets in",
			jeep.engine_playing() and absf(jeep.engine_pitch() - 0.7) < 0.05,
			"%.2f" % jeep.engine_pitch())
	var idle_pitch := jeep.engine_pitch()
	Input.action_press("move_forward")
	for i in 60:
		await physics_frame
	var speed := jeep.speed()
	var wanted := 0.7 + clampf(absf(speed) / Jeep.TOP_SPEED, 0.0, 1.0) * 0.8
	_check("the engine pitch follows the speed",
			speed > 2.0 and absf(jeep.engine_pitch() - wanted) < 0.05
			and jeep.engine_pitch() > idle_pitch,
			"%.1f m/s pitch %.2f" % [speed, jeep.engine_pitch()])
	_check("the engine gets louder with speed", jeep.engine_volume_db() > -16.0,
			"%.0f dB" % jeep.engine_volume_db())
	Input.action_release("move_forward")
	jeep._unhandled_input(key)
	for i in 3:
		await physics_frame
	_check("the engine stops when the player gets out", not jeep.engine_playing())

	# --- break sounds ------------------------------------------------------
	var prop := breakables.get_child(0) as Breakable
	var prop_at := prop.global_position
	prop.take_damage(10000.0)
	_check("a prop break is a 3D rumble",
			prop.is_broken() and audio.last_3d == "break_rumble"
			and audio.last_3d_position.distance_to(prop_at) < 1.5,
			audio.last_3d)
	var jeep_at := jeep.global_position
	jeep.take_damage(1000.0)
	_check("a jeep break has its own sound",
			jeep.is_broken() and audio.last_3d == "jeep_break"
			and audio.last_3d_position.distance_to(jeep_at) < 1.5,
			audio.last_3d)

	# --- round start and end ----------------------------------------------
	var low_before := audio.count("beep_low")
	var fight_before := audio.count("beep_fight")
	flow.start_round()
	for i in 24:
		flow.advance(0.25)
	_check("the countdown plays three low beeps",
			audio.count("beep_low") - low_before == 3,
			"%d" % (audio.count("beep_low") - low_before))
	_check("FIGHT plays a higher beep",
			audio.count("beep_fight") - fight_before == 1
			and audio.last_2d == "beep_fight", audio.last_2d)
	_check("the round goes live after the countdown", flow.is_live())
	zone.scoring.scores = [100, 0, 0]
	flow.advance(0.1)
	_check("a round end plays a low tone",
			flow.is_ended() and audio.last_2d == "round_end", audio.last_2d)

	# --- master volume -----------------------------------------------------
	var slider := buy.volume_slider()
	_check("the buy menu has a volume slider", slider != null
			and is_equal_approx(slider.value, AudioManager.DEFAULT_VOLUME),
			"%.2f" % slider.value)
	slider.value = 0.4
	_check("the slider changes the master volume",
			is_equal_approx(audio.master_volume, 0.4)
			and absf(audio.master_db() - linear_to_db(0.4)) < 0.1,
			"%.2f (%.1f dB)" % [audio.master_volume, audio.master_db()])
	_check("the master volume does not boost the sound", audio.master_db() <= 0.0,
			"%.1f dB" % audio.master_db())
	buy.test_beep_button().pressed.emit()
	_check("the test beep button plays a beep", audio.last_2d == "test_beep",
			audio.last_2d)

	_check("no sound created a new player", audio.created_total() == created,
			"%d players" % audio.created_total())

	# Let the last beep finish so the audio server releases its samples.
	await create_timer(0.7).timeout
	_report()


func _peak(stream: AudioStreamWAV) -> float:
	if stream == null or stream.format != AudioStreamWAV.FORMAT_16_BITS:
		return 0.0
	var data := stream.data
	var peak := 0
	for i in range(0, data.size() - 1, 2):
		var value := int(data[i]) + int(data[i + 1]) * 256
		if value >= 32768:
			value -= 65536
		peak = maxi(peak, absi(value))
	return float(peak) / 32768.0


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
