extends SceneTree

## Headless match flow test: countdown freeze and release, round reset,
## killfeed names, colours, cap and fade, death screen, Tab scoreboard and the
## result panel with Play again and the 20 second auto restart.
## Run: godot --headless --path . --script res://tests/match_test.gd

class FakeFighter extends Node3D:
	var display_name := ""
	var team := 0

var _fails := 0


func _initialize() -> void:
	print("=== match flow test ===")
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
	var hud := main.get_node_or_null("HUD")
	var bots := main.get_node_or_null("Bots") as BotField
	var flow := main.get_node_or_null("Match") as MatchFlow
	var ui := main.get_node_or_null("MatchUI") as MatchUI
	_check("player, terrain, zone, menu, HUD, bots, match and UI exist",
			player != null and terrain != null and zone != null and menu != null
			and hud != null and bots != null and flow != null and ui != null)
	if player == null or terrain == null or zone == null or menu == null \
			or hud == null or bots == null or flow == null or ui == null:
		_report()
		return

	_check("the match waits for a team pick", not flow.is_started())
	menu.choose(0)
	for i in 3:
		await physics_frame
	flow.set_process(false)
	zone.set_process(false)

	# --- countdown blocks input -------------------------------------------
	_check("a round starts with a countdown", flow.is_countdown())
	_check("the countdown lasts 5 seconds",
			is_equal_approx(MatchFlow.COUNTDOWN, 5.0) and flow.countdown_left > 4.0,
			"%.2f s" % flow.countdown_left)
	_check("the countdown blocks the player", not player.controls_enabled)
	_check("the countdown locks the bots", bots.bots[0].locked)
	_check("the countdown shows a number", flow.countdown_text() != "",
			flow.countdown_text())

	var player_start := _flat(player.global_position)
	var bot := bots.bots[0]
	var bot_start := _flat(bot.global_position)
	var rifle := player.get_rifle()
	Input.action_press("move_forward")
	Input.action_press("fire")
	for i in 30:
		await physics_frame
	Input.action_release("move_forward")
	Input.action_release("fire")
	_check("the player cannot move during the countdown",
			_flat(player.global_position).distance_to(player_start) < 0.2,
			"%.2f m" % _flat(player.global_position).distance_to(player_start))
	_check("the bots cannot move during the countdown",
			_flat(bot.global_position).distance_to(bot_start) < 0.2,
			"%.2f m" % _flat(bot.global_position).distance_to(bot_start))
	_check("the player cannot shoot during the countdown",
			rifle.weapon.magazine == WeaponStats.MAGAZINE,
			"%d rounds" % rifle.weapon.magazine)
	_check("the countdown text shows the last seconds",
			ui.countdown_text() in ["1", "2", "3", "4", "5"], ui.countdown_text())

	flow.countdown_left = 1.5
	await process_frame
	await process_frame
	_check("the countdown shows 2 with 1.5 s left", ui.countdown_text() == "2",
			ui.countdown_text())
	flow.countdown_left = 0.5
	await process_frame
	await process_frame
	_check("the countdown shows FIGHT in the last second",
			ui.countdown_text() == "FIGHT", ui.countdown_text())

	flow.advance(0.6)
	await process_frame
	_check("the countdown releases the player", flow.is_live() and player.controls_enabled)
	_check("the countdown releases the bots", not bot.locked)
	_check("the countdown label hides", ui.countdown_text() == "")

	player_start = _flat(player.global_position)
	Input.action_press("move_forward")
	for i in 40:
		await physics_frame
	Input.action_release("move_forward")
	_check("the player moves after the countdown",
			_flat(player.global_position).distance_to(player_start) > 1.0,
			"%.1f m" % _flat(player.global_position).distance_to(player_start))

	# --- new round resets everyone ----------------------------------------
	player.health.current = 20.0
	player.health.armour = 60.0
	player.cash.balance = 7
	player.kills = 9
	player.deaths = 4
	rifle.weapon.magazine = 3
	rifle.weapon.reserve = 4
	var reset_bot := bots.bots[1]
	reset_bot.health.current = 10.0
	reset_bot.weapon.magazine = 1
	reset_bot.cash.balance = 3
	flow.start_round()
	for i in 2:
		await physics_frame
	_check("a new round starts with a countdown",
			flow.is_countdown() and flow.round_number == 2)
	_check("the player resets to full health and no armour",
			player.health.current == 100.0 and player.health.armour == 0.0,
			"%.0f / %.0f" % [player.health.current, player.health.armour])
	_check("the player resets to $10000", player.cash.balance == 10000,
			"$%d" % player.cash.balance)
	_check("the player resets to full ammo",
			rifle.weapon.magazine == 30 and rifle.weapon.reserve == WeaponStats.RESERVE,
			"%d / %d" % [rifle.weapon.magazine, rifle.weapon.reserve])
	_check("kills and deaths reset", player.kills == 0 and player.deaths == 0)
	var alpha_spawn: Vector2 = Teams.SPAWNS[0]
	_check("the player respawns at the team spawn",
			_flat(player.global_position).distance_to(alpha_spawn) < 1.0,
			"%.1f m" % _flat(player.global_position).distance_to(alpha_spawn))
	_check("the bots reset at their spawn",
			reset_bot.is_alive() and reset_bot.health.current == 100.0
			and reset_bot.weapon.magazine == 30
			and _flat(reset_bot.global_position).distance_to(
				_flat(reset_bot.spawn_position)) < 0.5)
	_check("the bots reset to $10000 and zero kills",
			reset_bot.cash.balance == 10000 and reset_bot.kills == 0
			and reset_bot.deaths == 0)
	_check("the team scores reset",
			zone.scoring.scores[0] == 0 and zone.scoring.scores[1] == 0
			and zone.scoring.scores[2] == 0)
	_check("the new round locks the player and bots",
			not player.controls_enabled and reset_bot.locked)
	flow.advance(5.1)
	_check("the new round goes live", flow.is_live() and player.controls_enabled)

	# --- killfeed ----------------------------------------------------------
	var victim := bots.bots[3]  # Bravo 1
	victim.locked = true
	var ground := terrain.height_at(40.0, 40.0)
	victim.global_position = Vector3(40.0, ground + 0.2, 40.0)
	victim.rotation.y = 0.0
	victim.health.current = 10.0
	player.teleport_to(Vector3(40.0, terrain.height_at(40.0, 46.0) + 0.1, 46.0), 0.0)
	for i in 3:
		await physics_frame
	rifle.weapon.update(3.0)
	var fired := rifle.fire_shot()
	_check("the player kills an enemy bot", fired and victim.is_dead())
	_check("the killfeed records one kill", flow.killfeed.size() == 1,
			"%d" % flow.killfeed.size())
	_check("the killfeed has the right names",
			flow.killfeed.killer_name(0) == "Alpha Player"
			and flow.killfeed.victim_name(0) == "Bravo 1",
			flow.killfeed.line_text(0))
	_check("the killfeed has the right teams",
			flow.killfeed.killer_team(0) == 0 and flow.killfeed.victim_team(0) == 1)
	_check("the kill counts for the player and the victim",
			player.kills == 1 and victim.deaths == 1,
			"%d / %d" % [player.kills, victim.deaths])

	await process_frame
	await process_frame
	_check("the line reads killer killed victim",
			ui.kill_line_plain(0) == "Alpha Player killed Bravo 1",
			ui.kill_line_plain(0))
	var line_bbcode := ui.kill_line_bbcode(0)
	_check("both names use their team colours",
			line_bbcode.contains("[color=#%s]Alpha Player" % Teams.COLORS[0].to_html(false))
			and line_bbcode.contains("[color=#%s]Bravo 1" % Teams.COLORS[1].to_html(false)),
			line_bbcode)

	for i in 6:
		var fake := FakeFighter.new()
		fake.display_name = "Fake %d" % (i + 1)
		fake.team = i % Teams.COUNT
		main.add_child(fake)
		flow.record_kill(player, fake)
	_check("the killfeed holds at most five lines", flow.killfeed.size() == 5,
			"%d" % flow.killfeed.size())
	_check("the oldest line is dropped first",
			flow.killfeed.victim_name(0) == "Fake 2"
			and flow.killfeed.victim_name(4) == "Fake 6",
			flow.killfeed.victim_name(0) + " / " + flow.killfeed.victim_name(4))

	flow.killfeed.update(5.5)
	await process_frame
	await process_frame
	_check("five lines still show after 5.5 seconds", ui.kill_line_count() == 5,
			"%d" % ui.kill_line_count())
	_check("a line fades near its end",
			ui.kill_line_alpha(0) < 0.7 and ui.kill_line_alpha(0) > 0.0,
			"%.2f" % ui.kill_line_alpha(0))
	flow.killfeed.update(0.6)
	await process_frame
	await process_frame
	_check("lines drop after 6 seconds", ui.kill_line_count() == 0,
			"%d" % ui.kill_line_count())

	# --- death screen names the killer ------------------------------------
	var killer := bots.bots[4]  # Bravo 2
	killer.locked = true
	player.take_damage(1000.0, killer)
	_check("the player dies", player.is_dead())
	_check("the death records the killer", player.last_killer == "Bravo 2",
			player.last_killer)
	_check("the killer gets the kill", killer.kills == 1 and player.deaths == 1)
	await process_frame
	_check("the death screen names the killer",
			hud.get_node("Death/Killer").visible
			and hud.get_node("Death/Killer").text == "Killed by Bravo 2",
			hud.get_node("Death/Killer").text)
	_check("the death screen counts down",
			hud.get_node("Death/Countdown").text == "Respawning in 4",
			hud.get_node("Death/Countdown").text)
	player.update_death(1.0)
	await process_frame
	_check("the respawn count goes down",
			hud.get_node("Death/Countdown").text == "Respawning in 3",
			hud.get_node("Death/Countdown").text)
	player.update_death(4.1)
	_check("the player respawns", not player.is_dead())

	# --- Tab scoreboard ----------------------------------------------------
	Input.action_press("scoreboard")
	for i in 2:
		await process_frame
	_check("Tab opens the scoreboard", ui.scoreboard_open())
	_check("the scoreboard lists every player and bot", ui.row_count() == 10,
			"%d rows" % ui.row_count())
	var alpha_rows := 0
	var bravo_rows := 0
	for index in ui.row_count():
		if ui.row_team(index) == 0:
			alpha_rows += 1
		elif ui.row_team(index) == 1:
			bravo_rows += 1
	_check("Alpha has its player and three bots",
			alpha_rows == 4 and bravo_rows == 3, "%d / %d" % [alpha_rows, bravo_rows])
	_check("the bots have names", ui.row_for_name("Alpha 1") >= 0
			and ui.row_for_name("Alpha 3") >= 0
			and ui.row_for_name("Bravo 1") >= 0)
	var player_row := ui.row_for_name("Alpha Player")
	_check("the player row exists", player_row >= 0)
	_check("the row shows the player's kills and deaths",
			ui.row_stat(player_row, "kills") == "1"
			and ui.row_stat(player_row, "deaths") == "1",
			"%s / %s" % [ui.row_stat(player_row, "kills"), ui.row_stat(player_row, "deaths")])
	_check("the row shows the player's cash",
			ui.row_stat(player_row, "cash") == "$%d" % player.cash.balance,
			ui.row_stat(player_row, "cash"))
	_check("the rows use the team colour",
			ui.row_colour(player_row).is_equal_approx(Teams.COLORS[0]))
	_check("the team header shows the score", ui.team_header_text(0).begins_with("ALPHA"),
			ui.team_header_text(0))
	Input.action_release("scoreboard")
	for i in 2:
		await process_frame
	_check("releasing Tab closes the scoreboard", not ui.scoreboard_open())

	var overlap := false
	var feed_rect := ui.killfeed_rect()
	for node in [hud.get_node("Health"), hud.get_node("Cash"), hud.get_node("Top")]:
		var rect: Rect2 = (node as Control).get_global_rect()
		if rect.size.x > 0.0 and rect.size.y > 0.0 and rect.intersects(feed_rect):
			overlap = true
	_check("the killfeed does not cover health, cash or the zone score", not overlap)

	# --- round end panel ---------------------------------------------------
	zone.scoring.scores = [100, 20, 5]
	flow.advance(0.1)
	_check("a team at 100 ends the round", flow.is_ended() and flow.winner == 0)
	_check("the result waits 20 seconds",
			flow.end_left > 19.0 and flow.end_left <= MatchFlow.END_TIME,
			"%.1f s" % flow.end_left)
	await process_frame
	_check("the result panel shows", ui.result_visible())
	_check("the panel shows the winner in its colour",
			ui.winner_text() == "ALPHA WINS"
			and ui.winner_colour().is_equal_approx(Teams.COLORS[0]),
			ui.winner_text())
	_check("the panel shows the final team scores",
			ui.result_score_text(0) == "ALPHA  100"
			and ui.result_score_text(1) == "BRAVO  20"
			and ui.result_score_text(2) == "CHARLIE  5",
			ui.result_score_text(0) + " / " + ui.result_score_text(1))
	_check("the panel shows your kills and deaths",
			ui.your_text() == "YOUR KILLS  1      DEATHS  1", ui.your_text())
	_check("the round end locks the player and bots",
			not player.controls_enabled and bots.bots[0].locked)
	_check("the panel has a Play again button",
			ui.play_again_button().text == "Play again")

	var rounds_before := flow.round_number
	ui.play_again_button().pressed.emit()
	await process_frame
	_check("Play again starts a new round",
			flow.is_countdown() and flow.round_number == rounds_before + 1)
	_check("the new round resets the scores",
			flow.score_for(0) == 0 and flow.score_for(1) == 0)
	_check("the result panel hides", not ui.result_visible())

	flow.advance(5.1)
	zone.scoring.scores = [0, 100, 0]
	flow.advance(0.1)
	_check("the other team can win", flow.is_ended() and flow.winner == 1)
	var rounds_before_auto := flow.round_number
	flow.advance(19.0)
	_check("the panel is still up before 20 seconds", flow.is_ended())
	flow.advance(1.2)
	_check("the panel starts a new round after 20 seconds",
			flow.is_countdown() and flow.round_number == rounds_before_auto + 1,
			"round %d" % flow.round_number)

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
