"""The small signs: on the leather (cream), on the paper (brown) and on the round buttons (white)."""
from glyphs import glyph, polygons, tinted
from kit import clear, paint, save, shift

ON_LEATHER = [(0, '#fff6ea'), (1, '#f3d9c0')]
ON_PAPER = [(0, '#b5613f'), (1, '#9c4a2b')]


# The arrow of the font is too thin for the send button.
ARROW = [(30, 13), (46, 30), (41, 35), (33.5, 27.5), (33.5, 47), (26.5, 47), (26.5, 27.5), (19, 35), (14, 30)]


def on_leather(name, sign, size, box=60, dy=0):
    mask = glyph(sign, box, size, dy) if isinstance(sign, str) else polygons(box, box, [sign], .8)
    picture = clear(box, box)
    paint(picture, '#3f1406', shift(mask, 0, -2), .75)
    save(paint(picture, tinted(mask * 0 + 1, ON_LEATHER), mask), name)


def on_paper(name, sign, size, box=40, stops=ON_PAPER):
    mask = glyph(sign, box, size)
    picture = clear(box, box)
    paint(picture, '#ffffff', shift(mask, 0, 2), .9)
    save(paint(picture, tinted(mask * 0 + 1, stops), mask), name)


def draw():
    on_leather('sign-new', 'square_pencil_fill', 38)
    on_leather('sign-settings', 'gear_alt_fill', 38)
    on_leather('sign-camera', 'camera_fill', 42)
    on_leather('sign-send', ARROW, 0)
    on_leather('sign-stop', 'stop_fill', 30)
    on_leather('sign-more', 'chevron_down', 20, 28)
    on_paper('sign-copy', 'doc_on_doc', 32)
    on_paper('sign-share', 'square_arrow_up', 32)
    on_paper('sign-again', 'arrow_clockwise', 32)
    grey = [(0, '#a08b74'), (1, '#8a755f')]
    on_paper('sign-thinking', 'lightbulb_fill', 30, stops=grey)
    on_paper('sign-search', 'globe', 30, stops=grey)
    on_paper('sign-find', 'search', 28, stops=grey)
    on_paper('sign-warning', 'exclamationmark_triangle_fill', 32)
    on_paper('sign-remove', 'xmark_circle_fill', 36, 44, [(0, '#6b4a30'), (1, '#4a2f1c')])
