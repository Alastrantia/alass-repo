"""Settings for pytest: where the shared files are, and which tests can run on this computer."""
import sys
from pathlib import Path

import pytest

TESTS = Path(__file__).resolve().parent
for folder in (TESTS / "common", TESTS.parent / "tools"):
    sys.path.insert(0, str(folder))


def pytest_collection_modifyitems(items):
    """The tests of one phone size share one app, so they must run in the same process."""
    for item in items:
        phone = getattr(item, "callspec", None) and item.callspec.params.get("phone")
        item.add_marker(pytest.mark.xdist_group(str(phone or item.path.stem)))
