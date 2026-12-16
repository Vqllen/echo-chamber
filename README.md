# Echo Chamber

A first-person horror maze in Processing. You can't see. The thing hunting you can't see either. **It hunts by sound.**

| Ping | Afterimage | Caught |
|---|---|---|
| ![ping](docs/ping.png) | ![afterimage](docs/afterimage.png) | ![caught](docs/caught.png) |

## How it plays
- **SPACE pings.** A sonar wave lights up walls, shards, the exit and, if it's in range, the creature, as a frozen afterimage of where it *was*.
- **Every noise is a risk.** The ping, sprinting, and picking up a shard all pull the creature to where you made them. Walking is silent.
- **Find 3 shards** (always in dead ends), then reach the exit. The last shard makes it hear you from anywhere and speed up.
- **Your heartbeat is the danger meter.** It quickens, the screen pulses red and the lights flicker as it closes in.
- **The maze has rooms.** Three open halls with a pillar in the middle: no corners to hide in, but room to run circles. One shard always sits in a room corner. An echoing room tone swells in as you walk in.
- **You feel your own walk.** The camera bobs and sways with every step, and sprinting makes it heave; footsteps land in time with it.
- **Headphones recommended.** Its footsteps, growls and the exit's unlock sound are positioned in stereo.

### The creature
| State | Speed | Trigger |
|---|---|---|
| Wander | slow | drifts toward you |
| Search | medium | heard a noise; goes there, then stands and listens |
| Hunt | fast (faster than walking, slower than sprinting) | within ~1.8 cells of you |

## Controls
| Key | Action |
|---|---|
| W A S D | move (silent) |
| Shift | sprint (loud, drains stamina) |
| ← → ↑ ↓ | look |
| Space | start / ping |
| R | new maze |

## Install and play (Windows)
1. Paste this into PowerShell, then close it and open a new PowerShell window (so `git` is found):

```powershell
winget install Git.Git ProcessingFoundation.Processing
```

2. In the new window, paste this. It downloads the game into an `EchoChamber` folder (the folder must have that name):

```powershell
git clone https://github.com/Vqllen/echo-chamber.git EchoChamber
```

3. Open `EchoChamber\EchoChamber.pde` in Processing and press the **Run** button (▶). Click the game window, then press **Space** to start. Wear headphones.

Already have Git and Processing? Just do step 2. On Mac or Linux, install [Processing 4](https://processing.org/download) and `git clone` the same way.

To update later: `cd EchoChamber; git pull`

## Project layout
```
EchoChamber.pde      the whole game
data/sfx/            26 sound files (44.1 kHz mono WAV)
data/creature/       the animated monster, baked from a skinned glTF (mesh + texture)
data/face.png        the face hung on its head (transparent PNG, optional)
tools/audio/         scripts and spec used to make/convert/level/slice the sounds
tools/model/         bake_creature.py: skeletal animation -> per-frame vertices
docs/                screenshots
```

## Tuning
All gameplay constants sit at the top of `EchoChamber.pde` (maze size, speeds, hearing ranges, shard count, sonar range). Volumes are the last argument of each `play(...)` / `playAt(...)` call; `tools/audio/mix_check.py` measures them against the ambience bed.

## Known limits
- No audio device: the game runs silently, without warning.
- The creature's walk cycle is baked at 72 frames; its head tilts but the face photo stays axis-aligned to the body.
- The mix was levelled by measurement; it needs a human listen.
- Written for Processing's P3D renderer, tested on Windows with Processing 4.5.

## License
Code: MIT (see `LICENSE`). The creature model is CC BY 4.0; sounds and the face image have their own terms. See `CREDITS.md`.
