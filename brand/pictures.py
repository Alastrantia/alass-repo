#!/usr/bin/env python3
"""Makes the pictures of the documents from the recordings in out/recorded/ (see record.py).

    brand/pictures.py [tonearm] [parley] [airpods] [banner]
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from frame import LEFT, PHONE, TOP, clean_status_bar, in_phone, phone, shadow, shrink, to_image  # noqa: E402
from glyphs import HELVETICA, text_mask  # noqa: E402
from kit import add_light, gradient, inner_shadow, multiply, paint, shift  # noqa: E402
from materials import linen  # noqa: E402

ROOT = HERE.parent
RECORDED = ROOT / "out/recorded"
FRAME_SIZE = 8 + 320 * 480 * 4  # bytes of one frame in a .film file, see tools/phone/film.m
WIDTH = 564  # of a picture with one phone

SCREENS = {
    "tonearm": ["search", "albums", "queue", "mixtapes", "meters"],
    "parley": ["table", "program", "search", "photo", "model", "chats"],
    "airpods": ["switcher", "mode", "settings"],
}
FILMS = {"tonearm": "player", "parley": "answer", "airpods": "popup"}


def screen(name):
    return Image.open(RECORDED / f"{name}.png")


def frames_of_film(path):
    """The times and the pictures of a recording."""
    data = np.fromfile(path, np.uint8)
    frames = data[:len(data) // FRAME_SIZE * FRAME_SIZE].reshape(-1, FRAME_SIZE)
    times = frames[:, :8].copy().view("<f8")[:, 0]
    pictures = frames[:, 8:].reshape(-1, 480, 320, 4)[..., 2::-1]
    return times, [Image.fromarray(picture) for picture in pictures]


def with_clean_bar(picture):
    """clean_status_bar works in Retina size. Use it only for the bar, so that the rest stays sharp."""
    bar = clean_status_bar(picture.crop((0, 0, 320, 20)).resize((640, 40), Image.LANCZOS))
    picture = picture.copy()
    picture.paste(bar.resize((320, 20), Image.LANCZOS), (0, 0))
    return picture


def make_film(source, target):
    """Write an animated picture of the phone."""
    times, pictures = frames_of_film(source)
    body = shrink(phone(), PHONE[0] // 2)
    frames = []
    for picture in pictures:
        frame = body.copy()
        frame.paste(with_clean_bar(picture), (LEFT // 2, TOP // 2))
        frames.append(frame)
    durations = [round(1000 * step) for step in np.diff(times)] + [1200]
    frames[0].save(target, save_all=True, append_images=frames[1:], duration=durations, loop=0, quality=82, method=4)


def make_package(name):
    folder = ROOT / "packages" / name / "pictures"
    folder.mkdir(exist_ok=True)
    for file_name in SCREENS[name]:
        # The app switcher moves the screen up, so its picture has no status bar.
        picture = in_phone(screen(f"{name}/{file_name}"), WIDTH, has_status_bar=file_name != "switcher")
        picture.save(folder / f"{file_name}.png", optimize=True)
    if name == "tonearm":
        flow = in_phone(screen("tonearm/cover flow"), 1108, is_landscape=True, has_status_bar=False)
        flow.save(folder / "cover-flow.png", optimize=True)
    make_film(RECORDED / name / f"{FILMS[name]}.film", folder / f"{FILMS[name]}.webp")


def make_banner():
    """Three phones on linen, with the name."""
    width, height = 1840, 860
    tile = linen(460, "#4a4f59", amount=.06)
    cloth = np.tile(tile, (2, 4, 1))[:height, :width].copy()
    y, x = np.mgrid[0:height, 0:width].astype(np.float32)
    add_light(cloth, (.10 - .16 * y / height).astype(np.float32))
    multiply(cloth, (1 - .55 * np.clip(np.hypot((x - 1050) / width, (y - 330) / height) - .3, 0, 1)).astype(np.float32))

    for words, size, top, face in (("Linen", 150, 480, 1), ("Modern features for iOS 6", 43, 588, 0)):
        mask = text_mask(width, height, words, size, 110, top, face=face, anchor="lm", font=HELVETICA)
        paint(cloth, "#000000", shift(mask, 0, -2), .55)
        paint(cloth, gradient(width, height, [(top / height - .1, "#ffffff"), (top / height + .1, "#c4c8d0")]), mask)
        inner_shadow(cloth, mask, -1, 1, "#000000", .15)
    banner = to_image(cloth)
    icon = shadow(Image.open(HERE / "linen.png").resize((220, 220), Image.LANCZOS), 14, 10, .6, 40)
    banner.alpha_composite(icon, (110 - 40, 150 - 40))
    for name, size, left, top in (("parley/table", 400, 1340, 150), ("tonearm/turntable", 400, 730, 150),
                                  ("airpods/popup", 450, 1010, 60)):
        picture = shadow(in_phone(screen(name), size))
        picture = picture.crop((0, 0, picture.width, min(picture.height, height - top + 70)))
        banner.alpha_composite(picture, (left - 70, top - 70 if top >= 70 else 0), (0, 0 if top >= 70 else 70 - top))
    banner.convert("RGB").save(HERE / "banner.jpg", quality=90)


if __name__ == "__main__":
    for part in sys.argv[1:] or [*SCREENS, "banner"]:
        make_banner() if part == "banner" else make_package(part)
        print(part, "ok")
