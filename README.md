WIP Kignis is a hobby 3D game engine written in Zig, backed by raylib.

## Requirements

- Zig `0.16.0` (see `build.zig.zon`)
- Linux/macOS/Windows with raylib's usual system dependencies (X11/OpenGL libs on Linux)

## Commands

```
zig build check   # Verify all examples and the editor compile without running
zig build test    # Run engine tests
zig build editor  # Run the editor
```

## Editor

`zig build editor` opens the scene editor. It runs from the repo root and reads and writes
scenes under `assets/scenes/`.

- Toolbar: New, Open, Save, Save As, Play
- `Scene` panel lists the objects; click one to select it
- `Inspector` panel edits the selected object's components, and adds or removes components
- File path fields (such as a renderable's `model_path`) have a `...` button that opens a
  picker listing every model file found under `assets/`
- Right-drag orbits, wheel zooms, middle-drag pans
- The `?` button on the right of the toolbar (or `F1`) shows a Controls screen listing every
  keyboard and mouse binding
- `Ctrl+N` new, `Ctrl+O` open, `Ctrl+S` save, `F5` play/stop, `Delete` remove object,
  `F` frame the selection, `Esc` close a dialog or stop playing

A new scene starts with a ground plane and a cube centred on it. Play runs the scene with the
editor UI hidden; Stop restores the scene from the last edited state.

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
