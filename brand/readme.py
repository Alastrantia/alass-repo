#!/usr/bin/env python3
"""Makes the pictures of the READMEs: icons on the wallpaper with drops of water.

    brand/readme.py [main] [packages]

The main picture looks like one picture, but GitHub permits only one link for each picture. Thus it
is cut into one slice for the header and one slice for each icon. README.md puts them together again.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE.parent / "shared/art")]
from glyphs import text_mask  # noqa: E402
from kit import coverage, gradient, paint, rounded_rect_distance, shift  # noqa: E402

WIDTH = 1840  # README.md shows the pictures at about half of this size
CORNER = 60
BAR = 236  # the height of the black glass
BOLD, LIGHT = 1, 7  # faces in the file of Helvetica Neue

# name: (its slice, center of the icon, top of the icon, size, angle, name to show, text)
# A slice is (left, top, right, bottom). Its width must be a full percentage of WIDTH.
ROW_1, ROW_2, HEIGHT = BAR, 830, 1400
ICONS = {
    "tonearm": ((0, ROW_1, 644, ROW_2), 340, 298, 330, 5, "Tonearm", "YouTube on a turntable"),
    "parley": ((644, ROW_1, 1196, ROW_2), 924, 352, 290, -4, "Parley", "A chat app for Claude"),
    "airpods": ((1196, ROW_1, WIDTH, ROW_2), 1500, 304, 306, 3, "AirPods", "Batteries and noise control"),
    "airplayfix": ((0, ROW_2, 920, HEIGHT), 606, 866, 276, -6, "AirPlayFix", "Music on new AirPlay speakers"),
    "wpa3fix": ((920, ROW_2, WIDTH, HEIGHT), 1246, 912, 276, 5, "WPA3Fix", "Wi-Fi with WPA2 and WPA3"),
}

PACKAGE_HEIGHT, PACKAGE_ICON = 480, 320


def wallpaper(top, height):
    """A part of the wallpaper with round corners."""
    with Image.open(HERE / "renders/rain.jpg") as render:
        part = render.convert("RGB").crop((0, top, WIDTH, top + height))
    picture = np.ones((height, WIDTH, 4), np.float32)
    picture[..., :3] = np.asarray(part, np.float32) / 255
    return picture


def round_corners(picture):
    height = len(picture)
    picture[..., 3] = coverage(rounded_rect_distance(WIDTH, height, 0, 0, WIDTH, height, CORNER))


def glass_bar():
    """The black glass of the lock screen: the upper half reflects light."""
    bar = gradient(WIDTH, BAR, [(0, "#565b63"), (.5, "#24272c"), (.501, "#0b0c0e"), (1, "#121417")])
    bar[..., 3] = np.where(np.arange(BAR)[:, None] < BAR / 2, .66, .80)
    bar[-2] = (1, 1, 1, .28)
    bar[-1] = (0, 0, 0, .8)
    return bar


def write(picture, words, size, x, y, face, blur=1.):
    """White text with a dark shadow, as below the icons on the home screen."""
    picture = picture[max(y - 2 * size, 0):y + 2 * size]  # only this strip changes, this is faster
    mask = text_mask(WIDTH, len(picture), words, size, x, min(y, 2 * size), face=face)
    paint(picture, "#0b1420", np.clip(gaussian_filter(shift(mask, 0, 3), blur) * (1 + blur / 4), 0, 1), .75)
    paint(picture, "#ffffff", mask)


def put_icon(picture, name, center, top, size, angle):
    """An icon, as if somebody put it there by hand."""
    with Image.open(HERE.parent / "packages" / name / "icon.png") as file:
        icon = file.convert("RGBA").resize((size * 4, size * 4), Image.LANCZOS)
    # The turned icon is on a larger square, so that no corner is cut.
    square = Image.new("RGBA", (size * 6, size * 6))
    square.paste(icon, (size, size))
    square = square.rotate(angle, Image.BICUBIC).resize((size * 3 // 2, size * 3 // 2), Image.LANCZOS)
    layer = Image.new("RGBA", (WIDTH, len(picture)))
    layer.alpha_composite(square, (center - square.width // 2, top - size // 4))
    layer = np.asarray(layer, np.float32) / 255
    mask = layer[..., 3]
    paint(picture, "#0b1420", gaussian_filter(shift(mask, 0, 16), 18), .6)
    paint(picture, "#0b1420", gaussian_filter(shift(mask, 0, 4), 4), .5)
    paint(picture, layer, mask)


def save(picture, path):
    path.parent.mkdir(exist_ok=True)
    pixels = (np.clip(picture, 0, 1) * 255 + .5).astype(np.uint8)
    Image.fromarray(pixels, "RGBA").save(path, quality=92, method=6)


def make_main():
    picture = wallpaper(0, HEIGHT)
    bar = glass_bar()
    paint(picture[:BAR], bar, bar[..., 3])
    write(picture, "alass repo", 132, WIDTH / 2, 84, LIGHT)
    write(picture, "Apps and tweaks for iOS 6", 38, WIDTH / 2, 196, 0)
    for name, (_, center, top, size, angle, title, text) in ICONS.items():
        put_icon(picture, name, center, top, size, angle)
        write(picture, title, 50, center, top + size + 64, BOLD, blur=4)
        write(picture, text, 36, center, top + size + 118, BOLD, blur=4)
    round_corners(picture)
    save(picture[:BAR], HERE / "readme/header.webp")
    for name, ((left, top, right, bottom), *_) in ICONS.items():
        save(picture[top:bottom, left:right], HERE / "readme" / f"{name}.webp")


def make_packages():
    for number, (name, (*_, angle, _, _)) in enumerate(ICONS.items()):
        picture = wallpaper(230 * number, PACKAGE_HEIGHT)
        put_icon(picture, name, WIDTH // 2, (PACKAGE_HEIGHT - PACKAGE_ICON) // 2 - 6, PACKAGE_ICON, angle)
        round_corners(picture)
        save(picture, HERE.parent / "packages" / name / "pictures/header.webp")


if __name__ == "__main__":
    for part in sys.argv[1:] or ["main", "packages"]:
        {"main": make_main, "packages": make_packages}[part]()
        print(part, "ok")
