"""Layers and shapes on numpy arrays, as in a photo editor.

A picture is a float32 array (height, width, 4) with RGBA values from 0 to 1 and straight alpha.
A mask is a float32 array (height, width) from 0 to 1. All sizes are device pixels (@2x).
"""
import os
import sys

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

HERE = os.path.dirname(os.path.abspath(__file__))
# The pictures go to the package whose art/make.py runs.
RES = os.path.join(os.path.dirname(os.path.abspath(sys.argv[0])), '..', 'res')

# file name, width and height in pixels
ICON_FILES = (('Icon.png', 57), ('Icon@2x.png', 114), ('Icon-60@2x.png', 120), ('Icon-Small.png', 29),
              ('Icon-Small@2x.png', 58))


def hex_color(code):
    """Return the RGB values of a '#rrggbb' text."""
    code = code.lstrip('#')
    return np.array([int(code[i:i + 2], 16) / 255 for i in (0, 2, 4)], np.float32)


def clear(width, height):
    """Return a transparent picture."""
    return np.zeros((height, width, 4), np.float32)


def solid(width, height, color):
    """Return an opaque picture of one color."""
    picture = np.ones((height, width, 4), np.float32)
    picture[..., :3] = hex_color(color)
    return picture


def grid(width, height):
    """Return the x and y position of each pixel center."""
    y, x = np.mgrid[0:height, 0:width].astype(np.float32)
    return x + .5, y + .5


def gradient(width, height, stops):
    """Return a vertical gradient.

    The stops are pairs of position (0 = top, 1 = bottom) and color: [(0, '#fff'), (1, '#000')].
    """
    position = (np.arange(height) + .5) / height
    stop_positions = [stop[0] for stop in stops]
    stop_colors = np.stack([hex_color(stop[1]) for stop in stops])
    picture = np.ones((height, width, 4), np.float32)
    for channel in range(3):
        picture[..., channel] = np.interp(position, stop_positions, stop_colors[:, channel])[:, None]
    return picture


def coverage(distance):
    """Change a signed distance (negative = inside) to a mask with a soft edge of one pixel."""
    return np.clip(.5 - distance, 0, 1)


def rounded_rect_distance(width, height, x0, y0, x1, y1, radius):
    """Return the signed distance of each pixel to a rectangle with round corners."""
    x, y = grid(width, height)
    center_x = (x0 + x1) / 2
    center_y = (y0 + y1) / 2
    qx = np.abs(x - center_x) - (x1 - x0) / 2 + radius
    qy = np.abs(y - center_y) - (y1 - y0) / 2 + radius
    outside = np.hypot(np.maximum(qx, 0), np.maximum(qy, 0))
    inside = np.minimum(np.maximum(qx, qy), 0)
    return outside + inside - radius


def circle_distance(width, height, center_x, center_y, radius):
    """Return the signed distance of each pixel to a circle."""
    x, y = grid(width, height)
    return np.hypot(x - center_x, y - center_y) - radius


def polar(width, height, center_x, center_y):
    """Return the radius and angle of each pixel around a center."""
    x, y = grid(width, height)
    return np.hypot(x - center_x, y - center_y), np.arctan2(y - center_y, x - center_x)


def lobes(angle, directions, power):
    """Return fans of light that point in the given directions. A high power gives a narrow fan."""
    return sum(np.maximum(np.cos(angle - direction), 0) ** power for direction in directions)


def paint(target, source, mask=None, opacity=1.):
    """Paint the source over the target, in place, and return the target.

    The source is a picture or a '#rrggbb' text. The mask limits where the paint goes.
    """
    if isinstance(source, str):
        layer = np.empty(target.shape, np.float32)
        layer[..., :3] = hex_color(source)
        layer[..., 3] = 1
    else:
        layer = source
    if mask is None:
        alpha = layer[..., 3] * opacity
    else:
        alpha = layer[..., 3] * mask * opacity
    target_alpha = target[..., 3]
    out_alpha = alpha + target_alpha * (1 - alpha)
    divisor = np.where(out_alpha > 1e-6, out_alpha, 1)
    mixed = layer[..., :3] * alpha[..., None] + target[..., :3] * (target_alpha * (1 - alpha))[..., None]
    target[..., :3] = mixed / divisor[..., None]
    target[..., 3] = out_alpha
    return target


def add_light(target, amount):
    """Add brightness (negative = darker) to the colors. Alpha stays the same."""
    if amount.ndim == 2:
        amount = amount[..., None]
    target[..., :3] = np.clip(target[..., :3] + amount, 0, 1)
    return target


def multiply(target, factor):
    """Multiply the colors by a factor. Alpha stays the same."""
    if factor.ndim == 2:
        factor = factor[..., None]
    target[..., :3] = np.clip(target[..., :3] * factor, 0, 1)
    return target


def shift(mask, dx, dy):
    """Move a mask. Pixels that leave one side come back on the other side."""
    return np.roll(np.roll(mask, dy, 0), dx, 1)


def inner_shadow(target, mask, dy, blur, color, opacity, dx=0):
    """Paint a shadow or a highlight along the inner edge of the mask."""
    # Pad first, so that shift and blur do not wrap around the picture edges.
    padded = np.pad(mask, 12)
    outside = 1 - shift(padded, dx, dy)
    if blur:
        outside = gaussian_filter(outside, blur)
    edge = outside[12:-12, 12:-12]
    return paint(target, color, np.clip(edge * mask, 0, 1), opacity)


def drop_shadow(target, mask, dy, blur, opacity, color='#000000', dx=0):
    """Paint a shadow of the mask. Call this before you paint the object."""
    moved = shift(mask, dx, dy)
    if blur:
        moved = gaussian_filter(moved, blur)
    return paint(target, color, moved, opacity)


def save(picture, name, at2x=True):
    """Write the picture to res/ as PNG and return the path.

    An opaque picture is saved without alpha channel. The name gets '@2x' unless at2x is False.
    """
    image = Image.fromarray((np.clip(picture, 0, 1) * 255 + .5).astype(np.uint8), 'RGBA')
    if picture[..., 3].min() > .999:
        image = image.convert('RGB')
    path = os.path.join(RES, name + ('@2x.png' if at2x else '.png'))
    os.makedirs(os.path.dirname(path), exist_ok=True)
    image.save(path, optimize=True)
    return path


def save_icon(picture):
    """Write an app icon in all sizes to res/. `picture` is a large square."""
    picture = picture.copy()
    picture[..., 3] = 1
    large = Image.fromarray((np.clip(picture, 0, 1) * 255).astype(np.uint8), 'RGBA')
    large.convert('RGB').resize((512, 512), Image.LANCZOS).save(os.path.join(RES, 'iTunesArtwork'), 'PNG')
    # iOS 6 makes round corners only for apps in /var/mobile/Applications. An app from Cydia is in
    # /Applications, so its icon must have them.
    n = picture.shape[0]
    corners = coverage(rounded_rect_distance(n, n, 0, 0, n, n, n * .175))
    large.putalpha(Image.fromarray((corners * 255).astype(np.uint8)))
    for file_name, size in ICON_FILES:
        large.resize((size, size), Image.LANCZOS).save(os.path.join(RES, file_name), 'PNG')


def downscale(picture, factor):
    """Make a picture smaller with high quality. Color is weighted by alpha, to prevent dark edges."""
    premultiplied = picture.copy()
    premultiplied[..., :3] *= premultiplied[..., 3:]
    height, width = picture.shape[:2]
    size = (round(width / factor), round(height / factor))
    channels = [np.asarray(Image.fromarray(premultiplied[..., i], 'F').resize(size, Image.LANCZOS))
                for i in range(4)]
    result = np.clip(np.stack(channels, -1), 0, 1)
    result[..., :3] = np.clip(result[..., :3] / np.maximum(result[..., 3:], 1e-4), 0, 1)
    return result
