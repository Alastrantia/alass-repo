"""Build one package: compile, link, sign, and put the result in a .deb (and an .ipa for an app without tweaks).

Each folder in packages/ has a package.toml. That file is the only input that this tool needs.
"""
import plistlib
import shutil
import subprocess
import tomllib
import zipfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import deb
import mbedtls
import sdk

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "out"
TWEAK_FOLDER = "Library/MobileSubstrate/DynamicLibraries"
SITE = "https://alastrantia.github.io/alass-repo"

# -marm: the current Apple linker loses the Thumb bit in function pointers. ARM code has no such bit.
COMPILE = ["-target", "armv7-apple-ios6.0", "-marm", "-Os", "-Wall",
           "-Wno-deprecated-declarations", "-Wno-arc-performSelector-leaks", "-Wno-arc-retain-cycles",
           "-Werror=unguarded-availability", f"-I{ROOT / 'shared'}"]
LINK = ["-target", "armv7-apple-ios6.0", "-Wl,-dead_strip,-platform_version,ios,6.0,6.1"]


def all_names():
    return sorted(path.parent.name for path in ROOT.glob("packages/*/package.toml"))


def run(*command, **options):
    return subprocess.run([str(part) for part in command], check=True, **options)


class Package:
    def __init__(self, name, dev=False, private=False):
        """dev: a separate test app. private: use the pictures in *.local folders, for your own phone."""
        self.name, self.dev, self.private = name, dev, private
        self.source = ROOT / "packages" / name
        self.info = tomllib.loads((self.source / "package.toml").read_text())
        package_id = self.info["id"]
        if dev and "app" in self.info:  # a separate app beside the normal one, with its own data
            self.info["id"] += ".dev"
            self.info["name"] += "Dev"
        self.work = OUT / name
        self.root = self.work / "root"  # the files as they are on the phone
        self.deb = OUT / f"{self.info['id']}_{self.info['version']}_iphoneos-arm.deb"
        # An app can have a different id than its package. iOS keeps its own preferences below that id.
        self.app_id = self.info.get("app", {}).get("id", package_id) + (".dev" if dev else "")
        # An .ipa cannot contain tweaks, and without them such an app has no function.
        has_ipa = "app" in self.info and "tweak" not in self.info
        self.ipa = OUT / f"{self.info['name']}.ipa" if has_ipa else None

    def build(self):
        self.sdk = sdk.prepare()
        shutil.rmtree(self.work, ignore_errors=True)
        self.root.mkdir(parents=True)
        if "app" in self.info:
            self._app(self.info["app"])
        for tweak in self.info.get("tweak", []):
            self._tweak(tweak)
        for tool in self.info.get("tool", []):
            self._tool(tool)
        for source, target in self.info.get("resources", {}).items():
            self._copy_resources(self.source / source, self.root / target.lstrip("/"))
            private = self.source / f"{source}.local"  # git ignores this folder
            if self.private and private.exists():
                self._copy_resources(private, self.root / target.lstrip("/"))
        if "app" not in self.info:
            self._icon_for_cydia()
        scripts = {"postinst": self._script(), "postrm": self._script()}
        deb.write(self.deb, self.root, self.control_file(), scripts)
        print(f"built {self.deb.relative_to(ROOT)} ({self.deb.stat().st_size // 1024} KB)")

    def install(self):
        """Copy the .deb to the phone and install it there."""
        ssh = ROOT / "tools/phone/ssh.sh"
        run(ssh, "cat > /tmp/alass.deb", stdin=self.deb.open("rb"))
        run(ssh, "dpkg -i /tmp/alass.deb && rm /tmp/alass.deb")

    # ---- the parts of a package ----

    def _tweak(self, tweak):
        """A dynamic library that Substrate loads into the programs in its filter."""
        library = self.root / TWEAK_FOLDER / f"{tweak['name']}.dylib"
        self._link(library, tweak, ["-dynamiclib", "-install_name", f"/{TWEAK_FOLDER}/{library.name}"])
        self._sign(library)
        # Substrate wants all rules to be true. With the mode "Any", one of them is sufficient.
        rules = {key.capitalize(): tweak[key] for key in ("executables", "bundles", "mode") if key in tweak}
        library.with_suffix(".plist").write_bytes(plistlib.dumps({"Filter": rules}, fmt=plistlib.FMT_BINARY))

    def _tool(self, tool):
        """A program for the command line of the phone."""
        program = self.root / tool["path"].lstrip("/")
        self._link(program, tool)
        self._sign(program, self.source / tool["entitlements"] if "entitlements" in tool else None)

    def _app(self, app):
        """An app. The .deb puts it in /Applications."""
        bundle = self.root / "Applications" / f"{self.info['name']}.app"
        program = bundle / self.info["name"]
        self._link(program, app)
        if not self.dev:  # the names of the functions, StallWatch needs them
            run("strip", "-x", program, stderr=subprocess.DEVNULL)
        for folder in app["resources"]:
            self._copy_resources(self.source / folder, bundle)
        with (self.source / app["info"]).open("rb") as file:
            info = plistlib.load(file)
        info["CFBundleShortVersionString"] = info["CFBundleVersion"] = self.info["version"]
        info["CFBundleIdentifier"] = self.app_id
        info["CFBundleExecutable"] = info["CFBundleName"] = info["CFBundleDisplayName"] = self.info["name"]
        (bundle / "Info.plist").write_bytes(plistlib.dumps(info, fmt=plistlib.FMT_BINARY))
        (bundle / "PkgInfo").write_text("APPL????")
        self._sign(program, self.source / app["entitlements"], self.app_id)
        if self.ipa:
            self._archive(bundle, self.source / app["artwork"])

    def _archive(self, bundle, artwork):
        """The .ipa is for AppSync."""
        with zipfile.ZipFile(self.ipa, "w", zipfile.ZIP_DEFLATED) as archive:
            for path in sorted(bundle.rglob("*")):
                archive.write(path, Path("Payload", bundle.name) / path.relative_to(bundle))
            archive.write(artwork, "iTunesArtwork")
        print(f"built {self.ipa.relative_to(ROOT)} ({self.ipa.stat().st_size // 1024} KB)")

    def _icon_for_cydia(self):
        """Cydia shows the icon of a package only if it is a file on the phone. An app has one already."""
        icon = self.root / "Library/Alass" / f"{self.name}.png"
        icon.parent.mkdir(parents=True)
        run("sips", "-z", 128, 128, self.source / "icon.png", "--out", icon, stdout=subprocess.DEVNULL)

    # ---- steps ----

    def _link(self, output, part, extra=()):
        """Compile the sources of a part at the same time, then link them."""
        patterns = part["sources"] + (part.get("dev_sources", []) if self.dev else [])
        sources = [path for pattern in patterns for path in sorted(self.source.glob(pattern))]
        if not sources:
            raise SystemExit(f"{self.name}: no sources match {patterns}")
        sources += [path for pattern in part.get("shared", []) for path in sorted((ROOT / "shared").glob(pattern))]
        if self.dev and "app" in self.info:
            sources += sorted((ROOT / "shared/dev").glob("*.m"))
        libraries = []
        if part.get("tls"):  # the HTTPS client in shared/net, with Mbed TLS
            sources += self.tls_sources()
            fast = ["-O2" if flag == "-Os" else flag for flag in COMPILE]
            libraries = [mbedtls.build("ios", ["clang", *fast, "-isysroot", str(self.sdk)])]
        with ThreadPoolExecutor(4) as pool:
            objects = list(pool.map(lambda source: self._compile(source, part.get("defines", [])), sources))
        output.parent.mkdir(parents=True, exist_ok=True)
        frameworks = [word for name in part.get("frameworks", []) for word in ("-framework", name)]
        result = subprocess.run(
            ["clang", *LINK, "-isysroot", self.sdk, *extra, *objects, *libraries, "-o", output, *frameworks, *part.get("flags", [])],
            capture_output=True, text=True)
        messages = [line for line in result.stderr.splitlines() if "liblaunch" not in line and "deprecated" not in line]
        if messages:
            print("\n".join(messages))
        if result.returncode:
            raise SystemExit(f"{self.name}: the linker failed")
        if "[Thumb]" in run("nm", "-m", output, capture_output=True, text=True).stdout:
            raise SystemExit(f"{output.name} contains Thumb code, see COMPILE in tools/package.py")

    def _compile(self, source, defines):
        output = self.work / "objects" / source.relative_to(ROOT).with_suffix(".o")
        output.parent.mkdir(parents=True, exist_ok=True)
        flags = ["-fobjc-arc"] if source.suffix == ".m" else []
        flags += [f"-D{name}" for name in defines] + (["-DALASS_DEV"] if self.dev else [])
        flags += [f"-I{folder}" for folder in self._header_folders()]
        flags += mbedtls.FLAGS if source.parent.name == "net" else []
        if subprocess.run(["clang", *COMPILE, "-isysroot", self.sdk, *flags, "-c", source, "-o", output]).returncode:
            raise SystemExit(f"{source.relative_to(ROOT)} does not compile")
        return output

    def _header_folders(self):
        folders = {path.parent for path in (self.source / "src").rglob("*.h")}
        return sorted(folders | ({ROOT / "shared/net"} if self.info.get("app", {}).get("tls") else set()))

    @staticmethod
    def tls_sources():
        return sorted(path for path in (ROOT / "shared/net").iterdir() if path.suffix in (".c", ".m"))

    def _sign(self, program, entitlements=None, identifier=None):
        command = ["ldid", f"-S{entitlements or ''}"]
        run(*command, *([f"-I{identifier}"] if identifier else []), program)

    def _copy_resources(self, source, target):
        """Copy files. Text tables become binary, because iOS 6 reads those faster."""
        for path in source.rglob("*") if source.is_dir() else [source]:
            if path.is_dir() or path.name in (".DS_Store", "Info.plist", "entitlements.plist"):
                continue
            copy = target / (path.relative_to(source) if source.is_dir() else path.name)
            copy.parent.mkdir(parents=True, exist_ok=True)
            if path.suffix == ".strings":
                run("plutil", "-convert", "binary1", "-o", copy, path)
            else:
                shutil.copyfile(path, copy)

    # ---- texts for dpkg ----

    def control_file(self):
        icon = f"/Applications/{self.info['name']}.app/Icon@2x.png" if "app" in self.info else f"/Library/Alass/{self.name}.png"
        size = sum(path.stat().st_size for path in self.root.rglob("*") if path.is_file()) // 1024
        fields = {
            "Package": self.info["id"], "Name": self.info["name"], "Version": self.info["version"],
            "Architecture": "iphoneos-arm", "Section": self.info["section"], "Installed-Size": size,
            "Depends": ", ".join(self.info["depends"]),
            "Maintainer": "Alastrantia", "Author": "Alastrantia",
            "Homepage": "https://github.com/Alastrantia/alass-repo",
            "Depiction": f"{SITE}/{self.name}/", "Icon": f"file://{icon}",
            "Description": self.info["summary"],
        }
        return "".join(f"{key}: {value}\n" for key, value in fields.items())

    def _script(self):
        """Start the changed programs again. iOS starts them immediately after `killall`."""
        lines = ["#!/bin/sh"]
        if "app" in self.info:
            # Without this, an update shows the old icon.
            lines.append(f"rm -f /var/mobile/Library/Caches/com.apple.IconsCache/{self.app_id}_*")
            lines.append("su mobile -c uicache >/dev/null 2>&1")
        # Substrate must finish in one program before the next one starts, or it loads no tweaks there.
        lines.append(" ; sleep 4\n".join(f"killall {name} 2>/dev/null" for name in self.info.get("restart", [])))
        return "\n".join(line for line in lines + ["exit 0"] if line) + "\n"
