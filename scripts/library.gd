class_name Library
extends RefCounted
## Saved games, newest first, plus the grading used by game review.

const PATH := "user://games.json"
const KEEP := 200


static func all() -> Array:
	if not FileAccess.file_exists(PATH):
		return []
	var d = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return d if d is Array else []


static func _write(games: Array) -> void:
	var f := FileAccess.open(PATH + ".tmp", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(games))
		f.close()
		DirAccess.rename_absolute(PATH + ".tmp", PATH)


static func find(id: String) -> Dictionary:
	for g in all():
		if g.id == id:
			return g
	return {}


## Adds the game, or replaces the entry with the same id.
static func put(game: Dictionary) -> void:
	var games := all()
	for i in games.size():
		if games[i].id == game.id:
			if games[i].moves == game.moves and games[i].has("review"):
				game.review = games[i].review
			games[i] = game
			_write(games)
			return
	games.push_front(game)
	_write(games.slice(0, KEEP))


static func remove(id: String) -> void:
	_write(all().filter(func(g): return g.id != id))


static func win_chance(score: float) -> float:
	return 100.0 / (1.0 + exp(-0.00368208 * score))


## "??" blunder, "?" mistake, "?!" inaccuracy or "" for every move.
static func grades(moves: PackedStringArray, review: Dictionary) -> Array:
	var out := []
	for i in moves.size():
		var mover := 1 if i % 2 == 0 else -1
		var lost: float = (win_chance(review.scores[i]) - win_chance(review.scores[i + 1])) * mover
		var g := ""
		if moves[i] != review.best[i]:
			g = "??" if lost >= 30.0 else "?" if lost >= 20.0 else "?!" if lost >= 10.0 else ""
		out.append(g)
	return out
