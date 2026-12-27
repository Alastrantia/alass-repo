"""The paper: the page, the torn edge below the bar, cards for code, and the lines of the lists."""
import numpy as np
from scipy.ndimage import gaussian_filter, gaussian_filter1d

from kit import add_light, clear, coverage, gradient, hex_color, inner_shadow, paint, rounded_rect_distance, save, shift, solid

PAPER = '#f8f2e4'
LINE = '#e2d5bd'


def paper(width, height, base=PAPER, seed=21, amount=.0065):
    """Return paper with fine fibres. It repeats without a visible edge."""
    rng = np.random.default_rng(seed)

    def soft(sigma_x, sigma_y):
        blurred = gaussian_filter(rng.standard_normal((height, width)), (sigma_y, sigma_x), mode='wrap')
        return blurred / blurred.std()

    fibres = soft(.6, .6) * .55 + soft(5, .7) * .5 + soft(.7, 5) * .4 + soft(26, 26) * .6
    return add_light(solid(width, height, base), (fibres * amount).astype(np.float32))


def torn_edge(width, depth, seed):
    """Return the lower edge of a torn page: one height for each column. It repeats."""
    rng = np.random.default_rng(seed)
    result = np.zeros(width)
    for sigma, share in ((22, .45), (6, .35), (1.4, .28)):
        wave = gaussian_filter1d(rng.standard_normal(width), sigma, mode='wrap')
        result += wave / wave.std() * share
    return depth + result * depth * .22


def draw_torn_pages():
    """What stays of old pages below the bar, 8 points high."""
    width, height = 640, 18
    picture = clear(width, height)
    rows = np.arange(height)[:, None] + .5
    for depth, shade, seed in ((12.5, .955, 5), (8, 1.0, 8)):
        edge = torn_edge(width, depth, seed)[None, :]
        mask = np.clip(edge - rows + .5, 0, 1).astype(np.float32)
        paint(picture, '#5a3a20', np.clip(gaussian_filter(shift(np.vstack([mask[1:], mask[-1:] * 0]), 0, 2), 1.4), 0, 1), .30)
        sheet = paper(width, height, seed=seed)
        sheet[..., :3] *= shade
        paint(picture, sheet, mask)
        # A torn edge shows the white inside of the paper.
        inside = np.clip(mask - np.clip(edge - 2.2 - rows + .5, 0, 1), 0, 1).astype(np.float32)
        paint(picture, '#fffdf6', inside, .85)
    picture[0, :, 3] = 1
    save(picture, 'torn')


def draw_page():
    page = paper(640, 1136)
    # A page is a little darker at its sides.
    x = np.abs(np.arange(640) - 319.5) / 320
    add_light(page, np.repeat((-.035 * x ** 5)[None, :], 1136, 0).astype(np.float32))
    save(page, 'page')
    save(paper(256, 256), 'paper')


def draw_code_card():
    """A card with a head for the name of the language. Only the middle stretches."""
    width, height = 60, 100
    head = 52
    picture = clear(width, height)
    mask = coverage(rounded_rect_distance(width, height, 2, 1, width - 2, height - 4, 10))
    paint(picture, '#6b4a30', gaussian_filter(shift(mask, 0, 2), 1.6), .28)
    paint(picture, solid(width, height, '#fffdf7'), mask)
    top = mask.copy()
    top[head:] = 0
    paint(picture, gradient(width, height, [(0, '#f3e8d3'), (.5, '#e9dbc1'), (1, '#e9dbc1')]), top)
    line = mask.copy()
    line[:head] = 0
    line[head + 1:] = 0
    paint(picture, '#d3c1a2', line)
    rim = mask - coverage(rounded_rect_distance(width, height, 3, 2, width - 3, height - 5, 9))
    paint(picture, '#c9b594', np.clip(rim, 0, 1), .9)
    # A long program has several rows in the list: a top, middles and a bottom.
    save(picture[:head + 4], 'code-top')
    save(picture[head + 4:head + 12], 'code-middle')
    save(picture[head + 12:], 'code-bottom')


def draw_field():
    """The white field for the text, cut into the leather."""
    width, height = 60, 62
    mask = coverage(rounded_rect_distance(width, height, 1, 1, width - 1, height - 3, 26))
    picture = clear(width, height)
    paint(picture, '#ffd9bd', shift(mask, 0, 2), .45)
    paint(picture, '#fffdf8', mask)
    inner_shadow(picture, mask, 4, 3, '#5a2a12', .42)
    rim = mask - coverage(rounded_rect_distance(width, height, 2, 2, width - 2, height - 4, 25))
    paint(picture, '#5b2512', np.clip(rim, 0, 1), .85)
    save(picture, 'field')

    search = clear(width, height)
    paint(search, '#ffffff', shift(mask, 0, 2), .8)
    paint(search, '#fffefa', mask)
    inner_shadow(search, mask, 3, 2.5, '#6b4a30', .38)
    paint(search, '#b7a283', np.clip(rim, 0, 1), .9)
    save(search, 'search-field')


def draw_lines():
    line = clear(4, 4)
    line[0:2, :, :3], line[0:2, :, 3] = hex_color(LINE), 1
    line[2:4, :, :3], line[2:4, :, 3] = 1, .7
    save(line, 'line')
    selected = gradient(4, 140, [(0, '#e58a63'), (1, '#c65f3b')])
    selected[0:1, :, :3] = hex_color('#b4512f')
    save(selected, 'row-down')


def draw():
    draw_page()
    draw_torn_pages()
    draw_code_card()
    draw_field()
    draw_lines()
