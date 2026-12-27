"""The four noise modes: their symbols, and the buttons that show them."""
import math

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

from battery import gradient

MODES = ("off", "trans", "adapt", "anc")
SCALE = 8
DARK = [(0, (52, 52, 54)), (1, (8, 8, 9))]
BLUE = [(0, (110, 205, 255)), (.5, (20, 140, 250)), (1, (0, 96, 226))]
LIGHT = [(0, (255, 255, 255)), (1, (214, 214, 218))]
LIGHT_BLUE = [(0, (150, 215, 255)), (1, (60, 165, 255))]
SLATE = [(0, (92, 104, 128)), (1, (70, 82, 106))]


# ---- symbols: a listener, and what happens with the sound around them ----

def symbol(mode, size):
    """The shape of a symbol as a transparency mask, `size` pixels high."""
    big = size * SCALE
    mask = Image.new("L", (big, big))
    draw = ImageDraw.Draw(mask)

    def circle(x, y, radius, strength=255):
        draw.ellipse([(x - radius) * big, (y - radius) * big, (x + radius) * big, (y + radius) * big], fill=strength)

    middle = .40 if mode == "adapt" else .5  # the sparks need room at the right
    head, ring, first, last = (middle, .44), .365, 150, 390  # the ring is open below; angles in degrees
    if mode in ("off", "anc"):  # closed: no sound comes in. Off: the ring is only weak.
        box = [(head[0] - ring) * big, (head[1] - ring) * big, (head[0] + ring) * big, (head[1] + ring) * big]
        strength = 255 if mode == "anc" else 80
        draw.arc(box, first, last, fill=strength, width=round(.068 * big))
        for angle in (first, last):
            x, y = (head[k] + (ring - .034) * f(math.radians(angle)) for k, f in enumerate((math.cos, math.sin)))
            circle(x, y, .034, strength)
    elif mode == "trans":  # with gaps: the sound comes in
        for index in range(11):
            angle = math.radians(first + (last - first) * index / 10)
            circle(head[0] + (ring - .034) * math.cos(angle), head[1] + (ring - .034) * math.sin(angle), .041)
    else:  # it changes by itself
        for x, y, radius in ((.82, .27, .19), (.63, .075, .085)):
            _spark(draw, x * big, y * big, radius * big)
    circle(*head, .175)
    draw.ellipse([(middle - .33) * big, .70 * big, (middle + .33) * big, 1.32 * big], fill=255)
    draw.rectangle([0, .985 * big, big, big], fill=0)
    return mask.resize((size, size), Image.LANCZOS)


def _spark(draw, x, y, radius):
    """A star with four points and curved sides."""
    corners = []
    for step in range(120):
        angle = 2 * math.pi * step / 120
        distance = radius / (abs(math.cos(angle)) ** .55 + abs(math.sin(angle)) ** .55) ** (1 / .55)
        corners.append((x + distance * math.cos(angle), y + distance * math.sin(angle)))
    draw.polygon(corners, fill=255)


# ---- how a symbol looks on its button ----

def _centered(mask, size):
    result = Image.new("L", size)
    result.paste(mask, ((size[0] - mask.width) // 2, (size[1] - mask.height) // 2))
    return result


def _moved(mask, distance):
    result = Image.new("L", mask.size)
    result.paste(mask, (0, distance))
    return result


def _filled(mask, stops):
    rows = np.linspace(0, 1, mask.height)[:, None] * np.ones((1, mask.width))
    picture = Image.fromarray(gradient(stops, rows).astype(np.uint8), "RGB").convert("RGBA")
    picture.putalpha(mask)
    return picture


def _flat(mask, color, strength=1.0):
    picture = Image.new("RGBA", mask.size, color + (0,))
    picture.putalpha(mask.point(lambda a: min(255, int(a * strength))))
    return picture


def _silver_disc(is_pressed):
    """A round button like the play button of the app switcher in iOS 6."""
    size, middle, radius = 94, (46.5, 41.5), 41
    rows, columns = np.mgrid[0:size * SCALE, 0:size * SCALE] / SCALE
    x, y = columns - middle[0], rows - middle[1]
    distance, depth = np.hypot(x, y), (y + radius) / (2 * radius)
    is_gloss = y + x * .62 < 0
    value = np.where(is_gloss, np.interp(depth, [0, .8], [252, 226]), np.interp(depth, [0, 1], [236, 162]))
    value = np.where(distance > radius - 1.6, np.interp(depth, [0, 1], [255, 150]), value)
    value *= .58 if is_pressed else 1
    alpha = np.clip((radius - distance) * SCALE + .5, 0, 1) * 255
    disc = Image.fromarray(np.dstack([value, value, value, alpha]).clip(0, 255).astype(np.uint8), "RGBA")
    disc = disc.resize((size, size), Image.LANCZOS)
    shadow = _moved(disc.getchannel("A"), 3).filter(ImageFilter.GaussianBlur(3))
    result = _flat(shadow, (0, 0, 0), .75)
    result.alpha_composite(disc)
    return result


def round_button(mode, is_on, is_pressed):
    result = _silver_disc(is_pressed)
    mask = Image.new("L", result.size)
    mask.paste(_centered(symbol(mode, 48), (94, 84)))
    result.alpha_composite(_flat(_moved(mask, 2), (255, 255, 255), .35 if is_pressed else .9))
    if is_on:
        result.alpha_composite(_flat(mask.filter(ImageFilter.GaussianBlur(4)), (40, 150, 255), .8))
    result.alpha_composite(_filled(mask, BLUE if is_on else DARK))
    return result


def segment(mode, is_on):
    """For the control in the popup."""
    mask = _centered(symbol(mode, 36), (44, 44))
    result = _flat(_moved(mask, -2), (0, 0, 0), .8)
    result.alpha_composite(_filled(mask, LIGHT_BLUE if is_on else LIGHT))
    return result


def list_picture(mode, is_on):
    """For the page in Settings."""
    mask = _centered(symbol(mode, 44), (52, 52))
    result = _flat(_moved(mask, -2), (0, 0, 0), .35) if is_on else _flat(_moved(mask, 2), (255, 255, 255), .9)
    result.alpha_composite(_filled(mask, LIGHT if is_on else SLATE))
    return result


def large(mode):
    """For the message in the middle of the screen."""
    return _flat(_centered(symbol(mode, 150), (180, 170)), (255, 255, 255))
