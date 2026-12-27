"""Draws the icon of Linen and the icons of the tweaks. For the apps, it uses the pictures from packages/*/art.

Usage: icons.py [linen] [airpods] [airplayfix] [wpa3fix] [apps]
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, zoom

ROOT = Path(__file__).resolve().parent.parent
sys.path[:0] = [str(ROOT / "shared/art"), str(ROOT / "packages/airpods/art")]

import products  # noqa: E402
from glyphs import glyph, polygons  # noqa: E402
from kit import (add_light, circle_distance, clear, coverage, gradient, grid, inner_shadow, multiply,  # noqa: E402
                 paint, rounded_rect_distance, shift, solid)
from materials import brushed, linen, turned  # noqa: E402

N = 1024
CORNER = .175 * N


def save(picture, path):
    """Make the round corners of iOS 6 and write the icon."""
    picture = picture.copy()
    picture[..., 3] = coverage(rounded_rect_distance(N, N, 0, 0, N, N, CORNER))
    image = Image.fromarray((np.clip(picture, 0, 1) * 255 + .5).astype(np.uint8), "RGBA")
    image.resize((512, 512), Image.LANCZOS).save(ROOT / path, optimize=True)


def light_from_above(picture, amount=.14, vignette=.45):
    """Make the top brighter and the corners darker."""
    y, x = np.mgrid[0:N, 0:N].astype(np.float32) / N
    add_light(picture, (amount * (1 - 1.7 * y)).astype(np.float32))
    distance = np.hypot(x - .5, y - .42)
    return multiply(picture, (1 - vignette * np.clip(distance - .3, 0, 1)).astype(np.float32))


def bevel(picture):
    """The thin bright edge that icons of iOS 6 have."""
    mask = coverage(rounded_rect_distance(N, N, 0, 0, N, N, CORNER))
    inner_shadow(picture, mask, 5, 1.5, "#ffffff", .45)
    return inner_shadow(picture, mask, -5, 3, "#000000", .35)


def cloth(color, amount):
    """Linen with threads that you can see at icon size."""
    small = linen(N // 2, color, amount=amount)
    large = np.stack([zoom(small[..., i], 2, order=1) for i in range(4)], -1)
    large[..., 3] = 1
    return large.astype(np.float32)


# ---- Linen: the sign of the home button, sewn on the dark cloth of iOS 6 ----

def satin(picture, distance, across, along, width):
    """Sew a wide seam: threads side by side, each one with its own light."""
    mask = coverage(distance)
    paint(picture, "#000000", gaussian_filter(shift(mask, 0, 16), 13), .6)
    paint(picture, "#000000", gaussian_filter(shift(mask, 0, 4), 3), .5)
    thread = .5 + .5 * np.cos(2 * np.pi * along / 11)
    height = np.sqrt(np.clip(1 - (across / (width / 2)) ** 2, 0, 1))  # the seam is thick in the middle
    seam = solid(N, N, "#f1ede2")
    multiply(seam, (.62 + .27 * height + .11 * thread * height).astype(np.float32))
    paint(picture, seam, mask)
    inner_shadow(picture, mask, 5, 2, "#ffffff", .5)
    return inner_shadow(picture, mask, -6, 4, "#5c5340", .5)


def draw_linen():
    picture = light_from_above(cloth("#4a4f59", .085), .13, .7)
    half, radius, width = 210, 92, 62
    ring = rounded_rect_distance(N, N, N / 2 - half, N / 2 - half, N / 2 + half, N / 2 + half, radius)
    x, y = grid(N, N)
    x, y = x - N / 2, y - N / 2
    # The threads lie across the seam. `along` counts them: straight on the sides, in a fan at the corners.
    corner = half - radius
    in_corner = (np.abs(x) > corner) & (np.abs(y) > corner)
    angle = np.arctan2(np.abs(y) - corner, np.abs(x) - corner)
    along = np.where(in_corner, corner + angle * radius, np.where(np.abs(x) > np.abs(y), np.abs(y), np.abs(x)))
    satin(picture, np.abs(ring) - width / 2, ring, along + ring * .35, width)

    # A line of small stitches along the edge of the cloth
    inset, length, gap, thickness = 78, 40, 26, 11
    edge = rounded_rect_distance(N, N, inset, inset, N - inset, N - inset, CORNER - inset / 2)
    straight = N / 2 - inset - (CORNER - inset / 2)
    in_corner = (np.abs(x) > straight) & (np.abs(y) > straight)
    side = np.where(np.abs(x) > np.abs(y), y, x)
    turn = np.arctan2(np.abs(y) - straight, np.abs(x) - straight)
    fan = CORNER - inset / 2
    count = round(2 * straight / (length + gap))
    period = 2 * straight / count
    part = fan * np.pi / 2 / 3  # three stitches at each corner
    position = np.where(in_corner, np.abs(turn * fan % part - part / 2),
                        np.abs((side + straight) % period - period / 2))
    ends = np.maximum(position - (length - thickness) / 2, 0)
    stitches = coverage(np.hypot(ends, edge) - thickness / 2)
    multiply(picture, (1 - .22 * np.exp(-(edge / 12) ** 2)).astype(np.float32))
    paint(picture, "#000000", gaussian_filter(shift(stitches, 0, 5), 3), .6)
    paint(picture, gradient(N, N, [(0, "#c9ccd2"), (1, "#9a9ea7")]), stitches)
    save(bevel(picture), "brand/linen.png")


# ---- the tweaks ----

def draw_airpods():
    """Two earbuds on the blue of iOS 6."""
    picture = gradient(N, N, [(0, "#7fb4e6"), (.5, "#3f7fc4"), (1, "#1d4f93")])
    y, x = np.mgrid[0:N, 0:N].astype(np.float32) / N
    add_light(picture, (.22 * np.exp(-((x - .5) ** 2 + (y - .40) ** 2) / .07)).astype(np.float32))
    height = 640
    for side, center in (("l", 296), ("r", 728)):
        bud = products.draw_bud("pro", side, height)
        layer = Image.new("RGBA", (N, N))
        layer.paste(bud, (round(center - bud.width / 2), (N - bud.height) // 2 + 4))
        bud = np.asarray(layer, np.float32) / 255
        paint(picture, "#06224a", gaussian_filter(shift(bud[..., 3], 0, 30), 24), .55)
        paint(picture, "#06224a", gaussian_filter(shift(bud[..., 3], 0, 8), 6), .35)
        paint(picture, bud)
    save(bevel(picture), "packages/airpods/icon.png")


def draw_airplayfix():
    """The sign of AirPlay as a lamp behind black glass."""
    picture = gradient(N, N, [(0, "#3c4047"), (.5, "#1d1f24"), (1, "#0c0d10")])
    screen = np.maximum(rounded_rect_distance(N, N, 190, 236, 834, 690, 46), -rounded_rect_distance(
        N, N, 252, 298, 772, 628, 16))
    screen = coverage(screen) * (1 - polygons(N, N, [[(512, 480), (826, 834), (198, 834)]]))
    sign = np.maximum(screen, polygons(N, N, [[(512, 560), (728, 806), (296, 806)]], 12))
    for blur, opacity in ((90, .75), (34, .6), (12, .5)):
        glow = gaussian_filter(sign, blur)
        paint(picture, "#2f9bff", np.clip(glow * 1.25, 0, 1), opacity)
    paint(picture, gradient(N, N, [(.2, "#e2f4ff"), (.55, "#9fd6ff"), (.85, "#5fb4ff")]), sign)
    inner_shadow(picture, sign, -4, 5, "#1470d8", .8)
    x, y = grid(N, N)
    gloss = coverage(circle_distance(N, N, N / 2, -760, 1230)) * np.clip(1 - y / 640, 0, 1)
    paint(picture, "#ffffff", gloss.astype(np.float32), .17)
    save(bevel(picture), "packages/airplayfix/icon.png")


def draw_wpa3fix():
    """A brass padlock with the sign of Wi-Fi."""
    picture = light_from_above(cloth("#41688f", .07), .15, .7)

    # The shackle: a round steel bar
    x, y = grid(N, N)
    center_y, radius, bar = 372, 168, 38
    bend = np.where(y < center_y, np.hypot(x - N / 2, y - center_y), np.abs(x - N / 2)) - radius
    shackle = coverage(np.maximum(np.abs(bend) - bar, y - 560))
    paint(picture, "#04121f", gaussian_filter(shift(shackle, 0, 20), 16), .6)
    steel = solid(N, N, "#d3d8de")
    u = np.clip(bend / bar, -1, 1)
    shade = .42 + .66 * np.exp(-((u + .25) / .38) ** 2) + .22 * np.exp(-((u - .85) / .18) ** 2)
    paint(picture, multiply(steel, shade.astype(np.float32)), shackle)

    # The body
    body = coverage(rounded_rect_distance(N, N, 226, 452, 798, 868, 60))
    paint(picture, "#04121f", gaussian_filter(shift(body, 0, 28), 24), .7)
    brass = brushed(N, N, [(.42, "#f6dc8e"), (.62, "#d9ae4b"), (.86, "#a87822")], .035, 4, 120)
    paint(picture, brass, body)
    inner_shadow(picture, body, 7, 2.5, "#fff6d2", .9)
    inner_shadow(picture, body, -8, 5, "#5a3a06", .6)

    fan = shift(glyph("wifi", N, 330), 0, 146)
    paint(picture, "#fff2c0", shift(fan, 0, 5), .8)
    paint(picture, gradient(N, N, [(.5, "#4d3206"), (.8, "#7a5210")]), fan)
    inner_shadow(picture, fan, 6, 4, "#1c1100", .7)
    save(bevel(picture), "packages/wpa3fix/icon.png")


def copy_app_icons():
    for name in ("tonearm", "parley"):
        with Image.open(ROOT / "packages" / name / "res/iTunesArtwork") as artwork:
            large = artwork.convert("RGBA").resize((N, N), Image.LANCZOS)
        save(np.asarray(large, np.float32) / 255, f"packages/{name}/icon.png")


ICONS = {"linen": draw_linen, "airpods": draw_airpods, "airplayfix": draw_airplayfix, "wpa3fix": draw_wpa3fix,
         "apps": copy_app_icons}

if __name__ == "__main__":
    for name in sys.argv[1:] or ICONS:
        ICONS[name]()
