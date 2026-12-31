"""Paint Ironvale's terrain textures from nothing but noise and brush strokes.

All output is original to this project. Run from this folder with numpy,
scipy and pillow available: `uv run --with numpy,scipy,pillow bake.py`.
"""
import math
import random
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage
from scipy.spatial import cKDTree

SIZE = 1024
rng = np.random.default_rng(4177)
random.seed(4177)


def write_texture(image, target, **options):
    # Keep the last complete texture available to Godot throughout compression.
    path = Path(__file__).with_name(target)
    temp = path.with_suffix(".webp.tmp")
    try:
        image.save(temp, format="WEBP", **options)
        temp.replace(path)
    finally:
        temp.unlink(missing_ok=True)


def fbm(n, beta, low=1.0, high=1e9):
    """Seamless noise from a shaped spectrum, normalized to roughly -1..1."""
    f = np.hypot(np.fft.fftfreq(n)[:, None], np.fft.fftfreq(n)[None, :]) * n
    f[0, 0] = 1
    band = f ** (-beta / 2) * (f >= low) * np.exp(-((f / high) ** 2))
    band[0, 0] = 0
    out = np.fft.ifft2(np.fft.fft2(rng.standard_normal((n, n))) * band).real
    return np.clip(out / (out.std() * 2.4), -1, 1)


def cells(n, count, squash=1.0, warp=0.0, k=2):
    """Distances to the nearest seeds, in pixels, and the owning seed."""
    seeds = rng.random((count, 2)) * n
    y, x = np.mgrid[0:n, 0:n].astype(float)
    if warp:
        x = x + fbm(n, 3.0, 2, 60) * warp
        y = y + fbm(n, 3.0, 2, 60) * warp
    q = np.stack([y % n, x % n], -1).reshape(-1, 2)
    d, i = cKDTree(seeds, boxsize=n).query(q, k=k)
    return d.reshape(n, n, k), i.reshape(n, n, k)


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    return a + (b - a) * t


def rgb(*c):
    return np.array(c, float)[None, None, :]


def blur(a, s):
    return ndimage.gaussian_filter(a, s, mode="wrap")


def turf():
    """Tens of thousands of blades, painted from the thatch up to the tips."""
    n = SIZE * 2
    clump = fbm(256, 2.6, 3)
    dry = fbm(256, 2.4, 2)
    lean = fbm(256, 3.0, 2)
    color = Image.new("RGB", (n, n), (43, 41, 25))
    height = Image.new("L", (n, n), 26)
    ink, relief = ImageDraw.Draw(color), ImageDraw.Draw(height)
    total = 105000
    for i in range(total):
        age = i / total
        x, y = random.random() * n, random.random() * n
        u, v = int(y / n * 256) % 256, int(x / n * 256) % 256
        c = clump[u, v]
        if random.random() > 0.72 + c * 0.5:
            continue
        length = random.uniform(20, 58) * (0.85 + 0.35 * c)
        a = lean[u, v] * 5.0 + random.gauss(0, 1.15)
        bend = random.gauss(0, 0.55)
        light = 0.55 + 0.45 * age ** 1.25 + random.uniform(-0.11, 0.11)
        straw = random.random() < 0.10 + 0.16 * max(0, dry[u, v])
        hue = random.random()
        tone = (150, 140, 98) if straw else (mix(88, 122, hue), mix(108, 126, hue), mix(56, 70, hue))
        points = [(x, y)]
        for s in range(3):
            a += bend / 3
            points.append((points[-1][0] + math.cos(a) * length / 3, points[-1][1] + math.sin(a) * length / 3))
        for ox in (0, -n if x > n / 2 else n):
            for oy in (0, -n if y > n / 2 else n):
                if ox and not (x < 70 or x > n - 70) or oy and not (y < 70 or y > n - 70):
                    continue
                for s in range(3):
                    glow = light * (0.70 + 0.20 * s)
                    line = [(p[0] + ox, p[1] + oy) for p in points[s:s + 2]]
                    w = 4 - s
                    ink.line(line, tuple(int(min(255, t * glow)) for t in tone), w)
                    relief.line(line, int(min(255, 40 + 190 * age * (0.6 + 0.2 * s))), w)
    c = np.asarray(color.resize((SIZE, SIZE), Image.LANCZOS), float) / 255
    h = np.asarray(height.resize((SIZE, SIZE), Image.LANCZOS), float) / 255
    return c, blur(h, 0.6), 2.6


def stones(n, count, gap, warp=5.0):
    """Close-packed rounded stones: height, identity and gap mask."""
    d, i = cells(n, count, warp=warp)
    edge = (d[..., 1] - d[..., 0]) / math.sqrt(n * n / count)
    dome = np.sqrt(np.clip(step(gap, 0.75, edge), 0, 1))
    return dome, i[..., 0], step(gap * 0.7, gap * 1.5, edge)


def soil():
    n = SIZE
    lumps = fbm(n, 2.3, 3)
    fine = fbm(n, 0.9, 40)
    h = 0.42 + lumps * 0.20 + fine * 0.13
    c = mix(rgb(0.37, 0.285, 0.195), rgb(0.55, 0.455, 0.325), step(-0.7, 0.8, lumps + fine * 0.5)[..., None])
    c = c * (1 + 0.24 * fine[..., None])
    for count, keep, lift in ((9000, 0.20, 0.10), (1700, 0.13, 0.24), (420, 0.07, 0.34)):
        dome, who, mask = stones(n, count, 0.22)
        chosen = rng.random(count) < keep
        tone = rng.uniform(0.72, 1.22, count)[who][..., None]
        warm = rng.random(count)[who][..., None]
        m = (mask * chosen[who])[..., None]
        ring = blur(m[..., 0], 3)[..., None]
        c = c * (1 - 0.42 * ring * (1 - m))
        c = mix(c, mix(rgb(0.47, 0.455, 0.42), rgb(0.60, 0.52, 0.41), warm) * tone * (0.62 + 0.42 * dome[..., None]), m)
        h = mix(h, h + lift * dome, m[..., 0])
    # Fragments of dead grass and roots tie the soil to the turf above it.
    straw = Image.new("L", (n, n), 0)
    ink = ImageDraw.Draw(straw)
    for _ in range(1500):
        x, y, a = random.random() * n, random.random() * n, random.random() * 7
        ink.line([(x, y), (x + math.cos(a) * 15, y + math.sin(a) * 15)], random.randint(60, 170), 1)
    s = np.asarray(straw, float)[..., None] / 255
    return mix(c, rgb(0.66, 0.58, 0.39), s), h, 5.0


def granite():
    n = SIZE
    broad = fbm(n, 2.6, 2)
    mid = fbm(n, 1.9, 8)
    fine = fbm(n, 0.5, 90)
    joints = np.zeros((n, n))
    ledge = np.zeros((n, n))
    for count, width, weight, warp in ((24, 7.0, 1.0, 46), (150, 3.6, 0.62, 25), (900, 2.0, 0.27, 9)):
        d, i = cells(n, count, warp=warp)
        gap = d[..., 1] - d[..., 0]
        broken = step(-0.45, 0.35, fbm(n, 2.2, 3))
        joints = np.maximum(joints, (1 - step(0, width, gap)) * weight * broken)
        ledge += rng.uniform(-0.5, 0.5, count)[i[..., 0]] * weight * 0.34
    h = 0.55 + broad * 0.12 + mid * 0.17 + blur(ledge, 1.2) * 0.5 + fine * 0.035 - joints * 0.30
    c = mix(rgb(0.365, 0.365, 0.36), rgb(0.62, 0.605, 0.57), step(-0.9, 0.9, mid + broad * 0.6 + ledge)[..., None])
    iron = step(0.12, 0.85, fbm(n, 2.4, 3))[..., None]
    c = mix(c, c * rgb(1.12, 0.95, 0.76), iron * 0.75)
    # Feldspar and mica crystals, then dark joints and a pale lichen bloom.
    c = c * (1 + 0.23 * fine[..., None])
    c = mix(c, rgb(0.20, 0.20, 0.205), (step(0.52, 0.8, fbm(n, 0.6, 70)) * 0.62)[..., None])
    c = mix(c, rgb(0.13, 0.125, 0.115), joints[..., None] * 0.86)
    crust = step(0.30, 0.42, fbm(n, 1.5, 14) + 0.34 * fbm(n, 2.4, 3) - 0.13)
    c = mix(c, rgb(0.61, 0.62, 0.49) * (1 + 0.18 * fine[..., None]), crust[..., None] * 0.55)
    return c, h, 7.0


def shingle():
    n = SIZE
    c = np.ones((n, n, 3)) * rgb(0.33, 0.315, 0.28)
    h = 0.14 + 0.05 * fbm(n, 1.0, 30)
    palette = np.array([(0.52, 0.52, 0.505), (0.63, 0.61, 0.565), (0.44, 0.45, 0.455), (0.58, 0.51, 0.43), (0.70, 0.685, 0.64)])
    fine = fbm(n, 0.8, 50)[..., None]
    for count, keep, lift in ((7000, 1.0, 0.22), (2100, 0.42, 0.48), (460, 0.22, 0.74)):
        dome, who, mask = stones(n, count, 0.13, 7)
        chosen = (rng.random(count) < keep)[who]
        tone = palette[rng.integers(0, 5, count)][who] * rng.uniform(0.76, 1.08, count)[who][..., None]
        m = mask * chosen
        c *= 1 - 0.55 * (blur(m, 4) * (1 - m))[..., None]
        c = mix(c, tone * (0.55 + 0.52 * dome[..., None]) * (1 + 0.13 * fine), m[..., None])
        h = mix(h, lift * (0.4 + 0.6 * dome), m)
    return c, h, 6.0


def ground():
    albedo = Image.new("RGBA", (SIZE * 2, SIZE * 2))
    normal = Image.new("RGB", (SIZE, SIZE))
    for i, (c, h, bump) in enumerate((turf(), soil(), granite(), shingle())):
        h = (h - h.min()) / (h.max() - h.min())
        rgba = np.concatenate([np.clip(c, 0, 1), np.clip(h, 0.03, 1)[..., None]], -1)
        at = (i % 2, i // 2)
        albedo.paste(Image.fromarray((rgba * 255).round().astype(np.uint8), "RGBA"), (at[0] * SIZE, at[1] * SIZE))
        half = h.reshape(SIZE // 2, 2, SIZE // 2, 2).mean((1, 3))
        dx = (np.roll(half, 1, 1) - np.roll(half, -1, 1)) * bump
        dy = (np.roll(half, 1, 0) - np.roll(half, -1, 0)) * bump
        inv = 1 / np.sqrt(dx * dx + dy * dy + 1)
        cavity = np.clip(0.5 + (half - blur(half, 7)) * 1.9, 0, 1)
        nrm = np.stack([dx * inv * 0.5 + 0.5, dy * inv * 0.5 + 0.5, cavity], -1)
        normal.paste(Image.fromarray((nrm * 255).round().astype(np.uint8), "RGB"), (at[0] * SIZE // 2, at[1] * SIZE // 2))
    write_texture(albedo, "ground.webp", quality=90, method=6, exact=True)
    write_texture(normal, "ground_normal.webp", lossless=True, method=6)


def macro():
    layers = [fbm(256, b, l) for b, l in ((2.6, 1), (2.2, 3), (1.6, 6), (2.9, 2))]
    out = np.stack(layers, -1) * 0.5 + 0.5
    write_texture(Image.fromarray((out * 255).round().astype(np.uint8), "RGBA"), "macro.webp", lossless=True, exact=True)


def ripple():
    """Wind waves with a dominant heading. Slopes in RG, crest height in B."""
    n = 512
    ky, kx = np.meshgrid(np.fft.fftfreq(n) * n, np.fft.fftfreq(n) * n, indexing="ij")
    k = np.hypot(kx, ky)
    k[0, 0] = 1
    heading = np.abs((kx * 0.45 + ky * 0.89) / k) ** 2.2
    band = k ** -1.75 * (0.12 + heading) * (k > 3) * np.exp(-((k / 95) ** 2))
    spec = np.fft.fft2(rng.standard_normal((n, n))) * band
    h = np.fft.ifft2(spec).real
    sx, sy = np.fft.ifft2(spec * 1j * kx).real, np.fft.ifft2(spec * 1j * ky).real
    s = max(sx.std(), sy.std()) * 3
    out = np.clip(np.stack([sx / s, sy / s, h / (h.std() * 3)], -1), -1, 1) * 0.5 + 0.5
    write_texture(Image.fromarray((out * 255).round().astype(np.uint8), "RGB"), "ripple.webp", lossless=True)


def needles(ink, a, b, length, step_px, palette, spread):
    n = max(2, int(math.dist(a, b) / step_px))
    heading = math.atan2(b[1] - a[1], b[0] - a[0])
    for i in range(n):
        t = i / n
        x, y = mix(a[0], b[0], t), mix(a[1], b[1], t)
        for side in (-1, 1):
            r = heading + side * random.gauss(spread, 0.17)
            l = length * random.uniform(0.7, 1.1) * (1 - 0.35 * t)
            tone = random.choice(palette)
            glow = random.uniform(0.68, 1.12) * (0.75 + 0.35 * t)
            ink.line([(x, y), (x + math.cos(r) * l, y + math.sin(r) * l)],
                     tuple(int(min(255, c * glow)) for c in tone) + (255,), 6)


def bough(palette, count, droop, length, bare):
    """One flat spray of needles, trunk end at the left edge."""
    n = 2048
    image = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    ink = ImageDraw.Draw(image)
    mid = n / 2
    stem = [(0, mid), (n * 0.45, mid + random.uniform(-40, 40)), (n * 0.95, mid + random.uniform(-70, 70))]
    def along(t):
        return tuple(mix(mix(stem[0][k], stem[1][k], t), mix(stem[1][k], stem[2][k], t), t) for k in (0, 1))
    twigs = []
    for i in range(count):
        t = bare + (0.97 - bare) * i / count
        side = 1 if i % 2 else -1
        reach = n * 0.40 * math.sin(math.pi * min(1, (0.26 + t * 0.76))) ** 0.8 * random.uniform(0.55, 1.12)
        a = side * random.uniform(droop - 0.13, droop + 0.12)
        p = along(t)
        twigs.append((p, (p[0] + math.cos(a) * reach, p[1] + math.sin(a) * reach)))
    random.shuffle(twigs)
    wood = (78, 60, 42, 255)
    for p, q in twigs:
        ink.line([p, q], wood, 9)
        for j in range(2, 7):
            t = j / 7
            s = (mix(p[0], q[0], t), mix(p[1], q[1], t))
            a = math.atan2(q[1] - p[1], q[0] - p[0]) + (0.62 if j % 2 else -0.62)
            r = math.dist(p, q) * 0.36 * (1.1 - t)
            e = (s[0] + math.cos(a) * r, s[1] + math.sin(a) * r)
            ink.line([s, e], wood, 6)
            needles(ink, s, e, length * 0.85, 9, palette, 0.85)
        needles(ink, p, q, length, 9, palette, 0.85)
    ink.line([along(i / 12) for i in range(13)], wood, 17)
    needles(ink, along(bare), along(1), length, 8, palette, 0.72)
    small = np.asarray(image.resize((512, 512), Image.BOX), float)
    # Bleed foliage color outward so filtered edges never pick up a dark halo.
    a = small[..., 3:] / 255
    fill = small[..., :3] * 1.0
    solid = np.asarray(image.resize((512, 512), Image.BOX).getchannel("A")) > 90
    near = ndimage.distance_transform_edt(~solid, return_distances=False, return_indices=True)
    fill = fill[near[0], near[1]]
    return Image.fromarray(np.concatenate([fill, a * 255], -1).round().astype(np.uint8), "RGBA")


def foliage():
    sheet = Image.new("RGBA", (1024, 1024))
    spruce = [(72, 90, 58), (86, 104, 62), (60, 80, 56), (104, 118, 72)]
    pine = [(92, 112, 66), (108, 126, 74), (78, 100, 62), (128, 134, 84)]
    dead = [(124, 92, 58), (106, 84, 60), (138, 108, 70)]
    sheet.paste(bough(spruce, 23, 0.74, 54, 0.05), (0, 0))
    sheet.paste(bough(spruce, 19, 0.84, 54, 0.08), (512, 0))
    sheet.paste(bough(pine, 13, 0.62, 84, 0.26), (0, 512))
    sheet.paste(bough(dead, 13, 0.80, 22, 0.12), (512, 512))
    write_texture(sheet, "foliage.webp", lossless=True, exact=True, method=6)


if __name__ == "__main__":
    ground()
    macro()
    ripple()
    foliage()
