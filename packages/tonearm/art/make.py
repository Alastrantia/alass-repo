"""Draws all pictures of the app into res/.

Usage: make.py [part ...]
The parts are: chrome deck meters tapes misc icon launch. With no part, it draws all of them.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, '../../../shared/art')]

import chrome  # noqa: E402
import controls  # noqa: E402
import deck  # noqa: E402
import icon  # noqa: E402
import launch  # noqa: E402
import meters  # noqa: E402
import shelf  # noqa: E402
import tapes  # noqa: E402


def draw_misc():
    """Draw the player controls, the shelf and the small pictures."""
    controls.draw()
    shelf.draw()


PARTS = {'chrome': chrome.draw, 'deck': deck.draw, 'meters': meters.draw, 'tapes': tapes.draw,
         'misc': draw_misc, 'icon': icon.draw, 'launch': launch.draw}


def main():
    """Draw the parts that the command line names."""
    for part in sys.argv[1:] or PARTS:
        PARTS[part]()
        print(part, 'ok')


if __name__ == '__main__':
    main()
