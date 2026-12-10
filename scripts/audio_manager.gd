class_name AudioManager
extends Node

## Loads the project WAVs and plays them from two small pools: 2D for the
## player's own sounds and UI, 3D for sounds from other fighters.
## No player node is created during play, so shots do not allocate.

const SOUNDS := [
	"rifle_shot", "heavy_shot", "hit_click", "kill_thud", "reload_click",
	"step_soft", "step_loud", "engine_loop", "jeep_break", "break_rumble",
	"beep_low", "beep_fight", "round_end", "test_beep",
]
const POOL_2D := 8
const POOL_3D := 8
const DEFAULT_VOLUME := 0.8

var master_volume := DEFAULT_VOLUME

var last_2d := ""
var last_2d_db := 0.0
var last_2d_pitch := 1.0
var last_3d := ""
var last_3d_db := 0.0
var last_3d_pitch := 1.0
var last_3d_position := Vector3.ZERO

var _streams := {}
var _players_2d: Array[AudioStreamPlayer] = []
var _players_3d: Array[AudioStreamPlayer3D] = []
var _index_2d := 0
var _index_3d := 0
var _counts := {}
var _created := 0


func _ready() -> void:
	add_to_group("audio")
	_load_streams()
	for i in POOL_2D:
		var player := AudioStreamPlayer.new()
		player.bus = "Master"
		add_child(player)
		_players_2d.append(player)
		_created += 1
	for i in POOL_3D:
		var player := AudioStreamPlayer3D.new()
		player.bus = "Master"
		player.unit_size = 18.0
		player.max_distance = 140.0
		add_child(player)
		_players_3d.append(player)
		_created += 1
	set_master_volume(DEFAULT_VOLUME)


## Own sounds and UI: one of the 2D pool, at the listener.
func play_2d(name: String, volume_db := -8.0, pitch := 1.0) -> bool:
	if not _streams.has(name) or _players_2d.is_empty():
		return false
	var player := _players_2d[_index_2d]
	_index_2d = (_index_2d + 1) % _players_2d.size()
	player.stream = _streams[name]
	player.volume_db = volume_db
	player.pitch_scale = pitch
	player.play()
	last_2d = name
	last_2d_db = volume_db
	last_2d_pitch = pitch
	_counts[name] = int(_counts.get(name, 0)) + 1
	return true


## Sounds from other fighters: one of the 3D pool, at the shooter.
func play_3d(name: String, at: Vector3, volume_db := -10.0, pitch := 1.0) -> bool:
	if not _streams.has(name) or _players_3d.is_empty():
		return false
	var player := _players_3d[_index_3d]
	_index_3d = (_index_3d + 1) % _players_3d.size()
	player.stream = _streams[name]
	player.global_position = at
	player.volume_db = volume_db
	player.pitch_scale = pitch
	player.play()
	last_3d = name
	last_3d_db = volume_db
	last_3d_pitch = pitch
	last_3d_position = at
	_counts[name] = int(_counts.get(name, 0)) + 1
	return true


func _exit_tree() -> void:
	for player in _players_2d:
		player.stop()
		player.stream = null
	for player in _players_3d:
		player.stop()
		player.stream = null
	_streams.clear()


func set_master_volume(value: float) -> void:
	master_volume = clampf(value, 0.0, 1.0)
	var bus := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_mute(bus, master_volume <= 0.001)
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(master_volume, 0.001)))


func master_db() -> float:
	return AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Master"))


func stream(name: String) -> AudioStream:
	return _streams.get(name) as AudioStream


func has_stream(name: String) -> bool:
	return _streams.has(name)


func count(name: String) -> int:
	return int(_counts.get(name, 0))


func player_count_2d() -> int:
	return _players_2d.size()


func player_count_3d() -> int:
	return _players_3d.size()


func created_total() -> int:
	return _created


func _load_streams() -> void:
	for name in SOUNDS:
		var loaded := load("res://audio/%s.wav" % name)
		if loaded is AudioStream:
			_streams[name] = loaded
	var engine := _streams.get("engine_loop") as AudioStreamWAV
	if engine != null and engine.format == AudioStreamWAV.FORMAT_16_BITS:
		engine.loop_mode = AudioStreamWAV.LOOP_FORWARD
		engine.loop_begin = 0
		engine.loop_end = engine.data.size() / 2
