# HELLSINK · Dead Shift

An original first-person horror game for Apple Silicon, built with Godot 4.8, GDScript and the Forward+ Metal renderer. Restore power in Processing, follow the service duct into the abandoned laboratories, lift quarantine, and find the source of the sound beneath the facility.

**[Download the full playthrough (MP4 · 6:00 · 496 MB)](https://github.com/coneilen/Hellsink/releases/download/v0.7.0/HELLSINK-Dead-Shift.mp4)** · **[Mac preview and release notes](https://github.com/coneilen/Hellsink/releases/tag/v0.7.0)**

The video follows one uninterrupted automated run with 12 chapters and optional English walkthrough notes. Combat plays at 65% speed for viewing.

The [Apple Silicon build](https://github.com/coneilen/Hellsink/releases/download/v0.7.0/HELLSINK-0.7.0-macOS-arm64.zip) requires macOS 14 or later. It is signed with Developer ID and notarized by Apple. Unzip the download and move `HELLSINK.app` to Applications.

![The suspended reactor in Processing](docs/processing.jpg)

| Arrival airlock | The breach |
| --- | --- |
| ![Arrival airlock](docs/airlock.jpg) | ![The breach](docs/eclipse.jpg) |

### Dead Shift 0.7 · Pressure Drop

Six additional enemies bring the mission total to 35. Five short scares react to your progress and let you keep moving. Listen for the warning sounds and watch where you put your feet: restoring power changes the deck, maintenance vents run on a timed cycle, and the causeway has a marked path through its burning glyphs. Hold **Tab** to check the live deck, vent status, and safe lanes on your map.

At the west lab, clear the specimen bay and use the isolation console. Read the three pressures before choosing a cell with **1–3**, or use **D-pad left/right** and **X**. An incorrect sequence causes a shock and resets the panel. Step away or press **Esc** to leave it.

| Electrified deck | Isolation control |
| --- | --- |
| ![Electrified floor after restoring power](docs/live-deck.jpg) | ![Three pressure cells in the west laboratory](docs/pressure.jpg) |

### Equipment

You are an orbital infantry survivor in a sealed pressure suit. Each of the ten modules has its own silhouette, animation, HUD color and recharge clocks. All slots are available from the start. Number keys select directly; the mouse wheel cycles through the kit. **R** returns to the previous device during play.

| Slot | Module | Primary | Alternate |
| --- | --- | --- | --- |
| 1 | Vector | Accelerating ion stream builds heat | Piercing echo consumes the accumulated heat |
| 2 | Prism | Broad scatter and a distinct cycling beat | Heavier twin blast with longer recovery |
| 3 | Arc Loom | Lightning jumps between nearby creatures | A charged seed clings to surfaces and overloads on contact with the arc |
| 4 | Null Star | Three persistent wells draw enemies together | Collapse all active wells |
| 5 | Rime | Frost builds into a brittle freeze | Shatter frozen targets; chill the rest |
| 6 | Medlink | Suit repair and a six-second bioscan | Convert intercepted energy to armor |
| 7 | Shardstorm | Five hot fragments with one ricochet each | A core bursts into seven fragments |
| 8 | Tripline | Nearby filaments link into a continuous fence | Discharge all filaments |
| 9 | Comet | Accelerating projectile, exhaust and a concussive blast | Staggered, seeking three-comet salvo |
| 0 | Aphelion | Steer a miniature star; either click releases the nova | Autonomous seeking star |

![Orbit suit, gear selection and devices](docs/loadout.jpg)

The crosshair reflects the selected module, its live charge and its current response. Every slot recharges independently. A frozen creature can also be shattered by switching to another module.

| Shardstorm core | Comet impact |
| --- | --- |
| ![Shardstorm core bursting in Processing](docs/flak-core.jpg) | ![Comet detonation](docs/comet.jpg) |
| **Arc Loom** | **Vector** |
| ![A discharge branches across the breach](docs/arcloom.jpg) | ![Piercing beam striking the Regent](docs/rail.jpg) |
| **Rime** | **Shardstorm** |
| ![Shatter sends a wave through the lab](docs/shatter.jpg) | ![Illuminated ricochets](docs/ricochets.jpg) |

Moving lights follow energy effects through the rooms. Nearby fragments share a light when a swarm is dense. Smoke sheds from the moving trail and lingers after impact. Room steam, mist and soot are ray-marched volumes that curl in the draft and pick up nearby light. The quality preset controls the number of density samples.

The newest effects pass expands fireballs and their pressure fronts, gives the piercing beam a helical afterimage, and adds animated secondary strikes and branching filaments to electrical discharges. The plasma burst expands and collapses separately from the flame and soot effects.

The pressure suit has shaped forearm armor over a heavier flexor and extensor profile. Only powered displays and energy elements glow at rest. Here is the same locked pose in shadow, amber light and blue light:

![Suit lighting comparison](docs/suit-lighting.jpg)

### The descent

| Maintenance | Preservation |
| --- | --- |
| ![Service duct](docs/maintenance.jpg) | ![Abandoned specimen lab](docs/laboratory.jpg) |
| **The cave-in** | **The causeway** |
| ![Collapsed passage](docs/cave_in.jpg) | ![Suspended causeway](docs/abyss.jpg) |

The 196 m route moves through seven spaces. After the laboratory, follow the open sides of the two rubble piles. Cross the bridge and synchronize the suit with the stone seal. Hold **Tab** to see the way ahead. The machinery gives way to a choir as you descend.

![Safe lanes on the causeway and tactical map](docs/bridge-map.jpg)

Look down to see how the armored boots meet the floor. The load shifts with each stride and settles after a jump or dash. The creatures' brows, lids, cheeks and jaws deform as they move. Their bodies buckle, fall against the surrounding floor and walls, then remain in the level until you restart or reload a checkpoint.

| After the encounter | Synchronizing the seal |
| --- | --- |
| ![The reactor floor after the encounter](docs/remains.jpg) | ![The seal at the end of the crossing](docs/seal.jpg) |

### Bestiary

![Hollow, Skitter and Cantor in the processing hall](docs/bestiary.jpg)

The Hollow is a horned, hunched brute. The Skitter hunts low to the ground on six legs. The Cantor hangs above the floor with entrails trailing beneath its ribs. All three have separate skeletons, attack poses and hit reactions.

![Lancer, Brood and Wraith](docs/vanguard.jpg)

The Lancer's living spire spits violet shards. The Brood leaves pools of venom, and the Wraith alternates spectral bolts with a winged charge. The original creatures also have new rushes, pounces, volleys and ground attacks.

**The Regent** waits in the breach. This four-armed giant has three phases with a dedicated score and 13 returning guards across three waves. Clear the surviving guard to extract. The boss checkpoint restores your equipped slot and suit reserves.

![The Regent and its guard](docs/regent.jpg)

The processing line is running on emergency power. A weak inspection light, failing work lamps and the reactor are the main sources of light. Look for movement beyond the pools of light and listen for the direction of footsteps, scraping metal and breathing.

![A Hollow steps into the inspection beam](docs/hollow.jpg)

## Play on macOS

Launch `builds/HELLSINK.app` from a local build, or import `project.godot` in Godot 4.8 and press **F5**. The export is ARM64 only. The performance target is an M3 Pro or better. Use **F3** to display FPS and **F11** for fullscreen.

| Action | Keyboard / mouse | Controller |
| --- | --- | --- |
| Start / confirm | Enter | A |
| Move / look | WASD / mouse | Left / right stick |
| Walk carefully | Hold C while moving | Tilt left stick partway |
| Jump / dash | Space / Shift | A / LB |
| Primary / alternate | Left / right mouse | RT / LT |
| Select / cycle | 1–9, 0 / wheel | D-pad left / right |
| Previous slot | R | Y |
| Time fracture | Q | RB |
| Interact | E | X |
| Tactical map (hold) | Tab | Back |
| Pause | Esc | Start |

In the pause menu: **F** cycles Performance, High and Ultra, **− / +** adjusts mouse sensitivity, **R** restarts the mission, and **Q** exits. Checkpoints are saved at maintenance, the breach, and the Regent. Use **C** on the title screen to continue from the latest one. Starting a new shift clears it. Settings and checkpoint data live in Godot's `user://hellsink.cfg`.

## Build and verify

Install the matching Godot macOS export template. From the repo root run `bash tools/build-mac.sh` for a checked build, or use the individual commands below:

```sh
GODOT="$HOME/Applications/Godot.app/Contents/MacOS/Godot"
mkdir -p builds
"$GODOT" --headless --import
"$GODOT" --headless --script tests/mission.gd
"$GODOT" --headless --script tests/finale.gd --fixed-fps 90 --quit-after 7800
"$GODOT" --script tests/frames.gd
"$GODOT" --script tests/arsenal.gd --fixed-fps 60 --quit-after 1900
"$GODOT" --headless --export-release 'Apple Silicon' builds/HELLSINK.app
```

`tests/mission.gd` exercises the live scene tree, gates, corpse settling and checkpoint restores. It moves directly between arena test locations, walks the actual capsule through the extended route and clears waves programmatically. `tests/frames.gd` requires a graphical session and saves Metal-rendered PNGs under `builds/`. Build output is ignored by Git.

To run the effects checks and record a 30 fps preview with the in-game mix:

```sh
"$GODOT" --script tests/effects.gd --fixed-fps 30 --write-movie "$PWD/builds/Afterburn.avi" --quit-after 1210
```

The sequence checks returning fragments, secondary fragmentation, moving light positions, lingering exhaust, heat discharge and linked fences. It uses staged viewpoints without saving mission progress.

### Full gameplay recording

`tests/playthrough.gd` starts at the title, presses Enter, moves with simulated game input, uses the player's normal look function, solves the pressure interlock, fights, and attempts extraction. It uses ordinary health, damage, enemies, and cooldowns. Settings and checkpoints stay in memory so recording does not overwrite player progress.

The recording controller walks with **C**, checks the map at route decisions and waits through a vent cycle before crossing. For readability it eases the simulation to 65% speed during combat, including the player's inputs and enemy actions. The audio mix runs at its original pitch. This camera and pacing logic runs only in the recording script. `PLAYTHROUGH won` in the console indicates a completed run. For a rehearsal, omit `--write-movie` and its path and add `--headless`.

```sh
"$GODOT" --script tests/playthrough.gd --fixed-fps 30 --write-movie "$PWD/builds/dead-shift.avi" --quit-after 15500
ffmpeg -i builds/dead-shift.avi -c:v libx264 -crf 17 -pix_fmt yuv420p -c:a aac -b:a 192k -movflags +faststart builds/dead-shift.mp4
```

`tests/finale.gd` runs a synthetic, perfect-tracking pilot from the boss checkpoint. It uses suit actions and ordinary incoming damage. This checks that the fight can be completed, not how long a human player will take. `tests/arsenal.gd` switches through all ten slots and exercises the controls, effects, cameras and HUD. It then forces all three reinforcement thresholds for a 14-actor stress sample with the pilot protected. The reported intervals are wall-clock milliseconds between post-draw signals, not isolated GPU timings.

Run `"$GODOT" --script tests/airlock.gd --quit-after 750` in a graphical session to check the first door. It holds W, sends E, measures wall-clock time between rendered frames and checks that the player crosses into the active encounter. Keep the window focused; omit `--fixed-fps` and `--headless`. To test an exported pack, use `"$GODOT" --main-pack "$PWD/builds/HELLSINK.app/Contents/Resources/HELLSINK.pck" --script "$PWD/tests/airlock.gd" --quit-after 750`.

Run `"$GODOT" --script tests/lighting.gd --fixed-fps 60` to compare the same view before and after a power failure on High and Performance. For a side-by-side creature preview, use `"$GODOT" --script tests/gallery.gd`.

## Structure

- `main.gd` owns the title, menus, persisted state and input routing. `run.gd` owns a single mission's progression, encounters and powers.
- `world/facility.gd` composes the procedural rooms, physics, lighting environment and props. Coordinates are metres, Y up, forward −Z. All mesh and shader generation lives in the individual room scripts.
- `creatures/` contains the rigged GLB models, their animation scripts and the shared flesh shader. [Rebuild the original sculpts](tools/sculpt/README.md) using Python and NumPy. `player/` contains the pilot and pooled spell effects.
- `audio/` synthesizes the score and spatial effects; `ui/` draws the interface. No external art packs, audio libraries or plugins are required.

Built with [Godot Engine](https://godotengine.org/license/), distributed under the MIT license. See the [engine's third-party notices](https://github.com/godotengine/godot/blob/4.8-stable/COPYRIGHT.txt).
