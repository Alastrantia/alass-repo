#!/usr/bin/env python3
"""Get the system programs of iOS 6.1.3 from Apple, for the tests in tests/firmware.

The tests compare the tweaks with these programs. Thus they find errors for phones that nobody here
has. Apple does not permit us to put the programs in this repository.

    tools/firmware.py [folder]     download what is missing, approximately 1.2 GB

There are only two different sets: the iPhone 4 and the iPhone 4S have the same programs, and all
models of the iPhone 5 too (also in iOS 6.1.4). The checksums below come from the file lists
("post.bom") in Apple's updates for each model.
"""
import hashlib
import hmac
import io
import json
import shutil
import struct
import subprocess
import sys
import urllib.request
import zipfile
import zlib
from dataclasses import dataclass
from pathlib import Path

FOLDER = Path.home() / "Library/Caches/alass-repo/firmware"
CACHES = "System/Library/Caches/com.apple.dyld"
PATHS = {
    "BTServer": "usr/sbin/BTServer",
    "wifid": "usr/sbin/wifid",
    "mediaserverd": "usr/sbin/mediaserverd",
    "SpringBoard": "System/Library/CoreServices/SpringBoard.app/SpringBoard",
    "Preferences": "Applications/Preferences.app/Preferences",
}


@dataclass
class Firmware:
    """The programs of one group of phones, and their checksums (from the tool `cksum`)."""
    phones: str
    processor: str
    checksums: dict

    @property
    def cache(self):  # one large file with all system libraries
        return f"dyld_shared_cache_{self.processor}"

    def missing(self, folder):
        return [name for name, checksum in self.checksums.items()
                if not (folder / self.processor / name).exists()
                or _checksum(folder / self.processor / name) != checksum]


IPHONE_4 = Firmware("iPhone 4 and 4S", "armv7", {
    "BTServer": 1781979748, "wifid": 1726007630, "mediaserverd": 1522553298, "SpringBoard": 910130226,
    "Preferences": 3910456121, "dyld_shared_cache_armv7": 2470214848})
IPHONE_5 = Firmware("iPhone 5", "armv7s", {
    "BTServer": 1733577096, "wifid": 3865304842, "mediaserverd": 1409700417, "SpringBoard": 1000062013,
    "Preferences": 2888500795, "dyld_shared_cache_armv7s": 352302153})
ALL = [IPHONE_4, IPHONE_5]

# The complete update for the iPhone 4S. It is a ZIP file that is not encrypted.
UPDATE = ("http://appldnld.apple.com/iOS6.1/091-3360.20130311.BmfR4/com_apple_MobileAsset_SoftwareUpdate/"
          "82b056c7a9e455ad4f00d1b5169e5b56ab8c2cc7.zip")
# For the iPhone 5 there is only the complete system. Its image is encrypted.
SYSTEM = ("https://secure-appldnld.apple.com/iOS6.1/091-2516.20130319.7164R/iPhone5,2_6.1.3_10B329_Restore.ipsw",
          "048-2681-005.dmg")
KEYS = "https://api.ipsw.me/v4/keys/ipsw/iPhone5,2/10B329"


def _checksum(path):
    return int(subprocess.run(["cksum", path], capture_output=True, text=True, check=True).stdout.split()[0])


class RemoteFile(io.RawIOBase):
    """A file on a web server. Reads only the parts that are necessary."""
    BLOCK = 1 << 20

    def __init__(self, url):
        self.url, self.position, self.block, self.block_start = url, 0, b"", 0
        with urllib.request.urlopen(urllib.request.Request(url, method="HEAD"), timeout=30) as answer:
            self.size = int(answer.headers["Content-Length"])

    def readable(self):
        return True

    def seekable(self):
        return True

    def tell(self):
        return self.position

    def seek(self, offset, origin=io.SEEK_SET):
        self.position = offset + {io.SEEK_SET: 0, io.SEEK_CUR: self.position, io.SEEK_END: self.size}[origin]
        return self.position

    def open(self, start, end):
        """The bytes from `start` to `end`, as a stream."""
        request = urllib.request.Request(self.url, headers={"Range": f"bytes={start}-{end - 1}"})
        return urllib.request.urlopen(request, timeout=60)

    def readinto(self, buffer):
        count = min(len(buffer), self.size - self.position)
        start = self.position - self.block_start
        if not (0 <= start and start + count <= len(self.block)):
            with self.open(self.position, min(self.position + max(count, self.BLOCK), self.size)) as stream:
                self.block, self.block_start, start = stream.read(), self.position, 0
        buffer[:count] = self.block[start:start + count]
        self.position += count
        return count


def _get_iphone_4(folder):
    with zipfile.ZipFile(RemoteFile(UPDATE)) as archive:
        for name in IPHONE_4.missing(folder.parent):
            print("download", name)
            path = PATHS.get(name, f"{CACHES}/{name}")
            with archive.open(f"AssetData/payload/replace/{path}") as source, (folder / name).open("wb") as target:
                shutil.copyfileobj(source, target, 1 << 20)


def _decrypt(chunks, key, output):
    """Decrypt an image of the format "encrcdsa": a header, then blocks of AES-128-CBC.

    The key has two parts: one for AES, and one that gives the start value of each block.
    """
    from cryptography.hazmat.primitives.ciphers import Cipher, algorithms, modes  # not in Python itself
    aes, block_key = key[:16], key[16:]
    data, header, number, left = bytearray(), None, 0, 0
    for chunk in chunks:
        data += chunk
        if not header:
            header = struct.unpack(">8sIIIIIII16sIQQ", data[:72])
            assert header[0] == b"encrcdsa", "this is not an encrypted image"
            block_size, left, start = header[9:12]
            assert len(data) > start
            del data[:start]
        count = len(data) // block_size
        for index in range(count):
            start_value = hmac.new(block_key, struct.pack(">I", number), hashlib.sha1).digest()[:16]
            decryptor = Cipher(algorithms.AES(aes), modes.CBC(start_value)).decryptor()
            block = decryptor.update(bytes(data[index * block_size:(index + 1) * block_size]))[:left]
            output.write(block)
            left -= len(block)
            number += 1
        del data[:count * block_size]


def _get_iphone_5(folder):
    url, name = SYSTEM
    with urllib.request.urlopen(KEYS, timeout=30) as answer:
        key = next(entry["key"] for entry in json.load(answer)["keys"] if entry["filename"] == name)
    remote = RemoteFile(url)
    entry = zipfile.ZipFile(remote).getinfo(name)
    remote.seek(entry.header_offset + 26)  # the lengths of the name and of the extra data
    start = entry.header_offset + 30 + sum(struct.unpack("<HH", remote.read(4)))

    def chunks():
        unpacker = zlib.decompressobj(-15)
        with remote.open(start, start + entry.compress_size) as stream:
            while chunk := stream.read(1 << 20):
                yield unpacker.decompress(chunk)

    print("download the system of the iPhone 5 (1 GB)")
    image, mount = folder / "system.dmg", folder / "system"
    with image.open("wb") as output:
        _decrypt(chunks(), bytes.fromhex(key), output)
    subprocess.run(["hdiutil", "attach", "-quiet", "-readonly", "-nobrowse", "-mountpoint", mount, image], check=True)
    try:
        for name in IPHONE_5.checksums:
            shutil.copyfile(mount / PATHS.get(name, f"{CACHES}/{name}"), folder / name)
    finally:
        subprocess.run(["hdiutil", "detach", "-quiet", mount], check=True)
        image.unlink()


def get(folder=FOLDER):
    for firmware, download in ((IPHONE_4, _get_iphone_4), (IPHONE_5, _get_iphone_5)):
        if firmware.missing(folder):
            (folder / firmware.processor).mkdir(parents=True, exist_ok=True)
            download(folder / firmware.processor)
        wrong = firmware.missing(folder)
        if wrong:
            raise SystemExit(f"{firmware.phones}: wrong checksum of {', '.join(wrong)}. Try again.")
        print(f"{firmware.phones}: complete")


if __name__ == "__main__":
    get(*(Path(argument) for argument in sys.argv[1:2]))
