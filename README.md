# Echo Chamber

A first-person horror maze in Processing. You can't see. The thing hunting you can't see either. **It hunts by sound.**

![title](docs/title.png)

| Ping | Afterimage | Candlelight | The hatch |
|---|---|---|---|
| ![ping](docs/ping.png) | ![afterimage](docs/afterimage.png) | ![candlelight](docs/candlelight.png) | ![hatch](docs/hatch.png) |

## How it plays
- **You carry a weak lantern.** It shows you a few steps of stone, timber and flagstone; past that the dark eats everything.
- **Space pings.** A sonar wave lights up walls, shards, the exit hatch and, if it's in range, the creature, as a frozen afterimage of where it *was*.
- **Every noise is a risk.** The ping, sprinting, and picking up a shard all pull the creature to where you made them. Walking is silent.
- **Find 3 shards** (crystals, in dead ends), then reach the hatch in the far corner. It is shut until you have them all, then it is thrown open and light pours out of it. The last shard makes it hear you from anywhere and speed up.
- **Your heartbeat is the danger meter.** It quickens, the screen pulses red and the lights flicker as it closes in.
- **The maze has rooms.** Three open halls with a pillar in the middle: no corners to hide in, but room to run circles. One shard always sits in a room corner. Candles burn along their walls, and an echoing room tone swells in as you walk in. Candlelight is the one light it can't hide from: you'll see it if it walks through.
- **You feel your own walk.** The camera bobs and sways with every step, and sprinting makes it heave; footsteps land in time with it.
- **Ctrl crouches.** Slow, no sprinting, and it can't feel you nearby. But every moment within its reach adds up: about 3 s in all and it finds you anyway, and that takes 10 s out of its reach to wear off. Halfway there it stops and listens. Touching it still kills you, so crouching won't get you past it in a corridor.
- **Left-click throws a stone.** Where it lands, it goes, so you can send it down the wrong corridor. You carry up to 3 and pick them out of rubble piles by walking over them (one per pile). Throw at the same spot twice within 10 seconds and it doesn't fall for it.
- **No panic button.** A new maze is only in the menu, and the menu won't open within about 7 cells of it (wider than the red pulse). Press again within 1.5 s while it is that close and it hears you fumbling: it learns exactly where you are and moves 2% faster, stacking, for the rest of the maze.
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
| Mouse | look |
| Left-click | throw a stone |
| Space | start / ping |
| Ctrl | crouch (toggle) |
| Esc or P | menu: resume, new maze, quit |
| R | new maze (title and end screens only) |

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
EchoChamber.pde      game logic, sound, the creature
Render.pde           textured maze, per-vertex lighting, props (supports, rubble, candles, hatch, shards)
UI.pde               title, HUD, end screens
data/tex/            the five textures (256 px, seamless)
data/sfx/            26 sound files (44.1 kHz mono WAV)
data/creature/       the animated monster, baked from a skinned glTF (mesh + texture)
data/face.png        the face hung on its head (transparent PNG, optional)
tools/audio/         scripts and spec used to make/convert/level/slice the sounds
tools/model/         bake_creature.py: skeletal animation -> per-frame vertices
tools/textures/      make_tiles.py: generated images -> seamless, levelled tiles
docs/                screenshots
```

## Tuning
All gameplay constants sit at the top of `EchoChamber.pde` (maze size, speeds, hearing ranges, shard count, sonar range). Volumes are the last argument of each `play(...)` / `playAt(...)` call; `tools/audio/mix_check.py` measures them against the ambience bed.

## Known limits
- No audio device: the game runs silently, without warning.
- The creature's walk cycle is baked at 72 frames; its head tilts but the face photo stays axis-aligned to the body.
- The mix was levelled by measurement; it needs a human listen.
- Written for Processing's P3D renderer, tested on Windows with Processing 4.5. The window opens at 1024x768 and can be resized or maximised; the view and UI scale with it. It ran at about 55 fps at 1024x768 on the test laptop (a bigger window costs more).

## License
Code: MIT (see `LICENSE`). The creature model is CC BY 4.0; sounds and the face image have their own terms. See `CREDITS.md`.
