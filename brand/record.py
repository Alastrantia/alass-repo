#!/usr/bin/env python3
"""Records the pictures for the documents on a real iPhone. brand/pictures.py then makes the final files.

    brand/record.py [tonearm] [parley] [airpods]

Install the --dev builds of the apps before. The songs, the answers and the AirPods are invented.
The results are in out/recorded/.
"""
import os
import plistlib
import subprocess
import sys
import tempfile
import time
from contextlib import contextmanager
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path[:0] = [str(ROOT / folder) for folder in ("tools", "tests/common", "tests/phone")]

import claude_server  # noqa: E402
import conftest as phone_tests  # noqa: E402
import phone  # noqa: E402
import youtube_server  # noqa: E402
from client import wait_for  # noqa: E402
from package import OUT, Package  # noqa: E402

RECORDED = OUT / "recorded"
SCRATCH = "/tmp/linen"  # a folder on the phone
SETTINGS = "com.apple.Preferences"
GERMAN_TEXTS = "/Library/Application Support/AirPods/de.lproj"


# ---- pictures and films ----

def picture(name):
    phone.run(f"/var/root/finger any shot {SCRATCH}/picture.png")
    save(name + ".png", phone.run(f"cat {SCRATCH}/picture.png"))


def touch(*steps):
    phone.run("/var/root/finger any " + " ".join(map(str, steps)))


def film(name, seconds, *steps):
    """Record the screen while the finger does the steps."""
    words = " ".join(map(str, steps))
    phone.run(f"/var/root/film {SCRATCH}/film {seconds} & /var/root/finger any {words}; wait")
    save(name + ".film", phone.run(f"cat {SCRATCH}/film; rm {SCRATCH}/film", seconds=120))


def save(name, data):
    path = RECORDED / name
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)
    print("recorded", name)


@contextmanager
def prepared_phone():
    """Hide the round button of AssistiveTouch: this stops its program and changes no setting.
    At the end the phone has the same volume as before."""
    volume = phone.run("/var/root/volume").decode().strip()
    job = "/System/Library/LaunchDaemons/com.apple.assistivetouchd.plist"
    was_running = b"assistivetouchd" in phone.run("launchctl list")
    phone.run(f"launchctl unload {job}; mkdir -p {SCRATCH}; sleep 1")
    try:
        yield
    finally:
        phone.run(f"/var/root/volume {volume}")
        if was_running:
            phone.run(f"launchctl load {job}")


# ---- the apps ----

@contextmanager
def tonearm():
    server = youtube_server.start()
    with (tempfile.TemporaryDirectory() as folder, phone_tests.tunnels(server, phone_tests.YOUTUBE_PORT),
          phone_tests.running(Package("tonearm", dev=True), phone_tests.YOUTUBE_PORT,
                              lambda target: phone_tests.send_library(Path(folder), target)) as app):
        yield app


def record_tonearm():
    with tonearm() as app:
        app.do("play 9")
        app.do("now")
        wait_for(lambda: app.json("player")["position"] > 1, 20)
        app.do("page 0")
        time.sleep(1)
        next_page, page_before = ("swipe", 280, 200, 40, 200, .22), ("swipe", 40, 200, 280, 200, .22)
        film("tonearm/player", 9, "wait", 1.4, *next_page, "wait", 2.6, *next_page, "wait", 2.6, *page_before)
        for page, name in enumerate(("cover", "turntable", "meters")):
            app.do(f"page {page}")
            time.sleep(2.5)
            picture(f"tonearm/{name}")
        app.do("queue 1")
        time.sleep(1)
        picture("tonearm/queue")
        app.do("back")
        for number, name in ((2, "albums"), (3, "mixtapes")):
            app.do(f"tab {number}")
            time.sleep(1.5)
            picture(f"tonearm/{name}")
        app.do("tab 0")
        app.do("search night")
        time.sleep(3)
        picture("tonearm/search")
        app.do("flow")
        time.sleep(1.5)
        app.finger.swipe(160, 300, 160, 190, .3)
        time.sleep(1.5)
        picture("tonearm/cover flow")


def record_parley():
    server = claude_server.start(delay=.05)
    with (phone_tests.tunnels(server, phone_tests.CLAUDE_PORT),
          phone_tests.running(Package("parley", dev=True), phone_tests.CLAUDE_PORT,
                              lambda target: phone.run(f"rm -rf {target}")) as app):
        def ask(question, waits=True):
            app.do(f"type {question}")
            app.do("press Send")
            if waits:
                wait_for(lambda: not app.json("chat")["isRunning"], 60)
                time.sleep(1.5)

        app.do(f"key {claude_server.KEY}")
        app.do("new")
        app.do("type How do I make good coffee?")
        time.sleep(1)
        film("parley/answer", 12, "wait", .8, "tap", 300, 458, "wait", 5.6, "swipe", 160, 380, 160, 110, .7, "wait", 1.6,
             "swipe", 160, 380, 160, 150, .7)
        wait_for(lambda: not app.json("chat")["isRunning"], 60)
        server.delay = 0
        table = next(row for row in app.json("rows") if row["kind"] == "PRLTableRow")
        app.do(f"scroll {table['top'] - 90}")
        time.sleep(1.5)
        picture("parley/table")
        app.do("scroll 100000")
        time.sleep(1)
        picture("parley/program")
        app.do("new")
        ask("When can I see the comet?")
        picture("parley/search")
        app.do("press Model: Opus 5.6")
        time.sleep(1.5)
        picture("parley/model")
        app.do("press Done")
        app.do("new")
        photo = ROOT / "tests/common/hill.jpg"
        phone.run(f"cat > {SCRATCH}/hill.jpg", photo.read_bytes())
        app.do(f"photo {SCRATCH}/hill.jpg")
        wait_for(lambda: app.find("Remove Photo"))
        ask("What is on this photo?")
        picture("parley/photo")
        app.do("list")
        time.sleep(1)
        picture("parley/chats")
        app.do("key ")


# ---- AirPods ----

def send_fakes():
    for path in (ROOT / "tests/common/airpods").glob("*.fake"):
        phone.run(f"cat > {SCRATCH}/{path.name}", path.read_bytes())


def fake(name):
    phone.run(f"/var/root/pods fake {SCRATCH}/{name}.fake > /dev/null")


@contextmanager
def english_airpods():
    """iOS selects the language for the tweak. Hide its German texts and make the Settings app English."""
    path = f"{phone.PREFERENCES}/{SETTINGS}.plist"
    before = phone.run(f"cat {path}")
    phone.run(f"/var/root/finger quit {SETTINGS}; mv '{GERMAN_TEXTS}' {SCRATCH}/; killall SpringBoard; sleep 18")
    phone.write_preferences(SETTINGS, {**plistlib.loads(before), "AppleLanguages": ["en"]})
    try:
        yield
    finally:
        phone.run(f"/var/root/finger quit {SETTINGS}; mv {SCRATCH}/de.lproj '{GERMAN_TEXTS}'")
        phone.run(f"cat > {path}; chown mobile:mobile {path}", before)
        phone.run("killall SpringBoard; sleep 18")


def picture_of_new_mode(name):
    """The AirPods tell the phone that they are in the transparency mode now."""
    phone.run(f"cat > {SCRATCH}/mode.fake", b"04 00 04 00 09 00 0d 03 00 00 00\n")
    phone.run(f"/var/root/pods fake {SCRATCH}/mode.fake > /dev/null & /var/root/finger any wait .35 shot {SCRATCH}/picture.png; wait")
    save(name + ".png", phone.run(f"cat {SCRATCH}/picture.png"))


def record_airpods():
    """Install the public build before (./build airpods --install): the other one has Apple's pictures."""
    send_fakes()
    home, page_left = ("press", "home", .08), ("swipe", 60, 430, 280, 430, .2, "wait", 1)
    with english_airpods(), tonearm() as app:
        app.do("play 9")
        app.do("now")
        app.do("page 1")
        time.sleep(3)
        phone.run(f"(sleep 1; /var/root/pods fake {SCRATCH}/pro2.fake) > /dev/null 2>&1 & /var/root/film {SCRATCH}/film 9 &"
                  "/var/root/finger any wait 4.4 tap 126 365 wait 1.4 tap 192 365 wait 1.2 tap 160 442; wait")
        save("airpods/popup.film", phone.run(f"cat {SCRATCH}/film; rm {SCRATCH}/film", seconds=120))
        fake("pro2")
        time.sleep(2)
        picture("airpods/popup")
        touch("tap", 160, 442, "wait", 1)
        touch(*home, "wait", .15, *home, "wait", 1.2, *page_left * 2, "swipe", 60, 393, 280, 393, .2, "wait", 1)
        picture("airpods/switcher")
        touch(*home, "wait", 1)
        app.finger.do("wait", .5)
        picture_of_new_mode("airpods/mode")
        phone.run(f"/var/root/finger open {SETTINGS} wait 5 tap 160 229 wait 2")
        for name in ("settings", "settings 2", "settings 3"):
            picture(f"airpods/{name}")
            touch("swipe", 160, 420, 160, 130, .6, "wait", 1.2)


PARTS = {"tonearm": record_tonearm, "parley": record_parley, "airpods": record_airpods}

if __name__ == "__main__":
    os.chdir(ROOT)
    with prepared_phone():
        for part in sys.argv[1:] or PARTS:
            PARTS[part]()
