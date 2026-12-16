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

## Run it
1. Install [Processing 4](https://processing.org/download).
2. Open `EchoChamber.pde` (the folder must be named `EchoChamber`).
3. Press Run.

Or from a terminal: `Processing.exe cli --sketch=<path to EchoChamber> --run`

## Project layout
```
EchoChamber.pde      the whole game
data/sfx/            24 sound files (44.1 kHz mono WAV)
data/face.png        the monster's face (transparent PNG, optional)
tools/audio/         scripts and spec used to make/convert/level the sounds
docs/                screenshots
```

## Tuning
All gameplay constants sit at the top of `EchoChamber.pde` (maze size, speeds, hearing ranges, shard count, sonar range). Volumes are the last argument of each `play(...)` / `playAt(...)` call; `tools/audio/mix_check.py` measures them against the ambience bed.

## Known limits
- No audio device: the game runs silently, without warning.
- The mix was levelled by measurement; it needs a human listen.
- Written for Processing's P3D renderer, tested on Windows with Processing 4.5.

## License
Code: MIT (see `LICENSE`). Sounds and the face image have their own terms; see `CREDITS.md`.
