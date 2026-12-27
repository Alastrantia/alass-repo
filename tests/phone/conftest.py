"""Connects the phone tests with the phone: the apps, their data and the stand-in servers."""
import io
import os
import subprocess
import tarfile
from contextlib import contextmanager

import pytest

import claude_server
import music
import phone
import youtube_server
from client import App, wait_for
from design_rules import look
from package import OUT, Package

APP_PORT = 7777  # of the test server in each app
YOUTUBE_PORT, CLAUDE_PORT = 7780, 7781  # on the phone, they lead to the stand-in servers on this computer
PICTURES = OUT / "pictures"


def pytest_collection_modifyitems(items):
    if items and not phone.is_connected():
        for item in items:
            item.add_marker(pytest.mark.skip(reason="no phone, see tests/README.md"))


def send_library(folder, target, **options):
    """Replace the data of the test app. It has its own folder: the real songs are not touched."""
    music.write_library(folder, **options)
    archive = io.BytesIO()
    with tarfile.open(fileobj=archive, mode="w", format=tarfile.USTAR_FORMAT) as tar:
        tar.add(folder, ".")
    phone.run(f"rm -rf {target} && mkdir -p {target} && tar -xf - -C {target} && chown -R mobile:mobile {target}",
              archive.getvalue())


@contextmanager
def tunnels(server, port):
    """Two connections: from this computer to the app, and from the phone to the stand-in server."""
    tunnel = subprocess.Popen(
        [phone.SSH, "-N", "-L", f"{APP_PORT}:127.0.0.1:{APP_PORT}", "-R", f"{port}:127.0.0.1:{server.server_port}"],
        env={**os.environ, "T": "3600"})  # T: the time limit of ssh.sh in seconds
    try:
        yield
    finally:
        tunnel.terminate()
        tunnel.wait(5)


@contextmanager
def running(package, port, send_data):
    """Start a test app in English, with new data. Afterwards look for crash reports."""
    name, app_id = package.info["name"], package.info["id"]
    finger = phone.Finger(app_id)
    before = phone.crash_reports(name)
    finger.quit()
    send_data(f"/var/mobile/Library/{name}")
    phone.write_preferences(app_id, {"AppleLanguages": ["en"], "ALASS_SERVER": port})
    finger.do("wait", .5)
    app = App(APP_PORT)
    app.name = name.removesuffix("Dev").lower()
    app.finger = finger
    wait_for(app.is_running, 15, "the app does not start")
    yield app
    finger.quit()
    assert phone.crash_reports(name) == before, "the app crashed"


@pytest.fixture(scope="module")
def tonearm(tmp_path_factory):
    """The test app with the invented library."""
    server = youtube_server.start()
    with tunnels(server, YOUTUBE_PORT), running(
            Package("tonearm", dev=True), YOUTUBE_PORT,
            lambda target: send_library(tmp_path_factory.mktemp("library"), target)) as app:
        app.server = server
        yield app


@pytest.fixture(scope="module")
def parley():
    """The test app without a key and without chats."""
    server = claude_server.start(delay=.03)
    with tunnels(server, CLAUDE_PORT), running(Package("parley", dev=True), CLAUDE_PORT,
                                               lambda target: phone.run(f"rm -rf {target}")) as app:
        app.server = server
        yield app
        app.do("key ")  # the keychain stays when the app or its data goes away
    assert not server.mistakes


@pytest.fixture
def check_screen():
    """A function that saves a picture of the screen and checks it with the design rules."""
    def check(app, name):
        folder = PICTURES / app.name / "phone"
        folder.mkdir(parents=True, exist_ok=True)
        picture, found = look(app, 3)
        picture.save(folder / f"{name}.png")
        assert not found, "\n".join(found)
    return check
