class_name MatchFlow
extends Node

## Round flow: a 5 second freeze and countdown, live play, a result panel when a
## team reaches 100 points, and a new round after 20 seconds or Play again.
## Owns the killfeed data. Tests drive advance() with their own timing.

signal round_started
signal round_ended(winner)

const COUNTDOWN := 5.0
const END_TIME := 20.0
const FIGHT_TIME := 0.6
const PHASE_COUNTDOWN := 0
const PHASE_LIVE := 1
const PHASE_ENDED := 2

var phase := PHASE_COUNTDOWN
var countdown_left := COUNTDOWN
var end_left := 0.0
var winner := -1
var final_scores: Array[int] = [0, 0, 0]
var round_number := 0
var started := false
var killfeed := KillFeed.new()

var _player: Player
var _zone: ControlZone
var _bots: BotField
var _audio: AudioManager
var _last_countdown := ""


func _ready() -> void:
	add_to_group("match")
	_audio = get_tree().get_first_node_in_group("audio") as AudioManager
	_player = get_parent().get_node_or_null("Player") as Player
	_zone = get_parent().get_node_or_null("ControlZone") as ControlZone
	_bots = get_parent().get_node_or_null("Bots") as BotField
	var team_menu := get_parent().get_node_or_null("TeamMenu")
	if team_menu != null and team_menu.has_signal("team_chosen"):
		team_menu.connect("team_chosen", Callable(self, "_on_team_chosen"))
	if _player != null:
		_player.controls_enabled = false
	if _bots != null:
		for bot in _bots.bots:
			bot.locked = true


func _process(delta: float) -> void:
	killfeed.update(delta)
	advance(delta)


## One flow step. Tests call this with their own timing.
func advance(delta: float) -> void:
	if not started:
		return
	match phase:
		PHASE_COUNTDOWN:
			countdown_left -= delta
			_update_countdown_beeps()
			if countdown_left <= 0.0:
				_start_live()
		PHASE_LIVE:
			_check_win()
		PHASE_ENDED:
			end_left -= delta
			if end_left <= 0.0:
				start_round()


func start_round() -> void:
	round_number += 1
	started = true
	phase = PHASE_COUNTDOWN
	countdown_left = COUNTDOWN
	end_left = 0.0
	winner = -1
	final_scores = [0, 0, 0]
	_last_countdown = ""
	killfeed.clear()
	if _zone != null:
		_zone.set_process(true)
		_zone.scoring.reset()
	for jeep in get_tree().get_nodes_in_group("jeeps"):
		if jeep.has_method("force_exit"):
			jeep.force_exit()
	if _player != null:
		_player.reset_for_round()
		_player.controls_enabled = false
	if _bots != null:
		for bot in _bots.bots:
			bot.reset_for_round()
	round_started.emit()


## Skips the pre-round freeze. Used by tests and tools.
func skip_countdown() -> void:
	if started and phase == PHASE_COUNTDOWN:
		countdown_left = 0.0
		_start_live()


func play_again() -> void:
	start_round()


func record_kill(killer: Node, victim: Node) -> void:
	if killer == null or victim == null:
		return
	killfeed.add(_name_of(killer), _team_of(killer), _name_of(victim), _team_of(victim))


func countdown_text() -> String:
	if not started or phase != PHASE_COUNTDOWN:
		return ""
	if countdown_left > FIGHT_TIME:
		return str(int(ceil(countdown_left)))
	if countdown_left > 0.0:
		return "FIGHT"
	return ""


func score_for(team: int) -> int:
	if team < 0 or team >= Teams.COUNT:
		return 0
	if phase == PHASE_ENDED:
		return final_scores[team]
	if _zone == null:
		return 0
	return _zone.scoring.scores[team]


func is_started() -> bool:
	return started


func is_countdown() -> bool:
	return started and phase == PHASE_COUNTDOWN


func is_live() -> bool:
	return started and phase == PHASE_LIVE


func is_ended() -> bool:
	return started and phase == PHASE_ENDED


func _on_team_chosen(_team: int) -> void:
	if not started:
		start_round()


## Three low beeps on 3, 2, 1 and a higher one on FIGHT.
func _update_countdown_beeps() -> void:
	var text := countdown_text()
	if text == _last_countdown:
		return
	_last_countdown = text
	if _audio == null:
		_audio = get_tree().get_first_node_in_group("audio") as AudioManager
	if _audio == null:
		return
	if text == "3" or text == "2" or text == "1":
		_audio.play_2d("beep_low", -10.0)
	elif text == "FIGHT":
		_audio.play_2d("beep_fight", -8.0)


func _start_live() -> void:
	phase = PHASE_LIVE
	countdown_left = 0.0
	if _player != null and not _player.is_dead():
		_player.controls_enabled = not _player.is_driving()
	if _bots != null:
		for bot in _bots.bots:
			bot.locked = false


func _check_win() -> void:
	if _zone == null:
		return
	var reached := -1
	if _zone.scoring.winner >= 0:
		reached = _zone.scoring.winner
	else:
		for team in Teams.COUNT:
			if _zone.scoring.scores[team] >= Teams.WIN_SCORE:
				reached = team
	if reached >= 0:
		_end_round(reached)


func _end_round(team: int) -> void:
	winner = team
	final_scores = [0, 0, 0]
	if _zone != null:
		for index in Teams.COUNT:
			final_scores[index] = _zone.scoring.scores[index]
		_zone.set_process(false)
	phase = PHASE_ENDED
	end_left = END_TIME
	if _player != null:
		_player.controls_enabled = false
	if _bots != null:
		for bot in _bots.bots:
			bot.locked = true
	if _audio == null:
		_audio = get_tree().get_first_node_in_group("audio") as AudioManager
	if _audio != null:
		_audio.play_2d("round_end", -8.0)
	round_ended.emit(team)


func _name_of(node: Node) -> String:
	var value = node.get("display_name")
	if typeof(value) == TYPE_STRING and str(value) != "":
		return str(value)
	return str(node.name)


func _team_of(node: Node) -> int:
	var value = node.get("team")
	if typeof(value) == TYPE_INT:
		return int(value)
	return -1
