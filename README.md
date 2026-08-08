WIP Kignis is a hobby 3D game engine written in Zig, backed by raylib.

## Requirements

- Zig `0.16.0` (see `build.zig.zon`)
- Linux/macOS/Windows with raylib's usual system dependencies (X11/OpenGL libs on Linux)

## Commands

```
zig build check   # Verify app and editor compile without running
zig build test    # Run engine tests
zig build run     # Run the game app
```

## Examples

Every directory under `examples/` with a `main.zig` gets its own build step automatically, named `run-<examp
le-name>`.

### Sokoban

Run the Sokoban example from the repo root:

```
zig build run-sokoban
```

Controls:

- `W` / `A` / `S` / `D` — move the player
- `N` — advance to the next level (or automatically once the board is solved)
