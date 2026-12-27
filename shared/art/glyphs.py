"""Masks of icons, polygons and text, and the finishes that make them look like metal or light."""
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import gaussian_filter

from kit import HERE, clear, drop_shadow, gradient, inner_shadow, paint, shift

F7_FONT = os.path.join(HERE, 'F7Icons.ttf')  # Framework7 Icons
HELVETICA = '/System/Library/Fonts/HelveticaNeue.ttc'


def glyph(name, box, size, dy=0):
    """Return the mask of one F7 icon, in the center of a square of box x box pixels."""
    scale = 4  # draw large, then make smaller, for smooth edges
    font = ImageFont.truetype(F7_FONT, int(size * scale))
    image = Image.new('L', (box * scale, box * scale))
    draw = ImageDraw.Draw(image)
    bounds = draw.textbbox((0, 0), name, font=font)
    position = ((box * scale - bounds[2] - bounds[0]) / 2,
                (box * scale - bounds[3] - bounds[1]) / 2 + dy * scale)
    draw.text(position, name, font=font, fill=255)
    return np.asarray(image.resize((box, box), Image.LANCZOS), np.float32) / 255


def polygons(width, height, point_lists, radius=0):
    """Return the mask of one or more filled polygons. A radius rounds the corners."""
    scale = 8
    image = Image.new('L', (width * scale, height * scale))
    draw = ImageDraw.Draw(image)
    for points in point_lists:
        draw.polygon([(x * scale, y * scale) for x, y in points], fill=255)
    mask = np.asarray(image, np.float32) / 255
    if radius:
        # Blur, then make the edge sharp again: this rounds the corners.
        mask = np.clip((gaussian_filter(mask, radius * scale * .6) - .5) * 1.0 * scale + .5, 0, 1)
    small = Image.fromarray((mask * 255).astype(np.uint8)).resize((width, height), Image.BOX)
    return np.asarray(small, np.float32) / 255


def text_mask(width, height, words, size, x, y, face=1, anchor='mm', font=HELVETICA):
    """Return the mask of a text in Helvetica Neue. Face 1 of the font file is bold."""
    scale = 4
    image = Image.new('L', (width * scale, height * scale))
    ImageDraw.Draw(image).text((x * scale, y * scale), words,
                               font=ImageFont.truetype(font, int(size * scale), index=face),
                               fill=255, anchor=anchor)
    return np.asarray(image.resize((width, height), Image.LANCZOS), np.float32) / 255


def tinted(mask, stops):
    """Return a vertical gradient with the mask as its alpha."""
    height, width = mask.shape
    picture = gradient(width, height, stops)
    picture[..., 3] = mask
    return picture


def engraved(mask, top='#26282b', bottom='#5a5e63', lift=.75):
    """Return a dark sign cut into metal: a shadow above, light on the lower edge."""
    height, width = mask.shape
    picture = clear(width, height)
    paint(picture, '#ffffff', shift(mask, 0, 2), lift)
    paint(picture, tinted(np.ones_like(mask), [(0, top), (1, bottom)]), mask)
    return inner_shadow(picture, mask, 2, 1.2, '#000000', .55)


def lit(mask, core='#ffd479', edge='#ff9a14', glow='#ff8a00', blur=5, opacity=.55):
    """Return an amber sign that shines."""
    height, width = mask.shape
    picture = clear(width, height)
    paint(picture, glow, np.clip(gaussian_filter(mask, blur) * 1.3, 0, 1), opacity)
    return paint(picture, tinted(np.ones_like(mask), [(0, core), (1, edge)]), mask)


def silver(mask, top='#ffffff', bottom='#c9ccd0', shadow_opacity=.7):
    """Return a silver sign with a shadow, for dark surfaces."""
    height, width = mask.shape
    picture = clear(width, height)
    drop_shadow(picture, mask, 2, 1, shadow_opacity)
    return paint(picture, tinted(np.ones_like(mask), [(0, top), (1, bottom)]), mask)
