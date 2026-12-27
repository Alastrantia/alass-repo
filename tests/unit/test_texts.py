"""The apps are in English and German. Each text in the code must have a German text."""
import plistlib
import re
import subprocess

import pytest

from package import ROOT

APPS = ["tonearm", "parley"]
TEXT = r'@"((?:[^"\\]|\\.)*)"'
ESCAPES = {r"\n": "\n", r"\"": '"'}

# The names of the equalizer come from iOS, only in English.
FROM_IOS = {"Acoustic", "Bass Booster", "Bass Reducer", "Classical", "Dance", "Deep", "Electronic", "Flat",
            "Hip Hop", "Jazz", "Latin", "Loudness", "Lounge", "Piano", "Pop", "R & B", "Rock", "Small Speakers",
            "Spoken Word", "Treble Booster", "Treble Reducer", "Vocal Booster"}


def plain(text):
    for escaped, character in ESCAPES.items():
        text = text.replace(escaped, character)
    return text


def texts_in_code(app):
    """All texts in Tr(@"…"). The page for a computer has the form {{text}}."""
    found = {"Cancel"}  # shared/ui/Alerts.m uses it
    for path in (ROOT / "packages" / app).glob("src/**/*.m"):
        for call in re.findall(rf"\bTr\(\s*((?:{TEXT}\s*)+)\)", path.read_text()):
            found.add(plain("".join(re.findall(TEXT, call[0]))))
    for path in (ROOT / "packages" / app / "res").glob("*.html"):
        found.update(re.findall(r"\{\{(.*?)\}\}", path.read_text()))
    return found


def german_texts(app):
    path = ROOT / "packages" / app / "res/de.lproj/Localizable.strings"
    return plistlib.loads(subprocess.check_output(["plutil", "-convert", "xml1", "-o", "-", path]))


@pytest.mark.parametrize("app", APPS)
def test_each_text_is_in_german(app):
    assert texts_in_code(app) - german_texts(app).keys() == set()


@pytest.mark.parametrize("app", APPS)
def test_no_german_text_is_unused(app):
    # Some texts are in a list of the code, not in Tr(@"…").
    code = "".join(path.read_text() for path in (ROOT / "packages" / app).glob("src/**/*.m"))
    known = {plain(text) for text in re.findall(TEXT, code)} | texts_in_code(app) | FROM_IOS
    assert german_texts(app).keys() - known == set()


@pytest.mark.parametrize("app", APPS)
def test_both_languages_have_the_same_values(app):
    """A different number of %@ would crash the app."""
    for english, german in german_texts(app).items():
        assert re.findall(r"%\S", english) == re.findall(r"%\S", german), english
