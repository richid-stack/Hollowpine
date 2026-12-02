"""Eye colour fix: the pack's "brown" iris is a reddish brown that glows red in warm light."""
import numpy as np

import hair


def deepen_iris(material, brightness=0.5, vividness=0.7):
    """Makes the coloured part of the eye texture a dark, natural brown. Whites stay white.

    brightness and vividness are what remains of the iris's original brightness and colour.
    """
    image = hair.skin_image(material) if material and material.node_tree else None
    if image is None:
        print("EYES no eye texture to adjust")
        return
    width, height = image.size
    pixels = np.empty(width * height * 4, np.float32)
    image.pixels.foreach_get(pixels)
    pixels = pixels.reshape(height, width, 4)
    rgb = pixels[..., :3]
    top, bottom = rgb.max(-1), rgb.min(-1)
    saturation = np.where(top > 1e-4, (top - bottom) / np.maximum(top, 1e-4), 0.0)
    iris = np.clip((saturation - 0.25) / 0.25, 0.0, 1.0)[..., None]  # 0 on whites and greys, 1 on colour
    grey = rgb.mean(-1, keepdims=True)
    before = rgb[iris[..., 0] > 0.9].mean(0) if (iris > 0.9).any() else rgb.mean((0, 1))
    toned = grey + (rgb - grey) * vividness  # less vivid
    toned = toned * brightness  # darker
    toned[..., 0] *= 0.92  # and a little less red
    pixels[..., :3] = rgb * (1 - iris) + toned * iris
    after = pixels[..., :3][iris[..., 0] > 0.9].mean(0) if (iris > 0.9).any() else pixels[..., :3].mean((0, 1))
    image.pixels.foreach_set(pixels.ravel())
    image.pack()
    print("EYES iris %s: colour %s -> %s (%d pixels)" % (
        image.name, np.round(before, 2).tolist(), np.round(after, 2).tolist(), int((iris > 0.9).sum())))
