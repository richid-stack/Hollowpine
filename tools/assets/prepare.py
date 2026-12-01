"""Puts surface textures, the sky and noise masks into game/assets/.

    python -I tools/assets/prepare.py <downloaded assets> <game/assets> [--require]

Where a downloaded file is missing (a machine that cannot reach Poly Haven) a plain
generated stand-in is made under the same name, so the game code never changes.
"""
import json
import math
import os
import shutil
import sys

import numpy as np

os.environ["OPENCV_IO_ENABLE_OPENEXR"] = "1"
import cv2  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
SOURCE, GAME = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2])
REQUIRE = "--require" in sys.argv
SIZE = 512

# stand-ins: base colour (sRGB), colour variation, roughness, bumpiness, rib count, rib direction, tile metres
STAND_INS = {
    "asphalt": ((74, 73, 70), 0.22, 0.86, 3.0, 0, 0, 3.0),
    "concrete": ((128, 123, 114), 0.18, 0.82, 1.6, 0, 0, 3.0),
    "plaster": ((150, 143, 130), 0.14, 0.88, 1.2, 0, 0, 3.0),
    "brick": ((128, 74, 55), 0.2, 0.9, 3.0, 0, 0, 2.0),
    "cladding": ((118, 128, 132), 0.14, 0.55, 2.0, 26, 0, 2.0),
    "rusty": ((112, 62, 38), 0.35, 0.7, 2.0, 30, 0, 2.0),
    "paint": ((70, 92, 66), 0.12, 0.55, 0.7, 0, 0, 2.0),
    "rust": ((106, 58, 34), 0.38, 0.8, 1.8, 0, 0, 1.5),
    "wood": ((106, 82, 60), 0.28, 0.78, 1.8, 11, 1, 1.5),
    "shutter": ((62, 56, 50), 0.18, 0.62, 2.0, 32, 1, 2.5),
}


def noise(size, beta, seed):
    """Tileable fractal noise in 0..1."""
    rng = np.random.default_rng(seed)
    f = np.fft.fft2(rng.standard_normal((size, size)))
    kx, ky = np.fft.fftfreq(size)[None, :], np.fft.fftfreq(size)[:, None]
    k = np.sqrt(kx * kx + ky * ky)
    k[0, 0] = 1
    a = np.real(np.fft.ifft2(f * k ** (-beta)))
    lo, hi = np.percentile(a, [0.5, 99.5])
    return np.clip((a - lo) / (hi - lo), 0, 1)


def to_linear(srgb):
    return np.where(srgb <= 0.04045, srgb / 12.92, ((srgb + 0.055) / 1.055) ** 2.4)


def write_rgb(path, rgb):
    cv2.imwrite(path, cv2.cvtColor((np.clip(rgb, 0, 1) * 255).astype(np.uint8), cv2.COLOR_RGB2BGR),
                [cv2.IMWRITE_JPEG_QUALITY, 92])


def import_settings(path, **params):
    """Godot reads these when it imports the file for the first time."""
    with open(path + ".import", "w") as f:
        f.write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\n')
        for key, value in params.items():
            f.write(f"{key.replace('__', '/')}={json.dumps(value)}\n")


def stand_in(name, seed):
    colour, variation, rough, bump, ribs, direction, _ = STAND_INS[name]
    big, fine = noise(SIZE, 1.9, seed), noise(SIZE, 0.9, seed + 50)
    height = big * 0.5 + fine * 0.5
    if ribs:
        axis = np.arange(SIZE) / SIZE
        wave = np.clip(np.sin(axis * ribs * math.tau) * 1.6, -1, 1)
        wave = np.tile(wave, (SIZE, 1)) if direction == 0 else np.tile(wave[:, None], (1, SIZE))
        height = height * 0.35 + wave * 0.5
    shade = 1 + (big - 0.5) * variation * 2 + (fine - 0.5) * variation
    albedo = np.array(colour)[None, None, :] / 255 * shade[..., None]
    if name == "brick":
        yy, xx = np.mgrid[0:SIZE, 0:SIZE]
        row = (yy // 32) % 2
        mortar = ((yy % 32) < 3) | (((xx + row * 64) % 128) < 3)
        albedo[mortar] = np.array((0.55, 0.52, 0.47))
        height = np.where(mortar, height * 0.3 - 0.35, height)
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * bump
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * bump
    normal = np.stack([-dx, dy, np.ones_like(height)], -1)
    normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
    roughness = np.clip(rough + (fine - 0.5) * 0.25, 0, 1)
    return albedo, normal * 0.5 + 0.5, np.repeat(roughness[..., None], 3, axis=2)


def textures(sources, folder):
    info, missing = {}, []
    for number, entry in enumerate(sources["textures"]):
        name = entry["name"]
        found = os.path.join(SOURCE, "textures", name)
        real = os.path.isfile(os.path.join(found, "albedo.jpg"))
        paths = {kind: os.path.join(folder, f"{name}_{kind}.jpg") for kind in ("albedo", "normal", "rough")}
        tile = STAND_INS[name][6]
        if real:
            for kind, path in paths.items():
                shutil.copyfile(os.path.join(found, kind + ".jpg"), path)
            meta = os.path.join(found, "info.json")
            if os.path.isfile(meta):
                size = json.load(open(meta)).get("size_m") or []
                if size and 0.3 <= size[0] <= 30:
                    tile = size[0]
        else:
            missing.append(name)
            albedo, normal, roughness = stand_in(name, 100 + number)
            write_rgb(paths["albedo"], albedo)
            write_rgb(paths["normal"], normal)
            write_rgb(paths["rough"], roughness)
        small = cv2.resize(cv2.imread(paths["albedo"]), (64, 64), interpolation=cv2.INTER_AREA)
        linear = to_linear(small[..., ::-1].astype(np.float32) / 255)
        mean = linear.reshape(-1, 3).mean(0)
        import_settings(paths["albedo"], compress__mode=2, compress__high_quality=True, mipmaps__generate=True,
                        detect_3d__compress_to=0)
        import_settings(paths["normal"], compress__mode=2, compress__normal_map=1, mipmaps__generate=True,
                        detect_3d__compress_to=0)
        import_settings(paths["rough"], compress__mode=2, mipmaps__generate=True, detect_3d__compress_to=0)
        info[name] = {"tile": tile, "real": real, "mean": [round(float(v), 4) for v in mean]}
        print(f"TEXTURE {name}: {'downloaded' if real else 'stand-in'}, tile {tile} m")
    return info, missing


def stand_in_sky(width=1024, height=512):
    u = (np.arange(width) + 0.5) / width
    v = (np.arange(height) + 0.5) / height
    phi, theta = (u - 0.5) * math.tau, v * math.pi
    st, ct = np.sin(theta)[:, None], np.cos(theta)[:, None] * np.ones((1, width))
    d = np.stack([st * np.sin(phi)[None, :], ct, -st * np.cos(phi)[None, :]], -1)
    sun_phi, sun_up = math.radians(40), math.radians(11)
    sun = np.array([math.cos(sun_up) * math.sin(sun_phi), math.sin(sun_up), -math.cos(sun_up) * math.cos(sun_phi)])
    up = np.clip(d[..., 1], 0, 1)[..., None]
    horizon, mid, zenith = np.array((0.95, 0.55, 0.32)), np.array((0.34, 0.42, 0.58)), np.array((0.08, 0.15, 0.34))
    t = np.clip(up / 0.18, 0, 1)
    colour = horizon * (1 - t) + mid * t
    t = np.clip((up - 0.18) / 0.65, 0, 1)
    colour = colour * (1 - t) + zenith * t
    toward = np.clip(d @ sun, 0, 1)[..., None]
    colour = colour + np.array((1.0, 0.55, 0.22)) * (toward ** 8 * 0.8)
    clouds = cv2.resize(noise(512, 2.1, 7).astype(np.float32), (width, height))
    band = (np.clip((clouds - 0.52) * 3.2, 0, 1) * np.clip(d[..., 1] * 9, 0, 1))[..., None]
    lit = np.array((0.42, 0.34, 0.38)) + np.array((1.2, 0.6, 0.28)) * toward ** 3
    colour = colour * (1 - band * 0.8) + lit * band * 0.8
    colour = colour + np.array((60.0, 34.0, 14.0)) * np.exp((toward - 1) * 9000)
    below = np.clip(-d[..., 1] * 8, 0, 1)[..., None]
    colour = colour * (1 - below) + np.array((0.12, 0.10, 0.09)) * below
    return colour.astype(np.float32)


def sky(sources, folder):
    entry = sources["skies"][0]
    found = os.path.join(SOURCE, "skies", entry["name"] + ".hdr")
    path = os.path.join(folder, "sky.hdr")
    real = os.path.isfile(found)
    if real:
        shutil.copyfile(found, path)
    else:
        cv2.imwrite(path, stand_in_sky()[..., ::-1])
    image = cv2.imread(path, cv2.IMREAD_UNCHANGED)[..., ::-1].astype(np.float32)
    h, w = image.shape[:2]
    luminance = image @ np.array((0.2126, 0.7152, 0.0722), np.float32)
    # The sun (or the brightest glow behind cloud): blur, then take the maximum above the horizon.
    blurred = cv2.GaussianBlur(luminance[: h // 2], (0, 0), w / 400)
    y, x = np.unravel_index(int(np.argmax(blurred)), blurred.shape)
    azimuth = ((x + 0.5) / w - 0.5) * math.tau
    elevation = math.pi / 2 - (y + 0.5) / h * math.pi
    # Colour of the light around the sun, and of the sky overhead.
    r = max(2, w // 60)
    near = image[max(0, y - r): y + r, max(0, x - r): x + r].reshape(-1, 3).mean(0)
    near = near / max(float(near.max()), 1e-4)
    weights = np.sin((np.arange(h // 2) + 0.5) / h * math.pi)[:, None]
    mean = float((luminance[: h // 2] * weights).sum() / (weights.sum() * w))
    import_settings(path, compress__mode=0, mipmaps__generate=False, detect_3d__compress_to=0)
    data = {"real": real, "sun_azimuth": round(float(azimuth), 4), "sun_elevation": round(float(elevation), 4),
            "sun_colour": [round(float(v), 3) for v in near], "mean_luminance": round(mean, 4)}
    print("SKY", "downloaded" if real else "stand-in", data)
    return data, [] if real else [entry["name"]]


def masks(folder):
    layers = [noise(1024, beta, seed) for beta, seed in ((2.4, 11), (1.7, 12), (0.9, 13))]
    path = os.path.join(folder, "noise.png")
    cv2.imwrite(path, (np.stack(layers[::-1], -1) * 255).astype(np.uint8))  # R large, G medium, B fine
    import_settings(path, compress__mode=0, mipmaps__generate=True, detect_3d__compress_to=0)


def main():
    sources = json.load(open(os.path.join(HERE, "sources.json")))
    folder = os.path.join(GAME, "surfaces")
    shutil.rmtree(folder, ignore_errors=True)
    os.makedirs(folder)
    info, missing_textures = textures(sources, folder)
    sky_data, missing_sky = sky(sources, folder)
    masks(folder)
    with open(os.path.join(GAME, "surfaces.json"), "w") as f:
        json.dump({"textures": info, "sky": sky_data}, f, indent=2)
    missing = missing_textures + missing_sky
    if missing and REQUIRE:
        sys.exit(f"downloads missing: {missing}")
    print(f"PREPARE OK ({len(missing)} stand-ins)")


main()
