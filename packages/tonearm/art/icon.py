"""The app icon: a record so near that it fills the picture, and the tonearm that names the app."""
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, gaussian_filter1d

from kit import (add_light, coverage, drop_shadow, gradient, grid, lobes, multiply, paint, polar,
                 rounded_rect_distance, save_icon, shift, solid)
from materials import brushed, turned

SIZE = 912  # draw large, then make each icon size from this
LIGHT = (-2.25, .9)  # the two directions of the light


def draw():
    """Draw the icon and write all its sizes to res/."""
    n = SIZE
    icon = brushed(n, n, [(0, '#fbfbfc'), (.5, '#dfe1e4'), (1, '#b9bdc2')], .022, 2, 140)
    draw_record(icon)
    draw_arm(icon)
    draw_edge(icon)
    save_icon(icon)


def draw_record(icon):
    """Paint the record: black, two fans of light, three gaps between songs, a bright rim, the label."""
    n = SIZE
    center = (.325 * n, .675 * n)
    edge = .69 * n
    radius, angle = polar(n, n, *center)
    mask = coverage(radius - edge)
    paint(icon, '#000000', gaussian_filter(shift(mask, 6, 16), 18), .75)
    paint(icon, '#8d9197', coverage(radius - edge - 8))
    paint(icon, '#0b0b0d', mask)

    grooves = gaussian_filter1d(np.random.default_rng(4).standard_normal(4000), 3.4)
    grooves /= grooves.std()
    fine = np.interp(radius, np.arange(4000) * .5, grooves)
    fans = (lobes(angle, LIGHT, 24) * .60 + lobes(angle, LIGHT, 6) * .20
            + lobes(angle, (LIGHT[0] + 1.5, LIGHT[1] + 1.5), 14) * .06)
    bluish = np.stack([fans * (1 + .13 * fine) * mask * channel for channel in (.92, .95, 1.)], -1)
    add_light(icon, bluish.astype(np.float32))
    add_light(icon, (fine * .008 * mask).astype(np.float32))
    for gap in (.81, .66, .51):
        distance = (radius - gap * edge) / (edge * .0075)
        multiply(icon, (1 - .72 * np.exp(-distance ** 2) * mask).astype(np.float32))
        shine = .10 * np.exp(-(distance - 1.6) ** 2) * mask * (1 + 4 * fans)
        add_light(icon, shine.astype(np.float32))
    rim = .35 * np.exp(-((radius - edge * .985) / (edge * .008)) ** 2) * mask * (.25 + fans * 1.6)
    add_light(icon, rim.astype(np.float32))
    draw_label(icon, center, radius, angle)


def draw_label(icon, center, radius, angle):
    """Paint the amber label and the spindle."""
    n = SIZE
    label_radius = .222 * n
    mask = coverage(radius - label_radius)
    paint(icon, '#000000', coverage(radius - label_radius - 8), .8)
    stops = [((center[1] - label_radius) / n, '#ffc765'), ((center[1] + label_radius) / n, '#ee8200')]
    paint(icon, gradient(n, n, stops), mask)
    add_light(icon, (lobes(angle, LIGHT, 5) * .13 * mask).astype(np.float32))
    paint(icon, '#a34f00', coverage(np.abs(radius - label_radius * .86) - 2.5), .5)
    paint(icon, '#ffffff', np.clip(mask - coverage(radius - label_radius + 3.5), 0, 1), .35)
    spindle = .026 * n
    drop_shadow(icon, coverage(radius - spindle), 9, 8, .6)
    paint(icon, turned(n, n, *center, '#c3c7cc', 0, .30, 3, 6), coverage(radius - spindle))


def arm_tube(pivot):
    """Return the arm as a round tube, seen from above."""
    n = SIZE
    x, y = grid(n, n)
    t = np.linspace(0, 1, 50)[:, None]
    path = ((1 - t) ** 3 * pivot + 3 * (1 - t) ** 2 * t * np.array((.86 * n, .40 * n))
            + 3 * (1 - t) * t ** 2 * np.array((.83 * n, .50 * n)) + t ** 3 * np.array((.70 * n, .665 * n)))
    nearest = np.full((n, n), 1e9, np.float32)
    side = np.zeros((n, n), np.float32)
    thickness = .031 * n
    for start, end in zip(path[:-1], path[1:]):
        step = end - start
        length = np.hypot(*step)
        along = np.clip(((x - start[0]) * step[0] + (y - start[1]) * step[1]) / length ** 2, 0, 1)
        offset_x = x - start[0] - along * step[0]
        offset_y = y - start[1] - along * step[1]
        distance = np.hypot(offset_x, offset_y)
        closer = distance < nearest
        side = np.where(closer, (step[0] * offset_y - step[1] * offset_x) / length, side)
        nearest = np.where(closer, distance, nearest)
    u = np.clip(side / thickness, -1, 1)
    shade = (.40 + .72 * np.exp(-((u - .25) / .30) ** 2) + .22 * np.exp(-((u + .78) / .18) ** 2)
             - .18 * (np.abs(u) > .86))
    arm = solid(n, n, '#dfe2e6')
    multiply(arm, shade.astype(np.float32))
    arm[..., 3] = coverage(nearest - thickness)
    return arm


def draw_headshell(arm):
    """Paint the head of the arm with its amber cartridge."""
    n = SIZE
    x, y = grid(n, n)
    turn = np.deg2rad(128)
    length, half_width = .25 * n, .066 * n
    along = (x - .705 * n) * np.cos(turn) + (y - .652 * n) * np.sin(turn)
    across = -(x - .705 * n) * np.sin(turn) + (y - .652 * n) * np.cos(turn)
    widths = half_width * (.70 + .30 * np.clip(along / (length * .35), 0, 1))
    # The signed distance of a tapered rectangle with round corners.
    qx = np.abs(across) - widths + length * .06
    qy = np.abs(along - length / 2) - length / 2 + length * .06
    mask = coverage(np.hypot(np.maximum(qx, 0), np.maximum(qy, 0))
                    + np.minimum(np.maximum(qx, qy), 0) - length * .06)
    finger_lift = coverage(np.maximum(np.abs(along - length * .60) - length * .038,
                                      np.maximum(across, -across - half_width * 2.1)))
    paint(arm, '#d9dce0', finger_lift)
    head = solid(n, n, '#1c1d20')
    shine = (.42 * np.exp(-((across - widths * .45) / (half_width * .20)) ** 2)
             + .10 * np.exp(-((across + widths * .75) / (half_width * .10)) ** 2))
    add_light(head, shine.astype(np.float32))
    head[..., 3] = mask
    paint(arm, head)
    paint(arm, '#ffffff', np.clip(mask - shift(mask, 2, 3), 0, 1), .35)
    for at in (.28, .50):  # two screws
        distance = np.hypot(across, along - length * at)
        paint(arm, '#000000', coverage(distance - half_width * .27), .6)
        paint(arm, '#c8ccd1', coverage(distance - half_width * .21))
    cartridge = coverage(np.maximum(np.abs(across) - widths * .66,
                                    np.abs(along - length * .82) - length * .095))
    paint(arm, gradient(n, n, [(.7, '#ffc14f'), (.9, '#f08600')]), cartridge)
    paint(arm, '#ffffff', np.clip(cartridge - shift(cartridge, 2, 3), 0, 1), .5)


def draw_arm(icon):
    """Paint the arm: the pivot under it, the tube with its head, and the cap on top."""
    n = SIZE
    pivot = np.array((.835 * n, .165 * n))
    arm = arm_tube(pivot)
    draw_headshell(arm)
    radius, _ = polar(n, n, *pivot)

    def ring(ring_radius, base, shadow_opacity, seed):
        """Paint one turned disc of the pivot, with its shadow."""
        mask = coverage(radius - ring_radius)
        drop_shadow(icon, mask, int(ring_radius * .16), ring_radius * .14, shadow_opacity)
        paint(icon, turned(n, n, *pivot, base, .02, .26, seed, 9), mask)
        paint(icon, '#ffffff', np.clip(mask - coverage(radius - ring_radius + 4), 0, 1), .5)

    ring(.135 * n, '#a9adb3', .6, 9)
    ring(.098 * n, '#6b6f75', .4, 10)
    alpha = arm[..., 3]
    paint(icon, '#000000', gaussian_filter(shift(alpha, 14, 26), 14), .65)
    paint(icon, '#000000', gaussian_filter(shift(alpha, 4, 8), 5), .4)
    paint(icon, arm)
    ring(.062 * n, '#d5d8dc', .6, 11)
    paint(icon, '#26282b', coverage(radius - .018 * n))


def draw_edge(icon):
    """Paint the edge of the icon: light from above."""
    n = SIZE

    def shape(top, bottom):
        """Return the rounded icon shape between two y positions."""
        return coverage(rounded_rect_distance(n, n, 0, top, n, bottom, n * .175))

    paint(icon, '#ffffff', np.clip(shape(0, n) - shape(9, n + 40), 0, 1), .45)
    paint(icon, '#000000', np.clip(shape(0, n) - shape(-40, n - 9), 0, 1), .40)
