"""Bakes a skinned, animated .glb into what the Processing sketch can play: per-frame vertex positions.
usage: python bake_creature.py in.glb out_dir height frames
Writes out_dir/creature.mesh (little-endian: int frames, int verts, float uv[verts*2], float pos[frames*verts*3])
and out_dir/creature.png. Positions are Processing-style: y down, feet at y=0, centred on x/z, facing +z."""
import sys, json, struct, io, numpy as np
from PIL import Image

src, out, H, FR = sys.argv[1], sys.argv[2], float(sys.argv[3]), int(sys.argv[4])
b = open(src, "rb").read()
jl = struct.unpack("<I", b[12:16])[0]
j = json.loads(b[20:20 + jl])
bin0 = 20 + jl + 8
blob = b[bin0:]
CT = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}

def acc(i):
    a = j["accessors"][i]; bv = j["bufferViews"][a["bufferView"]]
    n = NC[a["type"]]; dt = np.dtype(CT[a["componentType"]])
    start = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
    stride = bv.get("byteStride") or n * dt.itemsize
    raw = np.frombuffer(blob, np.uint8, count=stride * a["count"], offset=start).reshape(a["count"], stride)
    return raw[:, :n * dt.itemsize].copy().view(dt).reshape(a["count"], n)

prim = j["meshes"][0]["primitives"][0]
P = acc(prim["attributes"]["POSITION"]).astype(np.float64)
UV = acc(prim["attributes"]["TEXCOORD_0"]).astype(np.float64)
JT = acc(prim["attributes"]["JOINTS_0"]).astype(int)
W = acc(prim["attributes"]["WEIGHTS_0"]).astype(np.float64)
IDX = acc(prim["indices"]).reshape(-1).astype(int)
if W.dtype != np.float64 or W.max() > 1.5: W = W / W.sum(1, keepdims=True)

skin = j["skins"][0]
joints = skin["joints"]
IBM = acc(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)  # glTF is column-major

nodes = j["nodes"]
parent = {c: i for i, n in enumerate(nodes) for c in n.get("children", [])}

def quat_mat(q):
    x, y, z, w = q
    return np.array([[1-2*(y*y+z*z), 2*(x*y-z*w), 2*(x*z+y*w)],
                     [2*(x*y+z*w), 1-2*(x*x+z*z), 2*(y*z-x*w)],
                     [2*(x*z-y*w), 2*(y*z+x*w), 1-2*(x*x+y*y)]])

def local(i, t, tr, ro, sc):
    n = nodes[i]
    T = tr.get(i, n.get("translation", [0, 0, 0])); R = ro.get(i, n.get("rotation", [0, 0, 0, 1])); S = sc.get(i, n.get("scale", [1, 1, 1]))
    m = np.eye(4); m[:3, :3] = quat_mat(R) * np.array(S); m[:3, 3] = T
    return m

def slerp(a, b_, t):
    a, b_ = np.array(a), np.array(b_)
    d = a @ b_
    if d < 0: b_, d = -b_, -d
    if d > 0.9995: r = a + t * (b_ - a)
    else:
        th = np.arccos(d); r = (np.sin((1 - t) * th) * a + np.sin(t * th) * b_) / np.sin(th)
    return r / np.linalg.norm(r)

anim = j["animations"][0]
dur = max(j["accessors"][s["input"]]["max"][0] for s in anim["samplers"])
chan = []
for c in anim["channels"]:
    s = anim["samplers"][c["sampler"]]
    assert s.get("interpolation", "LINEAR") in ("LINEAR", "STEP"), "cubic splines not supported"
    chan.append((c["target"]["node"], c["target"]["path"], acc(s["input"]).reshape(-1), acc(s["output"]), s.get("interpolation", "LINEAR")))

def sample(t):
    tr, ro, sc = {}, {}, {}
    for node, path, ts, vs, mode in chan:
        k = min(max(np.searchsorted(ts, t, "right") - 1, 0), len(ts) - 1)
        k2 = min(k + 1, len(ts) - 1)
        f = 0 if mode == "STEP" or k2 == k else (t - ts[k]) / (ts[k2] - ts[k])
        v = slerp(vs[k], vs[k2], f) if path == "rotation" else vs[k] + f * (vs[k2] - vs[k])
        {"translation": tr, "rotation": ro, "scale": sc}[path][node] = v
    return tr, ro, sc

def world(i, tr, ro, sc, cache):
    if i not in cache:
        m = local(i, 0, tr, ro, sc)
        cache[i] = world(parent[i], tr, ro, sc, cache) @ m if i in parent else m
    return cache[i]

frames = []
for f in range(FR):
    tr, ro, sc = sample(dur * f / FR)
    cache = {}
    M = np.array([world(jn, tr, ro, sc, cache) @ IBM[k] for k, jn in enumerate(joints)])
    sk = sum(W[:, c, None, None] * M[JT[:, c]] for c in range(4))
    v = np.einsum("nij,nj->ni", sk, np.c_[P, np.ones(len(P))])[:, :3]
    frames.append(v)
frames = np.array(frames)

# Processing space: y down, feet on y=0, centred on x/z, scaled to H tall
lo, hi = frames.reshape(-1, 3).min(0), frames.reshape(-1, 3).max(0)
sc_ = H / (hi[1] - lo[1])
frames = (frames - np.array([(lo[0] + hi[0]) / 2, lo[1], (lo[2] + hi[2]) / 2])) * sc_
frames[..., 1] *= -1
# non-indexed triangles
pos = frames[:, IDX, :].astype("<f4"); uv = UV[IDX].astype("<f4")
import os; os.makedirs(out, exist_ok=True)
with open(os.path.join(out, "creature.mesh"), "wb") as fh:
    fh.write(struct.pack("<ii", FR, len(IDX))); fh.write(uv.tobytes()); fh.write(pos.tobytes())
img = Image.open(io.BytesIO(blob[j["bufferViews"][j["images"][0]["bufferView"]]["byteOffset"]:][:j["bufferViews"][j["images"][0]["bufferView"]]["byteLength"]]))
img.convert("RGBA").save(os.path.join(out, "creature.png"))
print(f"{FR} frames, {len(IDX)} verts, anim {dur:.2f}s, bbox before scale {hi - lo}, texture {img.size}")
print("frame0 extent x", pos[0, :, 0].min(), pos[0, :, 0].max(), "y", pos[0, :, 1].min(), pos[0, :, 1].max(), "z", pos[0, :, 2].min(), pos[0, :, 2].max())
print("motion between frames (max vertex travel):", float(np.abs(pos[0] - pos[FR // 2]).max()))
