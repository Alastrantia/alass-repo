"""The turntable: plinth, platter, record, tonearm, keys and lamps."""
import numpy as np
from scipy.ndimage import gaussian_filter, gaussian_filter1d

from glyphs import polygons, text_mask
from kit import (add_light, clear, coverage, drop_shadow, gradient, grid, inner_shadow, lobes, multiply,
                 paint, polar, rounded_rect_distance, save, shift, solid)
from materials import brushed, turned, walnut

# The tonearm picture is 120 x 480 pixels. The pivot is at (60, 92). The arm points down.
ARM_SIZE = (120, 480)
ARM_PIVOT = (60, 92)
ARM_LENGTH = 340  # pixels from the pivot to the stylus (170 pt)


def draw():
    """Draw all turntable pictures."""
    draw_plinth()
    draw_platter()
    draw_record()
    draw_record_label()
    draw_tonearm()
    draw_arm_base()
    draw_start_stop_keys()
    draw_speed_keys()
    draw_lamps()


def draw_plinth():
    """Draw the wood under the platter: 320 x 320 pt, also used 408 pt high on the iPhone 5."""
    width, height = 640, 816
    wood = walnut(width, height, 21, 1.02, 1.5)
    x, y = grid(width, height)
    multiply(wood, 1.12 - .34 * (y / height))
    spot = .07 * np.exp(-(((x - 210) / 330) ** 2 + ((y - 90) / 230) ** 2))
    add_light(wood, spot.astype(np.float32))
    save(wood, 'plinth')


def draw_platter():
    """Draw the platter with its strobe dots, its light and its shadow.

    The platter turns, so it has no light in it. The light is a separate picture that does not turn.
    """
    size = 512
    center = size / 2
    radius, angle = polar(size, size, center, center)
    platter = clear(size, size)
    metal = turned(size, size, center, center, '#a9adb2', .03, .0)
    paint(platter, metal, coverage(radius - 250))
    multiply(platter, np.where(radius > 236, .62, 1).astype(np.float32))
    dot_radius, dot_count, dot_size = 243.5, 96, 3.1
    offset = (angle / (2 * np.pi) * dot_count) % 1 - .5  # -0.5 to 0.5 between two dots
    distance = np.hypot(offset / dot_count * 2 * np.pi * dot_radius, radius - dot_radius)
    paint(platter, '#eef0f2', coverage(distance - dot_size))
    save(platter, 'platter')

    shine = clear(size, size)
    fans = lobes(angle, (-2.25, .9), 8) + .5 * lobes(angle, (-.7, 2.45), 12)
    paint(shine, '#ffffff', np.clip(fans * .42, 0, 1) * coverage(radius - 250) * (radius > 232))
    paint(shine, '#000000', np.clip(.22 - fans * .3, 0, 1) * coverage(radius - 250) * (radius > 232))
    paint(shine, '#000000', np.clip(coverage(radius - 250) - coverage(radius - 247.5), 0, 1), .5)
    save(shine, 'platter-light')

    shadow = clear(600, 600)
    shadow_radius, _ = polar(600, 600, 300, 300)
    mask = coverage(shadow_radius - 250)
    drop_shadow(shadow, mask, 10, 16, .75)
    drop_shadow(shadow, mask, 2, 3, .5)
    save(shadow, 'platter-shadow')


def groove_noise(radius):
    """Return the fine rings of the record surface for each pixel radius."""
    rng = np.random.default_rng(4)
    return np.interp(radius, np.arange(1200) * .25, gaussian_filter1d(rng.standard_normal(1200), 1.1))


def draw_record():
    """Draw the record (236 pt diameter) and the light on it."""
    size = 472
    center = size / 2
    radius, angle = polar(size, size, center, center)
    edge = 235.
    vinyl = clear(size, size)
    paint(vinyl, '#0d0d0f', coverage(radius - edge))
    add_light(vinyl, (groove_noise(radius) * .022 * (radius > 100)).astype(np.float32))
    for gap in (222, 196, 171, 148, 122, 104):  # the gaps between the songs
        add_light(vinyl, (.055 * np.exp(-((radius - gap) / 1.3) ** 2)).astype(np.float32))
        multiply(vinyl, (1 - .45 * np.exp(-((radius - gap + 3) / 1.6) ** 2)).astype(np.float32))
    # An uneven brightness around the circle, so that the eye can see that the record turns.
    wobble = gaussian_filter1d(np.random.default_rng(8).standard_normal(720), 26, mode='wrap')
    wobble /= wobble.std()
    around = (angle + np.pi) / (2 * np.pi) * 720
    add_light(vinyl, (np.interp(around, np.arange(720), wobble) * .008).astype(np.float32))
    add_light(vinyl, (.10 * np.exp(-((radius - edge + 1.5) / 1.2) ** 2)).astype(np.float32))
    multiply(vinyl, np.where(radius < 92, .8, 1).astype(np.float32))
    save(vinyl, 'record')

    shine = clear(size, size)
    fans = (lobes(angle, (-2.25, .9), 26) * .9 + .30 * lobes(angle, (-2.25, .9), 5)
            + .22 * lobes(angle, (-.62, 2.5), 40))
    area = np.clip((radius - 88) / 14, 0, 1) * coverage(radius - edge + 2)
    fine = 1 + .25 * groove_noise(radius)
    paint(shine, '#dfe6f0', np.clip(fans * .34 * fine, 0, .6) * area)
    save(shine, 'record-light')


def draw_record_label():
    """Draw the light on the label of the record, with the spindle."""
    label = clear(180, 180)
    radius, angle = polar(180, 180, 90, 90)
    paint(label, '#000000', np.clip(coverage(radius - 88.5) - coverage(radius - 86), 0, 1), .5)
    paint(label, '#ffffff', np.clip(coverage(radius - 34) - coverage(radius - 32.4), 0, 1), .22)
    paint(label, '#000000', np.clip(coverage(radius - 32.4) - coverage(radius - 31), 0, 1), .25)
    paint(label, '#ffffff', np.clip(lobes(angle, (-2.25, .9), 6) * .12, 0, 1) * coverage(radius - 86))
    spindle = coverage(radius - 8)
    drop_shadow(label, spindle, 2, 2, .7)
    metal = turned(180, 180, 90, 90, '#c9ccd0', .02, .3, 3, 6)
    paint(label, metal, spindle)
    save(label, 'label-light')


def bezier(start, control_1, control_2, end):
    """Return 60 points of a cubic Bezier curve."""
    return [tuple((1 - t) ** 3 * np.array(start) + 3 * (1 - t) ** 2 * t * np.array(control_1)
                  + 3 * (1 - t) * t ** 2 * np.array(control_2) + t ** 3 * np.array(end))
            for t in np.linspace(0, 1, 60)]


def tube(points, thickness, base='#c4c8cd', brightness=1.0):
    """Return a round metal tube along the points. The thickness is the radius of the tube."""
    width, height = ARM_SIZE
    x, y = grid(width, height)
    path = np.array(points, np.float32)
    nearest = np.full((height, width), 1e9, np.float32)  # distance to the path
    side = np.zeros((height, width), np.float32)  # signed distance across the path
    for start, end in zip(path[:-1], path[1:]):
        step = end - start
        along = np.clip(((x - start[0]) * step[0] + (y - start[1]) * step[1]) / (step @ step + 1e-9), 0, 1)
        offset_x = x - start[0] - along * step[0]
        offset_y = y - start[1] - along * step[1]
        distance = np.hypot(offset_x, offset_y)
        normal_x = -step[1] / (np.hypot(*step) + 1e-9)
        normal_y = step[0] / (np.hypot(*step) + 1e-9)
        across = offset_x * normal_x + offset_y * normal_y
        closer = distance < nearest
        nearest = np.where(closer, distance, nearest)
        side = np.where(closer, across, side)
    u = np.clip(side / thickness, -1, 1)  # -1 to 1 from one side of the tube to the other
    shade = (.42 + .55 * np.exp(-((u - .28) / .30) ** 2) + .16 * np.exp(-((u + .75) / .2) ** 2)
             - .25 * (np.abs(u) > .8))
    picture = solid(width, height, base)
    multiply(picture, (shade * 1.18 * brightness).astype(np.float32))
    picture[..., 3] = coverage(nearest - thickness)
    return picture


def draw_counterweight(arm):
    """Paint the weight above the pivot onto the arm picture."""
    width, height = ARM_SIZE
    pivot_x, pivot_y = ARM_PIVOT
    x, y = grid(width, height)
    mask = np.clip(coverage(np.abs(x - pivot_x) - 21) * coverage(np.abs(y - (pivot_y - 58)) - 24), 0, 1)
    u = (x - pivot_x) / 21
    weight = solid(width, height, '#3a3c40')
    multiply(weight, (.55 + 1.5 * np.exp(-((u - .3) / .28) ** 2)).astype(np.float32))
    multiply(weight, np.where((y.astype(int) // 3) % 2 == 0, .82, 1.08).astype(np.float32))  # ridges
    weight[..., 3] = mask
    paint(arm, weight)

    ring = solid(width, height, '#d7dade')
    multiply(ring, (.5 + .8 * np.exp(-((u - .3) / .3) ** 2)).astype(np.float32))
    ring[..., 3] = coverage(np.abs(x - pivot_x) - 21) * coverage(np.abs(y - (pivot_y - 32)) - 4)
    paint(arm, ring)


def draw_headshell(arm):
    """Paint the head at the end of the arm: screws, finger lift and amber cartridge."""
    width, height = ARM_SIZE
    pivot_x, pivot_y = ARM_PIVOT
    x, y = grid(width, height)
    angle = np.deg2rad(20)
    from_x = x - (pivot_x + 3)
    from_y = y - (pivot_y + 294)
    along = from_x * -np.sin(angle) + from_y * np.cos(angle)
    across = from_x * np.cos(angle) + from_y * np.sin(angle)
    mask = coverage(np.maximum(np.abs(across) - (13 - along * .06), np.maximum(-along, along - 50)))
    head = gradient(width, height, [(0, '#1b1c1f'), (1, '#1b1c1f')])
    shine = .32 * np.exp(-((across - 5) / 3.2) ** 2) + .08 * np.exp(-((across + 9) / 2) ** 2)
    add_light(head, shine.astype(np.float32))
    head[..., 3] = mask
    paint(arm, head)
    for screw_at in (14, 26):
        paint(arm, '#c9ccd0', coverage(np.hypot(across, along - screw_at) - 3))
        paint(arm, '#4a4d52', coverage(np.hypot(across, along - screw_at) - 1.2))
    lift_distance = np.maximum(np.abs(along - 34) - 2, np.maximum(across, -across - 26))
    finger_lift = coverage(lift_distance) * (across < -10)
    paint(arm, '#d9dce0', finger_lift)
    paint(arm, '#ff9a14', coverage(np.maximum(np.abs(across) - 5, np.abs(along - 46) - 4)))


def draw_tonearm():
    """Draw the tonearm and its shadow."""
    width, height = ARM_SIZE
    pivot_x, pivot_y = ARM_PIVOT
    upper = bezier((pivot_x, pivot_y - 40), (pivot_x, pivot_y + 90), (pivot_x + 1, pivot_y + 105),
                   (pivot_x + 14, pivot_y + 170))
    lower = bezier((pivot_x + 14, pivot_y + 170), (pivot_x + 26, pivot_y + 235),
                   (pivot_x + 16, pivot_y + 262), (pivot_x + 3, pivot_y + 296))
    arm = clear(width, height)
    draw_counterweight(arm)
    paint(arm, tube(upper + lower, 5.0))
    draw_headshell(arm)
    save(arm, 'tonearm')
    shadow = clear(width, height)
    paint(shadow, '#000000', gaussian_filter(arm[..., 3], 4), .6)
    save(shadow, 'tonearm-shadow')
    print('arm pivot px', pivot_x, pivot_y, 'len', ARM_LENGTH, 'size', width, height)


def draw_arm_base():
    """Draw the round base under the pivot and the cap on top of it."""
    size = 150
    center = 75
    radius, _ = polar(size, size, center, center)
    base = clear(size, size)
    drop_shadow(base, coverage(radius - 62), 6, 7, .7)
    paint(base, turned(size, size, center, center, '#9da1a7', .02, .2, 9, 10), coverage(radius - 62))
    paint(base, '#ffffff', np.clip(coverage(radius - 62) - coverage(radius - 60.5), 0, 1), .5)
    paint(base, '#000000', np.clip(coverage(radius - 50) - coverage(radius - 47), 0, 1), .45)
    paint(base, turned(size, size, center, center, '#5a5e64', .02, .2, 10, 12), coverage(radius - 47))
    save(base, 'armbase')

    size = 64
    radius, _ = polar(size, size, 32, 32)
    cap = clear(size, size)
    drop_shadow(cap, coverage(radius - 21), 3, 3, .6)
    paint(cap, turned(size, size, 32, 32, '#d5d8dc', .02, .28, 11, 8), coverage(radius - 21))
    paint(cap, '#000000', np.clip(coverage(radius - 21) - coverage(radius - 19.5), 0, 1), .35)
    paint(cap, '#33363a', coverage(radius - 5))
    x, y = grid(size, size)
    paint(cap, '#ffffff', coverage(np.hypot(x - 30, y - 29) - 1.6), .6)
    save(cap, 'armcap')


def key_plate(width, height, corner, down, draw_sign):
    """Return a metal key in a well in the wood. draw_sign(picture) paints the sign on it."""
    distance = rounded_rect_distance(width, height, 6, 4, width - 6, height - 10, corner)
    mask = coverage(distance)
    picture = clear(width, height)
    well = coverage(rounded_rect_distance(width, height, 2, 1, width - 2, height - 5, corner + 3))
    paint(picture, '#120904', well, .8)
    paint(picture, '#ffffff', np.clip(shift(well, 0, 2) - well, 0, 1), .28)
    if down:
        stops = [(0, '#9fa3a9'), (1, '#c3c6cb')]
    else:
        drop_shadow(picture, mask, 4, 3, .6)
        stops = [(0, '#f2f3f5'), (1, '#a8acb2')]
    paint(picture, brushed(width, height, stops, .02, 5, 30), mask)
    inner_shadow(picture, mask, 2, .8, '#000000' if down else '#ffffff', .5 if down else .8)
    paint(picture, '#000000', np.clip(mask - coverage(distance + 1.6), 0, 1), .45)
    draw_sign(picture)
    return picture


def draw_start_stop_keys():
    """Draw the Start/Stop key (48 x 36 pt): a play triangle and a pause sign."""
    def sign(picture):
        """Paint the triangle and the two bars."""
        height, width = picture.shape[:2]
        triangle = polygons(width, height, [[(34, 21), (34, 45), (54, 33)]], .6)
        bars = (coverage(rounded_rect_distance(width, height, 63, 22, 69, 44, 1))
                + coverage(rounded_rect_distance(width, height, 74, 22, 80, 44, 1)))
        mask = np.maximum(triangle, bars)
        paint(picture, '#ffffff', shift(mask, 0, 2), .8)
        paint(picture, '#33363a', mask)

    for down in (0, 1):
        save(key_plate(112, 76, 8, down, sign), 'startstop' + ('-down' if down else ''))


def draw_speed_keys():
    """Draw the 33 and 45 keys. A pressed key has an amber number."""
    for speed in ('33', '45'):
        for down in (0, 1):
            def sign(picture):
                """Paint the speed number."""
                mask = text_mask(68, 60, speed, 22, 34, 27, 1)
                paint(picture, '#ffffff', shift(mask, 0, 2), .7)
                paint(picture, '#b25c00' if down else '#33363a', mask)

            save(key_plate(68, 60, 8, down, sign), 'rpm' + speed + ('-on' if down else ''))


def draw_lamps():
    """Draw the small lamp, off and on."""
    for on in (0, 1):
        size = 44
        radius, _ = polar(size, size, 22, 22)
        lamp = clear(size, size)
        if on:
            paint(lamp, '#ff8a00', np.exp(-(radius / 13) ** 2), .8)
        paint(lamp, '#1a1108', coverage(radius - 8.5))
        if on:
            stops = [(.3, '#fff0c4'), (.7, '#ff9b12')]
        else:
            stops = [(.3, '#6a4a26'), (.7, '#3b2712')]
        paint(lamp, gradient(size, size, stops), coverage(radius - 6.5))
        x, y = grid(size, size)
        paint(lamp, '#ffffff', coverage(np.hypot(x - 20, (y - 19) * 1.3) - 2), .7)
        save(lamp, 'lamp' + ('-on' if on else ''))
