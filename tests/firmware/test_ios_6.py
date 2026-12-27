"""Do the packages fit to iOS 6.1.3 on the iPhone 4, 4S and 5?

These tests read Apple's programs, they do not run them. They find a wrong address, a function that
iOS 6 does not have, and a private method with a wrong name. See tools/firmware.py.
"""
import re
import struct
import subprocess

import pytest

from apple_code import program
from package import ROOT

AIRPODS = ROOT / "packages/airpods/src"


# ---- the addresses in BTServer ----

def hub_addresses():
    """The tables of stack.c: for each known BTServer a dictionary {function: (address, first bytes)}."""
    text = (AIRPODS / "hub/stack.c").read_text()
    entries = re.findall(r"\[(\w+)\] = \{(0x\w+), \{([^}]+)\}\}", text)
    names = [name for name, _, _ in entries]
    size = names.index("Lock", 1)  # each table starts with this function
    tables = [entries[start:start + size] for start in range(0, len(entries), size)]
    assert all({name for name, _, _ in table} == set(names) for table in tables)
    return [{name: (int(address, 16), bytes(int(byte, 16) for byte in first_bytes.split(",")))
             for name, address, first_bytes in table} for table in tables]


def places(memory, table):
    """The distances at which all functions of a table are in the program. 0 is the correct one."""
    code = memory.bytes
    first_address, first_bytes = table["Connect"]
    found, position = [], code.find(first_bytes)
    while position >= 0:
        distance = position - memory.offset(first_address)
        starts = {memory.offset(address) + distance: first for address, first in table.values()}
        if all(code[start:start + len(first)] == first for start, first in starts.items()):
            found.append(distance)
        position = code.find(first_bytes, position + 1)
    return found


def test_exactly_one_address_table_fits(phone):
    memory = phone.programs["BTServer"].memory
    assert sorted(places(memory, table) for table in hub_addresses()) == [[], [0]]


# ---- WPA3Fix and AirPlayFix ----

def test_wifid_has_the_key(phone):
    """WPA3Fix finds its key in the list of constant strings: class, flags, address of the text, length."""
    wifid = phone.programs["wifid"]
    strings = struct.iter_unpack("<4I", wifid.section("__DATA", "__cfstring"))
    texts = [wifid.memory.text(address) for _, _, address, _ in strings]
    assert texts.count("IE_KEY_RSN_AUTHSELS") == 1


def test_wifid_uses_the_function(phone):
    assert b"_CFDictionarySetValue\0" in phone.programs["wifid"].memory.bytes[:]


def test_the_airplay_version_is_in_a_library(phone):
    """AirPlayFix changes this text in each library that mediaserverd loads."""
    found = [path for path, image in phone.libraries.images.items()
             if b"\0AirPlay/160.10\0" in b"\0" + image.section("__TEXT", "__cstring")]
    assert found == ["/System/Library/PrivateFrameworks/MediaControlSender.framework/MediaControlSender"]


# ---- imports ----

def imports(path):
    """(symbol, path of its library, is it weak) for each import of a program."""
    libraries = subprocess.run(["otool", "-L", path], capture_output=True, text=True, check=True).stdout
    paths = {re.sub(r"\..*", "", line.split("/")[-1].split(" ")[0]): line.split()[0]
             for line in libraries.splitlines()[1:]}
    symbols = subprocess.run(["nm", "-m", "-u", path], capture_output=True, text=True, check=True).stdout
    for line in symbols.splitlines():
        if match := re.search(r"external (\S+) \(from ([^)]+)\)", line):
            if match[2] in paths:
                yield match[1], paths[match[2]], "weak" in line


def test_all_imports_exist(phone, built_files):
    missing = [f"{name}: {symbol} from {library}" for name, path in built_files.items()
               for symbol, library, is_weak in imports(path)
               if not is_weak and symbol not in phone.libraries.exports(library)]
    assert missing == []


def test_all_methods_exist(phone, built_files):
    """A method name must be in iOS or in our own code. Else the call stops the app."""
    known = phone.libraries.method_names | phone.programs["SpringBoard"].method_names()
    known |= phone.programs["Preferences"].method_names()
    missing = {}
    for name, path in built_files.items():
        image = program(path)
        own = {method[1:] for methods in image.classes().values() for method in methods}
        own |= {method[1:] for method in image.category_methods()}
        if unknown := image.used_methods() - own - known:
            missing[name] = sorted(unknown)
    assert missing == {}


# ---- private classes ----

def private_methods():
    """All methods that our headers declare for private classes: (class, "-method")."""
    for header in sorted(AIRPODS.rglob("*Private.h")):
        text = re.sub(r"//.*", "", header.read_text())
        for class_name, body in re.findall(r"@interface (\w+)(.*?)@end", text, re.S):
            for kind, declaration in re.findall(r"^([-+]) \([^)]*\)([^;]+);", body, re.M):
                parts = re.findall(r"(\w+):", declaration)
                yield class_name, kind + ("".join(part + ":" for part in parts) or declaration.strip())


def hooked_methods():
    text = "".join(path.read_text() for path in sorted(AIRPODS.rglob("*.m")))
    for class_name, method in re.findall(r'(?:HOOK\(\w+,|HookMethod\()\s*@"(\w+)",\s*(?:@selector\()?([\w:]+)', text):
        yield class_name, "-" + method


@pytest.mark.parametrize("list_methods", [private_methods, hooked_methods])
def test_private_methods_exist(phone, list_methods):
    classes, wanted = phone.classes(), list(list_methods())
    assert len(wanted) > 5
    missing = [f"{name} {method}" for name, method in wanted
               if name not in classes
               or not (method in classes[name] or method in phone.libraries.category_methods)]
    assert missing == []
