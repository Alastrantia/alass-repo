"""The glass battery that the earbuds stand on. iOS 6 used the same idea for its own Bluetooth headset."""
import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

SCALE = 4  # draw large, then make it small: this gives smooth edges
WIDTH, HEIGHT, SLANT, MARGIN = 168, 28, 26, 20  # pixels

# Colours from the top edge to the bottom edge: a dark rim, a bright upper half, a darker lower half
GREEN = [(.13, (30, 200, 30)), (.17, (118, 250, 112)), (.50, (52, 200, 46)), (.505, (0, 172, 0)),
         (.76, (22, 208, 18)), (.80, (120, 250, 135)), (.88, (130, 252, 146))]
RED = [(.13, (200, 20, 16)), (.17, (255, 128, 118)), (.50, (228, 52, 44)), (.505, (198, 6, 2)),
       (.76, (232, 26, 20)), (.80, (255, 134, 126)), (.88, (255, 140, 132))]
WHITE, BLACK = (255, 255, 255), (0, 0, 0)


def gradient(stops, position):
    """The colour at each position (0 to 1) between the stops [(position, colour)]."""
    places = [place for place, _ in stops]
    return np.stack([np.interp(position, places, [color[k] for _, color in stops]) for k in range(3)], -1)


class Bar:
    """A picture of a slanted bar. Each layer goes over the earlier layers."""

    def __init__(self):
        rows, columns = np.mgrid[0:(HEIGHT + 2 * MARGIN) * SCALE, 0:(WIDTH + 2 * MARGIN) * SCALE].astype(float)
        self.x = columns / SCALE - MARGIN
        self.depth = (rows / SCALE - MARGIN) / HEIGHT  # 0 at the top edge, 1 at the bottom edge
        self.left, self.right = SLANT * (1 - self.depth), WIDTH - SLANT * self.depth
        self.color, self.alpha = np.zeros((*rows.shape, 3)), np.zeros(rows.shape)

    def inside(self, top=0, bottom=1, inset=0):
        return ((self.depth >= top) & (self.depth < bottom) &
                (self.x >= self.left + inset) & (self.x < self.right - inset))

    def add(self, where, color, alpha):
        alpha = np.where(where, alpha, 0.0)
        total = alpha + self.alpha * (1 - alpha)
        below = (self.alpha * (1 - alpha))[..., None]
        self.color = (np.asarray(color) * alpha[..., None] + self.color * below) / np.maximum(total, 1e-6)[..., None]
        self.alpha = total

    def picture(self):
        pixels = np.dstack([self.color, self.alpha * 255]).clip(0, 255).astype(np.uint8)
        return Image.fromarray(pixels, "RGBA").resize((WIDTH + 2 * MARGIN, HEIGHT + 2 * MARGIN), Image.LANCZOS)


def glass():
    """The empty battery."""
    bar = Bar()
    bar.add(bar.inside(), BLACK, .35)
    bar.add(bar.inside(0, .09), WHITE, .30)
    bar.add(bar.inside(.93, 1), WHITE, .22)
    is_side = (bar.x < bar.left + 1.6) | (bar.x > bar.right - 1.6)
    bar.add(bar.inside() & is_side, WHITE, .34)
    bar.add(bar.inside(.17, .52, 3), WHITE, np.interp(bar.depth, [.17, .52], [.34, .17]))
    bar.add(bar.inside(.74, .90, 3), WHITE, np.interp(bar.depth, [.74, .90], [.10, .20]))
    return bar.picture()


def charge(stops, glow, end=None):
    """The full battery in one colour, with a glow. With `end`, it stops there with a bright edge."""
    bar = Bar()
    body, color = bar.inside(.13, .88, 2.2), gradient(stops, bar.depth)
    if end:
        body &= bar.x < end
        color = np.where((bar.x > end - 1.6)[..., None], color * .35 + 255 * .65, color)
    bar.add(body, color, 1.0)
    picture = bar.picture()
    alpha = picture.getchannel("A")
    wide = alpha.filter(ImageFilter.GaussianBlur(9)).point(lambda a: a * .55)
    near = alpha.filter(ImageFilter.GaussianBlur(3)).point(lambda a: a * .5)
    result = Image.new("RGBA", picture.size, glow + (0,))
    result.putalpha(ImageChops.lighter(wide, near))
    result.alpha_composite(picture)
    return result


def charge_end(stops, glow):
    """Only the bright edge. The app puts it at the end of the charge."""
    middle = WIDTH // 2
    return charge(stops, glow, middle).crop((MARGIN + middle - 2, 0, MARGIN + middle + 26, HEIGHT + 2 * MARGIN))


def bolt():
    """The sign for "is charging"."""
    size, corners = (16, 28), ((10, 1), (2, 14), (7.4, 14), (5.4, 25), (14, 10.6), (8.4, 10.6))
    shape = Image.new("L", (size[0] * 8, size[1] * 8))
    ImageDraw.Draw(shape).polygon([(x * 8, y * 8) for x, y in corners], fill=255)
    shape = shape.resize(size, Image.LANCZOS)
    result = Image.new("RGBA", size)
    result.putalpha(shape.point(lambda a: a * .9))  # the shadow
    rows = np.linspace(0, 1, size[1])[:, None] * np.ones((1, size[0]))
    color = Image.fromarray(gradient([(0, (170, 255, 150)), (1, (60, 225, 50))], rows).astype(np.uint8), "RGB")
    lower = Image.new("L", size)
    lower.paste(shape, (0, 2))
    color.putalpha(lower)
    result.alpha_composite(color)
    return result
