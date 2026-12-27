"""The library "chrome": bars, keys, segments, tab icons and the parts of the lists.

See DESIGN.md: the library is silver with engraved signs, the player is black. Pressed in = selected.
"""
import numpy as np

from glyphs import glyph, polygons, tinted
from kit import (circle_distance, clear, coverage, gradient, hex_color, inner_shadow, paint, polar,
                 rounded_rect_distance, save, shift, solid)
from materials import brushed, linen

INK = [(0, '#6b6d70'), (1, '#3f4144')]  # the color of signs that are engraved into silver

# name: (top color, bottom color, rim color, highlight color, highlight opacity)
KEY_STYLES = {
    'btn': ('#fafafb', '#d2d4d7', '#85878a', '#ffffff', .85),
    'btn-done': ('#ffc056', '#ec8f10', '#a86000', '#ffffff', .55),
    'nowbtn': ('#77797d', '#3d3f42', '#28292b', '#ffffff', .35),
    'btn-k': ('#48494c', '#1f2022', '#000000', '#ffffff', .22),
}


def draw():
    """Draw all chrome pictures."""
    draw_bars()
    draw_keys()
    draw_tab_icons()
    draw_list_parts()


def draw_bars():
    """Draw the navigation bars and the tab bar."""
    bar = brushed(640, 88, [(0, '#f7f7f8'), (.5, '#eaebed'), (1, '#d9dbdd')], .005, 1)
    bar[0:2, :, :3] = 1
    bar[-2:-1, :, :3] = hex_color('#c9cbcd')
    bar[-1:, :, :3] = hex_color('#96989b')
    save(bar, 'navbar')

    black_bar = gradient(640, 88, [(0, '#3b3c3f'), (.06, '#2c2d2f'), (1, '#0e0e0f')])
    black_bar[0:1, :, :3] = hex_color('#5b5c60')
    black_bar[-1:, :, :3] = 0
    save(black_bar, 'navbar-k')

    shadow = clear(4, 8)
    for row in range(8):
        shadow[row, :, 3] = .20 * (1 - row / 8) ** 1.8
    save(shadow, 'navbar-shadow')

    tab_bar = gradient(640, 98, [(0, '#f8f8f9'), (.45, '#e9eaec'), (1, '#d6d8da')])
    tab_bar[0:1, :, :3] = hex_color('#96989b')
    tab_bar[1:3, :, :3] = 1
    save(tab_bar, 'tabbar')

    selected = gradient(160, 98, [(0, '#9fa1a4'), (.12, '#b3b5b8'), (.6, '#c9cbce'), (1, '#d3d5d7')])
    inner_shadow(selected, np.ones((98, 160), np.float32), 5, 5, '#000000', .30)
    selected[0:1, :, :3] = hex_color('#7f8184')
    save(selected, 'tab-sel')

    divider = clear(4, 98)
    divider[2:, 0:1, :3] = hex_color('#a7a9ac')
    divider[2:, 0:1, 3] = 1
    divider[2:, 1:2, :3] = 1
    divider[2:, 1:2, 3] = .9
    save(divider, 'tab-div')


def key(mask, rim, name, down):
    """Return one key of the given style, up or pressed down."""
    height, width = mask.shape
    top, bottom, rim_color, highlight, highlight_opacity = KEY_STYLES[name]
    picture = clear(width, height)
    paint(picture, '#ffffff', shift(mask, 0, 2), .10 if name == 'btn-k' else .85)
    stops = [(0, top), (1, bottom)]
    if down:
        # A pressed key is darker, and its gradient turns around.
        darken = .80 if name == 'btn' else .62
        stops = [(position, '#%02x%02x%02x' % tuple(int(v * 255 * darken) for v in hex_color(code)))
                 for position, code in ((0, bottom), (1, top if name == 'btn' else bottom))]
    paint(picture, gradient(width, height, stops), mask)
    if down:
        inner_shadow(picture, mask, 4, 3, '#000000', .45)
    else:
        inner_shadow(picture, mask, 3, .5, highlight, highlight_opacity)
    return paint(picture, rim_color, rim, 1)


def draw_keys():
    """Draw the keys (they stretch, 30 pt high), the arrow keys and the segmented control."""
    width, height = 32, 62
    distance = rounded_rect_distance(width, height, 1, 1, width - 1, 59, 10)
    mask = coverage(distance)
    rim = np.clip(coverage(distance) - coverage(distance + 1.5), 0, 1)
    for name in ('btn', 'btn-done', 'btn-k'):
        for down in (0, 1):
            save(key(mask, rim, name, down), name + ('-down' if down else ''))
    draw_arrow_keys()
    draw_segments(mask, rim)


def draw_arrow_keys():
    """Draw the Back keys and the "Now Playing" key, which points to the right."""
    width, height = 58, 62
    tip = 22

    def arrow_mask(inset):
        """Return the arrow shape, made smaller by inset pixels."""
        points = [(1.5 + inset * 1.3, 30), (tip + inset * .4, 1.5 + inset),
                  (width - 1.5 - inset, 1.5 + inset), (width - 1.5 - inset, 58.5 - inset),
                  (tip + inset * .4, 58.5 - inset)]
        return polygons(width, height, [points], 5)

    arrows = (('back', 'btn', 0), ('back-k', 'btn-k', 0), ('nowbtn', 'nowbtn', 1))
    for out_name, style, to_the_right in arrows:
        for down in (0, 1):
            rim = np.clip(arrow_mask(0) - arrow_mask(1.5), 0, 1)
            picture = key(arrow_mask(0), rim, style, down)
            if to_the_right:
                picture = picture[:, ::-1]
            save(picture, out_name + ('-down' if down else ''))


def draw_segments(mask, rim):
    """Draw the segmented control. The selected segment is pressed in."""
    width, height = 32, 62
    save(key(mask, rim, 'btn', 0), 'seg')
    selected = clear(width, height)
    paint(selected, '#ffffff', shift(mask, 0, 2), .85)
    paint(selected, gradient(width, height, [(0, '#a4a6a9'), (1, '#c8cacd')]), mask)
    inner_shadow(selected, mask, 4, 4, '#000000', .38)
    paint(selected, '#6f7174', rim)
    save(selected, 'seg-on')
    divider = clear(2, 60)
    divider[2:57, :, :3] = hex_color('#85878a')
    divider[2:57, :, 3] = 1
    save(divider, 'seg-div')


def cassette_glyph(size=60):
    """Return the mask of the Mixtapes tab icon."""
    body = coverage(rounded_rect_distance(size, size, 3, 13, 57, 49, 6))
    window = coverage(rounded_rect_distance(size, size, 13, 23, 47, 37, 7))
    mask = body - window
    for center_x in (20.5, 39.5):  # the two wheels
        wheel = coverage(circle_distance(size, size, center_x, 30, 5))
        hole = coverage(circle_distance(size, size, center_x, 30, 1.9))
        mask = np.maximum(mask, wheel - hole)
    notch = polygons(size, size, [[(16, 49.5), (19, 43.5), (41, 43.5), (44, 49.5)]])
    return np.clip(mask - notch * .999, 0, 1)


def record_glyph(size=60):
    """Return the mask of the Albums tab icon."""
    radius, angle = polar(size, size, 30, 30)
    disc = coverage(radius - 25) - coverage(radius - 10.5) * .999
    label = coverage(radius - 8.5) - coverage(radius - 2.4)
    mask = disc + label
    grooves = coverage(np.abs(radius - 15) - .9) + coverage(np.abs(radius - 20) - .9)
    return np.clip(mask - grooves * (np.abs(np.sin(angle * 1 - .6)) > .35) * .85, 0, 1)


def cut_in(mask, stops=INK, lift=.95):
    """Return a sign engraved into silver."""
    height, width = mask.shape
    picture = clear(width, height)
    paint(picture, '#ffffff', shift(mask, 0, 2), lift)
    paint(picture, tinted(np.ones_like(mask), stops), mask)
    return inner_shadow(picture, mask, 2, 1.2, '#000000', .35)


def draw_tab_icons():
    """Draw the tab icons, the bar icons and the sign of the empty page."""
    icons = {'search': glyph('search', 60, 48), 'songs': glyph('music_note_2', 60, 52),
             'albums': record_glyph(), 'mixtapes': cassette_glyph()}
    for name, mask in icons.items():
        save(cut_in(mask), 'tab-' + name)
        save(cut_in(mask, [(0, '#4b4d50'), (1, '#232427')], .7), 'tab-' + name + '-on')
    save(cut_in(glyph('gear_alt_fill', 48, 38, -1)), 'n-gear')
    save(cut_in(glyph('shuffle', 48, 34, -1)), 'n-shuffle')
    save(cut_in(glyph('shuffle', 56, 36)), 'shuffle-row')
    pale = [(0, '#b4b6b9'), (1, '#c6c8cb')]
    save(cut_in(glyph('music_note_2', 180, 150), pale, 1), 'empty-songs')


def draw_list_parts():
    """Draw the backgrounds, fields and small signs of the lists."""
    header = gradient(4, 44, [(0, '#dfe1e3'), (1, '#c8cacd')])
    header[0:1, :, :3] = hex_color('#ffffff')
    header[-1:, :, :3] = hex_color('#a3a5a8')
    save(header, 'header')
    selection = gradient(4, 110, [(0, '#ffbf52'), (1, '#ee8a08')])
    selection[0:2, :, :3] = hex_color('#ffd68c')
    selection[-2:, :, :3] = hex_color('#c96f00')
    save(selection, 'cell-sel')
    search_bar = gradient(640, 88, [(0, '#dfe1e3'), (1, '#c8cacd')])
    search_bar[0:1, :, :3] = 1
    search_bar[-1:, :, :3] = hex_color('#96989b')
    save(search_bar, 'searchbar')
    # The background behind the header of an album or a cassette.
    head = gradient(4, 230, [(0, '#9a9c9f'), (.55, '#c3c5c8'), (1, '#dfe0e2')])
    head[-1:, :, :3] = hex_color('#96989b')
    save(head, 'headgrad')
    reflection = clear(4, 30)
    for row in range(30):
        reflection[row, :, :3] = hex_color('#dfe0e2')
        reflection[row, :, 3] = .55 + .45 * row / 29
    save(reflection, 'reflect')
    draw_fields()
    draw_accessories()
    save(linen(256, '#1d1e20', 5, .012), 'linen')
    save(solid(8, 8, '#d3d5d8'), 'linen-light')


def draw_fields():
    """Draw the search field and the label field."""
    distance = rounded_rect_distance(64, 62, 1, 1, 63, 59, 29)
    mask = coverage(distance)
    field = clear(64, 62)
    paint(field, '#ffffff', shift(mask, 0, 2), .85)
    paint(field, '#ffffff', mask)
    inner_shadow(field, mask, 4, 3, '#000000', .30)
    paint(field, '#85878a', np.clip(mask - coverage(distance + 1.5), 0, 1))
    save(field, 'searchfield')

    distance = rounded_rect_distance(32, 32, 1, 1, 31, 30, 8)
    mask = coverage(distance)
    label = clear(32, 32)
    paint(label, '#ffffff', shift(mask, 0, 1), .8)
    paint(label, '#ffffff', mask)
    inner_shadow(label, mask, 3, 2, '#000000', .28)
    paint(label, '#8f8a78', np.clip(mask - coverage(distance + 1.5), 0, 1))
    save(label, 'labelfield')


def draw_accessories():
    """Draw the signs at the right of a row. They are engraved. Amber only means "playing" or "on"."""
    save(cut_in(glyph('plus', 52, 34), [(0, '#7d7f83'), (1, '#94969a')]), 'acc-add')
    save(cut_in(glyph('checkmark_alt', 52, 32), [(0, '#a9abaf'), (1, '#b7b9bc')]), 'acc-have')
    save(cut_in(glyph('checkmark_alt', 52, 36), [(0, '#c86f00'), (1, '#e08a14')]), 'check-on')
    speaker = glyph('speaker_2_fill', 40, 32)
    playing = clear(40, 40)
    amber = tinted(np.ones_like(speaker), [(0, '#ffb640'), (1, '#e67e00')])
    save(paint(playing, amber, speaker), 'playing')
    chevron = glyph('chevron_right', 28, 26)
    engraved_chevron = paint(clear(28, 28), '#ffffff', shift(chevron, 0, 2), .9)
    save(paint(engraved_chevron, '#7b7d81', chevron), 'chevron')
    save(paint(clear(28, 28), '#ffffff', chevron), 'chevron-w')
