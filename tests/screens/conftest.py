"""Starts the apps on the Mac for the tests, one time for each screen size."""
import shutil

import pytest

import claude_server
import music
import youtube_server
from design_rules import look
from mac_app import CACHE, SCREEN_HEIGHTS, MacApp
from package import OUT

PICTURES = OUT / "pictures"


@pytest.fixture(scope="session")
def youtube():
    return youtube_server.start()


@pytest.fixture(scope="session")
def tonearm_program():
    program = MacApp("tonearm")
    program.build()
    return program


@pytest.fixture(scope="module", params=SCREEN_HEIGHTS)
def phone(request):
    return request.param


@pytest.fixture(scope="module")
def tonearm(tonearm_program, youtube, phone):
    """The app with the invented library. The tests of one file share it."""
    home = CACHE / f"home {phone}"
    shutil.rmtree(home, ignore_errors=True)
    music.write_library(home)
    yield tonearm_program.start(phone, home, youtube.server_port)
    tonearm_program.stop()


@pytest.fixture(scope="session")
def parley_program():
    program = MacApp("parley")
    program.build()
    return program


@pytest.fixture(scope="module")
def parley(parley_program, phone):
    """The app without a key and without chats. app.server is the stand-in for the Claude API."""
    server = claude_server.start(delay=.002)
    home = CACHE / f"parley {phone}"
    shutil.rmtree(home, ignore_errors=True)
    home.mkdir(parents=True)
    app = parley_program.start(phone, home, server.server_port)
    app.server = server
    yield app
    parley_program.stop()
    server.shutdown()
    assert not server.mistakes


@pytest.fixture(scope="session")
def airpods_program():
    program = MacApp("airpods")
    program.build()
    return program


@pytest.fixture(scope="module")
def airpods(airpods_program, phone, tmp_path_factory):
    """The app without AirPods. app.home is the folder with its preferences."""
    home = tmp_path_factory.mktemp("airpods")
    app = airpods_program.start(phone, home)
    app.home = home
    yield app
    airpods_program.stop()


@pytest.fixture
def german_airpods(airpods_program, phone, tmp_path):
    app = airpods_program.start(phone, tmp_path, language="de")
    app.name, app.home = "airpods german", tmp_path
    yield app
    airpods_program.stop()


@pytest.fixture
def check_screen(phone):
    """A function that saves a picture of the screen and checks it with the design rules."""
    def check(app, name, seconds=3, moves=False):
        # A screen that always moves, such as the turntable, is never steady.
        picture, found = look(app, 1 if moves else seconds)
        if found:
            picture, found = look(app, seconds)
        folder = PICTURES / app.name / phone
        folder.mkdir(parents=True, exist_ok=True)
        picture.save(folder / f"{name}.png")
        assert not found, "\n".join(found)
    return check
