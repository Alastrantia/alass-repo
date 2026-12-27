"""The glossy bubbles of the user, the big buttons, and the paper note for a problem."""
import numpy as np
from scipy.ndimage import gaussian_filter

from kit import (clear, coverage, gradient, inner_shadow, paint, rounded_rect_distance, save, shift)


def bubble_mask(width, height):
    """A round body with a tail at the lower right."""
    body = rounded_rect_distance(width, height, 2, 2, width - 14, height - 4, 34)
    y, x = np.mgrid[0:height, 0:width].astype(np.float32) + .5
    # The tail is the area between two circles, as in the Messages app of iOS 6.
    right, bottom = width - 14, height - 4
    outer = np.hypot(x - (right + 14), y - (bottom - 28)) - 28
    inner = np.hypot(x - (right + 19), y - (bottom - 33)) - 26
    tail = np.maximum(np.maximum(outer, -inner), np.maximum(right - 22 - x, bottom - 26 - y))
    tail = np.maximum(tail, x - (width - 2))
    return coverage(np.minimum(body, tail))


def glossy(mask, stops, rim, shine=.75, shine_height=.46, inset=5):
    """Return a glossy shape: a gradient, a dark rim and a light spot at the top."""
    height, width = mask.shape
    picture = clear(width, height)
    paint(picture, '#5a2a12', gaussian_filter(shift(mask, 0, 2), 1.5), .35)
    paint(picture, gradient(width, height, stops), mask)
    inner_shadow(picture, mask, -5, 4, '#ffffff', .55)
    inner_shadow(picture, mask, 0, 2.2, rim, .75)
    return picture


def draw_bubble():
    width, height = 96, 80
    mask = bubble_mask(width, height)
    picture = glossy(mask, [(0, '#f6bf9f'), (.45, '#f3b48f'), (1, '#fbd3b8')], '#a85a38')
    shine = coverage(rounded_rect_distance(width, height, 11, 5, width - 23, 34, 15))
    fade = np.interp(np.arange(height), [5, 34], [.80, .10]).astype(np.float32)[:, None]
    paint(picture, '#ffffff', shine * fade)
    save(picture, 'bubble')


def button(name, stops, rim, height=92):
    """A big glossy button, 44 points high, with its pressed state."""
    width = 60
    mask = coverage(rounded_rect_distance(width, height, 1, 1, width - 1, height - 4, 20))
    for suffix, factor in (('', 1), ('-down', .78)):
        picture = clear(width, height)
        paint(picture, '#ffffff', shift(mask, 0, 2), .75)
        paint(picture, gradient(width, height, stops), mask)
        top = mask.copy()
        top[height // 2 - 1:] = 0
        paint(picture, '#ffffff', top, .20)
        inner_shadow(picture, mask, 3, 1, '#ffffff', .55)
        ring = mask - coverage(rounded_rect_distance(width, height, 2, 2, width - 2, height - 5, 19))
        paint(picture, rim, np.clip(ring, 0, 1))
        picture[..., :3] *= factor
        save(picture, name + suffix)


def draw_send():
    """The round send button and the stop button in the lower bar."""
    size = 62
    mask = coverage(np.hypot(*(np.mgrid[0:size, 0:size].astype(np.float32) + .5 - np.array([30, 31])[:, None, None])) - 28)
    for name, stops, rim in (('send', [(0, '#ffb58f'), (.5, '#ee8559'), (.51, '#e57446'), (1, '#f39a70')], '#5b2512'),
                             ('send-off', [(0, '#cf9379'), (1, '#c07f62')], '#5b2512')):
        for suffix, factor in (('', 1), ('-down', .74)):
            if name == 'send-off' and suffix:
                continue
            picture = clear(size, size)
            paint(picture, '#ffd9bd', shift(mask, 0, 2), .45)
            paint(picture, gradient(size, size, stops), mask)
            inner_shadow(picture, mask, 3, 1.4, '#ffffff', .6 if name == 'send' else .15)
            smaller = np.clip(coverage(np.hypot(*(np.mgrid[0:size, 0:size].astype(np.float32) + .5
                                                  - np.array([30, 31])[:, None, None])) - 26.8), 0, 1)
            paint(picture, rim, np.clip(mask - smaller, 0, 1), .9)
            picture[..., :3] *= factor
            save(picture, name + suffix)


def draw():
    draw_bubble()
    button('big', [(0, '#e98a62'), (.5, '#d86f45'), (1, '#c95d34')], '#8d3a1c')
    button('big-light', [(0, '#fffdf8'), (.5, '#f3ead9'), (1, '#e9dcc4')], '#b7a283')
    draw_send()
