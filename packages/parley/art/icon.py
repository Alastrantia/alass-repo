"""The app icon: a metal button with a spark behind orange glass, the sign for an assistant."""
import numpy as np
from scipy.ndimage import gaussian_filter

from kit import (circle_distance, coverage, gradient, grid, hex_color, inner_shadow, paint, polar, rounded_rect_distance,
                 save_icon, shift, solid)
from materials import brushed

N = 1024
CENTER = N / 2
SIZE = .91  # of the button. With 1, it nearly touches the edges of the icon.
GLASS_RADIUS = .385 * N * SIZE
RING_RADIUS = .445 * N * SIZE
RAYS = 8


def circle(radius):
    """Return the mask of a circle in the center of the icon."""
    return coverage(circle_distance(N, N, CENTER, CENTER, radius))


def ellipse(center_y, radius_x, radius_y):
    """Return the mask of an ellipse."""
    x, y = grid(N, N)
    distance = np.hypot((x - CENTER) / radius_x, (y - center_y) / radius_y) - 1
    return coverage(distance * min(radius_x, radius_y))


def spark(start=26 * SIZE, end=(.29 * N - 31) * SIZE, start_width=9 * SIZE, end_width=31 * SIZE):
    """Return the mask of the spark. Each ray is thin in the center and round at its end."""
    x, y = grid(N, N)
    mask = np.zeros((N, N), np.float32)
    for angle in np.radians(np.arange(RAYS) * 360 / RAYS):
        along = (x - CENTER) * np.cos(angle) + (y - CENTER) * np.sin(angle)
        across = (y - CENTER) * np.cos(angle) - (x - CENTER) * np.sin(angle)
        part = np.clip((along - start) / (end - start), 0, 1)
        distance = np.hypot(across, along - start - part * (end - start))
        mask = np.maximum(mask, coverage(distance - start_width - part * (end_width - start_width)))
    return mask


def paint_ring(picture):
    """Paint the metal ring and its shadow on the plate."""
    disc = circle(RING_RADIUS)
    paint(picture, '#000000', gaussian_filter(shift(disc, 0, 16), 14), .55)
    paint(picture, '#000000', gaussian_filter(shift(disc, 0, 4), 4), .5)

    radius, angle = polar(N, N, CENTER, CENTER)
    light = .75 + .10 * np.cos(2 * (angle + np.pi / 2)) + .12 * np.cos(4 * (angle - .5)) - .16 * np.sin(angle)
    is_inside = (radius - GLASS_RADIUS) / (RING_RADIUS - GLASS_RADIUS) < .5  # the inner half goes down to the glass
    light += np.where(is_inside, -.18, .10) * -np.sin(angle)
    metal = solid(N, N, '#ffffff')
    metal[..., :3] = np.clip(light, .2, 1)[..., None] * np.float32([1, .985, .97])
    paint(picture, metal, disc * (1 - circle(GLASS_RADIUS)))
    inner_shadow(picture, disc, 5, 2, '#ffffff', .8)
    paint(picture, '#000000', coverage(np.abs(radius - (GLASS_RADIUS + RING_RADIUS) / 2) - 1.6), .18)


def paint_glass(picture):
    """Paint the dark glass. The light comes from below."""
    x, y = grid(N, N)
    glass = circle(GLASS_RADIUS)
    distance = np.hypot(x - CENTER, y - CENTER - .55 * GLASS_RADIUS) / (1.5 * GLASS_RADIUS)
    colors = [hex_color(code) for code in ('#ff6a26', '#8a2608', '#3a0d03')]
    light = solid(N, N, '#ffffff')
    for channel in range(3):
        light[..., channel] = np.interp(distance, [0, .45, 1], [color[channel] for color in colors])
    paint(picture, light, glass)
    inner_shadow(picture, glass, 12, 12, '#000000', .8)
    inner_shadow(picture, glass, -5, 5, '#ffb07a', .5)


def paint_spark(picture):
    """Paint the spark and its glow."""
    glass, rays = circle(GLASS_RADIUS), spark()
    for blur, color, strength, opacity in ((81, '#ff6a22', 1.9, .85), (34.2, '#ff8436', 1.9, .9),
                                           (11.7, '#ffb06a', 1.4, .9)):
        paint(picture, color, np.clip(gaussian_filter(rays, blur * SIZE) * strength, 0, 1) * glass, opacity)
    paint(picture, gradient(N, N, [(.2, '#ffffff'), (.5, '#fff4e2'), (.8, '#ffd9b0')]), rays)
    inner_shadow(picture, rays, -4, 4, '#ff8a3c', .5)


def paint_reflection(picture):
    """Paint the reflection on the upper half of the glass."""
    _, y = grid(N, N)
    shape = ellipse(CENTER - .215 * N * SIZE, .315 * N * SIZE, .185 * N * SIZE) * circle(GLASS_RADIUS - 9 * SIZE)
    light = np.interp((y - CENTER) / (N * SIZE), [-.38, -.03], [.70, .06])
    paint(picture, '#ffffff', (shape * light).astype(np.float32))


def draw():
    """Draw the icon in all sizes."""
    picture = brushed(N, N, [(0, '#f6f6f7'), (.5, '#d3d4d7'), (1, '#a6a8ac')], amount=.024, length=110)
    paint_ring(picture)
    paint_glass(picture)
    paint_spark(picture)
    paint_reflection(picture)
    edge = coverage(rounded_rect_distance(N, N, 0, 0, N, N, .175 * N))
    inner_shadow(picture, edge, 5, 1.5, '#ffffff', .55)
    inner_shadow(picture, edge, -4, 3, '#000000', .30)
    save_icon(picture)
