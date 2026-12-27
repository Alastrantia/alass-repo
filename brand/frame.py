"""Puts pictures of the screen into a drawn iPhone 4."""
import sys
from functools import lru_cache
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "shared/art"))
from glyphs import glyph, text_mask  # noqa: E402
from kit import (circle_distance, clear, coverage, downscale, gradient, inner_shadow, paint,  # noqa: E402
                 rounded_rect_distance, shift, solid)

# Pixels of a Retina screen. The phone is 58.6 x 115.2 mm and its screen is 49.9 mm wide.
SCREEN = (640, 960)
PHONE = (752, 1480)
LEFT, TOP = 56, 260
CORNER = 113
STEEL = 13  # the width of the steel frame


@lru_cache
def phone():
    """The front of the phone, with a black screen."""
    scale = 2  # draw large, for smooth edges
    width, height = PHONE[0] * scale, PHONE[1] * scale
    outside = rounded_rect_distance(width, height, 0, 0, width, height, CORNER * scale)
    picture = clear(width, height)
    edge = coverage(outside)
    paint(picture, gradient(width, height, [(0, "#e9ebee"), (.5, "#a4a8ae"), (1, "#d5d8dc")]), edge)
    inner_shadow(picture, edge, 3, 1.5, "#ffffff", .9)
    inner_shadow(picture, edge, -3, 2, "#3b3e44", .7)
    glass = coverage(outside + STEEL * scale)
    paint(picture, "#000000", coverage(outside + (STEEL - 3) * scale), .8)
    paint(picture, gradient(width, height, [(0, "#17181b"), (1, "#0b0b0d")]), glass)
    inner_shadow(picture, glass, 2, 1.5, "#6d7178", .6)

    middle = width / 2
    speaker = coverage(rounded_rect_distance(width, height, middle - 104, 256, middle + 104, 276, 10))
    paint(picture, "#54575d", shift(speaker, 0, 2), .6)
    paint(picture, "#26282c", speaker)
    inner_shadow(picture, speaker, 5, 3, "#000000", .9)
    camera = coverage(circle_distance(width, height, middle - 160, 266, 15))
    paint(picture, "#1b2233", camera)
    paint(picture, "#53648c", coverage(circle_distance(width, height, middle - 163, 261, 4)), .8)

    center = (TOP + SCREEN[1]) * scale + (PHONE[1] - TOP - SCREEN[1]) * scale / 2 - 4
    button = coverage(circle_distance(width, height, middle, center, 144))
    paint(picture, gradient(width, height, [(.86, "#060607"), (.98, "#26282c")]), button)
    inner_shadow(picture, button, 6, 5, "#000000", .9)
    paint(picture, "#3f4248", np.clip(shift(button, 0, 2) - button, 0, 1), .8)
    sign = np.abs(rounded_rect_distance(width, height, middle - 44, center - 44, middle + 44, center + 44, 20)) - 3
    paint(picture, "#a9adb4", coverage(sign), .85)
    return to_image(downscale(picture, scale))


def to_image(picture):
    return Image.fromarray((np.clip(picture, 0, 1) * 255 + .5).astype(np.uint8), "RGBA")


@lru_cache
def carrier_and_time():
    """The masks of the left part and of the middle of the status bar."""
    left, middle = np.zeros((40, 226), np.float32), text_mask(180, 40, "9:41", 28, 90, 20.5)
    for bar in range(5):
        height = 6 + 4 * bar
        left = np.maximum(left, coverage(rounded_rect_distance(226, 40, 8 + bar * 9, 30 - height, 14 + bar * 9, 30, 1)))
    left = np.maximum(left, text_mask(226, 40, "alass", 28, 62, 20.5, anchor="lm"))
    return np.maximum(left, shift(np.pad(glyph("wifi", 40, 30), ((0, 0), (0, 186))), 144, 0)), middle


def clean_status_bar(screen):
    """Replace the name of the network and the time. The signs at the right side stay."""
    pixels = np.asarray(screen, np.float32) / 255
    bar = pixels[:40].copy()
    background = np.repeat(bar[:, 232:233], 640, 1)  # this column is always empty
    ink = np.float32([1, 1, 1]) if bar[20, 232].mean() > .2 else np.float32([.75, .75, .75])
    for x, mask in zip((0, 230), carrier_and_time()):
        width = mask.shape[1]
        bar[:, x:x + width] = background[:, :width] * (1 - mask[..., None]) + ink * mask[..., None]
    pixels[:40] = bar
    return Image.fromarray((pixels * 255 + .5).astype(np.uint8))


def in_phone(screen, width, is_landscape=False, has_status_bar=True):
    """Return a picture of the phone, `width` pixels wide, that shows the screen."""
    screen = screen.convert("RGB").resize(SCREEN, Image.LANCZOS)
    if has_status_bar:
        screen = clean_status_bar(screen)
    picture = phone().copy()
    picture.paste(screen, (LEFT, TOP))
    if is_landscape:
        picture = picture.rotate(90, expand=True)
    return shrink(picture, width)


def shrink(picture, width):
    pixels = np.asarray(picture, np.float32) / 255
    return to_image(downscale(pixels, picture.width / width))


def shadow(picture, blur=26, dy=22, opacity=.55, margin=70):
    """Add a soft shadow below an object."""
    size = (picture.width + 2 * margin, picture.height + 2 * margin)
    large = Image.new("RGBA", size)
    large.paste(picture, (margin, margin))
    mask = np.asarray(large.getchannel("A"), np.float32) / 255
    result = solid(*size, "#000000")
    result[..., 3] = gaussian_filter(shift(mask, 0, dy), blur) * opacity
    result = to_image(result)
    result.alpha_composite(large)
    return result
