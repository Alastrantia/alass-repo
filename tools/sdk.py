"""Get the iOS 9.3 SDK and prepare it for iOS 6 programs.

Apple does not permit us to put the SDK in this repository. The Theos project hosts a copy.
"""
import re
import subprocess
from pathlib import Path

FOLDER = Path.home() / "Library/Caches/ios6-sdk"
SDK = FOLDER / "iPhoneOS9.3.sdk"
URL = "https://github.com/theos/sdks/releases/download/master-146e41f/iPhoneOS9.3.sdk.tar.xz"
MARK = "# iOS 6 exports\n"

# iOS 6 has these symbols in a different library than iOS 9. The linker must know the iOS 6 place.
MISSING = {
    "System/Library/Frameworks/Foundation.framework/Foundation.tbd": (
        "objc-classes",
        ["_NSURLConnection", "_NSURLRequest", "_NSMutableURLRequest", "_NSHTTPURLResponse", "_NSURLResponse"],
    ),
    "usr/lib/libSystem.tbd": (
        "symbols",
        ["_memcpy", "_memmove", "_memset", "_memcmp", "_memchr", "_bzero", "_memset_pattern16", "_strcmp", "_strncmp",
         "_strchr", "_strlen", "_strnlen", "_strstr", "_strcpy", "_strncpy", "_strlcpy", "_strlcat"],
    ),
}


def prepare():
    """Return the path of an SDK that is ready for use. Download it if necessary."""
    if not SDK.exists():
        FOLDER.mkdir(parents=True, exist_ok=True)
        print("download the iOS SDK (6 MB)")
        subprocess.run(f"curl -fsSL {URL} | tar xJ -C '{FOLDER}'", shell=True, check=True)
        for stub in SDK.rglob("*.tbd"):
            if not stub.is_symlink():  # new linkers reject the simulator entries in these files
                stub.write_text(stub.read_text().replace(", i386, x86_64 ]", " ]"))
    for name, (kind, symbols) in MISSING.items():
        stub = (SDK / name).resolve()
        text = stub.read_text()
        entry = f"{MARK}  - archs:              [ armv7, armv7s, arm64 ]\n    {kind}: [ {', '.join(symbols)} ]\n"
        if entry in text:
            continue
        text = re.sub(r"# .*iOS 6 exports\n.*\n.*\n", "", text)  # the entry of an older version of this tool
        stub.write_text(text.replace("exports:\n", "exports:\n" + entry, 1))
    return SDK
