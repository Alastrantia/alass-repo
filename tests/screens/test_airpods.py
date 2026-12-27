"""Uses each screen of the AirPods app on the Mac, with the packets of real AirPods.

The app has the same pages as the Settings app. SpringBoard and the hub are not here: the tests in
tests/unit and tests/firmware check them.
"""
import pytest

from client import wait_for
from package import ROOT

LISTENING_MODE = "LISTENING MODE"  # the Mac shows titles of groups in capital letters
PRODUCTS = {"pro2": 0x2014, "airpods2": 0x200F, "max": 0x200A}
TITLES = {"pro2": "AirPods Pro 2", "airpods2": "AirPods 2", "max": "AirPods Max"}


def packets(name):
    """The bytes that these AirPods send after the connection."""
    lines = (ROOT / f"tests/common/airpods/{name}.fake").read_text().splitlines()
    return [bytes.fromhex(line) for line in lines if line[:1].isdigit()]


def connect(app, name):
    """What Bluetooth, the hub and then the AirPods report."""
    app.do(f"pods {PRODUCTS[name]} Kim's AirPods")
    app.do(f"hub O 00000000{PRODUCTS[name]:04x}a002")  # the address of the tests contains the model
    for packet in packets(name):
        app.do(f"hub P {packet.hex()}")

    def is_at_the_top():
        app.do("scroll 0")  # after a page below, the first one appears a moment later
        return app.find("Name") and app.json("page")["title"] == TITLES[name]
    wait_for(is_at_the_top)


def open_page(app, title):
    """Scroll to the row with this title and select it."""
    for position in range(0, 2000, 150):
        app.do(f"scroll {position}")
        if app.find(title):
            break
    app.do(f"open {title}")
    wait_for(lambda: app.json("page")["title"] == title)


@pytest.fixture
def connected(airpods):
    connect(airpods, "pro2")
    yield airpods
    airpods.do("back")
    airpods.do("hub D 0000")


def test_without_airpods(airpods, check_screen):
    assert airpods.find("Connect") and not airpods.find(LISTENING_MODE)
    check_screen(airpods, "not connected")


def test_the_settings(connected, check_screen):
    for text in ("85 %", "88 %", "62 %", LISTENING_MODE):
        assert connected.find(text), text
    check_screen(connected, "settings")
    connected.do("scroll 380")
    check_screen(connected, "settings middle")
    connected.do("scroll 10000")
    wait_for(lambda: connected.find("Disconnect"))
    check_screen(connected, "settings end")


@pytest.mark.parametrize("name", ["airpods2", "max"])
def test_other_models(airpods, check_screen, name):
    connect(airpods, name)
    assert bool(airpods.find(LISTENING_MODE)) == (name == "max")
    check_screen(airpods, name)
    airpods.do("hub D 0000")
    wait_for(lambda: airpods.find("Connect"))


@pytest.mark.parametrize("page", ["Left", "Listening Modes", "Accessibility", "Alerts", "Info"])
def test_the_pages_below(connected, check_screen, page):
    open_page(connected, page)
    check_screen(connected, page)


def test_german_texts_have_room(german_airpods, check_screen):
    check_screen(german_airpods, "not connected")
    connect(german_airpods, "pro2")
    for position in (0, 380, 10000):
        german_airpods.do(f"scroll {position}")
        check_screen(german_airpods, f"settings {position}")
