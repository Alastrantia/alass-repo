"""Procedural materials: brushed metal, turned metal, walnut wood and linen.

Each material uses a fixed random seed, so that each run draws the same picture.
"""
import numpy as np
from scipy.ndimage import gaussian_filter, gaussian_filter1d

from kit import add_light, gradient, grid, hex_color, lobes, multiply, polar, solid


def noise(width, height, sigma_x, sigma_y, rng):
    """Return noise that is blurred by the two sigmas, with a standard deviation of 1."""
    white = rng.standard_normal((height, width)).astype(np.float32)
    blurred = gaussian_filter(white, (sigma_y, sigma_x), mode='wrap')
    return blurred / (blurred.std() + 1e-9)


def brushed(width, height, stops, amount=.018, seed=1, length=60):
    """Return brushed metal: a gradient with long horizontal scratches."""
    rng = np.random.default_rng(seed)
    picture = gradient(width, height, stops)
    long_scratches = noise(width, height, length, .35, rng)
    short_scratches = noise(width, height, length / 6, .3, rng)
    scratches = long_scratches * .7 + short_scratches * .3
    return add_light(picture, scratches * amount)


def walnut(width, height, seed=3, tone=1.0, scale=1.0):
    """Return walnut wood with a horizontal grain: bent growth rings, fibres and pores."""
    rng = np.random.default_rng(seed)
    x, y = grid(width, height)

    def smooth(sigma_x, sigma_y):
        """Return soft noise from the same generator."""
        return noise(width, height, sigma_x, sigma_y, rng)

    warp = smooth(150 * scale, 26 * scale) * 15 * scale + smooth(60 * scale, 9 * scale) * 3 * scale
    bent_y = (y + warp) / (15 * scale)
    ring = bent_y - np.floor(bent_y)
    # Each ring rises slowly and falls fast. This gives the dark lines of late wood.
    band = np.where(ring < .82, ring / .82, (1 - ring) / .18) ** 1.4
    fibre = noise(width, height, 46, .5, rng) * .55 + noise(width, height, 12, .4, rng) * .3
    broad = smooth(220 * scale, 34 * scale)
    shade = np.clip(.52 - .34 * band + .055 * fibre + .10 * broad, 0, 1)

    positions = [0, .22, .45, .7, 1]
    colors = np.stack([hex_color(code) for code in ('#2a150b', '#4a2816', '#6e4024', '#8f5a35', '#b57c4e')])
    picture = np.ones((height, width, 4), np.float32)
    for channel in range(3):
        picture[..., channel] = np.interp(shade, positions, colors[:, channel])

    pores = (noise(width, height, 7, .45, rng) > 2.35).astype(np.float32)
    pores = gaussian_filter1d(pores, 2.2, axis=1)
    multiply(picture, 1 - .5 * np.clip(pores * 1.6, 0, 1))
    return multiply(picture, np.float32(tone))


def linen(size, base, seed=5, amount=.03):
    """Return a square tile of linen cloth."""
    rng = np.random.default_rng(seed)
    picture = solid(size, size, base)
    horizontal = gaussian_filter(rng.standard_normal((size, size)), (.45, 5), mode='wrap')
    vertical = gaussian_filter(rng.standard_normal((size, size)), (5, .45), mode='wrap')
    y, x = np.mgrid[0:size, 0:size]
    weave = ((x + y) % 2 - .5) * .35
    threads = (horizontal / horizontal.std() + vertical / vertical.std()) * .5 + weave
    return add_light(picture, threads.astype(np.float32) * amount)


def turned(width, height, center_x, center_y, base, amount=.02, sheen=.16, seed=7, power=14,
           directions=(-2.2, .95)):
    """Return metal from a lathe: round grooves with two fans of light."""
    radius, angle = polar(width, height, center_x, center_y)
    rng = np.random.default_rng(seed)
    grooves = np.interp(radius, np.arange(2048) * .5, gaussian_filter1d(rng.standard_normal(2048), .8))
    picture = solid(width, height, base)
    add_light(picture, (grooves * amount).astype(np.float32))
    crosswise = (directions[0] + 1.57, directions[1] + 1.57)
    fans = lobes(angle, directions, power) + .55 * lobes(angle, crosswise, power * 1.6)
    return add_light(picture, (fans * sheen - sheen * .35).astype(np.float32))
