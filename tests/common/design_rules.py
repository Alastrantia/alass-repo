"""Finds usual design errors on a screen, from the list of its views and a picture of it.

Each rule is a function. It gets one view and returns a text if the view breaks the rule.
"""
import time

FONT_SIZES = {10, 11, 12, 13, 14, 15, 16, 17, 20, 21, 24}
SMALLEST_TOUCH_AREA = 40  # points
SYSTEM_VIEWS = ("UIKB", "UIKeyboard", "UIPeripheral", "UIAlert", "UIActionSheet", "UIStatus", "UIPicker", "UISegment", "_UI", "NS")
MODAL_VIEWS = {"PRLModelSheet"}  # they cover the complete screen
SYSTEM_CONTROLS = ("UITextField", "UITable", "UISwitch", "UINavigationB", "UISearch")
SONG_TITLE_SIZES = (13, 15, 17)  # names of songs and albums can be longer than the screen
PIXELS = 2  # for each point


def is_complete(view):
    """No part of the view is outside of the screen or of its list."""
    frame, visible = view["frame"], view["visible"]
    return abs(frame[2] - visible[2]) < 1 and abs(frame[3] - visible[3]) < 1


def cut_text(view, picture):
    if view.get("cut") and view["size"] not in SONG_TITLE_SIZES and view["parent"] != "TAMarquee":
        return "the text has no room"


def font_size(view, picture):
    if "text" in view and view["size"] not in FONT_SIZES:
        return f"font size {view['size']:g}"


def _brightness(color):
    parts = [value / 255 / 12.92 if value <= 10 else ((value / 255 + .055) / 1.055) ** 2.4 for value in color]
    return .2126 * parts[0] + .7152 * parts[1] + .0722 * parts[2]


def contrast(view, picture):
    x, y, width, height = view["visible"]
    if "text" not in view or view["alpha"] < .9 or view["parent"] == "TAMarquee" or not is_complete(view):
        return None
    text = _brightness([int(view["color"][i:i + 2], 16) for i in (0, 2, 4)])
    area = picture.crop([round(value * PIXELS) for value in (x, y, x + width, y + height)])
    pixels = sorted(area.get_flattened_data(), key=sum)
    if not pixels:
        return None
    # Most pixels belong to the background: take one that is far from the color of the text.
    background = _brightness(pixels[len(pixels) * (3 if text < .4 else 1) // 4])
    ratio = (max(text, background) + .05) / (min(text, background) + .05)
    if ratio < (3 if view["size"] >= 14 else 4):
        return f"contrast {ratio:.1f}"


def touch_area(view, picture):
    if "touch" not in view or "label" not in view or not is_complete(view):
        return None
    if view["inBar"]:  # iOS makes the touch areas in a navigation bar larger, macOS does not
        return None
    width, height = view["touch"]
    if 0 < min(width, height) < SMALLEST_TOUCH_AREA:
        return f"touch area {width} x {height}"


def covered(view, picture):
    if view.get("touch") == [0, 0] and "label" in view and is_complete(view):
        return "a different view covers it"


def scaled_picture(view, picture):
    if "image" not in view or view["stretches"] or view["class"] != "UIImageView" or "Cover" in view["parent"]:
        return None
    (width, height), room = view["image"], view["room"]
    if min(width, height) > 4 and abs(width - room[0]) > 1 and abs(height - room[1]) > 1:
        return f"picture of {width:g} x {height:g} in a view of {room[0]:g} x {room[1]:g}"


def between_pixels(view, picture):
    if not (view["class"].startswith(("TA", "PAR")) or "text" in view) or "Marquee" in view["parent"]:
        return None
    if view["class"] != "TACoverView" and any(abs(v * PIXELS - round(v * PIXELS)) > .02 for v in view["frame"][:2]):
        return f"between two pixels: {view['frame'][0]:.2f}, {view['frame'][1]:.2f}"


RULES = [cut_text, font_size, contrast, touch_area, covered, scaled_picture, between_pixels]


def problems(views, picture):
    """All problems of a screen, as a list of texts."""
    if any(view["class"] in ("UIAlertView", "UIActionSheet") for view in views):
        return []  # the views behind a message are dark
    has_modal_view = any(view["class"] in MODAL_VIEWS for view in views)
    found = set()
    for view in views:
        is_system = view["class"].startswith(SYSTEM_VIEWS) or view["parent"].startswith(SYSTEM_VIEWS)
        if is_system or view.get("covered"):
            continue
        for rule in RULES:
            if rule in (touch_area, covered) and view["class"].startswith(SYSTEM_CONTROLS):
                continue
            if rule is covered and has_modal_view:
                continue
            if problem := rule(view, picture):
                name = view.get("text") or view.get("label") or f"{view['class']} in {view['parent']}"
                found.add(f"{name[:40]!r}: {problem}")
    return sorted(found)


def look(app, seconds):
    """Take a picture and check it. An animation can break a rule for a moment, a design error stays:
    look again until the screen is correct or the time is over."""
    end, last = time.monotonic() + seconds, None
    while True:
        picture, found = app.picture(), problems(app.views(), app.picture())
        is_steady = picture == last
        if (is_steady and not found) or time.monotonic() > end:
            return picture, found
        last = picture
        time.sleep(.2)
