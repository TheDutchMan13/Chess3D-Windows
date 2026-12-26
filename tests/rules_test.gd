extends SceneTree
func _init():
	var bad := 0
	for c in [[Rules.START, 3, 8902], ["r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1", 3, 97862],
			["8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1", 4, 43238], ["r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1", 3, 9467],
			["rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8", 3, 62379]]:
		var n = Rules.new(c[0]).perft(c[1])
		print(n == c[2], " perft ", n)
		if n != c[2]: bad += 1
	var f := FileAccess.open("/tmp/games.txt", FileAccess.READ)
	var games := 0
	while not f.eof_reached():
		var l := f.get_line()
		if l == "": continue
		var g = JSON.parse_string(l)
		var r := Rules.new()
		for u in g.uci: r.play(r.parse_uci(u))
		var res := r.result()
		if " ".join(r.sans) != g.san or res != g.result:
			bad += 1
			print("MISMATCH ", res, " want ", g.result)
		while r.moves.size(): r.take_back()
		if r.position_key() != Rules.new().position_key(): bad += 1; print("undo mismatch")
		games += 1
	print("games ", games, " bad ", bad)
	quit(bad)
