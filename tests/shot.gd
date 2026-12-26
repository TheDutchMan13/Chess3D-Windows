extends SceneTree
func _init(): run()
func wait(n):
	for i in n: await process_frame
func snap(n): 
	await wait(3)
	root.get_texture().get_image().save_jpg("/tmp/%s.jpg" % n, .9)
	print("shot ", n)
func run():
	DirAccess.remove_absolute(OS.get_user_data_dir() + "/game.json")
	var g = load("res://main.tscn").instantiate()
	root.add_child(g)
	await wait(2)
	await snap("dialog")
	g.ui.close_dialog()
	g.options.opponent = 1
	for u in "e2e4 e7e5 g1f3 b8c6 f1c4 f8c5 c4f7 e8f7 f3e5 c6e5".split(" "): g.rules.play(g.rules.parse_uci(u))
	g.view.sync(g.rules)
	g._select(3)
	for s in ["wood", "glass"]:
		g.set_style(s)
		await snap(s)
	g.view._target = {yaw=.7, pitch=.42, distance=8.0}; g.view.snap_camera()
	for s in ["wood", "glass"]:
		g.set_style(s)
		await snap(s + "_close")
	g.engine.shutdown()
	quit()
