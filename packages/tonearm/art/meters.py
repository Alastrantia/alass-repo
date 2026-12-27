"""The VU meter page: meter face, needle, glass and the dark metal behind it."""
import numpy as np

from glyphs import text_mask
from kit import (add_light, circle_distance, clear, coverage, gradient, grid, inner_shadow, multiply, paint,
                 rounded_rect_distance, save)
from materials import brushed

# The meter is 300 x 142 pt. All values are pixels.
WIDTH, HEIGHT = 600, 284
PIVOT_X, PIVOT_Y = 300., 332.  # needle pivot, below the meter
RADIUS = 256.
HALF_SWEEP = np.deg2rad(43)
INK = '#2a1a0c'
RED = '#b51d10'


def needle_angle(vu):
    """Return the angle of the needle for a level in VU. The scale goes from -20 to +3 VU."""
    fraction = (10 ** (vu / 20) - .1) / (10 ** (3 / 20) - .1)
    return -HALF_SWEEP + 2 * HALF_SWEEP * fraction


def label(words, size, x, y):
    """Return the mask of one scale label."""
    return text_mask(WIDTH, HEIGHT, words, size, x, y, 1)


def draw():
    """Draw all meter pictures."""
    draw_meter()
    draw_needle()
    draw_glass()
    back = brushed(640, 816, [(0, '#4a4d51'), (.5, '#393b3f'), (1, '#28292c')], .013, 13)
    save(back, 'gunmetal')


def draw_face():
    """Return the lit paper face with its scale."""
    x, y = grid(WIDTH, HEIGHT)
    radius = np.hypot(x - PIVOT_X, y - PIVOT_Y)
    angle = np.arctan2(x - PIVOT_X, PIVOT_Y - y)
    face = gradient(WIDTH, HEIGHT, [(0, '#ffe2a0'), (.55, '#fbd07c'), (1, '#e79a3a')])
    glow = np.exp(-(((x - 300) / 300) ** 2 + ((y - 300) / 220) ** 2))
    add_light(face, np.stack([glow * .10, glow * .09, glow * .05], -1).astype(np.float32))
    vignette = 1 - .30 * np.clip(np.hypot((x - 300) / 330, (y - 160) / 190) - .55, 0, 1)
    multiply(face, vignette.astype(np.float32))

    # The two arcs: thin black up to 0 VU, thick red above.
    zero, full = needle_angle(0), needle_angle(3)
    thin_arc = coverage(np.abs(radius - RADIUS) - 1.3) * ((angle >= -HALF_SWEEP - .004) & (angle <= zero))
    paint(face, INK, thin_arc)
    paint(face, RED, coverage(np.abs(radius - RADIUS - 4) - 5) * ((angle >= zero) & (angle <= full + .004)))
    draw_scale_marks(face, radius, angle)
    paint(face, INK, text_mask(WIDTH, HEIGHT, 'VU', 44, 300, 196, 1))
    paint(face, INK, label('-', 30, 78, 72))
    paint(face, RED, label('+', 30, 528, 72))
    return face


def draw_scale_marks(face, radius, angle):
    """Paint the VU marks outside the arc and the percent marks inside it."""
    x, y = grid(WIDTH, HEIGHT)
    marks = ((-20, '20'), (-10, '10'), (-7, '7'), (-5, '5'), (-3, '3'), (-2, '2'), (-1, '1'),
             (0, '0'), (1, '1'), (2, '2'), (3, '3'))
    for vu, words in marks:
        at = needle_angle(vu)
        color = RED if vu > 0 else INK
        distance = np.abs((x - PIVOT_X) * np.cos(at) + (y - PIVOT_Y) * np.sin(at))
        ring = coverage(np.abs(radius - RADIUS - 11) - 12)
        tick = coverage(distance - 1.5) * ring * (np.abs(angle - at) < .3)
        paint(face, color, tick)
        text_radius = RADIUS + 36
        paint(face, color, label(words, 21, PIVOT_X + text_radius * np.sin(at),
                                 PIVOT_Y - text_radius * np.cos(at)))
    zero = needle_angle(0)
    for percent in range(0, 101, 20):
        at = -HALF_SWEEP + (zero + HALF_SWEEP) * percent / 100
        distance = np.abs((x - PIVOT_X) * np.cos(at) + (y - PIVOT_Y) * np.sin(at))
        tick = coverage(distance - 1) * coverage(np.abs(radius - RADIUS + 9) - 6) * (np.abs(angle - at) < .3)
        paint(face, INK, tick)
        paint(face, INK, label(str(percent), 13, PIVOT_X + (RADIUS - 26) * np.sin(at),
                               PIVOT_Y - (RADIUS - 26) * np.cos(at)), .8)


def draw_meter():
    """Draw the meter: the face in a black frame."""
    face = draw_face()
    mask = coverage(rounded_rect_distance(WIDTH, HEIGHT, 14, 14, WIDTH - 14, HEIGHT - 14, 12))
    meter = clear(WIDTH, HEIGHT)
    frame = coverage(rounded_rect_distance(WIDTH, HEIGHT, 0, 0, WIDTH, HEIGHT, 18))
    paint(meter, gradient(WIDTH, HEIGHT, [(0, '#3a3b3e'), (.06, '#202124'), (1, '#0c0c0d')]), frame)
    inner_shadow(meter, frame, 2, .8, '#ffffff', .25)
    paint(meter, face, mask)
    inner_shadow(meter, mask, 9, 10, '#1a0c00', .75)
    inside = coverage(rounded_rect_distance(WIDTH, HEIGHT, 16, 16, WIDTH - 16, HEIGHT - 16, 11))
    paint(meter, '#000000', np.clip(mask - inside, 0, 1), .8)
    save(meter, 'vu')


def draw_needle():
    """Draw the needle. It is thicker at the pivot."""
    needle = clear(12, 560)
    x, y = grid(12, 560)
    half_width = 1.1 + 1.0 * y / 560
    paint(needle, '#17120e', coverage(np.abs(x - 6) - half_width) * (y < 540))
    save(needle, 'needle')


def draw_glass():
    """Draw the glass over the meter: the black hub of the needle and a reflection."""
    glass = clear(WIDTH, HEIGHT)
    x, y = grid(WIDTH, HEIGHT)
    window = coverage(rounded_rect_distance(WIDTH, HEIGHT, 16, 16, WIDTH - 16, HEIGHT - 16, 11))
    outer = coverage(circle_distance(WIDTH, HEIGHT, 300, 356, 116))
    hub = gradient(WIDTH, HEIGHT, [(0, '#2b2c2f'), (.7, '#2b2c2f'), (1, '#0f0f10')])
    paint(glass, hub, outer * window)
    inner = coverage(circle_distance(WIDTH, HEIGHT, 300, 356, 114))
    paint(glass, '#ffffff', np.clip(outer - inner, 0, 1) * window, .3)
    paint(glass, '#cfd2d6', coverage(circle_distance(WIDTH, HEIGHT, 300, 262, 7)))  # adjust screw
    paint(glass, '#3a3c40', coverage(rounded_rect_distance(WIDTH, HEIGHT, 294, 261, 306, 263, .5)))
    reflection = coverage((y - (30 + 120 * (1 - x / WIDTH) ** 1.4)) * 1.0)
    paint(glass, gradient(WIDTH, HEIGHT, [(0, '#ffffff'), (.6, '#ffffff')]), reflection * window, .17)
    inner_shadow(glass, window, 2, 1, '#ffffff', .25)
    save(glass, 'vu-glass')
