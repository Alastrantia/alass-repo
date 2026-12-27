"""The mixtape cassettes (260 x 166 pt) in six colors, and their reels."""
import numpy as np

from glyphs import polygons, text_mask
from kit import (add_light, circle_distance, clear, coverage, downscale, drop_shadow, gradient, grid,
                 inner_shadow, paint, polar, rounded_rect_distance, save, shift, solid)
from materials import noise, turned

WIDTH, HEIGHT = 520, 332

# The two label colors of each cassette. The last one is for the smart mixtapes.
LABEL_COLORS = [('#d9542b', '#f0a030'), ('#2f6f8f', '#8cc4c8'), ('#3f7d4e', '#c9d36a'),
                ('#7a3e78', '#e58fa8'), ('#b98a1e', '#f3d060'), ('#4a4d52', '#b9bdc2')]


def screw(size, seed=0):
    """Return a small screw head. The seed also turns the slot."""
    radius, _ = polar(size, size, size / 2, size / 2)
    picture = clear(size, size)
    edge = size / 2 - 3
    mask = coverage(radius - edge)
    paint(picture, '#ffffff', shift(mask, 0, 1), .5)
    paint(picture, turned(size, size, size / 2, size / 2, '#b8bcc1', .02, .22, seed, 6), mask)
    paint(picture, '#000000', np.clip(mask - coverage(radius - edge + 1.2), 0, 1), .5)
    x, y = grid(size, size)
    slot_angle = .7 + seed
    distance = np.abs((x - size / 2) * np.sin(slot_angle) - (y - size / 2) * np.cos(slot_angle))
    slot = coverage(distance - size * .045) * coverage(radius - edge * .86)
    paint(picture, '#ffffff', shift(slot, 0, 1), .6)
    return paint(picture, '#2a2c2f', slot)


def reel(size):
    """Return a white reel hub with six teeth."""
    radius, angle = polar(size, size, size / 2, size / 2)
    picture = clear(size, size)
    teeth = ((np.abs(((angle / (2 * np.pi) * 6) % 1) - .5) < .17) * coverage(radius - size * .47)
             * (radius > size * .27))
    ring = coverage(np.abs(radius - size * .455) - size * .035)
    paint(picture, '#f1efe8', np.clip(ring + teeth, 0, 1))
    return picture


def draw():
    """Draw each cassette in two sizes, and the reel that turns in the player."""
    for index, (color_1, color_2) in enumerate(LABEL_COLORS):
        tape = draw_shell()
        draw_label(tape, color_1, color_2)
        window = draw_window(tape)
        draw_screws(tape)
        save(tape, f'tape{index}')
        save(downscale(add_reels(tape, window), 4.0), f'tape{index}-s')
    save(reel(42), 'reel')


def draw_shell():
    """Return the black plastic body with the head opening at the bottom."""
    distance = rounded_rect_distance(WIDTH, HEIGHT, 4, 4, WIDTH - 4, HEIGHT - 8, 18)
    mask = coverage(distance)
    tape = clear(WIDTH, HEIGHT)
    drop_shadow(tape, mask, 3, 2.5, .55)
    plastic = gradient(WIDTH, HEIGHT, [(0, '#3b3c40'), (.5, '#2a2b2e'), (1, '#1c1d1f')])
    add_light(plastic, noise(WIDTH, HEIGHT, .8, .8, np.random.default_rng(2)) * .008)
    paint(tape, plastic, mask)
    inner_shadow(tape, mask, 3, 1, '#ffffff', .3)
    inner_shadow(tape, mask, -3, 2, '#000000', .6)

    opening = polygons(WIDTH, HEIGHT, [[(96, HEIGHT - 8), (112, HEIGHT - 78), (WIDTH - 112, HEIGHT - 78),
                                        (WIDTH - 96, HEIGHT - 8)]])
    paint(tape, gradient(WIDTH, HEIGHT, [(0, '#4b4d51'), (.76, '#424448'), (1, '#2e3033')]), opening)
    inner_shadow(tape, opening, 2, .8, '#ffffff', .25)
    for center_x in (150, 206, WIDTH - 206, WIDTH - 150):  # the holes for the tape transport
        inner = center_x in (206, WIDTH - 206)
        center_y = HEIGHT - 34 - (8 if inner else 0)
        radius = 9 if center_x in (150, WIDTH - 150) else 7
        paint(tape, '#0b0b0c', coverage(circle_distance(WIDTH, HEIGHT, center_x, center_y, radius)))
    return tape


def draw_label(tape, color_1, color_2):
    """Paint the paper label with its lines, color stripes and texts."""
    x, y = grid(WIDTH, HEIGHT)
    label = coverage(rounded_rect_distance(WIDTH, HEIGHT, 30, 24, WIDTH - 30, 236, 12))
    paint(tape, '#000000', shift(label, 0, -1), .5)
    paper = solid(WIDTH, HEIGHT, '#f5efe0')
    add_light(paper, noise(WIDTH, HEIGHT, 1.2, 1.2, np.random.default_rng(3)) * .010)
    paint(tape, paper, label)
    for line_y in (68, 92):  # the lines to write on
        paint(tape, '#9db4c4', label * coverage(np.abs(y - line_y) - .8) * (x > 50) * (x < WIDTH - 50), .9)
    paint(tape, color_1, label * coverage(np.maximum(108 - y, y - 236)))
    paint(tape, color_2, label * coverage(np.maximum(108 - y, y - 122)))
    paint(tape, color_2, label * coverage(np.maximum(206 - y, y - 212)))
    paint(tape, '#ffffff', text_mask(WIDTH, HEIGHT, '60', 30, WIDTH - 58, 184, 1), .95)
    paint(tape, '#ffffff', text_mask(WIDTH, HEIGHT, 'A', 34, 60, 150, 1), .95)


def draw_window(tape):
    """Paint the window with the tape rolls and reel holes. Return the window mask."""
    x, y = grid(WIDTH, HEIGHT)
    window = coverage(rounded_rect_distance(WIDTH, HEIGHT, 118, 126, WIDTH - 118, 200, 36))
    paint(tape, '#ffffff', shift(window, 0, 2), .35)
    paint(tape, gradient(WIDTH, HEIGHT, [(.38, '#141416'), (.6, '#26272a')]), window)
    for center_x, radius in ((178, 58), (WIDTH - 178, 34)):  # a full and an almost empty roll
        roll = coverage(circle_distance(WIDTH, HEIGHT, center_x, 163, radius))
        paint(tape, '#3d2516', roll * window)
        rings = .03 * np.sin(np.hypot(x - center_x, y - 163) * 1.6) * roll * window
        add_light(tape, rings.astype(np.float32))
    for center_x in (178, WIDTH - 178):
        paint(tape, '#e9e6dd', coverage(circle_distance(WIDTH, HEIGHT, center_x, 163, 27)) * window)
        paint(tape, '#0c0c0d', coverage(circle_distance(WIDTH, HEIGHT, center_x, 163, 21)) * window)
    inner_shadow(tape, window, 5, 5, '#000000', .7)
    return window


def draw_screws(tape):
    """Paint the five screws."""
    positions = ((17, 17), (WIDTH - 17, 17), (17, HEIGHT - 22), (WIDTH - 17, HEIGHT - 22),
                 (WIDTH // 2, HEIGHT - 40))
    for seed, (center_x, center_y) in enumerate(positions):
        paint(tape[center_y - 10:center_y + 10, center_x - 10:center_x + 10], screw(20, seed))


def add_reels(tape, window):
    """Return a copy with reels and a reflection, for the small picture that does not move."""
    _, y = grid(WIDTH, HEIGHT)
    full = tape.copy()
    for center_x in (178, WIDTH - 178):
        paint(full[163 - 21:163 + 21, center_x - 21:center_x + 21], reel(42))
    paint(full, '#ffffff', window * coverage(y - 150), .10)
    return full
