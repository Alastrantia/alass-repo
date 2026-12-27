"""The controls of the black player: faceplate, transport keys, icons, sliders and AirPlay."""
import numpy as np

from glyphs import engraved, glyph, lit, polygons, silver
from kit import (clear, coverage, drop_shadow, gradient, hex_color, inner_shadow, lobes, paint, polar,
                 rounded_rect_distance, save, shift)
from materials import turned

# file name, F7 icon name, icon size
STRIP_ICONS = (('shuffle', 'shuffle', 40), ('repeat', 'repeat', 40), ('repeat1', 'repeat_1', 40),
               ('radio', 'dot_radiowaves_left_right', 46), ('add', 'plus', 38), ('have', 'checkmark_alt', 40),
               ('more', 'ellipsis', 42), ('lyrics', 'text_alignleft', 38), ('moon', 'moon_fill', 34),
               ('get', 'arrow_down_to_line', 36))


def draw():
    """Draw all player control pictures."""
    draw_faceplate()
    draw_transport_keys()
    draw_strip_icons()
    draw_bar_icons()
    draw_volume_slider()
    draw_position_slider()
    draw_output_icons()


def draw_faceplate():
    """Draw the surface under the cover, 320 x 96 pt, one surface without lines."""
    plate = gradient(640, 192, [(0, '#2b2c2e'), (.5, '#1b1c1e'), (1, '#0c0c0d')])
    plate[0:1, :, :3] = 0
    save(plate, 'faceplate')


def draw_transport_keys():
    """Draw play, pause, next and previous, normal and pressed (amber)."""
    size = 88

    def triangle(left, right, top=20, bottom=68):
        """Return the three points of a triangle that points to the right."""
        return [(left, top), (left, bottom), (right, (top + bottom) / 2)]

    play = polygons(size, size, [triangle(24, 70, 17, 71)], .8)
    pause = polygons(size, size, [[(24, 19), (38, 19), (38, 69), (24, 69)],
                                  [(50, 19), (64, 19), (64, 69), (50, 69)]], .8)
    skip = polygons(size, size, [triangle(12, 42, 25, 63), triangle(41, 71, 25, 63),
                                 [(71, 25), (77, 25), (77, 63), (71, 63)]], .6)
    signs = {'play': play, 'pause': pause, 'next': skip, 'prev': skip[:, ::-1]}
    for name, mask in signs.items():
        save(silver(mask, '#ffffff', '#b4b6ba'), 't-' + name)
        pressed = lit(mask, '#ffd98a', '#ff9410', blur=7, opacity=.8)
        save(paint(clear(size, size), pressed), 't-' + name + '-down')


def draw_strip_icons():
    """Draw the small icons on the black glass, normal (white) and on (amber)."""
    for name, icon, size in STRIP_ICONS:
        mask = glyph(icon, 64, size)
        if name == 'more':
            mask = shift(mask, 0, 5)
        save(silver(mask), 's-' + name)
        save(lit(mask), 's-' + name + '-on')
    play = polygons(64, 64, [[(20, 14), (20, 50), (50, 32.0)]], .6)
    pause = polygons(64, 64, [[(19, 15), (28, 15), (28, 49), (19, 49)],
                              [(36, 15), (45, 15), (45, 49), (36, 49)]], .6)
    save(silver(play), 's-play')
    save(silver(pause), 's-pause')


def raised_icon(name, size, color='#ffffff', shadow_opacity=.5):
    """Return a 48 x 48 icon with a shadow above it."""
    mask = glyph(name, 48, size)
    picture = clear(48, 48)
    drop_shadow(picture, mask, -2, 0, shadow_opacity)
    return paint(picture, color, mask)


def draw_bar_icons():
    """Draw the icons of the black bar and of the search field."""
    save(raised_icon('arrow_left', 38), 'n-back')
    save(paint(clear(32, 32), '#8d9299', glyph('search', 32, 28)), 'mag')
    save(raised_icon('list_bullet', 36), 'n-list')


def volume_groove(width, stops):
    """Return the groove of the volume slider."""
    distance = rounded_rect_distance(width, 20, 1, 4, width - 1, 16, 6)
    mask = coverage(distance)
    groove = clear(width, 20)
    paint(groove, '#ffffff', shift(mask, 0, 2), .14)
    paint(groove, gradient(width, 20, stops), mask)
    inner_shadow(groove, mask, 3, 2, '#000000', .6)
    return paint(groove, '#000000', np.clip(mask - coverage(distance + 1.6), 0, 1), .8)


def draw_volume_slider():
    """Draw the groove (amber left of the knob) and the aluminum knob with its light."""
    save(volume_groove(24, [(0, '#e07d00'), (1, '#ffbe4d')]), 'vol-min')
    save(volume_groove(24, [(0, '#0b0b0c'), (1, '#2b2c2f')]), 'vol-max')
    size = 60
    radius, angle = polar(size, size, 30, 29)
    mask = coverage(radius - 24)
    knob = clear(size, size)
    drop_shadow(knob, mask, 3, 3, .6)
    paint(knob, gradient(size, size, [(.1, '#fdfdfe'), (.9, '#8d9298')]), mask)
    face = coverage(radius - 21.5)
    paint(knob, turned(size, size, 30, 29, '#c5c9ce', .03, .0, 17), face)
    paint(knob, '#000000', np.clip(mask - coverage(radius - 23), 0, 1), .45)
    save(knob, 'knob')
    shine = clear(size, size)
    paint(shine, '#ffffff', np.clip(lobes(angle, (-1.57, 1.57), 7) * .85, 0, 1) * face)
    paint(shine, '#000000', np.clip(lobes(angle, (0, 3.14159), 5) * .30, 0, 1) * face)
    save(shine, 'knob-light')


def position_slot(stops, width=8):
    """Return the slot of the position slider."""
    slot = gradient(width, 12, [(0, '#000000'), (1, '#000000')])
    slot[2:10] = gradient(width, 8, stops)
    slot[2:4, :, :3] *= .55
    slot[11:12, :, :3] = hex_color('#46474a')
    return slot


def draw_position_slider():
    """Draw the slot between cover and faceplate, and its small knob."""
    save(position_slot([(0, '#e07d00'), (1, '#ffbe4d')]), 'pos-min')
    save(position_slot([(0, '#17181a'), (1, '#2d2e31')]), 'pos-max')
    size = 52
    radius, _ = polar(size, size, 26, 25)
    mask = coverage(radius - 16)
    knob = clear(size, size)
    drop_shadow(knob, mask, 3, 3, .7)
    paint(knob, gradient(size, size, [(.2, '#ffffff'), (.8, '#8d9298')]), mask)
    paint(knob, turned(size, size, 26, 25, '#ccd0d4', .02, .22, 3, 8), coverage(radius - 13.8))
    paint(knob, '#000000', np.clip(mask - coverage(radius - 15), 0, 1), .45)
    save(knob, 'pos-knob')


def airplay_mask():
    """Return the AirPlay sign: a screen with a triangle in front of it."""
    width, height = 88, 80
    frame = coverage(np.abs(rounded_rect_distance(width, height, 25, 22, 63, 50, 4)) - 2)
    triangle = polygons(width, height, [[(44, 41), (57, 58), (31, 58)]], .7)
    gap = polygons(width, height, [[(44, 34), (63, 59), (63, 62), (25, 62), (25, 59)]])
    return np.maximum(frame * (1 - gap), triangle)


def draw_output_icons():
    """Draw the signs for volume, AirPlay and the two speaker sizes."""
    save(raised_icon('speaker_fill', 34, '#7d8086', .6), 'vol-icon')
    mask = airplay_mask()
    for suffix, color in (('', '#f1f2f4'), ('-down', '#8a8d92')):
        picture = clear(88, 80)
        drop_shadow(picture, mask, -2, 0, .6)
        save(paint(picture, color, mask), 'airplay' + suffix)
    save(lit(mask), 'airplay-on')
    for name, icon in (('spk-lo', 'speaker_fill'), ('spk-hi', 'speaker_3_fill')):
        save(engraved(glyph(icon, 40, 30), '#3a3d41', '#6a6e74', .7), name)
