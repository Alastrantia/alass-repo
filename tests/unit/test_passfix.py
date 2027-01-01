"""PassFix: are the lines of the barcodes correct?"""
import ctypes

import pytest

from programs import compile_for_mac

CODE_128, CODE_39, EAN_13, ITF, CODABAR = 1, 2, 3, 4, 5
WIDTH = 490


@pytest.fixture(scope="module")
def draw():
    library = ctypes.CDLL(str(compile_for_mac("linear", ["packages/passfix/src/Linear.c"], "-shared")))
    library.DrawLinearCode.restype = ctypes.c_bool

    def call(kind, text):
        row = (ctypes.c_ubyte * WIDTH)()
        drawn = library.DrawLinearCode(kind, text.encode("latin1"), ctypes.c_size_t(len(text)), row)
        return bytes(row) if drawn else None
    return call


@pytest.mark.parametrize("kind, text, result", [
    (CODE_128, "1234567890", None), (CODE_128, "ABC-abc 123", None), (CODE_128, "12345", None), (CODE_128, "42", None),
    (CODE_128, "M1DOE/JOHN E12345678901234", None), (CODE_128, "A\tb1234567", None), (CODE_128, "7", None),
    (CODE_39, "ABC-123 $/+%.", None), (CODE_39, "*MEMBER42*", "MEMBER42"),
    (EAN_13, "4006381333931", None), (EAN_13, "400638133393", "4006381333931"),
    (ITF, "12345678", None), (ITF, "1234567", "01234567"),
    (CODABAR, "A12345B", None), (CODABAR, "123456789", "A123456789A"),
] + [(EAN_13, f"{first}12345678901", "") for first in range(10)])
def test_a_scanner_reads_the_text(draw, kind, text, result):
    scanner = pytest.importorskip("zxingcpp")
    numpy = pytest.importorskip("numpy")
    row = draw(kind, text)
    white = b"\xff" * 12  # the paper of PassKit
    picture = numpy.tile(numpy.frombuffer(white + row + white, numpy.uint8), (128, 1))
    found = scanner.read_barcodes(numpy.ascontiguousarray(picture), try_invert=False, try_downscale=False)
    assert len(found) == 1
    if result == "":
        assert found[0].text.startswith(text)
    else:
        assert found[0].bytes.decode("latin1") == (result or text)


def test_wrong_texts_are_refused(draw):
    assert draw(CODE_128, "") is None
    assert draw(CODE_128, "\xe4") is None
    assert draw(CODE_128, "x" * 200) is None
    assert draw(CODE_39, "small") is None
    assert draw(EAN_13, "4006381333932") is None  # the last digit is wrong
    assert draw(EAN_13, "123") is None
    assert draw(ITF, "12A4") is None
    assert draw(CODABAR, "HELLO") is None
