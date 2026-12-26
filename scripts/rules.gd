class_name Rules
extends RefCounted
## Complete chess rules. Squares are 0..63 (a1 = 0, h8 = 63).
## Pieces: 1 pawn, 2 knight, 3 bishop, 4 rook, 5 queen, 6 king; negative = black.
## A move is one int: from | to << 6 | promotion piece << 12.

const LETTERS := " PNBRQK"
const KNIGHT := [[1, 2], [2, 1], [2, -1], [1, -2], [-1, -2], [-2, -1], [-2, 1], [-1, 2]]
const DIRS := [[1, 0], [-1, 0], [0, 1], [0, -1], [1, 1], [1, -1], [-1, 1], [-1, -1]]
const START := "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"

var board := PackedInt32Array()
var turn := 1            # 1 white, -1 black
var castling := 15       # 1 K, 2 Q, 4 k, 8 q
var ep := -1
var halfmove := 0
var fullmove := 1
var moves := PackedInt32Array()
var sans: Array[String] = []
var _undo := []
var _keys: Array[String] = []


func _init(fen := START) -> void:
	load_fen(fen)


func load_fen(fen: String) -> void:
	board.resize(64)
	board.fill(0)
	var part := fen.split(" ")
	var r := 7
	var f := 0
	for c in part[0]:
		if c == "/":
			r -= 1
			f = 0
		elif c.is_valid_int():
			f += int(c)
		else:
			var p := LETTERS.find(c.to_upper())
			board[r * 8 + f] = p if c == c.to_upper() else -p
			f += 1
	turn = 1 if part[1] == "w" else -1
	castling = 0
	for i in 4:
		if part[2].contains("KQkq"[i]):
			castling |= 1 << i
	ep = -1 if part[3] == "-" else parse_square(part[3])
	halfmove = int(part[4]) if part.size() > 4 else 0
	fullmove = int(part[5]) if part.size() > 5 else 1
	moves.clear()
	sans.clear()
	_undo.clear()
	_keys = [position_key()]


static func square_name(s: int) -> String:
	return "abcdefgh"[s % 8] + str(s / 8 + 1)


static func parse_square(t: String) -> int:
	return "abcdefgh".find(t[0]) + (int(t[1]) - 1) * 8


static func from_sq(m: int) -> int:
	return m & 63


static func to_sq(m: int) -> int:
	return (m >> 6) & 63


static func promo(m: int) -> int:
	return m >> 12


static func uci(m: int) -> String:
	return square_name(from_sq(m)) + square_name(to_sq(m)) + " pnbrqk"[promo(m)].strip_edges()


func parse_uci(t: String) -> int:
	for m in legal_moves():
		if uci(m) == t:
			return m
	return -1


func position_key() -> String:
	# En passant only matters for repetition when a capture is really possible.
	var e := -1
	if ep >= 0:
		for df in [-1, 1]:
			var f: int = ep % 8 + df
			if f >= 0 and f < 8 and board[(ep / 8 - turn) * 8 + f] == turn:
				e = ep
	return "%s %d %d %d" % [str(board), turn, castling, e]


func king_square(side: int) -> int:
	return board.find(6 * side)


func attacked(s: int, by: int) -> bool:
	var f := s % 8
	var r := s / 8
	for df in [-1, 1]:
		var pf: int = f + df
		var pr := r - by
		if pf >= 0 and pf < 8 and pr >= 0 and pr < 8 and board[pr * 8 + pf] == by:
			return true
	for k in KNIGHT:
		var nf: int = f + k[0]
		var nr: int = r + k[1]
		if nf >= 0 and nf < 8 and nr >= 0 and nr < 8 and board[nr * 8 + nf] == 2 * by:
			return true
	for i in 8:
		var nf: int = f + DIRS[i][0]
		var nr: int = r + DIRS[i][1]
		var dist := 1
		while nf >= 0 and nf < 8 and nr >= 0 and nr < 8:
			var p := board[nr * 8 + nf] * by
			if p != 0:
				if p == 5 or (p == 4 and i < 4) or (p == 3 and i >= 4) or (p == 6 and dist == 1):
					return true
				break
			nf += DIRS[i][0]
			nr += DIRS[i][1]
			dist += 1
	return false


func in_check(side := turn) -> bool:
	return attacked(king_square(side), -side)


func pseudo_moves(captures_only := false) -> PackedInt32Array:
	var out := PackedInt32Array()
	for s in 64:
		var p := board[s] * turn
		if p <= 0:
			continue
		var f := s % 8
		var r := s / 8
		if p == 1:
			var last := 7 if turn == 1 else 0
			var home := 1 if turn == 1 else 6
			var t := s + 8 * turn
			if board[t] == 0 and (not captures_only or t / 8 == last):
				_pawn(out, s, t, last)
				if r == home and not captures_only and board[t + 8 * turn] == 0:
					out.append(s | (t + 8 * turn) << 6)
			for df in [-1, 1]:
				if f + df >= 0 and f + df < 8:
					var c: int = t + df
					if board[c] * turn < 0 or c == ep:
						_pawn(out, s, c, last)
		elif p == 2:
			for k in KNIGHT:
				_step(out, s, f + k[0], r + k[1], captures_only)
		elif p == 6:
			for d in DIRS:
				_step(out, s, f + d[0], r + d[1], captures_only)
			if not captures_only:
				_castle(out, s)
		else:
			var a := 4 if p == 3 else 0
			var b := 4 if p == 4 else 8
			for i in range(a, b):
				var nf: int = f + DIRS[i][0]
				var nr: int = r + DIRS[i][1]
				while _step(out, s, nf, nr, captures_only):
					nf += DIRS[i][0]
					nr += DIRS[i][1]
	return out


func _pawn(out: PackedInt32Array, s: int, t: int, last: int) -> void:
	if t / 8 == last:
		for q in [5, 4, 3, 2]:
			out.append(s | t << 6 | q << 12)
	else:
		out.append(s | t << 6)


## Adds the move if allowed. Returns true when a sliding piece may keep going.
func _step(out: PackedInt32Array, s: int, f: int, r: int, captures_only: bool) -> bool:
	if f < 0 or f > 7 or r < 0 or r > 7:
		return false
	var t := r * 8 + f
	var o := board[t] * turn
	if o > 0:
		return false
	if o < 0 or not captures_only:
		out.append(s | t << 6)
	return o == 0


func _castle(out: PackedInt32Array, s: int) -> void:
	var k := 1 if turn == 1 else 4
	var home := 4 if turn == 1 else 60
	if s != home or castling & (k * 3) == 0 or attacked(s, -turn):
		return
	if castling & k and board[s + 1] == 0 and board[s + 2] == 0 and not attacked(s + 1, -turn):
		out.append(s | (s + 2) << 6)
	if castling & (k * 2) and board[s - 1] == 0 and board[s - 2] == 0 and board[s - 3] == 0 \
			and not attacked(s - 1, -turn):
		out.append(s | (s - 2) << 6)


func legal_moves(captures_only := false) -> PackedInt32Array:
	var out := PackedInt32Array()
	for m in pseudo_moves(captures_only):
		apply(m)
		if not in_check(-turn):
			out.append(m)
		revert()
	return out


## Changes the board only. Use play() for a real game move.
func apply(m: int) -> void:
	var s := m & 63
	var t := (m >> 6) & 63
	var p := board[s]
	var kind := absi(p)
	var cap_sq := t
	if kind == 1 and t == ep:
		cap_sq = t - 8 * turn
	_undo.append([m, p, cap_sq, board[cap_sq], castling, ep, halfmove])
	halfmove = 0 if kind == 1 or board[cap_sq] != 0 else halfmove + 1
	board[cap_sq] = 0
	board[s] = 0
	board[t] = (m >> 12) * turn if m >> 12 else p
	ep = -1
	if kind == 1 and absi(t - s) == 16:
		ep = (s + t) / 2
	elif kind == 6 and absi(t - s) == 2:
		if t > s:
			board[t - 1] = board[t + 1]
			board[t + 1] = 0
		else:
			board[t + 1] = board[t - 2]
			board[t - 2] = 0
	if castling:
		for q in [s, t]:
			match q:
				4: castling &= ~3
				60: castling &= ~12
				7: castling &= ~1
				0: castling &= ~2
				63: castling &= ~4
				56: castling &= ~8
	if turn == -1:
		fullmove += 1
	turn = -turn


func revert() -> void:
	var u: Array = _undo.pop_back()
	turn = -turn
	if turn == -1:
		fullmove -= 1
	var m: int = u[0]
	var s := m & 63
	var t := (m >> 6) & 63
	board[t] = 0
	board[s] = u[1]
	board[u[2]] = u[3]
	if absi(u[1]) == 6 and absi(t - s) == 2:
		if t > s:
			board[t + 1] = board[t - 1]
			board[t - 1] = 0
		else:
			board[t - 2] = board[t + 1]
			board[t + 1] = 0
	castling = u[4]
	ep = u[5]
	halfmove = u[6]


func captured_by(m: int) -> int:
	return -turn if (m >> 6 & 63) == ep and absi(board[m & 63]) == 1 else board[m >> 6 & 63]


## Plays a legal move and records its notation.
func play(m: int) -> void:
	var text := san(m)
	apply(m)
	if in_check():
		text += "#" if legal_moves().is_empty() else "+"
	moves.append(m)
	sans.append(text)
	_keys.append(position_key())


func take_back() -> void:
	revert()
	moves.remove_at(moves.size() - 1)
	sans.pop_back()
	_keys.pop_back()


func san(m: int) -> String:
	var s := from_sq(m)
	var t := to_sq(m)
	var kind := absi(board[s])
	if kind == 6 and absi(t - s) == 2:
		return "O-O" if t > s else "O-O-O"
	var takes := captured_by(m) != 0
	if kind == 1:
		var text := square_name(t)
		if takes:
			text = "abcdefgh"[s % 8] + "x" + text
		return text + ("=" + LETTERS[promo(m)] if promo(m) else "")
	var clash := false
	var same_file := false
	var same_rank := false
	for o in legal_moves():
		var q := from_sq(o)
		if to_sq(o) == t and q != s and board[q] == board[s]:
			clash = true
			same_file = same_file or q % 8 == s % 8
			same_rank = same_rank or q / 8 == s / 8
	var who := ""
	if clash:
		if not same_file:
			who = "abcdefgh"[s % 8]
		elif not same_rank:
			who = str(s / 8 + 1)
		else:
			who = square_name(s)
	return LETTERS[kind] + who + ("x" if takes else "") + square_name(t)


## True when neither side has enough pieces left to ever give checkmate.
func bare_material() -> bool:
	var knights := 0
	var bishops := [0, 0]
	for s in 64:
		match absi(board[s]):
			1, 4, 5: return false
			2: knights += 1
			3: bishops[(s / 8 + s % 8) % 2] += 1
	if knights == 0:
		return bishops[0] == 0 or bishops[1] == 0
	return knights == 1 and bishops[0] + bishops[1] == 0


## "" while the game goes on, otherwise checkmate, stalemate or a kind of draw.
func result() -> String:
	if legal_moves().is_empty():
		return "checkmate" if in_check() else "stalemate"
	if bare_material():
		return "material"
	if _keys.count(_keys[-1]) >= 3:
		return "repetition"
	if halfmove >= 100:
		return "fifty"
	return ""


func uci_line() -> String:
	var out := PackedStringArray()
	for m in moves:
		out.append(uci(m))
	return " ".join(out)


func perft(depth: int) -> int:
	if depth == 0:
		return 1
	var n := 0
	for m in pseudo_moves():
		apply(m)
		if not in_check(-turn):
			n += perft(depth - 1)
		revert()
	return n
