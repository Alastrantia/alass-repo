"""Get Mbed TLS and compile it for iOS 6, or for the Mac (for the unit tests).

The library is under the Apache License 2.0. It is not in this repository. This tool downloads the
official release and checks it with its SHA-256 value.
"""
import hashlib
import shutil
import subprocess
import tarfile
import tempfile
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

VERSION = "3.6.8"  # a version with long-term support
URL = f"https://github.com/Mbed-TLS/mbedtls/releases/download/mbedtls-{VERSION}/mbedtls-{VERSION}.tar.bz2"
SHA256 = "bc54b818e87f49c0b3281dd85d24adaede0e63b4e822e3fbd49c005a38b9595b"
CACHE = Path.home() / "Library/Caches/alass-repo/mbedtls"
SOURCE = CACHE / f"mbedtls-{VERSION}"
CONFIG = Path(__file__).resolve().parent.parent / "shared/net/mbedtls_config.h"
# Other files that use the library need these flags too.
FLAGS = [f"-I{SOURCE / 'include'}", f'-DMBEDTLS_CONFIG_FILE="{CONFIG}"']


def _download():
    if SOURCE.exists():
        return
    print(f"download Mbed TLS {VERSION} (5 MB)")
    CACHE.mkdir(parents=True, exist_ok=True)
    data = urllib.request.urlopen(URL, timeout=60).read()
    if hashlib.sha256(data).hexdigest() != SHA256:
        raise SystemExit("Mbed TLS: the SHA-256 value of the download is wrong")
    with tempfile.TemporaryDirectory(dir=CACHE) as folder:
        archive = Path(folder) / "archive.tar.bz2"
        archive.write_bytes(data)
        with tarfile.open(archive) as tar:
            tar.extractall(folder, filter="data")
        (Path(folder) / SOURCE.name).rename(SOURCE)


def build(name, compiler):
    """Return the path of the static library. `compiler` is the clang command with its flags."""
    _download()
    key = hashlib.sha256(repr(compiler).encode() + CONFIG.read_bytes()).hexdigest()[:12]
    library = CACHE / f"libmbedtls-{name}-{key}.a"
    if library.exists():
        return library
    print(f"compile Mbed TLS for {name}")
    for old in CACHE.glob(f"libmbedtls-{name}-*.a"):
        old.unlink()
    folder = CACHE / f"objects-{name}"
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir()

    def compile_file(source):
        output = folder / f"{source.stem}.o"
        subprocess.run([*compiler, *FLAGS, "-w", "-c", str(source), "-o", str(output)], check=True)
        return output

    with ThreadPoolExecutor(4) as pool:
        objects = list(pool.map(compile_file, sorted(SOURCE.glob("library/*.c"))))
    subprocess.run(["libtool", "-static", "-no_warning_for_no_symbols", "-o", str(library), *map(str, objects)], check=True)
    shutil.rmtree(folder)
    return library
