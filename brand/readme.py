#!/usr/bin/env python3
"""Makes the pictures of the main README: the lock screen at the top and the loose icons below it.

    brand/readme.py [banner] [tiles]
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE.parent / "shared/art")]
from glyphs import text_mask  # noqa: E402
from kit import clear, gradient, paint, shift, solid  # noqa: E402

LIGHT = 7  # the face in the file of Helvetica Neue

# ---- the lock screen ----

WIDTH, HEIGHT = 1840, 460
BAR = 236  # the height of the black glass


def glass_bar():
    """The black glass of the lock screen: the upper half reflects light."""
    bar = gradient(WIDTH, BAR, [(0, "#565b63"), (.5, "#24272c"), (.501, "#0b0c0e"), (1, "#121417")])
    bar[..., 3] = np.where(np.arange(BAR)[:, None] < BAR / 2, .66, .80)
    bar[-2] = (1, 1, 1, .28)
    bar[-1] = (0, 0, 0, .8)
    return bar


def white_text(picture, words, size, y, face):
    mask = text_mask(WIDTH, HEIGHT, words, size, WIDTH / 2, y, face=face)
    paint(picture, "#000000", gaussian_filter(shift(mask, 0, -2), 1), .7)
    paint(picture, "#ffffff", mask)


def make_banner():
    """The name is in the place of the clock."""
    picture = np.ones((HEIGHT, WIDTH, 4), np.float32)
    picture[..., :3] = np.asarray(Image.open(HERE / "renders/rain.jpg"), np.float32)[:HEIGHT] / 255
    bar = glass_bar()
    paint(picture[:BAR], bar, bar[..., 3])
    white_text(picture, "alass repo", 132, 84, LIGHT)
    white_text(picture, "Apps and tweaks for iOS 6", 36, 196, 0)
    pixels = (np.clip(picture[..., :3], 0, 1) * 255 + .5).astype(np.uint8)
    Image.fromarray(pixels).save(HERE / "banner.jpg", quality=92, subsampling=0)


# ---- the icons, as if somebody put them there by hand ----

ROW_HEIGHTS = (496, 462)  # of the tiles, two pixels for each point
TILES = {  # name: (width of the tile, size of the icon, its angle, its distance from the top, the text)
    "tonearm": (570, 330, 5, 24, "YouTube on a turntable"),
    "parley": (500, 280, -4, 92, "A chat app for Claude"),
    "airpods": (540, 300, 3, 40, "Batteries and noise control"),
    "airplayfix": (560, 240, -6, 30, "Music on new AirPlay speakers"),
    "wpa3fix": (540, 240, 5, 96, "Wi-Fi with WPA2 and WPA3"),
}
NAMES = {"tonearm": "Tonearm", "parley": "Parley", "airpods": "AirPods", "airplayfix": "AirPlayFix", "wpa3fix": "WPA3Fix"}
INKS = {"light": ("#1f2328", "#59636e", .34), "dark": ("#f0f6fc", "#9198a1", .8)}  # name, text, shadow


def tile(name, mode):
    width, size, angle, top, text = TILES[name]
    tile_height = ROW_HEIGHTS[name in ("airplayfix", "wpa3fix")]
    ink, soft_ink, opacity = INKS[mode]
    icon = Image.open(HERE.parent / "packages" / name / "icon.png").convert("RGBA")
    turned = Image.new("RGBA", (size * 6, size * 6))
    turned.paste(icon.resize((size * 4, size * 4), Image.LANCZOS), (size, size))
    turned = turned.rotate(angle, Image.BICUBIC).resize((size * 3 // 2, size * 3 // 2), Image.LANCZOS)

    # The turned icon is on a larger square, so that no corner is cut.
    layer = Image.new("RGBA", (width, tile_height))
    offset = (width // 2 - turned.width // 2, top - size // 4)
    layer.paste(turned, offset) if offset[1] >= 0 else layer.paste(turned.crop((0, -offset[1], *turned.size)), (offset[0], 0))
    mask = np.asarray(layer.getchannel("A"), np.float32) / 255

    picture = solid(width, tile_height, "#000000")
    picture[..., 3] = np.maximum(gaussian_filter(shift(mask, 0, 12), 13) * opacity,
                                 gaussian_filter(shift(mask, 0, 3), 3) * opacity * .7)
    picture = Image.fromarray((picture.clip(0, 1) * 255).astype(np.uint8), "RGBA")
    picture.alpha_composite(layer)
    for words, height, face, color, below in ((NAMES[name], 38, 1, ink, 56), (text, 28, 0, soft_ink, 97)):
        words = solid(width, tile_height, color) * [1, 1, 1, 0] + clear(width, tile_height) + \
            text_mask(width, tile_height, words, height, width / 2, top + size + below, face=face)[..., None] * [0, 0, 0, 1]
        picture.alpha_composite(Image.fromarray((words.clip(0, 1) * 255).astype(np.uint8), "RGBA"))
    return picture


def make_tiles():
    (HERE / "tiles").mkdir(exist_ok=True)
    for name in TILES:
        for mode in INKS:
            tile(name, mode).save(HERE / "tiles" / f"{name}-{mode}.png", optimize=True)


if __name__ == "__main__":
    for part in sys.argv[1:] or ["banner", "tiles"]:
        {"banner": make_banner, "tiles": make_tiles}[part]()
        print(part, "ok")
