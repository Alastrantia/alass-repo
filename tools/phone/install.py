#!/usr/bin/env python3
"""Compile the small programs in this folder and copy them to /var/root on the phone.

    tools/phone/install.py            all programs
    tools/phone/install.py finger     one program

Each .m file starts with a comment that tells what it does.
"""
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
import sdk  # noqa: E402
from package import COMPILE, LINK, OUT, run  # noqa: E402

FRAMEWORKS = ["UIKit", "Foundation", "CoreGraphics", "CoreFoundation", "QuartzCore"]


def install(name):
    folder = OUT / "phone"
    folder.mkdir(parents=True, exist_ok=True)
    program, objects = folder / name, folder / f"{name}.o"
    root = ["-isysroot", sdk.prepare()]
    run("clang", *COMPILE, *root, "-fobjc-arc", "-c", HERE / f"{name}.m", "-o", objects)
    frameworks = [word for framework in FRAMEWORKS for word in ("-framework", framework)]
    run("clang", *LINK, *root, objects, "-o", program, *frameworks, stderr=subprocess.DEVNULL)
    entitlements = HERE / f"{name}.plist"
    run("ldid", f"-S{entitlements}" if entitlements.exists() else "-S", program)
    target = f"/var/root/{name}"
    run(HERE / "ssh.sh", f"cat > {target}.new && chmod 755 {target}.new && mv {target}.new {target}", stdin=program.open("rb"))
    print("installed", target)


if __name__ == "__main__":
    for name in sys.argv[1:] or sorted(path.stem for path in HERE.glob("*.m")):
        install(name)
