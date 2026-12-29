# 2048 Ability

A 2048 puzzle game with tactical powerups, milestone progression, and a rewarded-ad revive system, built in **Godot 4.8** (GDScript).

## Powerups
- **Undo** — Revert the last move or powerup action (`+1` each time you combine into **128**).
- **Swap Tiles** — Swap the positions of any two tiles on the board (`+1` each time you combine into **256**).
- **Move Tile** — Relocate any tile to an empty spot (`+1` each time you combine into **256**).
- **Delete Number** — Remove all tiles matching a chosen number (`+1` each time you combine into **512**).
- **Clear Row / Col** — Clear an entire row or column (`+1` each time you combine into **512**).
- **Clear 2×2 Square** — Remove all tiles inside any 2×2 square area on the board (`+1` each time you combine into **512**).
- **Game Over Revive (Rewarded Ad)** — Undo recent move(s) and grant `+1` of every powerup.

## Project Structure
- `scenes/` — Godot scenes (`main.tscn`, board, tiles, modals)
- `scripts/core/` — Pure 2048 model, state snapshots, and save/load logic
- `scripts/powerups/` — Powerup definitions, inventory, and targeting state machine
- `scripts/services/` — Ad service abstraction (mock in dev, real SDK in production)
- `scripts/ui/` — Board visuals, animations, and HUD controllers
- `assets/` — Fonts, icons, and sound effects

## Development
Open `project.godot` with **Godot 4.8** and press **F5** (Play) to run.
