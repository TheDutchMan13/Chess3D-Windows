class_name ChessEngine
extends Node
## Talks to Stockfish in a background thread. If Stockfish cannot be started,
## a small built-in player takes over so the game always works.

signal move_ready(uci: String)
signal lost

const LEVELS := [
	{name = "1 · Beginner", skill = 0, depth = 1, slip = 0.35},
	{name = "2 · Easy", skill = 0, depth = 2, slip = 0.12},
	{name = "3 · Casual", skill = 3, depth = 4, slip = 0.0},
	{name = "4 · Club", skill = 7, depth = 6, slip = 0.0},
	{name = "5 · Strong", skill = 12, depth = 9, slip = 0.0},
	{name = "6 · Expert", skill = 17, depth = 13, slip = 0.0},
	{name = "7 · Master", skill = 20, depth = 0, time = 700, slip = 0.0},
	{name = "8 · Maximum", skill = 20, depth = 0, time = 2500, slip = 0.0},
]

var uses_stockfish := false
var thinking := false
var _pipe: FileAccess
var _pid := -1
var _reader: Thread
var _worker: Thread
var _queue: Array[Dictionary] = []
var _current := {}    # the one search Stockfish is working on
var _ticket := 0


func _ready() -> void:
	for path in _candidates():
		if FileAccess.file_exists(path):
			var io := OS.execute_with_pipe(path, [])
			if io.is_empty():
				continue
			_pipe = io.stdio
			_pid = io.pid
			uses_stockfish = true
			_reader = Thread.new()
			_reader.start(_read_loop.bind(io.stdio, io.pid))
			_send("uci")
			_send("setoption name Threads value %d" % clampi(OS.get_processor_count() / 2, 1, 4))
			_send("setoption name Hash value 64")
			_send("isready")
			break


func _candidates() -> Array:
	var dir := OS.get_executable_path().get_base_dir()
	return [OS.get_environment("CHESS_ENGINE"), dir.path_join("engine/stockfish.exe"), dir.path_join("engine/stockfish")]


func _send(line: String) -> void:
	if _pipe:
		_pipe.store_string(line + "\n")
		_pipe.flush()


func _read_loop(pipe: FileAccess, pid: int) -> void:
	var score := 0
	while true:
		var line := pipe.get_line()
		if line.begins_with("bestmove"):
			_on_best.call_deferred(line.split(" ")[1].strip_edges(), score)
			score = 0
		elif line.begins_with("info") and line.contains(" score "):
			var w := line.split(" ")
			var i := w.find("score")
			var n := int(w[i + 2])
			if w[i + 1] == "cp":
				score = n
			else:   # mate in n, from the point of view of the side to move
				score = (10000 - absi(n) * 10) * (1 if n > 0 else -1)
		elif line == "":
			if pipe.get_error() != OK or not OS.is_process_running(pid):
				_lost.call_deferred()
				return


func _submit(rules: Rules, skill: int, go: String, done: Callable) -> void:
	_queue.append({moves = rules.uci_line(), skill = skill, go = go, done = done, dead = false})
	_pump()


func _pump() -> void:
	if not _current.is_empty() or _queue.is_empty() or not _pipe:
		return
	_current = _queue.pop_front()
	_send("setoption name Skill Level value %d" % _current.skill)
	_send("position startpos" + (" moves " + _current.moves if _current.moves else ""))
	_send(_current.go)


func _on_best(uci: String, score: int) -> void:
	var job := _current
	_current = {}
	if not job.is_empty() and not job.dead:
		job.done.call(uci, score)
	_pump()


## Full-strength look at a position, used for hints and game review.
## Calls done(best_move, score_for_side_to_move).
func analyse(rules: Rules, msec: int, done: Callable) -> void:
	_submit(rules, 20, "go movetime %d" % msec, done)


## Stockfish closed unexpectedly: carry on with the built-in player.
func _lost() -> void:
	uses_stockfish = false
	_pipe = null
	_current = {}
	_queue.clear()
	lost.emit()
	if thinking and _last:
		think(_last, _last_level)


var _last: Rules
var _last_level := 0


func think(rules: Rules, level: int) -> void:
	_last = rules
	_last_level = level
	thinking = true
	var lv: Dictionary = LEVELS[level]
	if randf() < lv.slip:
		var legal := rules.legal_moves()
		var pick := Rules.uci(legal[randi() % legal.size()])
		_ticket += 1
		_later(pick, _ticket)
		return
	if uses_stockfish:
		_submit(rules, lv.skill, "go depth %d" % lv.depth if lv.depth else "go movetime %d" % lv.time, _opponent_done)
	else:
		if _worker:
			_worker.wait_to_finish()
		_ticket += 1
		var copy := Rules.new()
		for m in rules.moves:
			copy.apply(m)
		_worker = Thread.new()
		_worker.start(_simple_search.bind(copy, 1 if level < 2 else 2, _ticket))


func _opponent_done(uci: String, _score_cp: int) -> void:
	if thinking:
		thinking = false
		move_ready.emit(uci)


func _later(uci: String, ticket: int) -> void:
	await get_tree().create_timer(0.3).timeout
	if thinking and ticket == _ticket:
		thinking = false
		move_ready.emit(uci)


## Drops every search: the computer's move, a hint or a review.
func cancel() -> void:
	thinking = false
	_ticket += 1
	_queue.clear()
	if not _current.is_empty() and not _current.dead:
		_current.dead = true
		_send("stop")


func shutdown() -> void:
	_send("quit")
	if _reader:
		_reader.wait_to_finish()
	if _worker:
		_worker.wait_to_finish()
	_reader = null
	_worker = null


# --- built-in player -------------------------------------------------------

const VALUE := [0, 100, 320, 330, 500, 900, 0]


func _simple_search(r: Rules, depth: int, ticket: int) -> void:
	var best := -1
	var top := -99999
	var list := Array(r.legal_moves())
	list.shuffle()
	for m in list:
		r.apply(m)
		var s := -_negamax(r, depth - 1, -99999, -top)
		r.revert()
		if s > top:
			top = s
			best = m
	_simple_done.call_deferred(Rules.uci(best), ticket)


func _simple_done(uci: String, ticket: int) -> void:
	if ticket == _ticket and thinking:
		thinking = false
		move_ready.emit(uci)


func _negamax(r: Rules, depth: int, alpha: int, beta: int) -> int:
	var quiet := depth <= 0
	if quiet:
		var stand := _score(r) * r.turn
		if stand >= beta or depth < -3:
			return stand
		alpha = maxi(alpha, stand)
	var any := false
	var list := Array(r.pseudo_moves(quiet))
	list.sort_custom(func(a, b): return absi(r.board[a >> 6 & 63]) > absi(r.board[b >> 6 & 63]))
	for m in list:
		r.apply(m)
		if not r.in_check(-r.turn):
			any = true
			alpha = maxi(alpha, -_negamax(r, depth - 1, -beta, -alpha))
		r.revert()
		if alpha >= beta:
			return alpha
	if not any and not quiet:
		return -20000 - depth if r.in_check() else 0
	return alpha


func _score(r: Rules) -> int:
	var total := 0
	for s in 64:
		var p := r.board[s]
		if p:
			var side := signi(p)
			var kind := absi(p)
			var rank := s / 8 if side == 1 else 7 - s / 8
			var centre := 6 - absi(2 * (s % 8) - 7) / 2 - absi(2 * (s / 8) - 7) / 2
			var bonus := centre * 4
			if kind == 1:
				bonus = rank * 5 + centre * 3
			elif kind == 6:
				bonus = -centre * 5
			total += side * (VALUE[kind] + bonus)
	return total
