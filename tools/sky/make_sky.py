# Rajzfilmes égbolt (skybox) generátor: sima színátmenet + puha szélű, lapos aljú gomolyfelhők.
# Kimenet: assets/sky/Sky_{Ft,Bk,Lf,Rt,Up,Dn}.png (1024×1024). Feltöltés után az ID-k: Config/Sky.luau (Skybox).
# Használat: python tools/sky/make_sky.py   (kell: numpy, pillow)
#
# A négy oldallap önálló: a felhők nem érnek át a lapok szélén (azimut ±38°, magasság < 30°), a színátmenet
# csak a horizont feletti szögtől függ, ezért a lapok találkozásánál nincs varrat, bárhogy állnak a lapok.
import os

import numpy as np
from PIL import Image, ImageFilter

SIZE = 1024
SS = 2  # szupermintavétel (élsimítás)
ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "assets", "sky")

# színátmenet a horizont feletti szög (fok) szerint
STOPS = [
    (-90, (52, 150, 226)),
    (-6, (120, 200, 250)),
    (0, (190, 232, 255)),
    (10, (132, 204, 255)),
    (32, (70, 160, 246)),
    (90, (34, 112, 224)),
]
CLOUD_TOP = np.array([255, 255, 255], dtype=np.float32)
CLOUD_BOTTOM = np.array([196, 222, 250], dtype=np.float32)
FAR_TINT = np.array([214, 236, 255], dtype=np.float32)  # a horizont közeli, távoli felhők


def gradient(elev):
    out = np.zeros(elev.shape + (3,), dtype=np.float32)
    xs = [s[0] for s in STOPS]
    for channel in range(3):
        out[..., channel] = np.interp(elev, xs, [s[1][channel] for s in STOPS])
    return out


def smooth(x):
    x = np.clip(x, 0, 1)
    return x * x * (3 - 2 * x)


def make_clouds(rng):
    """Egy oldallap felhői: (azimut, alap magasság, [(dx, sugár)], távoli-e)."""
    clouds = []
    # 3 közeli (nagy) és 3 távoli (kicsi, a horizont felett) felhő, elosztva a lap szélességében
    near = np.array([-24.0, 0.0, 24.0])
    far_slots = np.array([-30.0, -6.0, 18.0])
    rng.shuffle(near)
    for index, az in enumerate(list(near) + list(far_slots)):
        far = index >= 3
        az = az + rng.uniform(-5, 5)
        if far:
            base = rng.uniform(1.5, 4.5)
            width = rng.uniform(8, 13)
            radius = rng.uniform(1.0, 1.6)
        else:
            base = rng.uniform(7, 17)
            width = rng.uniform(13, 21)
            radius = rng.uniform(2.6, 3.8)
        # a felhő ne érjen át a lap szélén (±45°)
        limit = 39 - width / 2 - radius
        az = float(np.clip(az, -limit, limit))
        count = int(width / radius) + 2
        blobs = []
        for i in range(count):
            t = i / (count - 1) * 2 - 1  # -1..1 a felhő mentén
            hump = 1 - t * t
            r = radius * (0.55 + 0.75 * hump * rng.uniform(0.7, 1.15))
            blobs.append((t * width / 2, r))
        clouds.append((az, base, blobs, far))
    return clouds


def render_side(seed):
    rng = np.random.default_rng(seed)
    n = SIZE * SS
    c = (np.arange(n) + 0.5) / n * 2 - 1
    u, v = np.meshgrid(c, -c)  # v felfelé nő
    az = np.degrees(np.arctan(u))
    elev = np.degrees(np.arctan2(v, np.sqrt(1 + u * u)))
    image = gradient(elev)
    cos_e = np.cos(np.radians(elev))
    # a távoliak kerülnek hátra
    for caz, base, blobs, far in sorted(make_clouds(rng), key=lambda cl: not cl[3]):
        edge = 0.1 if far else 0.16  # puha szél (fok)
        cover = np.zeros_like(elev)
        top = 0.0
        for dx, r in blobs:
            # a korong közepe az alap vonalon ül: lapos alj, fent domború
            x = (az - caz - dx) * cos_e
            y = elev - (base + r * 0.25)
            d = np.sqrt(x * x + y * y)
            cover = np.maximum(cover, smooth((r - d) / edge))
            top = max(top, r * 1.25)
        # lapos alj, enyhén lekerekítve
        cover *= smooth((elev - base) / (edge * 1.5))
        shade = smooth((elev - base) / max(top, 0.01))
        color = CLOUD_BOTTOM + (CLOUD_TOP - CLOUD_BOTTOM) * (0.25 + 0.75 * shade)[..., None]
        alpha = cover
        if far:
            color = color * 0.55 + FAR_TINT * 0.45
            alpha = cover * 0.9
        image = image * (1 - alpha[..., None]) + color * alpha[..., None]
    return image


def render_cap(up):
    n = SIZE * SS
    c = (np.arange(n) + 0.5) / n * 2 - 1
    u, w = np.meshgrid(c, c)
    elev = np.degrees(np.arctan2(1.0, np.sqrt(u * u + w * w)))
    return gradient(elev if up else -elev)


def save(image, name):
    picture = Image.fromarray(np.clip(image + 0.5, 0, 255).astype(np.uint8), "RGB")
    picture = picture.resize((SIZE, SIZE), Image.LANCZOS).filter(ImageFilter.GaussianBlur(0.6))
    path = os.path.join(OUT, f"Sky_{name}.png")
    picture.save(path, optimize=True)
    print(path)


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, seed in (("Ft", 11), ("Bk", 23), ("Lf", 37), ("Rt", 58)):
        save(render_side(seed), name)
    save(render_cap(True), "Up")
    save(render_cap(False), "Dn")


if __name__ == "__main__":
    main()
