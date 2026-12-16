# Converts the chosen sounds into the game's format: 44.1 kHz mono 16-bit WAV in data/sfx/
import sys, glob, os, numpy as np, soundfile as sf, soxr
made, el, out = sys.argv[1], sys.argv[2], sys.argv[3]
os.makedirs(out, exist_ok=True)
SR = 44100

def load(p):
    x, sr = sf.read(p, always_2d=True)
    return soxr.resample(x.mean(1), sr, SR) if sr != SR else x.mean(1)

def save(name, x):
    x = np.clip(x, -1, 1)
    sf.write(os.path.join(out, name + ".wav"), x, SR, subtype="PCM_16")
    print(f"{name:10s} {len(x)/SR:5.2f}s peak {20*np.log10(np.abs(x).max()+1e-9):6.1f} dBFS")

def peak_norm(x, db=-3):
    return x * (10 ** (db / 20) / (np.abs(x).max() + 1e-9))

def env(x, ms=10):
    h = int(SR * ms / 1000)
    return np.array([np.abs(x[i:i+h]).max() for i in range(0, len(x) - h, h)]), h

# earshot set: already levelled against each other, keep their balance
for p in sorted(glob.glob(os.path.join(made, "*.wav"))):
    name = os.path.splitext(os.path.basename(p))[0]
    x = load(p)
    if name == "heart":
        # one lub-dub: from the first thump to just before the third
        e, h = env(x)
        hits = [i for i in range(1, len(e)) if e[i] > 0.35 * e.max() and e[i-1] <= 0.35 * e.max()]
        a = max(0, hits[0] * h - int(0.01 * SR))
        b = hits[2] * h - int(0.04 * SR) if len(hits) > 2 else a + int(0.7 * SR)
        x = x[a:b].copy()
        f = int(0.03 * SR); x[-f:] *= np.linspace(1, 0, f)
        assert 0.25 < len(x) / SR < 1.2, f"heart trim looks wrong: {len(x)/SR:.2f}s, hits {hits[:4]}"
    save(name, x)

# ElevenLabs one-shots
for src, name in [("braam", "unlock"), ("revcymbal", "hunt"), ("glitch", "reveal")]:
    save(name, peak_norm(load(os.path.join(el, src + ".wav"))))

# ElevenLabs beds: dungeon drone with the cave's drips under it. Both are 15 s loops, so the sum loops too.
d, c = load(os.path.join(el, "dungeon.wav")), load(os.path.join(el, "cave.wav"))
n = min(len(d), len(c))
save("bed", peak_norm(d[:n] + 0.5 * c[:n], -6))
