"""App icon: the real lamp shade mesh (from reference/geometry.js), flat-shaded with a warm
glow from inside, on a dark background. Writes ios/Resources/Assets.xcassets/AppIcon.appiconset/
AppIcon.png (1024 x 1024, no transparency) and a 180 px preview next to this script.

    uv run --with pillow --with numpy python tools/make_icon.py
"""
import json
import subprocess
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "ios/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
SS = 4  # supersampling
N = 1024 * SS

JS = """
const G = require(process.argv[1]);
G.configure({ wall: 2.4, socket: "E27" });
const m = G.buildShade("globe", 170, 2);
process.stdout.write(JSON.stringify(m.tris));
"""


def mesh():
    out = subprocess.check_output(["node", "-e", JS, str(ROOT / "reference/geometry.js")])
    v = np.array(json.loads(out), dtype=float)
    return v.reshape(-1, 3, 3)


def look_at(eye, target):
    f = target - eye
    f /= np.linalg.norm(f)
    r = np.cross(f, [0, 0, 1.0])
    r /= np.linalg.norm(r)
    u = np.cross(r, f)
    return r, u, f


def main():
    tris = mesh()
    tris[:, :, 2] -= 63  # centre the 126 mm tall shade on the origin
    eye = np.array([0.0, -300.0, 170.0])
    r, u, f = look_at(eye, np.array([0.0, 0.0, -6.0]))
    focal = 2.35

    def project(p):
        d = p - eye
        z = d @ f
        x = (d @ r) / z * focal
        y = (d @ u) / z * focal
        return np.stack([N / 2 + x * N / 2, N / 2 - y * N / 2], axis=-1), z

    # Background: dark slate, warm towards the middle.
    yy, xx = np.mgrid[0:N, 0:N].astype(np.float32) / N
    dist = np.sqrt((xx - 0.5) ** 2 + (yy - 0.47) ** 2)
    warm = np.clip(1 - dist / 0.75, 0, 1) ** 2
    bg = np.zeros((N, N, 3), np.float32)
    base = np.array([20, 22, 26], np.float32)
    glow = np.array([92, 58, 24], np.float32)
    bg[:] = base + (glow - base) * warm[..., None]
    img = Image.fromarray(bg.astype(np.uint8), "RGB")

    # Soft amber halo behind the shade.
    halo = Image.new("L", (N, N), 0)
    ImageDraw.Draw(halo).ellipse([N * 0.18, N * 0.14, N * 0.82, N * 0.78], fill=150)
    halo = halo.filter(ImageFilter.GaussianBlur(N * 0.08))
    img = Image.composite(Image.new("RGB", (N, N), (232, 163, 61)), img, halo)

    light = np.array([-0.45, -0.75, 0.55])
    light /= np.linalg.norm(light)
    cream = np.array([244, 232, 208], float)
    amber = np.array([255, 186, 82], float)

    faces = []
    for t in tris:
        n = np.cross(t[1] - t[0], t[2] - t[0])
        ln = np.linalg.norm(n)
        if ln == 0:
            continue
        n /= ln
        c = t.mean(axis=0)
        if n @ (eye - c) <= 0:  # back face
            continue
        radial = np.array([c[0], c[1], 0.0])
        inner = (n @ radial) < 0 and abs(n[2]) < 0.999
        pts, z = project(t)
        faces.append((z.mean(), pts, n, inner, c))
    # Inside faces are only seen through the opening, behind every outside face: draw them
    # first, then the outside far to near.
    faces.sort(key=lambda x: (not x[3], -x[0]))

    draw = ImageDraw.Draw(img)
    for _, pts, n, inner, c in faces:
        if inner:
            # Inside, lit by the bulb: brighter lower down and on faces turned to the axis.
            k = 0.75 + 0.25 * np.clip(-(n @ np.array([c[0], c[1], 0]) / (np.hypot(c[0], c[1]) + 1e-9)), 0, 1)
            col = amber * k
        else:
            diff = max(0.0, n @ light)
            rim = max(0.0, n[2]) * 0.10
            k = 0.42 + 0.58 * diff + rim
            col = cream * k + amber * 0.10
        col = tuple(int(x) for x in np.clip(col, 0, 255))
        poly = [tuple(p) for p in pts]
        draw.polygon(poly, fill=col)
        line = (150, 92, 30) if inner else (40, 34, 28)
        draw.line(poly + [poly[0]], fill=line, width=int((1.6 if inner else 2.2) * SS), joint="curve")

    img = img.resize((1024, 1024), Image.LANCZOS)
    OUT.parent.mkdir(parents=True, exist_ok=True)
    img.save(OUT, optimize=True)
    img.resize((180, 180), Image.LANCZOS).save(Path(__file__).with_name("icon-preview-180.png"))
    print("wrote", OUT)


if __name__ == "__main__":
    main()
