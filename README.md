# HELLSINK · Dead Shift

An original first-person action game for Apple Silicon, built with Godot 4.8, GDScript and the Forward+ Metal renderer. The first playable mission starts at the processing airlock. Restore the two power circuits, reach the breach, and extract beneath the eclipse.

![The suspended reactor in Processing](docs/processing.jpg)

| Arrival airlock | The breach |
| --- | --- |
| ![Arrival airlock](docs/airlock.jpg) | ![The breach](docs/eclipse.jpg) |

### Dead Shift 0.3 · Bestiary

![Hollow, Skitter and Cantor in the processing hall](docs/bestiary.jpg)

The Hollow is a horned, hunched brute. The Skitter hunts low to the ground on six legs. The Cantor hangs above the floor with entrails trailing beneath its ribs. All three have separate skeletons, attack poses and hit reactions.

The processing line is running on emergency power. A weak inspection light, failing work lamps and the reactor are the main sources of light. Look for movement beyond the pools of light and listen for the direction of footsteps, scraping metal and breathing.

![A Hollow steps into the inspection beam](docs/hollow.jpg)

## Play on macOS

Launch `builds/HELLSINK.app` from a local build, or import `project.godot` in Godot 4.8 and press **F5**. The export is ARM64 only. The performance target is an M3 Pro or better. Use **F3** to display FPS and **F11** for fullscreen.

| Action | Keyboard / mouse | Controller |
| --- | --- | --- |
| Start / confirm | Enter | A |
| Move / look | WASD / mouse | Left / right stick |
| Jump / dash | Space / Shift | A / LB |
| Pulse / radial burst | Left / right mouse | RT / LT |
| Time fracture | Q | RB |
| Interact | E | X |
| Tactical map (hold) | Tab | Back |
| Pause | Esc | Start |

In the pause menu: **F** cycles Performance, High and Ultra, **− / +** adjusts mouse sensitivity, **R** restarts the mission, and **Q** exits. Crossing into the breach saves a checkpoint. Use **C** on the title screen to continue it. Starting a new shift clears it. Settings and checkpoint data live in Godot's `user://hellsink.cfg`.

## Build and verify

Install the matching Godot macOS export template. From the repo root run `bash tools/build-mac.sh` for a checked build, or use the individual commands below:

```sh
GODOT="$HOME/Applications/Godot.app/Contents/MacOS/Godot"
mkdir -p builds
"$GODOT" --headless --import
"$GODOT" --headless --script tests/mission.gd
"$GODOT" --script tests/frames.gd
"$GODOT" --headless --export-release 'Apple Silicon' builds/HELLSINK.app
```

`tests/mission.gd` exercises the live scene tree, physics, gates, combat events and checkpoint restore. It moves the player between test locations and clears waves programmatically. `tests/frames.gd` requires a graphical session and saves Metal-rendered PNGs under `builds/`. Build output is ignored by Git.

Run `"$GODOT" --script tests/airlock.gd --quit-after 750` in a graphical session to check the first door. It holds W, sends E, measures wall-clock time between rendered frames and checks that the player crosses into the active encounter. Keep the window focused; omit `--fixed-fps` and `--headless`. To test an exported pack, use `"$GODOT" --main-pack "$PWD/builds/HELLSINK.app/Contents/Resources/HELLSINK.pck" --script "$PWD/tests/airlock.gd" --quit-after 750`.

Run `"$GODOT" --script tests/lighting.gd --fixed-fps 60` to compare the same view before and after a power failure on High and Performance. For a side-by-side creature preview, use `"$GODOT" --script tests/gallery.gd`.

## Structure

- `main.gd` owns the title, menus, persisted state and input routing. `run.gd` owns a single mission's progression, encounters and powers.
- `world/facility.gd` composes the procedural rooms, physics, lighting environment and props. Coordinates are metres, Y up, forward −Z. All mesh and shader generation lives in the individual room scripts.
- `creatures/` contains the rigged GLB models, their animation scripts and the shared flesh shader. [Rebuild the original sculpts](tools/sculpt/README.md) using Python and NumPy. `player/` contains the pilot and pooled spell effects.
- `audio/` synthesizes the score and spatial effects; `ui/` draws the interface. No external art packs, audio libraries or plugins are required.

Built with [Godot Engine](https://godotengine.org/license/), distributed under the MIT license. See the [engine's third-party notices](https://github.com/godotengine/godot/blob/4.8-stable/COPYRIGHT.txt).
