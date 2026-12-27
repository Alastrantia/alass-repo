"""AirPlayFix: does it find the version text, and only this text?"""
import ctypes

import pytest

from programs import compile_for_mac


@pytest.fixture(scope="module")
def find():
    library = ctypes.CDLL(str(compile_for_mac("version", ["packages/airplayfix/src/Version.c"], "-shared")))
    library.FindOldVersion.restype = ctypes.c_void_p
    library.FindOldVersion.argtypes = [ctypes.c_void_p, ctypes.c_void_p]

    def call(memory):
        buffer = ctypes.create_string_buffer(memory, len(memory))
        start = ctypes.addressof(buffer)
        found = library.FindOldVersion(start, start + len(memory))
        return found - start if found else None
    return call


def test_finds_the_text(find):
    assert find(b"AirPlay/160.10\0") == 0
    assert find(b"RTSP/1.0\0AirPlay/160.10\0User-Agent\0") == 9


def test_ignores_other_texts(find):
    assert find(b"") is None
    assert find(b"AirPlay/160.101\0") is None
    assert find(b"AirPlay/160.10") is None  # the final 0 is outside of the memory
    assert find(b"AirPlay/160.1\0") is None
