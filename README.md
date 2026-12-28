# 2048 Ability

A 2048 puzzle game with tactical powerups, milestone progression, and a rewarded-ad revive system, built in **Godot 4.8** (GDScript).

## Planned Powerups
- **Undo** — Revert the last move/action.
- **Swap Rows** — Exchange any two rows on the board.
- **Delete Value X** — Remove all tiles matching a chosen number.
- **Delete Row / Col** — Clear an entire row or column.
- **Move Tile** — Relocate any tile to an empty cell.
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
