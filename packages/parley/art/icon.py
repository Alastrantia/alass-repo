"""The app icon: a letter with a seal of wax. brand/scenes.py makes the picture."""
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

from kit import coverage, inner_shadow, rounded_rect_distance, save_icon

RENDER = Path(__file__).resolve().parents[3] / "brand/renders/parley.jpg"


def draw():
    with Image.open(RENDER) as render:
        color = np.asarray(render, np.float32) / 255
    color = color + .5 * (color - gaussian_filter(color, (9, 9, 0)))  # makes the bubble clear at a small size
    n = len(color)
    picture = np.dstack([color, np.ones((n, n), np.float32)])
    edge = coverage(rounded_rect_distance(n, n, 0, 0, n, n, .175 * n))
    inner_shadow(picture, edge, 5, 1.5, "#ffffff", .5)
    inner_shadow(picture, edge, -5, 3, "#5a3a20", .35)
    save_icon(picture)
