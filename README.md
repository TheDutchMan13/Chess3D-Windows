# Chess 3D

A 3D chess game for Windows, made with [Godot 4.4.1](https://godotengine.org), with [Stockfish](https://stockfishchess.org) as the computer opponent.

![Game review in the classic wood style](docs/review.jpg)
![Glass and marble style](docs/glass.jpg)

## Features

- Classic wood and glass-and-marble styles, switchable mid-game
- Play Stockfish at 8 levels, or a friend on the same PC
- Full rules, including castling, en passant, promotion and draws
- Hints, game review, saved games and replay
- Undo, optional clocks, move list and sound

## Run from source

1. Open the folder in Godot 4.4.1.
2. Download Stockfish 17.1 from the [official releases](https://github.com/official-stockfish/Stockfish/releases) and set the `CHESS_ENGINE` environment variable to the full path of its `.exe`.
3. Press F5.

Without Stockfish, a much weaker built-in player is used, and hints and review are turned off.

## Build for Windows

Install the 4.4.1 export templates, then export the `Windows` preset. Put Stockfish at `engine/stockfish.exe` beside the exported game.

Stockfish is not part of this repository. It is licensed under the GPL v3, so include its license when you share a build.

## License

GPL v3. See [LICENSE](LICENSE).
