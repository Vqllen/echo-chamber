"""Cuts runs of footsteps from ElevenLabs into single-step WAVs, and tidies the two loops.
usage: python slice_steps.py wav_dir out_dir   (wav_dir holds boots*.wav claw*.wav room*.wav breath*.wav, 44.1 kHz mono)"""
import sys, os, glob, numpy as np, soundfile as sf
src, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
SR = 44100

def steps(x, win_s, gap_s=0.35):
    h = int(SR * 0.005)
    env = np.array([np.abs(x[i:i + h]).max() for i in range(0, len(x) - h, h)])
    thr = 0.3 * env.max(); on = []
    for i in range(1, len(env)):
        if env[i] > thr and env[i - 1] <= thr and (not on or (i - on[-1]) * 0.005 > gap_s): on.append(i)
    res = []
    for k, i in enumerate(on):
        a = max(0, i * h - int(0.02 * SR))
        b = min(i * h + int(win_s * SR), (on[k + 1] * h - int(0.03 * SR)) if k + 1 < len(on) else len(x))
        if b - a < 0.2 * SR: continue
        y = x[a:b].copy(); f = min(int(0.05 * SR), len(y) // 3); y[-f:] *= np.linspace(1, 0, f)
        res.append(y * (10 ** (-3 / 20) / (np.abs(y).max() + 1e-9)))
    return res

def save(name, y):
    sf.write(os.path.join(out, name + ".wav"), np.clip(y, -1, 1), SR, subtype="PCM_16")
    print(f"{name:10s} {len(y)/SR:5.2f}s")

for kind, win, n in [("boots", 0.5, 6), ("claw", 0.9, 6)]:
    allsteps = []
    for p in sorted(glob.glob(os.path.join(src, kind + "*.wav"))):
        x, sr = sf.read(p); assert sr == SR
        s = steps(x, win); print(os.path.basename(p), "->", len(s), "steps")
        allsteps += s
    assert len(allsteps) >= n, f"only {len(allsteps)} {kind} steps found"
    # keep the n whose first 30 ms are quietest relative to the peak: a clean attack, no bleed from the last step
    allsteps.sort(key=lambda y: np.abs(y[:int(0.01 * SR)]).max())
    pick = allsteps[:n]
    # spread across takes rather than favour one: shuffle deterministically
    rng = np.random.default_rng(1); rng.shuffle(pick)
    for i, y in enumerate(pick): save(f"{'boot' if kind == 'boots' else 'claw'}_{i+1}", y)

for kind, name, g in [("room", "room", 0.18), ("breath", "breath", 0.25)]:
    x, _ = sf.read(os.path.join(src, kind + "1.wav"))
    seam = abs(x[0] - x[-1]) / (np.abs(x).max() + 1e-9)
    print(kind, "seam jump", round(float(seam), 4), "of peak")
    save(name, x * (10 ** (-6 / 20) / (np.abs(x).max() + 1e-9)))
