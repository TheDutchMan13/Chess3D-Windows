extends Node3D
## Runs the game: input, turns, clocks, sound and saving.

const SAVE := "user://game.json"
const ENDINGS := {
	stalemate = "Stalemate: no legal moves left", material = "Not enough pieces left to checkmate",
	repetition = "Same position three times", fifty = "Fifty moves without a capture or pawn move",
}

var rules := Rules.new()
var view := BoardView.new()
var ui := GameUI.new()
var engine := ChessEngine.new()
var options := {opponent = 0, level = 2, color = 0, minutes = 0}
var human := 1            # the side you play against the computer
var over := ""
var clocks := {1: 0.0, -1: 0.0}
var sound_on := true
var quality := true
var bottom := 1           # which side the camera sits behind

var _selected := -1
var _targets := {}        # square -> list of moves
var _press := Vector2.INF
var _press_square := -1
var _dragging := false    # turning the camera
var _carrying := false    # moving a piece by hand
var _hover := -1
var _pending := []
var _sounds := {}
var _shown_second := -1
var game_id := ""
var replay := {}          # the saved game being watched; empty while playing
var at := 0               # moves shown in the replay
var _line := PackedStringArray()
var _sans: Array[String] = []
var _live: Rules          # your own game, set aside during a replay
var _live_bottom := 1
var _playing := false
var _wait := 0.0
var _review := {}         # scores and best moves while Stockfish is checking
var _review_rules: Rules
var _show_better := false
var _hint := -1
var _hinting := false
var _note := ""


func _ready() -> void:
	get_window().min_size = Vector2i(960, 640)
	add_child(view)
	add_child(engine)
	add_child(ui)
	for n in ["wood_move", "wood_capture", "glass_move", "glass_capture", "check", "end"]:
		var p := AudioStreamPlayer.new()
		p.stream = load("res://sounds/%s.wav" % n)
		add_child(p)
		_sounds[n] = p
	engine.move_ready.connect(_on_engine_move)
	ui.new_game.connect(start_game)
	ui.hint.connect(hint_or_review)
	ui.save_game.connect(keep_game)
	ui.open_games.connect(func(): ui.show_library(Library.all()))
	ui.replay_game.connect(func(id): open_replay(Library.find(id)))
	ui.delete_game.connect(func(id):
		Library.remove(id)
		ui.show_library(Library.all()))
	ui.replay_command.connect(replay_command)
	engine.lost.connect(func():
		_hinting = false
		_review = {}
		refresh())
	ui.undo.connect(undo)
	ui.flip.connect(flip)
	ui.top_view.connect(func(): view.view_from(bottom, not view.is_top()))
	ui.style_toggled.connect(func(): set_style("glass" if view.style == "wood" else "wood"))
	ui.promoted.connect(_on_promoted)
	ui.sound_toggled.connect(func(on):
		sound_on = on
		save())
	ui.quality_toggled.connect(func(on):
		quality = on
		view.set_quality(on)
		save())
	var resumed := _load()
	view.sync(rules)
	view.view_from(bottom)
	view.snap_camera()
	refresh()
	if not resumed:
		ui.open_dialog(false)
	elif over == "":
		_next_turn()


func vs_computer() -> bool:
	return options.opponent == 0


func my_turn() -> bool:
	return replay.is_empty() and over == "" and not ui.is_open() and not view.busy and (not vs_computer() or rules.turn == human)


func start_game(o: Dictionary) -> void:
	engine.cancel()
	_leave_replay()
	game_id = _new_id()
	options = o
	human = [1, -1, 1 if randf() < 0.5 else -1][o.color] if o.opponent == 0 else 1
	rules = Rules.new()
	over = ""
	clocks = {1: o.minutes * 60.0, -1: o.minutes * 60.0}
	bottom = human
	_deselect()
	ui.hide_banner()
	view.sync(rules)
	view.view_from(bottom)
	refresh()
	save()
	_next_turn()


func _next_turn() -> void:
	if replay.is_empty() and over == "" and vs_computer() and rules.turn != human:
		engine.think(rules, options.level)
		refresh()


func _on_engine_move(uci: String) -> void:
	var m := rules.parse_uci(uci)
	if m >= 0 and over == "" and replay.is_empty():
		play(m)


func play(m: int) -> void:
	engine.cancel()
	_clear_hint()
	var took := rules.captured_by(m) != 0
	_deselect()
	view.animate(m, rules)
	var shown := view.generation
	rules.play(m)
	var res := rules.result()
	if res != "":
		over = res
		_archive()
	refresh()
	save()
	await view.settled
	if shown != view.generation:
		return
	_sound(view.style + ("_capture" if took else "_move"))
	if over != "":
		_finish()
	else:
		if rules.in_check():
			_sound("check")
		_next_turn()


func _finish() -> void:
	_sound("end")
	_show_ending()


func _show_ending() -> void:
	var won := -rules.turn
	match over:
		"checkmate", "time":
			var title := ("White" if won == 1 else "Black") + " wins"
			if vs_computer():
				title = "You win!" if won == human else "The computer wins"
			ui.show_banner(title, "Checkmate" if over == "checkmate" else "Out of time")
		"time_draw":
			ui.show_banner("Draw", "Out of time, but the other side can't checkmate")
		_:
			ui.show_banner("Draw", ENDINGS[over])


func can_undo() -> bool:
	if not replay.is_empty() or view.busy or rules.moves.is_empty():
		return false
	return not vs_computer() or human == 1 or rules.moves.size() > 1


func undo() -> void:
	if ui.is_open() or not can_undo():
		return
	engine.cancel()
	_clear_hint()
	rules.take_back()
	while vs_computer() and rules.turn != human:
		rules.take_back()
	over = ""
	if options.minutes and clocks[rules.turn] <= 0.0:
		clocks[rules.turn] = 60.0
	ui.hide_banner()
	_deselect()
	view.sync(rules)
	refresh()
	save()


func flip() -> void:
	bottom = -bottom
	view.view_from(bottom, view.is_top())
	refresh()


func set_style(id: String) -> void:
	view.set_style(id)
	ui.set_style(id)
	refresh()
	save()
	if not replay.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
		if d is Dictionary:
			d.style = id
			FileAccess.open(SAVE, FileAccess.WRITE).store_string(JSON.stringify(d))


func _sound(n: String) -> void:
	if sound_on:
		_sounds[n].pitch_scale = randf_range(0.96, 1.04) if n.contains("_") else 1.0
		_sounds[n].play()


# --- what is shown ----------------------------------------------------------

func refresh() -> void:
	var marks := PackedInt32Array()
	marks.resize(64)
	if rules.moves.size():
		var last := rules.moves[-1]
		marks[Rules.from_sq(last)] |= 1
		marks[Rules.to_sq(last)] |= 1
	if rules.in_check():
		marks[rules.king_square(rules.turn)] |= 16
	if _selected >= 0:
		marks[_selected] |= 2
	for t in _targets:
		marks[t] |= 8 if rules.captured_by(_targets[t][0]) else 4
	if _hover >= 0:
		marks[_hover] |= 32
	if _hint >= 0:
		marks[Rules.from_sq(_hint)] |= 64
		marks[Rules.to_sq(_hint)] |= 64
	view.set_marks(marks)
	if not replay.is_empty():
		_refresh_replay(marks)
		return
	ui.set_replay(false)
	ui.set_moves(rules.sans)
	ui.set_tools("Review" if over != "" else "Hint",
		engine.uses_stockfish and (over != "" or (not _hinting and not engine.thinking and (not vs_computer() or rules.turn == human))),
		not rules.moves.is_empty())
	_refresh_players()
	var side := "White" if rules.turn == 1 else "Black"
	var text := side + " to move"
	if over != "":
		text = "Game over"
	elif engine.thinking:
		text = "Computer is thinking…"
	elif rules.in_check():
		text = side + " is in check"
	if _note != "":
		text = _note
	ui.set_status(text, can_undo())


func _refresh_players() -> void:
	var names := {1: "White", -1: "Black"}
	if not replay.is_empty():
		names = {1: replay.white, -1: replay.black}
	elif vs_computer():
		var brain := "Stockfish" if engine.uses_stockfish else "Computer"
		names[human] = "You"
		names[-human] = "%s · Level %d" % [brain, options.level + 1]
	var points := 0
	for p in rules.board:
		points += signi(p) * [0, 1, 3, 3, 5, 9, 0][absi(p)]
	for s in [1, -1]:
		if points * s > 0:
			names[s] += "  +%d" % (points * s)
	ui.set_players(names[-bottom], names[bottom], _clock(-bottom), _clock(bottom))


func _clock(side: int) -> String:
	if not options.minutes or not replay.is_empty():
		return ""
	var t := ceili(clocks[side])
	return "%02d:%02d" % [t / 60, t % 60]


func _process(delta: float) -> void:
	view.panel_fraction = GameUI.PANEL / get_viewport().get_visible_rect().size.x
	if _playing and not view.busy and not ui.is_open():
		_wait -= delta
		if _wait <= 0.0:
			_wait = 0.7
			step_forward()
			if at >= _line.size():
				_playing = false
				refresh()
	if replay.is_empty() and options.minutes and over == "" and rules.moves.size() and not ui.is_open():
		clocks[rules.turn] = maxf(0.0, clocks[rules.turn] - delta)
		var sec := ceili(clocks[rules.turn])
		if sec != _shown_second:
			_shown_second = sec
			_refresh_players()
		if clocks[rules.turn] == 0.0 and not view.busy:
			engine.cancel()
			_deselect()
			over = "time" if _can_mate(-rules.turn) else "time_draw"
			_clear_hint()
			_archive()
			refresh()
			save()
			_finish()


func _can_mate(side: int) -> bool:
	for p in rules.board:
		if p * side > 0 and p * side < 6:
			return true
	return false


# --- choosing moves -----------------------------------------------------------

func _deselect() -> void:
	_selected = -1
	_targets = {}
	_carrying = false


func _select(s: int) -> void:
	_selected = s
	_targets = {}
	for m in rules.legal_moves():
		if Rules.from_sq(m) == s:
			_targets.get_or_add(Rules.to_sq(m), []).append(m)
	refresh()


func _mine(s: int) -> bool:
	return s >= 0 and rules.board[s] * rules.turn > 0


func _useful(s: int) -> bool:
	return _mine(s) or _targets.has(s)


func _go(t: int) -> void:
	var list: Array = _targets[t]
	if list.size() > 1:
		_pending = list
		_put_back()
		ui.ask_promotion()
	else:
		if _carrying:
			view.pieces[_selected].position.y = 0.0
		play(list[0])


func _on_promoted(kind: int) -> void:
	for m in _pending:
		if Rules.promo(m) == kind:
			play(m)
			return


func _put_back() -> void:
	if _carrying and view.pieces.has(_selected):
		view.pieces[_selected].position = BoardView.square_pos(_selected)
	_carrying = false


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and not ui.is_open():
		if not replay.is_empty():
			var what: String = {KEY_LEFT: "back", KEY_RIGHT: "next", KEY_HOME: "start", KEY_END: "end", KEY_SPACE: "play", KEY_ESCAPE: "close"}.get(e.keycode, "")
			if what != "":
				replay_command(what)
				return
		match e.keycode:
			KEY_H:
				if replay.is_empty() and over == "":
					hint_or_review()
			KEY_S: ui.style_toggled.emit()
			KEY_F: flip()
			KEY_T: ui.top_view.emit()
			KEY_U: undo()
			KEY_N: ui.open_dialog(true)
			KEY_F11:
				var full := get_window().mode == Window.MODE_FULLSCREEN
				get_window().mode = Window.MODE_WINDOWED if full else Window.MODE_FULLSCREEN
			KEY_ESCAPE:
				if get_window().mode == Window.MODE_FULLSCREEN:
					get_window().mode = Window.MODE_WINDOWED
				_put_back()
				_deselect()
				refresh()
	if ui.is_open():
		return
	if e is InputEventMouseButton:
		if e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP:
			view.zoom(0.93)
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			view.zoom(1.075)
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_down(e.position)
			else:
				_up(e.position)
	elif e is InputEventMouseMotion:
		_moved(e)


func _down(at: Vector2) -> void:
	_press = at
	_dragging = false
	_press_square = view.pixel_square(at, _useful) if my_turn() else -1


func _moved(e: InputEventMouseMotion) -> void:
	if e.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
		view.orbit(e.relative)
		return
	if e.button_mask & MOUSE_BUTTON_MASK_LEFT and _press != Vector2.INF:
		if not _dragging and not _carrying and e.position.distance_to(_press) > 7.0:
			if my_turn() and _mine(_press_square):
				_select(_press_square)
				_carrying = true
			else:
				_dragging = true
		if _dragging:
			view.orbit(e.relative)
		elif _carrying:
			var p := view.plane_point(e.position, 0.35)
			if p != Vector3.INF:
				view.pieces[_selected].position = Vector3(clampf(p.x, -5, 5), 0.35, clampf(p.z, -5, 5))
			_set_hover(_drop_square(e.position))
		return
	if my_turn():
		var s := view.pixel_square(e.position, _useful)
		_set_hover(s if s >= 0 and _useful(s) else -1)
	else:
		_set_hover(-1)


func _drop_square(at: Vector2) -> int:
	var p := view.plane_point(at, 0.35)
	if absf(p.x) >= 4.0 or absf(p.z) >= 4.0:
		return -1
	return floori(4.0 - p.z) * 8 + floori(p.x + 4.0)


func _set_hover(s: int) -> void:
	if s != _hover:
		_hover = s
		refresh()


func _up(at: Vector2) -> void:
	var was_drag := _dragging
	_press = Vector2.INF
	_dragging = false
	if was_drag:
		return
	if _carrying:
		var t := _drop_square(at)
		if my_turn() and _targets.has(t):
			_go(t)
		else:
			_put_back()
		refresh()
		return
	if not my_turn():
		return
	var s := _press_square
	if _targets.has(s):
		_go(s)
	elif _mine(s) and s != _selected:
		_select(s)
	else:
		_deselect()
		refresh()


# --- hints ---------------------------------------------------------------------

func hint_or_review() -> void:
	if view.busy or ui.is_open() or not engine.uses_stockfish:
		return
	if over != "":
		_archive()
		open_replay(Library.find(game_id))
		replay_command("review")
		return
	if not my_turn() or _hinting:
		return
	_hinting = true
	_note = "Finding a good move…"
	refresh()
	engine.analyse(rules, 800, func(best: String, _score: int):
		_hinting = false
		_hint = rules.parse_uci(best)
		if _hint >= 0:
			_note = "Hint: %s (%s to %s)" % [rules.san(_hint), Rules.square_name(Rules.from_sq(_hint)), Rules.square_name(Rules.to_sq(_hint))]
		refresh())


func _clear_hint() -> void:
	_hint = -1
	_hinting = false
	_note = ""


# --- saved games and replay ----------------------------------------------------

func _new_id() -> String:
	return "%d-%d" % [Time.get_unix_time_from_system() * 1000.0, randi() % 100000]


func _record() -> Dictionary:
	var names := {1: "White", -1: "Black"}
	if vs_computer():
		names[human] = "You"
		names[-human] = "Computer %d" % (options.level + 1)
	var result := "Unfinished"
	if over in ["checkmate", "time"]:
		result = ("White" if rules.turn == -1 else "Black") + " won" + (" on time" if over == "time" else "")
	elif over != "":
		result = "Draw"
	var d := Time.get_datetime_dict_from_system()
	return {id = game_id, date = "%04d-%02d-%02d %02d:%02d" % [d.year, d.month, d.day, d.hour, d.minute],
		white = names[1], black = names[-1], result = result, moves = rules.uci_line(),
		options = options.duplicate(), human = human, over = over}


func _archive() -> void:
	if not rules.moves.is_empty():
		Library.put(_record())


func keep_game() -> void:
	if rules.moves.is_empty() or not replay.is_empty():
		return
	_archive()
	_note = "Game saved. Find it under Games."
	refresh()


func open_replay(game: Dictionary) -> void:
	if game.is_empty():
		return
	ui.close_dialog()
	ui.hide_banner()
	engine.cancel()
	_clear_hint()
	_deselect()
	_hover = -1
	if replay.is_empty():
		_live = rules
		_live_bottom = bottom
	replay = game
	_playing = false
	_review = {}
	_show_better = false
	_line = PackedStringArray(game.moves.split(" ", false))
	var all := Rules.new()
	for u in _line:
		all.play(all.parse_uci(u))
	_sans = all.sans.duplicate()
	rules = Rules.new()
	at = 0
	bottom = int(game.human) if int(game.options.opponent) == 0 else 1
	view.sync(rules)
	view.view_from(bottom)
	ui.set_replay(true)
	refresh()


func _leave_replay() -> void:
	if replay.is_empty():
		return
	replay = {}
	_playing = false
	_review = {}
	_show_better = false
	_hint = -1
	rules = _live
	bottom = _live_bottom
	ui.set_replay(false)


func close_replay() -> void:
	engine.cancel()
	_leave_replay()
	view.sync(rules)
	view.view_from(bottom)
	refresh()
	if over != "":
		_show_ending()
	else:
		_next_turn()


func goto(n: int) -> void:
	n = clampi(n, 0, _line.size())
	_show_better = false
	_hint = -1
	while rules.moves.size() > n:
		rules.take_back()
	while rules.moves.size() < n:
		rules.play(rules.parse_uci(_line[rules.moves.size()]))
	at = n
	view.sync(rules)
	refresh()


func step_forward() -> void:
	if at >= _line.size() or view.busy:
		return
	if _show_better:
		goto(at + 1)
		return
	var m := rules.parse_uci(_line[at])
	var took := rules.captured_by(m) != 0
	view.animate(m, rules)
	var shown := view.generation
	rules.play(m)
	at += 1
	refresh()
	await view.settled
	if shown == view.generation:
		_sound(view.style + ("_capture" if took else "_move"))


func replay_command(what: String) -> void:
	if replay.is_empty() or ui.is_open():
		return
	if what == "close":
		close_replay()
		return
	if view.busy:
		return
	if what != "play":
		_playing = false
	if what.begins_with("goto "):
		goto(int(what.substr(5)))
		return
	match what:
		"start": goto(0)
		"end": goto(_line.size())
		"back": goto(at if _show_better else at - 1)
		"next": step_forward()
		"play":
			if not _playing and at >= _line.size():
				goto(0)
			_playing = not _playing
			_wait = 0.3
			refresh()
		"review": start_review()
		"better": show_better()
		"resume": resume_here()


## Steps back to before the last move shown and marks what was better.
func show_better() -> void:
	if _show_better:
		goto(at)
		return
	if at == 0 or not replay.has("review"):
		return
	rules.take_back()
	_hint = rules.parse_uci(replay.review.best[at - 1])
	_show_better = true
	view.sync(rules)
	refresh()


func resume_here() -> void:
	var here := PackedStringArray(rules.uci_line().split(" ", false))
	var test := Rules.new()
	for u in here:
		test.play(test.parse_uci(u))
	if test.result() != "":
		return
	var game := replay
	engine.cancel()
	_leave_replay()
	# Keep the game being replaced if it was still going.
	if over == "":
		_archive()
	for k in game.options:
		options[k] = int(game.options[k])
	human = int(game.human)
	bottom = human if vs_computer() else 1
	rules = test
	over = ""
	game_id = _new_id()
	clocks = {1: options.minutes * 60.0, -1: options.minutes * 60.0}
	ui.restore_options(options)
	view.sync(rules)
	view.view_from(bottom)
	refresh()
	save()
	_next_turn()


# --- game review ---------------------------------------------------------------

func start_review() -> void:
	if replay.is_empty() or replay.has("review") or not _review.is_empty() or not engine.uses_stockfish:
		return
	_review = {scores = [], best = []}
	_review_rules = Rules.new()
	_review_next()


func _review_next() -> void:
	var i: int = _review.scores.size()
	if i > _line.size():
		replay.review = _review
		_review = {}
		var stored := Library.find(replay.id)
		if not stored.is_empty() and stored.moves == replay.moves:
			stored.review = replay.review
			Library.put(stored)
		refresh()
		return
	if i > 0:
		_review_rules.play(_review_rules.parse_uci(_line[i - 1]))
	refresh()
	if _review_rules.legal_moves().is_empty():
		_review.scores.append(-10000 * _review_rules.turn if _review_rules.in_check() else 0)
		_review.best.append("")
		_review_next()
		return
	var turn := _review_rules.turn
	engine.analyse(_review_rules, 350, func(best: String, score: int):
		_review.scores.append(score * turn)
		_review.best.append(best)
		_review_next())


func _refresh_replay(marks: PackedInt32Array) -> void:
	var done := replay.has("review")
	var grades: Array = Library.grades(_line, replay.review) if done else []
	ui.set_moves(_sans, grades, at - 1, true)
	_refresh_players()
	var text := "Replay: move %d of %d\n%s" % [at, _line.size(), replay.result]
	var better := false
	if not _review.is_empty():
		text = "Stockfish is reviewing… %d of %d" % [_review.scores.size(), _line.size() + 1]
	elif done:
		better = at > 0 and replay.review.best[at - 1] != _line[at - 1] and replay.review.best[at - 1] != ""
		if at == 0:
			var tally := []
			for side in 2:
				var c := {"??": 0, "?": 0, "?!": 0}
				for i in range(side, grades.size(), 2):
					if grades[i] != "":
						c[grades[i]] += 1
				tally.append("%s: %d blunders, %d mistakes, %d slips" % [["White", "Black"][side], c["??"], c["?"], c["?!"]])
			text = "\n".join(tally)
		else:
			var g: String = grades[at - 1]
			var word: String = {"??": "Blunder", "?": "Mistake", "?!": "Inaccuracy", "": "Good move" if better else "Best move"}[g]
			text = "%s: %s" % [_sans[at - 1], word]
			if better:
				var before := Rules.new()
				for i in at - 1:
					before.play(before.parse_uci(_line[i]))
				text += "\nStockfish preferred " + before.san(before.parse_uci(replay.review.best[at - 1]))
	if _show_better:
		text = "Better was the move marked in green"
	ui.set_status(text, false)
	ui.set_eval(done, replay.review.scores[at - (1 if _show_better else 0)] if done else 0)
	var label := "Reviewed" if done else "Reviewing…" if not _review.is_empty() else "Review game"
	ui.set_replay_buttons(_playing, label, not done and _review.is_empty() and engine.uses_stockfish and not _line.is_empty(),
		better, _review.is_empty() and _can_resume())


func _can_resume() -> bool:
	return rules.result() == ""


# --- saving -------------------------------------------------------------------

func save() -> void:
	if not replay.is_empty():
		return   # your own game is already on disk
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({moves = rules.uci_line(), options = options, human = human, over = over,
			clocks = [clocks[1], clocks[-1]], id = game_id, style = view.style, sound = sound_on, quality = quality}))


func _load() -> bool:
	game_id = _new_id()
	if not FileAccess.file_exists(SAVE):
		return false
	var d = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	if not d is Dictionary or not d.has("quality"):
		return false
	for k in d.options:
		options[k] = int(d.options[k])
	human = int(d.human)
	bottom = human if vs_computer() else 1
	sound_on = d.sound
	quality = d.quality
	clocks = {1: d.clocks[0], -1: d.clocks[1]}
	for u in d.moves.split(" ", false):
		var m := rules.parse_uci(u)
		if m < 0:
			break
		rules.play(m)
	over = d.over
	game_id = d.get("id", game_id)
	if over != "":
		_archive()
	view.set_style(d.style)
	view.set_quality(quality)
	ui.set_style(d.style)
	ui.set_switches(sound_on, quality)
	ui.restore_options(options)
	if over != "":
		_show_ending()
	return true


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save()
		engine.shutdown()
		get_tree().quit()
