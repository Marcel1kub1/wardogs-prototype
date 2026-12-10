class_name MatchUI
extends CanvasLayer

## On-screen match pieces: the countdown, the top-left killfeed, the Tab
## scoreboard and the full screen result panel. Reads MatchFlow and draws it.

var _match: MatchFlow
var _player: Player

var _countdown: Label
var _kill_box: VBoxContainer
var _kill_labels: Array[RichTextLabel] = []

var _scoreboard: Control
var _score_box: VBoxContainer
var _teams_box: VBoxContainer
var _team_headers: Array[Label] = []
var _rows: Array[Dictionary] = []

var _result: Control
var _winner_label: Label
var _score_labels: Array[Label] = []
var _your_label: Label
var _play_again: Button


func _ready() -> void:
	layer = 6
	_match = get_parent().get_node_or_null("Match") as MatchFlow
	_player = get_parent().get_node_or_null("Player") as Player
	_build_countdown()
	_build_killfeed()
	_build_scoreboard()
	_build_result()


func _process(_delta: float) -> void:
	if _match == null:
		return
	var text := _match.countdown_text()
	_countdown.visible = text != ""
	_countdown.text = text
	_refresh_killfeed()

	var rows_open := Input.is_action_pressed("scoreboard") \
			and _match.is_started() and not _match.is_ended()
	if rows_open and not _scoreboard.visible:
		_rebuild_scoreboard()
	_scoreboard.visible = rows_open
	if rows_open:
		_refresh_scoreboard()

	_result.visible = _match.is_ended()
	if _result.visible:
		_refresh_result()


# --- build ---------------------------------------------------------------

func _build_countdown() -> void:
	_countdown = Label.new()
	_countdown.anchor_left = 0.5
	_countdown.anchor_right = 0.5
	_countdown.offset_left = -220.0
	_countdown.offset_top = 160.0
	_countdown.offset_right = 220.0
	_countdown.offset_bottom = 244.0
	_countdown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_countdown.add_theme_font_size_override("font_size", 64)
	_countdown.add_theme_color_override("font_color", Color(1.0, 0.96, 0.86))
	_countdown.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	_countdown.add_theme_constant_override("outline_size", 10)
	_countdown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_countdown.visible = false
	add_child(_countdown)


func _build_killfeed() -> void:
	_kill_box = VBoxContainer.new()
	_kill_box.add_theme_constant_override("separation", 2)
	_kill_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_kill_box)
	_kill_box.position = Vector2(24.0, 286.0)
	_kill_box.size = Vector2(440.0, 160.0)
	for index in KillFeed.MAX_LINES:
		var line := RichTextLabel.new()
		line.bbcode_enabled = true
		line.fit_content = true
		line.scroll_active = false
		line.custom_minimum_size = Vector2(440.0, 24.0)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_theme_font_size_override("normal_font_size", 16)
		line.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
		line.add_theme_constant_override("outline_size", 4)
		line.visible = false
		_kill_box.add_child(line)
		_kill_labels.append(line)


func _build_scoreboard() -> void:
	_scoreboard = Control.new()
	_scoreboard.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scoreboard.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scoreboard.visible = false
	add_child(_scoreboard)

	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.06, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scoreboard.add_child(dim)

	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scoreboard.add_child(centre)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(760.0, 0.0)
	centre.add_child(panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 26)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_right", 26)
	margin.add_theme_constant_override("margin_bottom", 22)
	panel.add_child(margin)
	_score_box = VBoxContainer.new()
	_score_box.add_theme_constant_override("separation", 5)
	margin.add_child(_score_box)

	var title := Label.new()
	title.text = "SCOREBOARD"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	_score_box.add_child(title)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 10)
	columns.add_child(_column_label("TEAM", 300.0, HORIZONTAL_ALIGNMENT_LEFT))
	columns.add_child(_column_label("K", 70.0, HORIZONTAL_ALIGNMENT_RIGHT))
	columns.add_child(_column_label("D", 70.0, HORIZONTAL_ALIGNMENT_RIGHT))
	columns.add_child(_column_label("CASH", 120.0, HORIZONTAL_ALIGNMENT_RIGHT))
	_score_box.add_child(columns)

	_teams_box = VBoxContainer.new()
	_teams_box.add_theme_constant_override("separation", 5)
	_score_box.add_child(_teams_box)


func _build_result() -> void:
	_result = Control.new()
	_result.set_anchors_preset(Control.PRESET_FULL_RECT)
	_result.mouse_filter = Control.MOUSE_FILTER_STOP
	_result.visible = false
	add_child(_result)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.78)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_result.add_child(dim)

	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	_result.add_child(centre)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(660.0, 0.0)
	centre.add_child(panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 40)
	margin.add_theme_constant_override("margin_top", 32)
	margin.add_theme_constant_override("margin_right", 40)
	margin.add_theme_constant_override("margin_bottom", 32)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	margin.add_child(box)

	_winner_label = Label.new()
	_winner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_winner_label.add_theme_font_size_override("font_size", 52)
	_winner_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	_winner_label.add_theme_constant_override("outline_size", 10)
	box.add_child(_winner_label)

	var subtitle := Label.new()
	subtitle.text = "FINAL SCORES"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 16)
	subtitle.add_theme_color_override("font_color", Color(0.8, 0.83, 0.88, 1.0))
	box.add_child(subtitle)

	for team in Teams.COUNT:
		var label := Label.new()
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 22)
		label.add_theme_color_override("font_color", Teams.COLORS[team])
		box.add_child(label)
		_score_labels.append(label)

	_your_label = Label.new()
	_your_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_your_label.add_theme_font_size_override("font_size", 20)
	box.add_child(_your_label)

	_play_again = Button.new()
	_play_again.text = "Play again"
	_play_again.custom_minimum_size = Vector2(320.0, 54.0)
	_play_again.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_play_again.add_theme_font_size_override("font_size", 22)
	_play_again.pressed.connect(_on_play_again)
	box.add_child(_play_again)


# --- refresh -------------------------------------------------------------

func _refresh_killfeed() -> void:
	var feed := _match.killfeed
	for index in _kill_labels.size():
		var label := _kill_labels[index]
		if index >= feed.size():
			label.visible = false
			continue
		label.visible = true
		label.text = _kill_bbcode(feed, index)
		var alpha := feed.alpha_of(index)
		label.modulate = Color(1.0, 1.0, 1.0, alpha)


func _kill_bbcode(feed: KillFeed, index: int) -> String:
	var killer_team := feed.killer_team(index)
	var victim_team := feed.victim_team(index)
	var killer_colour: Color = Teams.COLORS[killer_team] if killer_team >= 0 else Color.WHITE
	var victim_colour: Color = Teams.COLORS[victim_team] if victim_team >= 0 else Color.WHITE
	return "[color=#%s]%s[/color] killed [color=#%s]%s[/color]" % [
		killer_colour.to_html(false), feed.killer_name(index),
		victim_colour.to_html(false), feed.victim_name(index),
	]


## Rows follow the current teams, so a player who changes team moves rows.
func _rebuild_scoreboard() -> void:
	for child in _teams_box.get_children():
		child.queue_free()
	_team_headers.clear()
	_rows.clear()
	for team in Teams.COUNT:
		var header := Label.new()
		header.text = str(Teams.NAMES[team]).to_upper()
		header.add_theme_font_size_override("font_size", 20)
		header.add_theme_color_override("font_color", Teams.COLORS[team])
		_teams_box.add_child(header)
		_team_headers.append(header)
		for member in _members_of(team):
			_add_row(member, team)


func _refresh_scoreboard() -> void:
	for team in Teams.COUNT:
		_team_headers[team].text = "%s  %d" % [str(Teams.NAMES[team]).to_upper(),
				_match.score_for(team)]
	for row in _rows:
		var member := row["node"] as Node
		if member == null or not is_instance_valid(member):
			continue
		(row["name"] as Label).text = str(member.get("display_name"))
		(row["kills"] as Label).text = str(int(member.get("kills")))
		(row["deaths"] as Label).text = str(int(member.get("deaths")))
		var cash = member.get("cash")
		var balance := 0
		if cash != null:
			balance = int(cash.get("balance"))
		(row["cash"] as Label).text = "$%d" % balance


func _refresh_result() -> void:
	if _match.winner >= 0 and _match.winner < Teams.COUNT:
		_winner_label.text = str(Teams.NAMES[_match.winner]).to_upper() + " WINS"
		_winner_label.add_theme_color_override("font_color", Teams.COLORS[_match.winner])
	else:
		_winner_label.text = "ROUND OVER"
	for team in Teams.COUNT:
		_score_labels[team].text = "%s  %d" % [str(Teams.NAMES[team]).to_upper(),
				_match.final_scores[team]]
	if _player != null:
		_your_label.text = "YOUR KILLS  %d      DEATHS  %d" % [_player.kills, _player.deaths]


func _on_play_again() -> void:
	if _match != null:
		_match.play_again()


func _members_of(team: int) -> Array:
	var player: Node = null
	var bots: Array = []
	for member in get_tree().get_nodes_in_group(Teams.MEMBER_GROUP):
		var member_team = member.get("team")
		if typeof(member_team) != TYPE_INT or int(member_team) != team:
			continue
		if member is Player:
			player = member
		else:
			bots.append(member)
	bots.sort_custom(func(a, b):
		return str(a.get("display_name")) < str(b.get("display_name")))
	var result: Array = []
	if player != null:
		result.append(player)
	result.append_array(bots)
	return result


func _add_row(member: Node, team: int) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var name_label := _column_label("", 300.0, HORIZONTAL_ALIGNMENT_LEFT)
	name_label.add_theme_color_override("font_color", Teams.COLORS[team])
	var kills := _column_label("0", 70.0, HORIZONTAL_ALIGNMENT_RIGHT)
	var deaths := _column_label("0", 70.0, HORIZONTAL_ALIGNMENT_RIGHT)
	var cash := _column_label("$0", 120.0, HORIZONTAL_ALIGNMENT_RIGHT)
	row.add_child(name_label)
	row.add_child(kills)
	row.add_child(deaths)
	row.add_child(cash)
	_teams_box.add_child(row)
	_rows.append({
		"node": member,
		"team": team,
		"name": name_label,
		"kills": kills,
		"deaths": deaths,
		"cash": cash,
	})


func _column_label(text: String, width: float, align: int) -> Label:
	var label := Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(width, 0.0)
	label.horizontal_alignment = align
	label.add_theme_font_size_override("font_size", 18)
	return label


# --- test and tool helpers ----------------------------------------------

func countdown_text() -> String:
	return _countdown.text if _countdown.visible else ""


func kill_line_count() -> int:
	var count := 0
	for label in _kill_labels:
		if label.visible and not label.text.is_empty():
			count += 1
	return count


func kill_line_plain(index: int) -> String:
	if index < 0 or index >= _kill_labels.size():
		return ""
	return _kill_labels[index].get_parsed_text()


func kill_line_bbcode(index: int) -> String:
	if index < 0 or index >= _kill_labels.size():
		return ""
	return _kill_labels[index].text


func kill_line_alpha(index: int) -> float:
	if index < 0 or index >= _kill_labels.size():
		return 0.0
	return _kill_labels[index].modulate.a


func killfeed_rect() -> Rect2:
	return _kill_box.get_global_rect()


func scoreboard_open() -> bool:
	return _scoreboard.visible


func row_count() -> int:
	return _rows.size()


func row_name(index: int) -> String:
	if index < 0 or index >= _rows.size():
		return ""
	return (_rows[index]["name"] as Label).text


func row_team(index: int) -> int:
	if index < 0 or index >= _rows.size():
		return -1
	return int(_rows[index]["team"])


func row_colour(index: int) -> Color:
	if index < 0 or index >= _rows.size():
		return Color.WHITE
	return (_rows[index]["name"] as Label).get_theme_color("font_color")


func row_stat(index: int, key: String) -> String:
	if index < 0 or index >= _rows.size():
		return ""
	var label := _rows[index][key] as Label
	return label.text if label != null else ""


func row_for_name(name: String) -> int:
	for index in _rows.size():
		if row_name(index) == name:
			return index
	return -1


func team_header_text(team: int) -> String:
	if team < 0 or team >= _team_headers.size():
		return ""
	return _team_headers[team].text


func result_visible() -> bool:
	return _result.visible


func winner_text() -> String:
	return _winner_label.text


func winner_colour() -> Color:
	return _winner_label.get_theme_color("font_color")


func result_score_text(team: int) -> String:
	if team < 0 or team >= _score_labels.size():
		return ""
	return _score_labels[team].text


func your_text() -> String:
	return _your_label.text


func play_again_button() -> Button:
	return _play_again
