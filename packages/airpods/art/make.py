#!/usr/bin/env python3
"""Draws all pictures in ../res. All of them are for the Retina display (@2x).

You can have your own pictures in ../res.local. The build tool then uses them for your phone, but
not for the packages that others download.
"""
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

import battery
import noise
import products

RES = Path(__file__).resolve().parent.parent / "res"
BUD_HEIGHT, CASE_HEIGHT, REFLECTION = 128, 104, 34

# APModel.m uses these names.
HEADPHONES = {"max": 152, "solo": 152, "beats": 78, "power": 96}  # name and height


def save(picture, name):
    picture.save(RES / f"{name}@2x.png", optimize=True)


def with_reflection(picture):
    """Add a weak mirror image below. In the app, the glass battery covers it."""
    result = Image.new("RGBA", (picture.width + 8, picture.height + REFLECTION))
    mirror = picture.transpose(Image.FLIP_TOP_BOTTOM).crop((0, 0, picture.width, REFLECTION))
    fade = np.linspace(.42, 0, REFLECTION)[:, None]
    mirror.putalpha(Image.fromarray((np.asarray(mirror.getchannel("A")) * fade).astype(np.uint8)))
    result.alpha_composite(mirror, (4, picture.height))
    result.alpha_composite(picture, (4, 0))
    return result


def make_batteries():
    save(battery.glass(), "slab")
    for name, stops, glow in (("green", battery.GREEN, (40, 255, 40)), ("red", battery.RED, (255, 40, 30))):
        save(battery.charge(stops, glow), f"slab-{name}")
        save(battery.charge_end(stops, glow), f"slab-{name}-cap")
    save(battery.bolt(), "bolt")


def make_noise_modes():
    for mode in noise.MODES:
        save(noise.large(mode), f"hud-{mode}")
        for is_on in (False, True):
            on = "-on" if is_on else ""
            save(noise.segment(mode, is_on), f"seg-{mode}{on}")
            save(noise.list_picture(mode, is_on), f"list-{mode}{on}")
            for is_pressed in (False, True):
                save(noise.round_button(mode, is_on, is_pressed), f"round-{mode}{on}{'-down' if is_pressed else ''}")


def make_earbuds(model):
    for side in ("l", "r"):
        picture = products.draw_bud(model, side, round(BUD_HEIGHT * 1.09))
        save(with_reflection(picture), f"{model}-{side}")
    save(with_reflection(products.draw_case(model, CASE_HEIGHT)), f"{model}-c")


def make_headphones(name):
    save(with_reflection(products.draw_headphones(name, HEADPHONES[name])), name)


def make_icon():
    """The icon of the row in Settings."""
    scale, size = 4, 58
    big = size * scale
    rows = np.linspace(0, 1, big)[:, None].repeat(big, 1)
    color = battery.gradient([(0, (128, 140, 158)), (.5, (72, 84, 104)), (1, (36, 44, 60))], rows)
    icon = Image.fromarray(color.astype(np.uint8), "RGB").convert("RGBA")
    for side, x in (("l", 17), ("r", 41)):
        bud = products.draw_bud("pro", side, 42 * scale)
        icon.alpha_composite(bud, (round(x * scale - bud.width / 2), 10 * scale))
    columns = np.linspace(-1, 1, big)[None, :].repeat(big, 0)
    shine = np.where(rows < .5 - .1 * columns ** 2, (.34 - .26 * rows) * 255, 0).astype(np.uint8)
    gloss = Image.new("RGBA", icon.size, (255, 255, 255, 0))
    gloss.putalpha(Image.fromarray(shine))
    icon.alpha_composite(gloss)
    corners = Image.new("L", icon.size)
    ImageDraw.Draw(corners).rounded_rectangle((0, 0, big - 1, big - 1), 10 * scale, fill=255)
    icon.putalpha(corners)
    save(icon.resize((size, size), Image.LANCZOS), "icon")


if __name__ == "__main__":
    RES.mkdir(exist_ok=True)
    with ProcessPoolExecutor(4) as pool:
        jobs = [pool.submit(make_batteries), pool.submit(make_noise_modes), pool.submit(make_icon)]
        jobs += [pool.submit(make_earbuds, model) for model in products.BUDS]
        jobs += [pool.submit(make_headphones, name) for name in HEADPHONES]
        for job in jobs:
            job.result()
