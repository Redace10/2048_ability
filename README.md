# 2048 Ability

A 2048 puzzle game with tactical powerups, milestone progression, and a rewarded-ad revive system, built in **Godot 4.8** (GDScript).

## Powerups (Max 3 Each)
- **Undo** — Revert the last move or powerup action (`+1` when combining into **128**).
- **Swap Tiles** / **Move Tile** — Combine into **256** to gain `+1` of whichever has the fewest charges.
- **Delete Number** / **Clear Row / Col** / **Clear 2×2 Square** — Combine into **512** to gain `+1` of whichever has the fewest charges.
- **Game Over Revive (Rewarded Ad)** — Once per game (on Wi-Fi), grant `+1` of every powerup (up to max 3).

## Project Structure
- `scenes/` — Godot scenes (`main.tscn`, board, tiles, modals)
- `scripts/core/` — Pure 2048 model, state snapshots, and save/load logic
- `scripts/powerups/` — Powerup definitions, inventory, and targeting state machine
- `scripts/services/` — Ad service abstraction (mock in dev, real SDK in production)
- `scripts/ui/` — Board visuals, animations, and HUD controllers
- `assets/` — Fonts, icons, and sound effects

## Development
Open `project.godot` with **Godot 4.8** and press **F5** (Play) to run.
