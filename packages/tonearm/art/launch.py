"""Default.png: the empty app, so that the start looks immediate.

It uses the bar pictures from res/, so draw the chrome before this.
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
    """Status bar, navigation bar, empty rows and tab bar."""
    screen = Image.new('RGBA', (640, height), (233, 234, 236, 255))
    screen.paste((0, 0, 0, 255), (0, 0, 640, 40))  # status bar
    for y in range(128, height - 98, 100):  # the lines between the rows
        screen.paste((198, 199, 201, 255), (0, y + 98, 640, y + 99))
        screen.paste((255, 255, 255, 255), (0, y + 99, 640, y + 100))
    navigation_bar = picture('navbar')
    shadow = picture('navbar-shadow')
    tab_bar = picture('tabbar')
    screen.alpha_composite(navigation_bar.resize((640, 88)), (0, 40))
    screen.alpha_composite(shadow.resize((640, shadow.height)), (0, 128))
    screen.alpha_composite(tab_bar.resize((640, 98)), (0, height - 98))
    return screen.convert('RGB')
