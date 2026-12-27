"""WPA3Fix: which key managements of a network does the phone see?"""
import ctypes

import pytest

from programs import compile_for_mac

WPA_ENTERPRISE, WPA2, WPA2_FAST_ROAMING, WPA3 = 1, 2, 4, 8


@pytest.fixture(scope="module")
def library():
    return ctypes.CDLL(str(compile_for_mac(
        "key_management", ["tests/unit/programs/key_management.c", "packages/wpa3fix/src/KeyManagement.c"],
        "-shared", "-framework", "CoreFoundation", headers=["packages/wpa3fix/src"])))


@pytest.fixture
def known(library):
    def call(*offered):
        result = (ctypes.c_int * len(offered))()
        count = library.KnownKeyManagements((ctypes.c_int * len(offered))(*offered), len(offered), result)
        return None if count < 0 else list(result[:count])
    return call


def test_wpa3_is_removed_if_wpa2_is_there(known):
    assert known(WPA2, WPA3) == [WPA2]
    assert known(WPA3, WPA2) == [WPA2]
    assert known(WPA_ENTERPRISE, WPA2, WPA2_FAST_ROAMING, 6, WPA3, 18) == [WPA_ENTERPRISE, WPA2, WPA2_FAST_ROAMING]


def test_other_networks_stay_as_they_are(known):
    assert known(WPA2) is None
    assert known(WPA_ENTERPRISE, WPA2) is None
    assert known(WPA3) is None  # WPA3 only: iOS 6 cannot join it, and must show the correct error
    assert known() is None


def test_other_objects_do_no_damage(library):
    assert library.AcceptsOtherObjects()
