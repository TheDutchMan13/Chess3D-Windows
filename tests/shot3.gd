extends "res://tests/shot.gd"
func settle(g):
	while g.view.busy or g._hinting or not g._review.is_empty(): await process_frame
func run():
	DirAccess.remove_absolute(OS.get_user_data_dir() + "/game.json"); DirAccess.remove_absolute(OS.get_user_data_dir() + "/games.json")
	var g = load("res://main.tscn").instantiate(); root.add_child(g); await wait(2)
	g.ui.close_dialog(); g.options.opponent = 1
	for u in "e2e4 e7e5 d1h5 b8c6 f1c4".split(" "): g.rules.play(g.rules.parse_uci(u))
	g.view.sync(g.rules); g.hint_or_review(); await settle(g); await snap("n_hint")
	g.rules.play(g.rules.parse_uci("g8f6")); g.rules.play(g.rules.parse_uci("h5f7")); g.over = "checkmate"; g._clear_hint(); g._archive()
	g.open_replay(Library.all()[0]); g.replay_command("review"); await settle(g); g.goto(6); g.view.snap_camera(); await snap("n_review")
	g.ui.show_library(Library.all()); await snap("n_library")
	g.ui.close_dialog(); root.size = Vector2i(960, 640); DisplayServer.window_set_size(root.size); await wait(5); await snap("n_small")
	g.engine.shutdown(); quit()
