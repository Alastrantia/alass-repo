"""Simple models of headphones: earbuds with and without a tip, their cases, and headbands.

They show which kind of headphones is connected. They are own drawings, not pictures from Apple.
"""
import numpy as np

from scene import (CLOTH, DARK_RUBBER, GRAPHITE, MESH, RUBBER, SAND, STEEL, WHITE, Material, arc, capsule, ellipsoid, join, length,
                   render, rounded_box, rounded_slab, unit, vector)


def mirrored(parts):
    flip = vector(-1, 1, 1)

    def flipped(material):
        return (lambda points: material(points * flip)) if callable(material) else material
    return lambda points: [(distance, flipped(material)) for distance, material in parts(points * flip)]


def painted(base, *spots):
    """A material with spots of another material: [(function of the points, material)]."""
    def choose(points):
        free = np.ones(len(points), bool)
        for is_inside, material in spots:
            inside = is_inside(points) & free
            free &= ~inside
            yield inside, material
        yield free, base
    return choose


def in_ellipsoid(center, radii):
    return lambda points: length((points - center) / radii) < 1


# ---- left earbuds, from the front. The side for the ear is at the right. ----

def stem(points, x, top, bottom, radius):
    body = capsule(points, vector(x, top, 0), vector(x, bottom, 0), radius * 1.12, radius)
    return np.maximum(body, bottom - .03 - points[..., 1])  # the end is flat


def bud_with_tip(points):
    """Short stem, a silicone tip, and a black microphone at the outer side."""
    direction = unit(vector(.86, -.30, .42))
    head = ellipsoid(points, vector(-.05, .62, 0), vector(.31, .285, .28))
    neck = capsule(points, vector(.05, .57, .04), vector(.05, .57, .04) + direction * .24, .20, .135)
    body = join(join(head, neck, .10), stem(points, -.11, .55, -.42, .083), .10)
    end = vector(.05, .57, .04) + direction * .33
    along = (points - end) @ direction
    across = length(points - end - along[..., None] * direction)
    dome = np.stack([along / .15, across / .215], -1)
    tip = (length(dome) - 1) * .14
    hole = np.maximum(across - .085, .02 - along)
    tip = np.maximum(tip, -np.maximum(hole, along - .4))
    opening = np.maximum(np.abs(along - .055) - .012, across - .10)
    ring = painted(WHITE, (lambda p: p[..., 1] < -.415, STEEL),
                   (in_ellipsoid(vector(-.13, .73, .25), vector(.115, .052, .12)), MESH))
    return [(body, ring), (tip, RUBBER), (opening, MESH)]


def bud_without_tip(points):
    """Short stem, a round head and a black opening for the ear."""
    head = ellipsoid(points, vector(.02, .60, .02), vector(.325, .29, .27))
    nose = ellipsoid(points, vector(.17, .53, .12), vector(.20, .21, .19))
    body = join(join(head, nose, .12), stem(points, -.12, .52, -.42, .088), .09)
    paint = painted(WHITE, (lambda p: p[..., 1] < -.415, STEEL),
                    (in_ellipsoid(vector(.275, .53, .22), vector(.062, .135, .16)), MESH),
                    (in_ellipsoid(vector(-.03, .67, .27), vector(.06, .045, .12)), MESH))
    return [(body, paint)]


def bud_with_long_stem(points):
    head = ellipsoid(points, vector(.03, .66, .02), vector(.27, .235, .23))
    nose = ellipsoid(points, vector(.17, .62, .08), vector(.15, .165, .15))
    body = join(join(head, nose, .10), stem(points, -.115, .62, -.50, .078), .10)
    paint = painted(WHITE, (lambda p: p[..., 1] < -.495, STEEL),
                    (in_ellipsoid(vector(.255, .63, .16), vector(.05, .085, .12)), MESH),
                    (in_ellipsoid(vector(-.06, .79, .16), vector(.06, .03, .12)), MESH))
    return [(body, paint)]


# ---- cases ----

def case(width, height, corner, lid):
    """A closed case. `lid` is the height of the lid. A small green light is at the front."""
    def parts(points):
        body = rounded_slab(points, vector(0, 0, 0), (width, height, .46), corner, .17)
        seam = height / 2 - lid
        gap = np.maximum(np.abs(points[..., 1] - seam) - .004, -body - .012)
        body = np.maximum(body, -gap)
        light = ellipsoid(points, vector(0, seam - .17, .228), vector(.016, .016, .01))
        return [(body, WHITE), (light, Material((.25, .95, .35), gloss=0))]
    return parts


# ---- headphones ----

def headphones(frame, cushion, cloth, metal):
    """A headband with two ear cups. The cups are turned to the front, so that their outer side shows."""
    lean, turn = np.radians(14), np.radians(38)

    def cup_view(side):
        """The points in the coordinates of a cup: x goes to the outside."""
        x, y, z = np.moveaxis(side - vector(.53, -.36, 0), -1, 0)
        x, y = x * np.cos(lean) - y * np.sin(lean), x * np.sin(lean) + y * np.cos(lean)
        return np.stack([x * np.cos(turn) + z * np.sin(turn), y, z * np.cos(turn) - x * np.sin(turn)], -1)

    def parts(points):
        side = points.copy()
        side[..., 0] = np.abs(side[..., 0])  # both sides are the same
        band = arc(points, vector(0, .22, 0), .56, (.042, .042, .11), 6, 174)
        pad = arc(points, vector(0, .22, 0), .532, (.05, .05, .09), 38, 142)
        arm = capsule(side, vector(.557, .28, 0), vector(.585, -.10, 0), .019)
        cup_points = cup_view(side)
        cup = ellipsoid(cup_points, vector(.03, 0, 0), vector(.15, .335, .265))
        cup = np.maximum(cup, -.02 - cup_points[..., 0])  # flat at the side of the ear
        inner = rounded_slab(cup_points[..., [2, 1, 0]], vector(0, 0, -.09), (.47, .62, .15), .22, .07)
        return [(band, frame), (pad, cloth), (arm, metal), (cup, frame), (inner, cushion)]
    return parts


def bud_without_stem(points):
    direction = unit(vector(.80, -.32, .5))
    body = join(ellipsoid(points, vector(-.12, .08, 0), vector(.30, .25, .22)),
                ellipsoid(points, vector(.05, .0, .08), vector(.19, .19, .18)), .08)
    end = vector(.05, 0, .08) + direction * .24
    along = (points - end) @ direction
    across = length(points - end - along[..., None] * direction)
    tip = (length(np.stack([along / .11, across / .17], -1)) - 1) * .11
    button = ellipsoid(points, vector(-.20, .11, .195), vector(.085, .085, .03))
    return [(body, GRAPHITE), (tip, DARK_RUBBER), (button, STEEL)]


def bud_with_hook(points):
    hook = arc(points, vector(.06, .30, 0), .30, (.045, .045, .05), 20, 215)
    body = join(ellipsoid(points, vector(-.13, .02, 0), vector(.24, .19, .17)), hook, .07)
    direction = unit(vector(.8, -.35, .5))
    end = vector(-.02, -.02, .06) + direction * .22
    along = (points - end) @ direction
    across = length(points - end - along[..., None] * direction)
    tip = (length(np.stack([along / .10, across / .14], -1)) - 1) * .10
    button = ellipsoid(points, vector(-.18, .03, .15), vector(.07, .07, .03))
    return [(body, GRAPHITE), (tip, DARK_RUBBER), (button, STEEL)]


def pair(parts, distance):
    """The left and the right earbud beside each other, in one picture."""
    def both(points):
        return parts(points - vector(-distance, 0, 0)) + mirrored(parts)(points - vector(distance, 0, 0))
    return both


BUDS = {"pro": bud_with_tip, "open": bud_without_tip, "classic": bud_with_long_stem}
CASES = {"pro": case(1.42, 1.06, .40, .33), "open": case(1.16, 1.06, .36, .33), "classic": case(.84, 1.06, .27, .27)}
HEADPHONES = {
    "max": headphones(SAND, CLOTH, CLOTH, STEEL),
    "solo": headphones(GRAPHITE, DARK_RUBBER, DARK_RUBBER, GRAPHITE),
    "beats": pair(bud_without_stem, .46),
    "power": pair(bud_with_hook, .46),
}


def draw_bud(name, side, height):
    parts = BUDS[name] if side == "l" else mirrored(BUDS[name])
    turn = -14 if side == "l" else 14
    return _cut(render(parts, height, height, height / 1.45, center=(0, .18), turn=turn, tilt=6))


def draw_case(name, height):
    return _cut(render(CASES[name], round(height * 1.5), round(height * 1.1), height / 1.06, tilt=5))


def draw_headphones(name, height):
    size = round(height * 1.35)
    is_large = name in ("max", "solo")
    return _cut(render(HEADPHONES[name], size if is_large else size * 2, size, height / (1.62 if is_large else .85),
                       center=(0, .06), tilt=4))


def _cut(picture):
    return picture.crop(picture.getchannel("A").point(lambda a: 255 if a > 8 else 0).getbbox())
