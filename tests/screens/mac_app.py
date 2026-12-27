"""Runs an app from this repo on the Mac, without a phone and without a simulator.

macOS contains UIKit (for "Mac Catalyst" apps), so the real code of an app can run here. The apps do
not look exactly like on iOS 6: system controls have the look of macOS.
"""
import fcntl
import os
import plistlib
import shutil
import socket
import subprocess
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import mbedtls
from client import App, wait_for
from package import ROOT, Package

SDK = Path("/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk")
CACHE = Path.home() / "Library/Caches/alass-repo/mac"
TARGET = ["-target", "arm64-apple-ios14.0-macabi", "-isysroot", str(SDK),
          "-iframework", str(SDK / "System/iOSSupport/System/Library/Frameworks")]
PHONE_ONLY = ["StallWatch.m"]  # it uses functions that Catalyst does not have
SCREEN_HEIGHTS = {"iPhone 4": 480, "iPhone 5": 568}  # points; the iPhone 4S has the size of the iPhone 4


def free_port():
    with socket.socket() as probe:
        probe.bind(("127.0.0.1", 0))
        return probe.getsockname()[1]


class MacApp:
    def __init__(self, name):
        self.package = Package(name, dev=True)
        self.app = self.package.info["app"]
        self.folder = CACHE / name
        self.bundle = self.folder / f"{self.package.info['name']}.app" / "Contents"
        self.program = self.bundle / "MacOS" / self.package.info["name"]

    # ---- build ----

    def build(self):
        """Compile what changed. The lock lets several test runs start at the same time."""
        self.folder.mkdir(parents=True, exist_ok=True)
        with (self.folder / "lock").open("w") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            self._build()

    def _build(self):
        source = self.package.source
        files = [path for pattern in self.app["sources"] + self.app["dev_sources"] for path in source.glob(pattern)]
        files += [path for path in (ROOT / "shared/dev").glob("*.m") if path.name not in PHONE_ONLY]
        files += [path for pattern in self.app.get("shared", []) for path in (ROOT / "shared").glob(pattern)]
        libraries = []
        if self.app.get("tls"):
            files += self.package.tls_sources()
            libraries = [mbedtls.build("mac", ["clang", *TARGET, "-O2"])]
        headers = [*source.rglob("*.h"), *(ROOT / "shared").rglob("*.h")]
        self.newest_header = max(path.stat().st_mtime for path in headers)
        with ThreadPoolExecutor(4) as pool:
            objects = list(pool.map(self._compile, sorted(files)))
        self.resources = self.app["resources"] + list(self.package.info.get("resources", {}))
        resources = [path for folder in self.resources for path in (source / folder).rglob("*")]
        newest = max(path.stat().st_mtime for path in [*objects, *resources])
        if self.program.exists() and self.program.stat().st_mtime > newest:
            return
        self.program.parent.mkdir(parents=True, exist_ok=True)
        frameworks = [word for name in self.app["frameworks"] for word in ("-framework", name)]
        subprocess.run(["clang", *TARGET, *objects, *libraries, "-o", self.program, *frameworks,
                        *self.app.get("flags", []),
                        "-Wl,-platform_version,mac-catalyst,14.0,14.0"], check=True)
        self._copy_resources()
        subprocess.run(["codesign", "-s", "-", "-f", self.bundle.parent], check=True, stderr=subprocess.DEVNULL)

    def _compile(self, source):
        output = self.folder / "objects" / source.relative_to(ROOT).with_suffix(".o")
        if output.exists() and output.stat().st_mtime > max(source.stat().st_mtime, self.newest_header):
            return output
        output.parent.mkdir(parents=True, exist_ok=True)
        flags = [f"-D{name}" for name in ["ALASS_DEV", *self.app.get("defines", [])]]
        flags += [f"-I{ROOT / 'shared'}", *(f"-I{f}" for f in self.package._header_folders())]
        flags += ["-fobjc-arc"] if source.suffix == ".m" else []
        flags += mbedtls.FLAGS if source.parent.name == "net" else []
        subprocess.run(["clang", *TARGET, "-O1", "-g", "-w", *flags, "-c", source, "-o", output], check=True)
        return output

    def _copy_resources(self):
        resources = self.bundle / "Resources"
        shutil.rmtree(resources, ignore_errors=True)
        for folder in self.resources:
            self.package._copy_resources(self.package.source / folder, resources)
        info = {"CFBundleExecutable": self.program.name, "CFBundlePackageType": "APPL",
                "CFBundleIdentifier": f"{self.package.info['id']}.mac", "CFBundleShortVersionString": "1",
                "LSMinimumSystemVersion": "11.0", "UIDeviceFamily": [2],
                "LSUIElement": True}  # no icon in the Dock
        (self.bundle / "Info.plist").write_bytes(plistlib.dumps(info))

    # ---- run ----

    def start(self, phone, home, server=0, language="en"):
        """Start the app in the size of a phone. `home` is the folder for its data. Returns a client."""
        port = free_port()
        environment = {**os.environ, "ALASS_HOME": str(home), "ALASS_SILENT": "1", "ALASS_TEST_PORT": str(port),
                       "ALASS_SCREEN_HEIGHT": str(SCREEN_HEIGHTS[phone]), "ALASS_SERVER": str(server)}
        self.log = (self.folder / f"log {phone}.txt").open("w")
        self.process = subprocess.Popen([self.program, "-AppleLanguages", f"({language})", "-AppleLocale", language],
                                        env=environment, stdout=self.log, stderr=self.log)
        app = App(port)
        app.name = self.package.info["name"].removesuffix("Dev").lower()
        wait_for(lambda: self.process.poll() is not None or app.is_running(), 20, "the app does not start")
        assert self.process.poll() is None, f"the app stopped, see {self.log.name}"
        log = Path(self.log.name).read_text()
        assert "is implemented in both" not in log, f"Apple has a class with the same name: {log[:300]}"
        return app

    def stop(self):
        self.process.terminate()
        self.process.wait(5)
        self.log.close()
