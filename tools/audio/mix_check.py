# Loudness of each sound as the game plays it (code gain x distance falloff), against the ambience bed
import numpy as np, soundfile as sf
from earshot.gallery import lufs_max
D = "C:/Users/ASUS/Downloads/EchoChamber/data/sfx/"
def L(name, g):
    x, sr = sf.read(D + name + ".wav"); return lufs_max(np.clip(x * g, -1, 1)[:, None], sr)
fall = lambda d_cells, range_cells: (max(0, 1 - d_cells / range_cells)) ** 2
rows = [
 ("bed (always)",                 "bed", 0.17),
 ("heart, calm",                  "heart", 0.3),
 ("heart, it is right there",     "heart", 1.5),
 ("your step, walking",           "step_1", 0.2),
 ("your step, sprinting",         "step_1", 0.6),
 ("its step, 1.5 cells away",     "estep_1", 1.2 * fall(1.5, 6)),
 ("its step, 3.5 cells away",     "estep_1", 1.2 * fall(3.5, 6)),
 ("growl, 3 cells away",          "growl", 0.8 * fall(3, 14)),
 ("growl, 6 cells away",          "growl", 0.8 * fall(6, 14)),
 ("hunt swell, 1.8 cells",        "hunt", 0.8 * fall(1.8, 6)),
 ("ping",                         "ping", 0.7),
 ("reveal glitch",                "reveal", 0.5),
 ("shard pickup",                 "shard", 0.8),
 ("exit unlock (braam)",          "unlock", 0.9),
 ("kill screech",                 "screech", 1.0),
 ("pant (winded)",                "pant", 0.6),
 ("false alarm creak, 3 cells",   "creak", 0.7 * fall(3, 12)),
 ("false alarm chain, 6 cells",   "chain", 0.7 * fall(6, 12)),
]
bed = L("bed", 0.17)
for label, n, g in rows:
    v = L(n, g); print(f"{label:30s} {v:6.1f} LUFS  {v - bed:+6.1f} LU vs bed")
