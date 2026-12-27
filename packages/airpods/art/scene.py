"""A small 3D renderer for smooth objects, made only with numpy.

An object is a "distance function": it tells how far each point is from the surface. The renderer
goes along each line of sight in steps of this distance until it touches the surface. Such functions
are easy to join smoothly, and this is what the shape of an earbud needs.
"""
import numpy as np
from PIL import Image

SAMPLES = 3  # lines of sight for each pixel, in each direction


def vector(*numbers):
    return np.array(numbers, float)


def length(points):
    return np.sqrt((points ** 2).sum(-1))


def unit(vectors):
    return vectors / np.maximum(length(vectors), 1e-9)[..., None]


# ---- shapes: each function returns the distance of all points from one shape ----

def ellipsoid(points, center, radii):
    scaled = (points - center) / radii
    distance = length(scaled)
    return distance * (distance - 1) / np.maximum(length(scaled / radii), 1e-9)


def capsule(points, start, end, start_radius, end_radius=None):
    """A stick with round ends. It can have two different radii."""
    end_radius = start_radius if end_radius is None else end_radius
    line = end - start
    part = np.clip(((points - start) @ line) / (line @ line), 0, 1)
    return length(points - start - part[..., None] * line) - (start_radius + (end_radius - start_radius) * part)


def rounded_box(points, center, size, radius):
    outside = np.abs(points - center) - np.array(size) / 2 + radius
    return length(np.maximum(outside, 0)) + np.minimum(outside.max(-1), 0) - radius


def rounded_slab(points, center, size, corner, edge):
    """A box with large corners at the front and small edges at the side, such as a charging case."""
    relative = np.abs(points - center) - np.array(size) / 2
    flat = np.stack([relative[..., 0] + corner, relative[..., 1] + corner], -1)
    front = length(np.maximum(flat, 0)) + np.minimum(flat.max(-1), 0) - corner
    both = np.stack([front + edge, relative[..., 2] + edge], -1)
    return length(np.maximum(both, 0)) + np.minimum(both.max(-1), 0) - edge


def arc(points, center, radius, thickness, start, end):
    """A part of a ring in the plane of the picture. Angles in degrees, 90 is up."""
    relative = points - center
    angle = np.degrees(np.arctan2(relative[..., 1], relative[..., 0]))
    angle = np.clip((angle - start) % 360, 0, None)
    span = (end - start) % 360
    angle = np.where(angle > span, np.where(angle - span < 360 - angle, span, 0), angle) + start
    on_ring = np.stack([np.cos(np.radians(angle)), np.sin(np.radians(angle)), 0 * angle], -1) * radius
    offset = (relative - on_ring) / np.array(thickness)
    distance = length(offset)
    return (distance - 1) * min(thickness)


def join(first, second, smoothness):
    """Join two shapes with a smooth transition."""
    mix = np.clip(.5 + .5 * (second - first) / smoothness, 0, 1)
    return second + (first - second) * mix - smoothness * mix * (1 - mix)


# ---- materials ----

class Material:
    def __init__(self, color, gloss=.04, metal=0.0, roughness=0.0):
        self.color, self.gloss, self.metal, self.roughness = vector(*color), gloss, metal, roughness


WHITE = Material((.96, .96, .97), gloss=.045)
RUBBER = Material((1.0, 1.0, 1.02), gloss=.05, roughness=.5)
MESH = Material((.035, .035, .04), gloss=.05, roughness=.5)
STEEL = Material((.78, .79, .81), metal=1)
GRAPHITE = Material((.27, .275, .295), gloss=.12, roughness=.2)
DARK_RUBBER = Material((.20, .203, .215), gloss=.10, roughness=.5)
SAND = Material((.80, .76, .70), metal=.55, roughness=.45)
CLOTH = Material((.70, .67, .63), gloss=.01, roughness=1)


# ---- light: a photo studio with a large lamp at the top left and a narrow one at the right ----

def studio(directions, roughness):
    """The brightness that comes from each direction. A rough surface sees a blurred studio."""
    x, y, z = directions[..., 0], directions[..., 1], directions[..., 2]
    blur = .04 + .5 * roughness

    def lamp(position, edge):
        return 1 / (1 + np.exp(-(position - edge) / (blur * .25)))

    background = .30 + .22 * y + .10 * z
    floor = .42 * lamp(-y, .55)
    large = 1.55 * lamp(y, .28) * lamp(-x, -.35) * lamp(-y, -.93) * lamp(z, -.2)
    narrow = 1.1 * lamp(x, .72) * lamp(-x, -.93) * lamp(y, -.55)
    return background + floor + (large + narrow) * (1 - .45 * roughness)


def diffuse_light(normals):
    main = np.clip(normals @ unit(vector(-.45, .75, .62)), 0, 1)
    side = np.clip(normals @ unit(vector(.9, .1, .35)), 0, 1)
    return .66 + .10 * normals[..., 1] + .40 * main + .08 * side


# ---- the renderer ----

def render(parts, width, height, scale, center=(0, 0), turn=0, tilt=0):
    """Draw `parts` and return a picture with a transparent background.

    parts: a function that gets points and returns [(distances, material or function of the points)].
    scale: pixels for each unit. center: the point in the middle of the picture. turn, tilt: degrees.
    """
    rows, columns = np.mgrid[0:height * SAMPLES, 0:width * SAMPLES]
    x = ((columns + .5) / SAMPLES - width / 2) / scale + center[0]
    y = (height / 2 - (rows + .5) / SAMPLES) / scale + center[1]
    turned = _rotation(turn, tilt)
    points = np.stack([x, y, np.full_like(x, 3)], -1).reshape(-1, 3) @ turned
    direction = vector(0, 0, -1) @ turned

    def nearest(at):
        return np.min([distance for distance, _ in parts(at)], 0)

    active, hit = np.arange(len(points)), np.zeros(len(points), bool)
    travelled = np.zeros(len(points))
    for _ in range(110):
        distance = nearest(points[active])
        points[active] += direction * (distance * .85)[:, None]
        travelled[active] += distance * .85
        close = distance < .0006
        hit[active[close]] = True
        active = active[~close & (travelled[active] < 6)]
        if not len(active):
            break

    surface = points[hit]
    color = _shade(surface, parts, nearest, direction, turned)
    picture = np.zeros((len(points), 4))
    picture[hit] = np.concatenate([color, np.ones((len(surface), 1))], 1)
    picture = picture.reshape(height, SAMPLES, width, SAMPLES, 4).mean((1, 3))
    alpha = picture[..., 3:]
    picture[..., :3] /= np.maximum(alpha, 1e-6)
    return Image.fromarray((np.clip(picture, 0, 1) * 255 + .5).astype(np.uint8), "RGBA")


def _rotation(turn, tilt):
    a, b = np.radians(turn), np.radians(tilt)
    around_y = np.array([[np.cos(a), 0, np.sin(a)], [0, 1, 0], [-np.sin(a), 0, np.cos(a)]])
    around_x = np.array([[1, 0, 0], [0, np.cos(b), -np.sin(b)], [0, np.sin(b), np.cos(b)]])
    return around_x @ around_y


def _shade(points, parts, nearest, direction, turned):
    step = .002
    offsets = np.eye(3) * step
    normals = unit(np.stack([nearest(points + o) - nearest(points - o) for o in offsets], -1))
    seen = normals @ turned.T  # the same, but as the camera sees it: the lamps move with the camera

    # Corners and gaps get less light. Compare the free space above the surface with a plane.
    openness = np.ones(len(points))
    for number, distance in enumerate((.02, .05, .1, .2)):
        openness -= .62 ** (number + 1) * np.clip(1 - nearest(points + normals * distance) / distance, 0, 1)
    openness = .35 + .65 * np.clip(openness, 0, 1)

    view = vector(0, 0, 1)
    reflected = 2 * (seen @ view)[:, None] * seen - view
    edge = np.clip(1 - seen @ view, 0, 1) ** 5

    all_parts = parts(points)
    owner = np.argmin([distance for distance, _ in all_parts], 0)
    color = np.zeros_like(points)
    for index, (_, material) in enumerate(all_parts):
        mask = owner == index
        if not mask.any():
            continue
        groups = [(mask, material)] if isinstance(material, Material) else [
            (mask & chosen, paint) for chosen, paint in material(points)]
        for group, paint in groups:
            mirror = paint.gloss + (1 - paint.gloss) * edge[group] * (1 - .6 * paint.roughness)
            shine = studio(reflected[group], paint.roughness) * (.35 + .65 * openness[group])
            matte = paint.color * (diffuse_light(seen[group]) * openness[group])[:, None]
            metal = paint.color * (shine * 1.05)[:, None]
            color[group] = matte * (1 - paint.metal) + metal * paint.metal + (shine * mirror * (1 - paint.metal))[:, None]
    # Bright areas become white slowly, as in a photo. Without this they have hard edges.
    return np.where(color > .8, .8 + .2 * (1 - np.exp(-(color - .8) / .2)), color)
