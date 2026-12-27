"""The record shelf, the sleeves, the placeholder cover and some small pictures."""
import numpy as np

from kit import (add_light, circle_distance, clear, coverage, downscale, drop_shadow, gradient, grid,
                 lobes, multiply, paint, polar, rounded_rect_distance, save, shift, solid)
from materials import noise, walnut


def draw():
    """Draw all these pictures."""
    draw_shelf()
    draw_sleeve()
    draw_placeholder_cover()
    draw_small_parts()


def draw_shelf():
    """Draw one row of the record shelf, 320 x 128 pt."""
    width, height = 640, 256
    wood = walnut(width, height, 41, 1.12, .9)
    _, y = grid(width, height)
    multiply(wood, (.50 + .55 * np.clip(y / 120, 0, 1)).astype(np.float32))  # dark at the back
    board = 214  # the y position of the board
    multiply(wood, np.where(y > board - 26, 1 - .35 * (y - board + 26) / 26, 1).astype(np.float32))
    # The top surface of the board.
    top = walnut(width, 60, 43, 1.75, .9)
    wood[board - 8:board + 2] = top[:10]
    add_light(wood[board - 8:board + 2], np.float32(.05))
    # The front edge of the board.
    lip = walnut(width, 60, 44, 2.1, .8)[:28]
    shade = gradient(width, 28, [(0, '#ffffff'), (.12, '#d8d8d8'), (1, '#a8a8a8')])[..., :3]
    lip[..., :3] *= shade
    wood[board + 2:board + 30] = lip
    wood[board + 2:board + 4, :, :3] = np.clip(wood[board + 2:board + 4, :, :3] + .22, 0, 1)
    wood[board + 28:board + 30, :, :3] *= .5
    for row in range(12):  # the shadow under the board
        wood[board + 30 + row, :, :3] *= .35 + .05 * row
    save(wood, 'shelf')


def draw_sleeve():
    """Draw the shadow around a record sleeve and the gloss on it."""
    shadow = clear(220, 220)
    mask = coverage(rounded_rect_distance(220, 220, 20, 14, 200, 194, 2))
    drop_shadow(shadow, mask, 6, 7, .8)
    drop_shadow(shadow, mask, 2, 2, .5)
    # Cut out the middle: the cover lies there.
    shadow[..., 3] *= 1 - coverage(rounded_rect_distance(220, 220, 22, 16, 198, 192, 1))
    save(shadow, 'sleeve-shadow')
    gloss = clear(180, 180)
    x, y = grid(180, 180)
    paint(gloss, '#ffffff', coverage((y - (100 - x * .32))), .13)
    paint(gloss, '#ffffff', coverage(np.abs(y - 1) - 1), .5)
    paint(gloss, '#000000', coverage(np.maximum(-x, x - 5)), .22)  # the spine
    paint(gloss, '#ffffff', coverage(np.maximum(5 - x, x - 7)), .20)
    save(gloss, 'sleeve-gloss')


def draw_placeholder_cover():
    """Draw the cover for a song without a picture: a plain sleeve with the record."""
    size = 640
    sleeve = gradient(size, size, [(0, '#6d7177'), (1, '#4a4d52')])
    add_light(sleeve, noise(size, size, 1.2, 1.2, np.random.default_rng(5)) * .008)
    radius, angle = polar(size, size, 320, 320)
    record = coverage(radius - 200)
    paint(sleeve, '#ffffff', shift(record, 0, 3), .18)
    paint(sleeve, '#111113', record)
    add_light(sleeve, (.05 * np.sin(radius * .9) * (radius < 198) * (radius > 84)).astype(np.float32) * .5)
    paint(sleeve, '#e9ebee', np.clip(lobes(angle, (-2.25, .9), 20) * .3, 0, 1) * record * (radius > 84))
    paint(sleeve, '#ff9a14', coverage(radius - 80))
    paint(sleeve, '#ffc25a', coverage(radius - 76) - coverage(radius - 74))
    paint(sleeve, '#4a4d52', coverage(radius - 10))
    save(sleeve, 'nocover-l')
    save(downscale(sleeve, 640 / 180), 'nocover')


def draw_small_parts():
    """Draw the dark glass, a white square, the toast background and the page dots."""
    glass = gradient(4, 60, [(0, '#000000'), (1, '#000000')])
    glass[..., 3] = .72
    save(glass, 'glass')
    save(solid(4, 4, '#ffffff'), 'white')

    distance = rounded_rect_distance(60, 60, 2, 2, 58, 58, 18)
    toast = clear(60, 60)
    mask = coverage(distance)
    paint(toast, '#000000', mask, .82)
    paint(toast, '#ffffff', np.clip(mask - coverage(distance + 2), 0, 1), .35)
    save(toast, 'toast')

    def dot(on):
        """Return one page dot."""
        picture = paint(clear(20, 20), '#000000', coverage(circle_distance(20, 20, 10, 10, 7)), .5)
        color = '#ffb640' if on else '#ffffff'
        return paint(picture, color, coverage(circle_distance(20, 20, 10, 10, 5)), 1 if on else .55)

    save(dot(False), 'dot')
    save(dot(True), 'dot-on')
