extends "res://tests/shot.gd"
func run():
	DirAccess.remove_absolute(OS.get_user_data_dir() + "/game.json")
	var g = load("res://main.tscn").instantiate()
	root.add_child(g)
	await wait(2)
	g.ui.close_dialog(); g.options.opponent = 1
	for u in "e2e4 d7d5 e4d5 d8d5 b1c3 d5a5 g1f3 c8g4 h2h3 g4f3 d1f3 b8c6 f1b5 g8f6 b5c6 b7c6 f3c6".split(" "): g.rules.play(g.rules.parse_uci(u))
	g.view.sync(g.rules)
	await snap("check")
	g.rules.take_back(); g.view.sync(g.rules); g._select(21)
	for s in ["glass", "wood"]:
		g.set_style(s); await wait(12); await snap(s)
	# icon
	g._deselect(); g.refresh(); g.ui.visible = false; g.view.panel_fraction = 0.0; g.set_process(false)
	for c in g.view._holder.get_children(): c.visible = false
	var k = g.view._spawn(2, Vector3(0,0,0)); k.rotation.y = -.35
	for c in g.view.get_children():
		if c is Label3D: c.visible = false
	g.view.set_process(false)
	g.view._camera.position = Vector3(0, 1.25, 4.6); g.view._camera.h_offset = 0; g.view._camera.look_at(Vector3(0.02,.66,0)); g.view._camera.fov = 19
	await snap("icon")
	g.engine.shutdown(); quit()
