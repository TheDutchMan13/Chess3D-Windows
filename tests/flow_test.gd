extends SceneTree
var g
var bad := 0
func _init(): run()
func ok(name, cond):
	print("PASS " if cond else "FAIL ", name, "" if cond else "  " + " ".join(g.rules.sans))
	if not cond: bad += 1
func frames(n):
	for i in n: await process_frame
func until(f: Callable, secs := 20.0):
	var t := Time.get_ticks_msec()
	while not f.call() and Time.get_ticks_msec() - t < secs * 1000: await process_frame
	return f.call()
func at(sq: String) -> Vector2:
	var s := Rules.parse_square(sq)
	var up: float = BoardView.HEIGHT[absi(g.rules.board[s])] * .8
	return g.view._camera.unproject_position(BoardView.square_pos(s) + Vector3.UP * up)
func btn(p, down, b := MOUSE_BUTTON_LEFT):
	var e := InputEventMouseButton.new()
	e.position = p; e.global_position = p; e.button_index = b; e.pressed = down
	e.button_mask = 1 if down else 0
	root.push_input(e, true)
func move_to(p, mask := 0, rel := Vector2.ZERO):
	var e := InputEventMouseMotion.new()
	e.position = p; e.global_position = p; e.button_mask = mask; e.relative = rel
	root.push_input(e, true)
func click(sq):
	btn(at(sq), true); btn(at(sq), false); await frames(1)
func go(a, b):
	await click(a); await click(b); await until(func(): return not g.view.busy, 5); await frames(3)
func same_board():
	for s in 64:
		var n = g.view.pieces.get(s)
		var p: int = n.get_meta("kind") * n.get_meta("side") if n else 0
		if p != g.rules.board[s]: return false
		if n and n.position.distance_to(BoardView.square_pos(s)) > .01: return false
	return true
func open(o): 
	g.start_game(o); await frames(3); g.view.snap_camera(); await frames(1)
func run():
	RenderingServer.render_loop_enabled = false
	DirAccess.remove_absolute(OS.get_user_data_dir() + "/game.json")
	DirAccess.remove_absolute(OS.get_user_data_dir() + "/games.json")
	g = load("res://main.tscn").instantiate(); root.add_child(g); await frames(3)
	ok("new game window on first start", g.ui.is_open())
	g.ui.close_dialog()
	ok("stockfish running", g.engine.uses_stockfish)
	for lv in 8:
		await open({opponent=0, level=lv, color=0, minutes=0})
		await go("e2", "e4")
		ok("level %d replies" % (lv + 1), await until(func(): return g.rules.moves.size() == 2 and not g.view.busy))
	await frames(5)
	ok("pieces match", same_board())
	g.undo(); await frames(2)
	ok("undo takes back both moves", g.rules.moves.size() == 0 and same_board())
	await go("e2", "e4"); g.undo(); await frames(2)
	ok("undo while computer thinks", g.rules.moves.size() == 0 and not g.engine.thinking)
	await go("d2", "d4")
	ok("late answer from cancelled search ignored", await until(func(): return g.rules.moves.size() == 2 and not g.view.busy) and g.rules.sans[0] == "d4")
	await open({opponent=0, level=2, color=1, minutes=0})
	ok("computer opens as White", await until(func(): return g.rules.moves.size() == 1 and not g.view.busy))
	ok("cannot undo its first move", not g.can_undo())
	await open({opponent=1, level=2, color=0, minutes=0})
	btn(at("g1"), true); move_to(at("g2"), 1); move_to(at("f3"), 1)
	var p = g.view._camera.unproject_position(Vector3(1.5, .35, 1.5))
	move_to(p, 1); btn(p, false); await until(func(): return not g.view.busy, 5); await frames(3)
	ok("drag and drop", g.rules.sans == ["Nf3"] and same_board())
	var y = g.view._target.yaw
	btn(Vector2(30, 60), true); move_to(Vector2(60, 60), 1, Vector2(30, 0)); move_to(Vector2(90, 60), 1, Vector2(30, 0)); btn(Vector2(90, 60), false)
	ok("dragging the table turns the view", g.view._target.yaw != y); g.view.view_from(1); g.view.snap_camera()
	g.view.view_from(1, true); g.view.snap_camera()
	for m in ["g7g6", "g2g3", "f8g7", "f1g2", "g8f6"]: await go(m.substr(0, 2), m.substr(2))
	await go("e1", "g1"); await go("e8", "g8")
	ok("castling by clicks", g.rules.sans.slice(-2) == ["O-O", "O-O"] and same_board())
	g.set_style("glass"); await frames(2)
	ok("style switch keeps the game", g.rules.moves.size() == 8 and same_board() and g.view.pieces[6].material_override == g.view._materials[1].glass)
	# hint
	await open({opponent=0, level=2, color=0, minutes=0})
	g.hint_or_review()
	ok("hint appears", await until(func(): return g._hint >= 0) and g.ui._status.text.begins_with("Hint: "))
	await go("e2", "e4")
	ok("hint clears after moving", g._hint == -1)
	ok("computer still replies after hint", await until(func(): return g.rules.moves.size() == 2 and not g.view.busy))
	g.hint_or_review(); g.undo(); await frames(3)
	ok("undo cancels a pending hint", g._hint == -1 and not g._hinting and g.rules.moves.size() == 0)
	g.hint_or_review()
	ok("hint works after cancel", await until(func(): return g._hint >= 0))
	# save and replay
	await open({opponent=1, level=2, color=0, minutes=0})
	for m in ["e2e4", "e7e5", "d1h5", "b8c6", "f1c4", "g8f6"]: await go(m.substr(0, 2), m.substr(2))
	g.keep_game()
	ok("unfinished game saved", Library.all().size() == 1 and Library.all()[0].result == "Unfinished")
	g.keep_game(); ok("saving twice keeps one copy", Library.all().size() == 1)
	await go("h5", "f7")
	ok("finished game saved automatically", Library.all().size() == 1 and Library.all()[0].result == "White won")
	var finished: String = g.rules.uci_line()
	await open({opponent=1, level=2, color=0, minutes=0}); await go("d2", "d4")
	g.ui.show_library(Library.all()); await frames(2); g.open_replay(Library.all()[0]); await frames(3)
	ok("replay starts at move 0", not g.replay.is_empty() and g.at == 0 and same_board() and not g.ui.is_open())
	for i in 3:
		g.replay_command("next"); await until(func(): return not g.view.busy, 5); await frames(2)
	ok("step forward", g.at == 3 and same_board())
	g.replay_command("back"); ok("step back", g.at == 2 and same_board())
	g.replay_command("end"); ok("jump to end", g.at == 7 and g.rules.uci_line() == finished and same_board())
	g.replay_command("goto 4"); ok("click a move in the list", g.at == 4 and same_board())
	g.replay_command("start"); g.replay_command("play")
	ok("autoplay runs to the end", await until(func(): return g.at == 7 and not g._playing and not g.view.busy, 15) and same_board())
	g.replay_command("goto 2"); g.replay_command("next"); g.replay_command("close"); await frames(3)
	ok("close returns to your game", g.replay.is_empty() and g.rules.sans == ["d4"] and same_board() and not g.view.busy)
	# review
	g.open_replay(Library.all()[0]); g.replay_command("review")
	ok("review finishes", await until(func(): return g.replay.has("review"), 30))
	var gr: Array = Library.grades(g._line, g.replay.review)
	print("grades ", gr, " scores ", g.replay.review.scores, " best ", g.replay.review.best)
	ok("Nf6 flagged as blunder", gr[5] == "??")
	ok("mating move not flagged", gr[6] == "")
	ok("review kept with the game", Library.all()[0].has("review"))
	g.replay_command("goto 6")
	ok("better move offered", not g.ui._better_button.disabled and "preferred" in g.ui._status.text)
	g.replay_command("better")
	ok("better move shown", g._hint >= 0 and g.rules.moves.size() == 5 and same_board())
	g.replay_command("better"); ok("and hidden again", g._hint == -1 and g.rules.moves.size() == 6 and same_board())
	g.replay_command("goto 4"); g.replay_command("resume"); await frames(3)
	ok("play from here", g.replay.is_empty() and g.rules.moves.size() == 4 and g.over == "" and same_board())
	ok("replaced game was kept", Library.all().size() == 2)
	await go("d2", "d3"); ok("can move after resuming", g.rules.moves.size() == 5)
	# review interrupted
	g.open_replay(Library.all()[1]); g.replay.erase("review"); g.replay_command("review"); await frames(2); g.replay_command("close")
	await open({opponent=0, level=2, color=0, minutes=0}); await go("e2", "e4")
	ok("computer replies after closing a review midway", await until(func(): return g.rules.moves.size() == 2 and not g.view.busy))
	g.ui.show_library(Library.all()); g.ui.delete_game.emit(Library.all()[0].id); await frames(2)
	ok("delete a saved game", Library.all().size() == 1); g.ui.close_dialog()
	# en passant, promotion with capture
	await open({opponent=1, level=2, color=0, minutes=0})
	g.view.view_from(1, true); g.view.snap_camera()
	for m in ["e2e4", "a7a6", "e4e5", "d7d5", "e5d6", "a6a5", "d6c7", "a5a4", "c7b8"]: await go(m.substr(0, 2), m.substr(2))
	ok("en passant shown", g.rules.sans.size() > 4 and g.rules.sans[4] == "exd6" and g.ui._promo.visible)
	g.ui._shade.visible = false; g.ui._promo.visible = false; g.ui.promoted.emit(2)
	if g.rules.sans.is_empty(): quit(1); return
	await until(func(): return not g.view.busy, 5); await create_timer(.8).timeout
	ok("promotes to knight", g.rules.sans[-1] == "cxb8=N" and same_board())
	# checkmate
	await open({opponent=1, level=2, color=0, minutes=0})
	for m in ["f2f3", "e7e5", "g2g4", "d8h4"]: await go(m.substr(0, 2), m.substr(2))
	ok("checkmate announced", g.over == "checkmate" and g.ui._banner.visible and g.ui._banner_text.text == "Black wins")
	g.undo(); ok("undo after checkmate", g.over == "" and not g.ui._banner.visible)
	await open({opponent=1, level=2, color=0, minutes=5}); await go("e2", "e4")
	g.clocks[-1] = .05; await until(func(): return g.over != "", 3)
	ok("clock runs out", g.over == "time" and g.ui._banner_text.text == "White wins")
	# engine crash falls back
	await open({opponent=0, level=6, color=0, minutes=0}); await go("e2", "e4")
	OS.kill(g.engine._pid)
	ok("keeps playing if Stockfish dies", await until(func(): return g.rules.moves.size() == 2, 30) and await until(func(): return not g.engine.uses_stockfish, 5))
	await until(func(): return not g.view.busy, 5); await frames(3); await go("d2", "d3")
	ok("built-in player replies", await until(func(): return g.rules.moves.size() == 4, 60))
	# resume
	await open({opponent=1, level=2, color=0, minutes=0}); await go("e2", "e4"); g.set_style("glass"); var line = g.rules.uci_line(); g.engine.shutdown(); g.queue_free(); await frames(3)
	OS.set_environment("CHESS_ENGINE", ""); g = load("res://main.tscn").instantiate(); root.add_child(g); await frames(3)
	ok("resumes saved game and style", g.rules.uci_line() == line and g.view.style == "glass" and same_board() and not g.ui.is_open())
	g.engine.shutdown(); DirAccess.remove_absolute(OS.get_user_data_dir() + "/game.json")
	print("FAILURES ", bad); quit(bad)
