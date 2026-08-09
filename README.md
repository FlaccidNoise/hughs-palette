# Hugh's Palette

A paint-themed roguelite built in Godot 4.6 with GDScript. Colour is the
resource: you mix it, spend it, and run out of it.

![Godot](https://img.shields.io/badge/Godot-4.6-478cbf) ![GDScript](https://img.shields.io/badge/GDScript-blue)

## Requirements

**Godot 4.6** (Forward Plus renderer). Download from
<https://godotengine.org/download>. The project pins `4.6` in
`project.godot` — older 4.x releases will fail to open the scenes.

The `Makefile` invokes `godot` from your `PATH`:

```bash
# macOS, after dragging Godot.app to /Applications
ln -s /Applications/Godot.app/Contents/MacOS/Godot /usr/local/bin/godot
```

If you would rather not touch `PATH`, point any target at the binary directly:

```bash
make run GODOT=~/Downloads/Godot.app/Contents/MacOS/Godot
```

## Run it

```bash
git clone https://github.com/FlaccidNoise/hughs-palette.git
cd hughs-palette
make run
```

First launch imports the asset library, which takes a minute. To do that step on
its own without opening the editor: `make import`.

## Make targets

| Target | Does |
|---|---|
| `make run` | Run the game, output to stdout |
| `make run-log` | Run and capture output to `godot.log` |
| `make editor` | Open the Godot editor |
| `make import` | Import resources, no editor UI |
| `make run-headless` | Headless 5-second run to surface parse/load errors |
| `make validate` | Import + headless run, fails on any error |
| `make screenshot` | Capture the game window to `screenshot.png` |
| `make dev-run` | Run with the DevTools bridge armed (`tools/devctl.py` drives it) |

`make validate` is the one to run before committing — it catches broken scene
and script references that a normal run silently tolerates.

## Layout

```
project.godot   engine config, entry scene
scripts/        GDScript, main.gd is the entry point
scenes/         .tscn scene files
assets/         art and audio (KayKit packs + originals)
addons/         Godot plugins
tools/          devctl.py and other dev-side helpers
docs/           design notes
```

## Assets

Uses [KayKit](https://kaylousberg.itch.io/) asset packs. Check their licence
terms before redistributing the art.

## License

No license file yet — all rights reserved by default. Add one before reusing.
