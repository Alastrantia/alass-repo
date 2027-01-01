#!/usr/bin/env python3
"""Makes the pictures of the READMEs: Cover Flow for the repo, an icon on the wallpaper for each package.

    brand/readme.py [main] [packages]

The main picture looks like one picture, but GitHub permits only one link for each picture. Thus it
is cut into one slice for each icon. README.md puts them together again.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE.parent / "shared/art")]
from glyphs import text_mask  # noqa: E402
from kit import add_light, coverage, gradient, grid, multiply, paint, rounded_rect_distance, shift  # noqa: E402

WIDTH = 1840  # README.md shows the pictures at about half of this size
CORNER = 60

# name: (place in Cover Flow, angle on the wallpaper). Place 0 is the middle, None is not in Cover Flow.
ICONS = {"tonearm": (0, 5), "parley": (-1, -4), "airpods": (1, 3), "airplayfix": (-2, -6), "wpa3fix": (2, 5),
         "passfix": (None, -5)}
COVERS = {name: place for name, (place, _) in ICONS.items() if place is not None}

HEIGHT, FLOOR = 660, 440  # of the main picture, and where its icons stand
COVER = 360  # the size of an icon in Cover Flow
CAMERA, EYE = 1500, 190  # the distance of the camera, and its height above the floor
SLICE = WIDTH // len(COVERS)  # must be a full percentage of WIDTH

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


def write(picture, words, size, y, color):
    """Bold text in the middle, with a dark shadow."""
    mask = text_mask(WIDTH, len(picture), words, size, WIDTH / 2, y)
    paint(picture, "#000000", np.clip(gaussian_filter(shift(mask, 0, 2), 1) * 1.25, 0, 1), .75)
    paint(picture, color, mask)


def with_reflection(name):
    """An icon, and below it the same icon upside down, which becomes weaker."""
    with Image.open(HERE.parent / "packages" / name / "icon.png") as file:
        icon = file.convert("RGBA")
    size = icon.width
    mirror = np.asarray(icon.transpose(Image.FLIP_TOP_BOTTOM)).copy()
    fade = .42 * np.clip(1 - np.arange(size) / (size * .52), 0, 1) ** 1.3
    mirror[..., 3] = (mirror[..., 3] * fade[:, None]).astype(np.uint8)
    both = Image.new("RGBA", (size, 2 * size))
    both.paste(icon, (0, 0))
    both.paste(Image.fromarray(mirror, "RGBA"), (0, size + 3))
    return both


def corners_of_cover(place):
    """Where the camera sees the corners of an icon and its reflection, clockwise from the upper left."""
    side = np.sign(place)
    angle = np.radians(50) * side
    center, depth = side * (92 + 300 * abs(place)), -70 * abs(side)
    corners = []
    for x, y in ((-.5, 1), (.5, 1), (.5, -1), (-.5, -1)):
        zoom = CAMERA / (CAMERA - depth - x * COVER * np.sin(angle))
        corners.append((WIDTH / 2 + (center + x * COVER * np.cos(angle)) * zoom,
                        FLOOR - EYE - (y * COVER - EYE) * zoom))
    return corners


def warp(image, corners):
    """Pull the corners of an image to the given points. The result is as large as the main picture."""
    scale = 2  # draw large, for smooth edges
    rows, values = [], []
    for (u, v), corner in zip(((0, 0), (image.width, 0), image.size, (0, image.height)), corners):
        x, y = np.multiply(corner, scale)
        rows += [[x, y, 1, 0, 0, 0, -u * x, -u * y], [0, 0, 0, x, y, 1, -v * x, -v * y]]
        values += [u, v]
    size = (WIDTH * scale, HEIGHT * scale)
    large = image.transform(size, Image.PERSPECTIVE, tuple(np.linalg.solve(rows, values)), Image.BICUBIC)
    return np.asarray(large.resize((WIDTH, HEIGHT), Image.LANCZOS), np.float32) / 255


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
    picture = gradient(WIDTH, HEIGHT, [(0, "#000000"), (.5, "#0a0b0d"), (.68, "#212429"), (1, "#050506")])
    x, y = grid(WIDTH, HEIGHT)
    add_light(picture, .1 * np.exp(-((x - WIDTH / 2) / 620) ** 2 - ((y - FLOOR) / 150) ** 2))
    # The icon in the middle is in front of all others, so paint it last.
    for name, place in sorted(COVERS.items(), key=lambda item: -abs(item[1])):
        cover = warp(with_reflection(name), corners_of_cover(place))
        paint(picture, "#000000", gaussian_filter(cover[..., 3], 12), .5)
        paint(picture, multiply(cover, np.float32(.92 if place else 1)))
    write(picture, "alass repo", 46, 556, "#ffffff")
    write(picture, "Apps and tweaks for iOS 6", 34, 608, "#a9adb5")
    round_corners(picture)
    for name, place in COVERS.items():
        left = (place + len(COVERS) // 2) * SLICE
        save(picture[:, left:left + SLICE], HERE / "readme" / f"{name}.webp")


def make_packages():
    for number, (name, (_, angle)) in enumerate(ICONS.items()):
        picture = wallpaper(230 * number, PACKAGE_HEIGHT)
        put_icon(picture, name, WIDTH // 2, (PACKAGE_HEIGHT - PACKAGE_ICON) // 2 - 6, PACKAGE_ICON, angle)
        round_corners(picture)
        save(picture, HERE.parent / "packages" / name / "pictures/header.webp")


if __name__ == "__main__":
    for part in sys.argv[1:] or ["main", "packages"]:
        {"main": make_main, "packages": make_packages}[part]()
        print(part, "ok")
