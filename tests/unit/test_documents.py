"""The documents have correct links and short sentences, and the Cydia source has the correct files."""
import bz2
import hashlib
import re

import pytest

from package import ROOT, Package, all_names

DOCUMENTS = sorted([*ROOT.glob("*.md"), *ROOT.glob("packages/*/README.md"), ROOT / "tests/README.md"])
LONGEST_SENTENCE = 25  # words, from ASD-STE100
DOCS = ROOT / "docs"


def name(path):
    return str(path.relative_to(ROOT))


@pytest.mark.parametrize("document", DOCUMENTS, ids=name)
def test_links_and_pictures_exist(document):
    text = document.read_text()
    links = re.findall(r"\]\(([^)#\s]+)", text) + re.findall(r'(?:src|href)="([^"#]+)"', text)
    missing = [link for link in links if "://" not in link and not (document.parent / link).exists()]
    assert not missing


@pytest.mark.parametrize("document", DOCUMENTS, ids=name)
def test_sentences_are_short(document):
    text = re.sub(r"```.*?```|<[^>]*>|`[^`]*`", "", document.read_text(), flags=re.S)
    text = re.sub(r"\]\([^)]*\)", "]", text)
    # The end of a paragraph, of a list item or of a table cell ends a sentence too.
    sentences = re.split(r"[.:!?](?:\s|$)|\n\n|\n\s*(?:[-*]|\d+\.) |\|", text)
    too_long = [" ".join(sentence.split()) for sentence in sentences if len(sentence.split()) > LONGEST_SENTENCE]
    assert not too_long


def index():
    """The packages in the Cydia source, as dictionaries of their fields."""
    text = bz2.decompress((DOCS / "Packages.bz2").read_bytes()).decode()
    return [dict(line.split(": ", 1) for line in entry.splitlines()) for entry in text.strip().split("\n\n")]


def test_the_source_has_all_packages_in_their_newest_version():
    expected = {(package.info["id"], package.info["version"]) for package in map(Package, all_names())}
    assert {(entry["Package"], entry["Version"]) for entry in index()} == expected, "run tools/source.py"


def test_the_checksums_are_correct():
    for entry in index():
        data = (DOCS / entry["Filename"]).read_bytes()
        assert (len(data), hashlib.sha256(data).hexdigest()) == (int(entry["Size"]), entry["SHA256"]), entry["Package"]


def test_each_package_has_a_page():
    for package in all_names():
        assert (DOCS / package / "index.html").exists() and (DOCS / package / "icon.png").exists()
