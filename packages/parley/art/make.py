"""Draws all pictures of the app into res/.

Usage: make.py [part ...]
The parts are: leather paper bubbles signs icon launch. With no part, it draws all of them.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, '../../../shared/art')]

import bubbles  # noqa: E402
import icon  # noqa: E402
import launch  # noqa: E402
import leather  # noqa: E402
import paper  # noqa: E402
import signs  # noqa: E402

PARTS = {'leather': leather.draw, 'paper': paper.draw, 'bubbles': bubbles.draw, 'signs': signs.draw,
         'icon': icon.draw, 'launch': launch.draw}


def main():
    """Draw the parts that the command line names."""
    for part in sys.argv[1:] or PARTS:
        PARTS[part]()
        print(part, 'ok')


if __name__ == '__main__':
    main()
