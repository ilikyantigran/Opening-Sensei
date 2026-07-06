# Opening Sensei

A native iOS app for learning and drilling **chess openings**. Import an opening
as PGN (or build one move-by-move on the board), organize your repertoire into
folders, and train it until the lines are second nature — with instant feedback
and sound.

Built with **SwiftUI** and **SwiftData**, offline-first and light on the eye.

## Features

- **Build openings two ways** — paste/​import a **PGN** file, or construct lines
  by hand on an interactive board (the *Manual Builder*).
- **Repertoire management** — group openings into **folders**, preview them, and
  browse every line as a tree.
- **Training mode** — play your side while the app quizzes you on the moves; wrong
  moves are caught immediately so you reinforce the correct continuation.
- **Full chess rules engine** — legal-move generation, SAN parsing, and PGN
  export, all in-app (`Chess/`).
- **Polished, distraction-free UI** — a warm light theme, board animations, and
  optional move sounds.

## Project layout

| Path | What it holds |
|------|---------------|
| `OpeningsSensei/Chess/` | Rules engine — `ChessEngine`, `SAN` (notation), `OpeningTree`, `PGNExporter` |
| `OpeningsSensei/Models/` | SwiftData models — `Opening`, `Folder` |
| `OpeningsSensei/Training/` | `TrainingEngine` (drilling) and `BuilderEngine` (manual line building) |
| `OpeningsSensei/Views/` | SwiftUI screens — board, opening detail, line browser, PGN import, manual builder, training |
| `OpeningsSensei/Audio/` | `SoundManager` — move / feedback sounds |
| `OpeningsSensei/Theme.swift` | App-wide appearance and colors |

## Requirements

- Xcode 16+ / Swift 5.9+
- iOS 17+ (uses SwiftData and modern SwiftUI)

## Getting started

1. Open `OpeningsSensei.xcodeproj` in Xcode.
2. Select an iOS 17+ simulator (or your device).
3. Build & run (⌘R).

There are no external package dependencies — the app builds and runs as-is.

## Adding an opening

- **From PGN:** tap import, choose a `.pgn` file, and the line is parsed into an
  opening you can browse and train.
- **By hand:** open the Manual Builder and play the moves on the board; save it to
  a folder when you're done.

## Credits

Chess piece artwork is the **"Cburnett"** set by Colin M. L. Burnett (Wikimedia
Commons) — see [`CREDITS.md`](CREDITS.md) for full attribution and license.

## License

See [`LICENSE`](LICENSE).
