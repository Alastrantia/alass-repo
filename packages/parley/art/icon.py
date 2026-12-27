"""The app icon: a speech bubble of paper, sewn on terracotta leather."""
import numpy as np
from scipy.ndimage import gaussian_filter

from scipy.spatial import cKDTree

from glyphs import polygons
from kit import (add_light, coverage, downscale, gradient, grid, inner_shadow, multiply, paint,
                 rounded_rect_distance, save_icon, shift)
from leather import leather
from paper import paper

N = 1024


BODY = (150, 208, 874, 742)  # left, top, right, bottom
RADIUS = 200
TAIL = ((262, 640), (272, 800), (196, 872), (440, 868), (512, 725), (520, 690))  # two curves


def body(inset=0):
    """The distance to the bubble without its tail."""
    left, top, right, bottom = BODY
    return rounded_rect_distance(N, N, left + inset, top + inset, right - inset, bottom - inset, RADIUS - inset)


def curve(start, middle, end):
    """Points of a quadratic curve."""
    t = np.linspace(0, 1, 40)[:, None]
    start, middle, end = np.float32([start, middle, end])
    return (1 - t) ** 2 * start + 2 * t * (1 - t) * middle + t ** 2 * end


def tail():
    """A short tail that points to the lower left."""
    left, right = curve(*TAIL[:3]), curve(*TAIL[2:5])
    points = [*left, *right, TAIL[5]]
    return polygons(N, N, [[tuple(map(float, point)) for point in points]])


def seam(target, inset, length=44, gap=25, thickness=13):
    """Sew along the edge of the bubble, `inset` pixels from it."""
    distance = body(inset)
    x, y = grid(N, N)
    line = np.abs(distance) < .75
    # Put the points of the line in order and measure the way along it. Then all stitches have one size.
    order = np.argsort(np.arctan2(y[line] - N / 2, x[line] - N / 2))
    points = np.stack([x[line], y[line]], 1)[order]
    steps = np.hypot(*np.diff(points, axis=0).T)
    along = np.concatenate([[0], np.cumsum(steps)])
    period = along[-1] / round(along[-1] / ((length + gap) * steps.sum() / perimeter(inset)))
    near = np.abs(distance) < 40
    across, nearest = cKDTree(points).query(np.stack([x[near], y[near]], 1))
    scale = perimeter(inset) / along[-1]  # `along` is too long, because the points are not on one line
    position = (along[nearest] % period - period / 2) * scale
    ends = np.maximum(np.abs(position) - (length - thickness) / 2, 0)
    thread = np.zeros((N, N), np.float32)
    thread[near] = coverage(np.hypot(ends, across) - thickness / 2)
    multiply(target, (1 - .16 * np.exp(-(distance / 13) ** 2)).astype(np.float32))
    paint(target, '#5a2a12', gaussian_filter(shift(thread, 0, 5), 4), .55)
    return paint(target, gradient(N, N, [(0, '#d97a52'), (1, '#b9552f')]), thread)


def perimeter(inset):
    left, top, right, bottom = BODY
    radius = RADIUS - inset
    straight = (right - left - 2 * inset - 2 * radius) + (bottom - top - 2 * inset - 2 * radius)
    return 2 * straight + 2 * np.pi * radius


def draw():
    picture = leather(N, N, size=24, base='#c4653f', amount=.085, seed=4)
    y, x = np.mgrid[0:N, 0:N].astype(np.float32) / N
    add_light(picture, (.13 - .24 * y).astype(np.float32))
    multiply(picture, (1 - .30 * np.clip(np.hypot(x - .5, y - .45) - .38, 0, 1) * 1.6).astype(np.float32))

    mask = np.maximum(coverage(body()), tail())
    paint(picture, '#2a0d04', gaussian_filter(shift(mask, 0, 26), 24), .62)
    paint(picture, '#2a0d04', gaussian_filter(shift(mask, 0, 8), 5), .45)
    sheet = paper(N, N, '#fbf5e8', amount=.008)
    add_light(sheet, (.02 - .075 * y).astype(np.float32))
    paint(picture, sheet, mask)
    inner_shadow(picture, mask, 7, 2, '#ffffff', .95)
    inner_shadow(picture, mask, -6, 5, '#a98660', .55)
    seam(picture, 46)

    # Three lines of writing
    for row, (start, end) in enumerate(((320, 704), (320, 650), (320, 540))):
        line = coverage(rounded_rect_distance(N, N, start, 378 + row * 80, end, 408 + row * 80, 14))
        paint(picture, '#ffffff', shift(line, 0, 4), .9)
        paint(picture, gradient(N, N, [(0, '#7a4a32'), (1, '#5a3220')]), line)
        inner_shadow(picture, line, 5, 3, '#2a0d04', .5)
    save_icon(downscale(picture, 2))
