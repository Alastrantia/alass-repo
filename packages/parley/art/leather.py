"""The leather cover of the notebook: the bars and their buttons."""
import numpy as np
from scipy.ndimage import gaussian_filter
from scipy.spatial import cKDTree

from glyphs import polygons
from kit import (add_light, clear, coverage, gradient, grid, inner_shadow, multiply, paint, rounded_rect_distance,
                 save, shift, solid)

LEATHER = '#b9603f'  # terracotta
THREAD = [(0, '#ffe9d2'), (1, '#e0b38f')]


def grain(width, height, size, seed=11):
    """Return the light on leather: small bumps with creases between them, about -1 to 1."""
    rng = np.random.default_rng(seed)
    count = int(width * height / size ** 2)
    points = rng.uniform((-size, -size), (width + size, height + size), (count, 2))
    x, y = grid(width, height)
    # The bumps have irregular shapes, so bend the grid a little.
    x = x + gaussian_filter(rng.standard_normal(x.shape), size * .5) * size * 1.4
    y = y + gaussian_filter(rng.standard_normal(y.shape), size * .5) * size * 1.4
    near, _ = cKDTree(points).query(np.stack([x.ravel(), y.ravel()], 1), k=2)
    crease = (near[:, 1] - near[:, 0]).reshape(height, width) / size
    # Round bumps: the creases are narrow and soft, and the top of a bump is flat.
    surface = gaussian_filter(1 - np.exp(-(crease * 3.2) ** 2), size * .09)
    slope = np.gradient(surface, axis=0) * size / 9  # the light comes from above
    fine = gaussian_filter(rng.standard_normal(surface.shape), .8)
    pores = gaussian_filter(rng.standard_normal(surface.shape), size * .22)
    return (slope * 1.9 + (surface - surface.mean()) * .5 + fine * .10 + pores * .35).astype(np.float32)


def leather(width, height, size=7.5, base=LEATHER, amount=.085, seed=11):
    """Return a flat piece of leather."""
    rng = np.random.default_rng(seed)
    picture = add_light(solid(width, height, base), grain(width, height, size, seed) * amount)
    broad = gaussian_filter(rng.standard_normal((height, width)), 40)
    return multiply(picture, (1 + broad / broad.std() * .018).astype(np.float32))


def stitches(target, y, length=17, gap=9, thickness=4.2):
    """Sew a horizontal seam at the height y: a groove with a thread in it."""
    height, width = target.shape[:2]
    x, rows = grid(width, height)
    groove = np.exp(-((rows - y) / 4.5) ** 2)
    multiply(target, 1 - .20 * groove)
    period = length + gap
    # Full periods only, so that the picture can repeat.
    period = width / round(width / period)
    position = np.abs((x % period) - period / 2) - (length - thickness) / 2
    slant = (x % period - period / 2) * -.05
    distance = np.hypot(np.maximum(position, 0), rows - y - slant) - thickness / 2
    thread = coverage(distance)
    paint(target, '#4a1c0c', gaussian_filter(shift(thread, 0, 2), 1.3), .75)
    fill = gradient(width, height, [(0, '#ffffff'), (1, '#ffffff')])
    for channel in range(3):
        from_y, to_y = y - thickness / 2, y + thickness / 2
        colors = np.array([[int(code[i:i + 2], 16) / 255 for i in (1, 3, 5)] for _, code in THREAD])
        fill[..., channel] = np.interp(rows, [from_y, to_y], colors[:, channel])
    twist = np.sin((x + rows * 1.6) * 1.5) * .05
    paint(target, add_light(fill, twist.astype(np.float32)), thread)
    return target


def draw_bars():
    """The navigation bar at the top and the bar for the text at the bottom."""
    bar = leather(640, 88)
    light = np.interp(np.arange(88), [0, 3, 30, 88], [.16, .06, .02, -.075]).astype(np.float32)
    add_light(bar, np.repeat(light[:, None], 640, 1))
    bar[0, :, :3] = np.clip(bar[0, :, :3] + .14, 0, 1)
    stitches(bar, 80.5)
    bar[-1, :, :3] *= .55
    save(bar, 'bar')

    # The field for the text grows, so this picture has the largest height that the bar can have.
    # Leather with a grain cannot stretch or repeat: people see that immediately.
    bottom = leather(640, 380, seed=12)
    light = np.interp(np.arange(380), [0, 4, 24, 380], [.10, .05, .0, .0]).astype(np.float32)
    add_light(bottom, np.repeat(light[:, None], 640, 1))
    bottom[0, :, :3] *= .5
    bottom[1, :, :3] = np.clip(bottom[1, :, :3] + .16, 0, 1)
    save(bottom, 'bar-bottom')

    shadow = clear(4, 12)
    shadow[..., 3] = (.34 * (1 - np.arange(12) / 12) ** 2)[:, None]
    save(shadow, 'bar-shadow')
    save(shadow[::-1], 'bar-shadow-up')


def pressed_into_leather(mask, down):
    """Return a button: a dark, transparent area with a light lower edge. The leather shines through."""
    height, width = mask.shape
    picture = clear(width, height)
    paint(picture, '#ffd9bd', shift(mask, 0, 2), .42)
    fill = gradient(width, height, [(0, '#8a3d22'), (.5, '#76301a'), (1, '#682814')])
    # Cut the area out of the light edge first, or the button is brighter than it must be.
    picture[..., 3] *= 1 - mask
    paint(picture, fill, mask, .92 if down else .66)
    if down:
        multiply(picture, np.float32([[.72]]))
        inner_shadow(picture, mask, 4, 3, '#000000', .55)
    else:
        inner_shadow(picture, mask, 2, 1.2, '#2a0d04', .55)
    rim = np.clip(mask - shift_in(mask), 0, 1)
    return paint(picture, '#4d1c0c', rim, .75)


def shift_in(mask):
    """Make a mask smaller by one pixel on each side."""
    smaller = mask
    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        smaller = np.minimum(smaller, shift(mask, dx, dy))
    return smaller


def draw_buttons():
    """The buttons in the navigation bar, 30 points high. The last row is for the light edge."""
    width, height = 40, 62
    plain = coverage(rounded_rect_distance(width, height, 1, 1, width - 1, height - 3, 9))
    back = polygons(64, height, [[(27, 1), (63, 1), (63, height - 3), (27, height - 3), (2, (height - 2) / 2)]], 1.6)
    corners = coverage(rounded_rect_distance(64, height, -20, 1, 63, height - 3, 9))
    back = np.minimum(back, corners)
    for name, mask in (('button', plain), ('back', back)):
        save(pressed_into_leather(mask, False), name)
        save(pressed_into_leather(mask, True), name + '-down')


def draw():
    draw_bars()
    draw_buttons()
