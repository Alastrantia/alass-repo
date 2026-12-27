"""Default.png: the empty list of chats, so that the start looks immediate.

It uses the pictures in res/, so draw the leather and the paper before this.
"""
import os

from PIL import Image

from kit import RES


def picture(name):
    """Load a @2x picture from res/."""
    return Image.open(os.path.join(RES, name + '@2x.png')).convert('RGBA')


def draw():
    """Draw one picture for each screen: iPhone 4 and 4S, iPhone 5, and phones without Retina."""
    save(draw_screen(960), 'Default@2x.png')
    save(draw_screen(1136), 'Default-568h@2x.png')  # iOS uses the full iPhone 5 screen only with this file
    save(draw_screen(960).resize((320, 480), Image.LANCZOS), 'Default.png')


def save(image, name):
    image.save(os.path.join(RES, name))


def draw_screen(height):
    """Status bar, navigation bar and an empty page."""
    screen = Image.new('RGBA', (640, height), (0, 0, 0, 255))
    screen.paste(picture('page').crop((0, 0, 640, height - 128)), (0, 128))
    screen.alpha_composite(picture('bar'), (0, 40))
    screen.alpha_composite(picture('torn'), (0, 128))
    return screen.convert('RGB')
