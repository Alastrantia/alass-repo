#!/usr/bin/env python3
"""Make the website and the Cydia source in docs/. GitHub Pages shows this folder.

    tools/source.py            build all packages, then write docs/
    tools/source.py --pages    write only the pages, with the packages that are in docs/ now

Commit docs/ after this. Cydia reads `Release` and `Packages.bz2`, and opens the page of a package.
"""
import bz2
import gzip
import hashlib
import html
import re
import shutil
import sys
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE.parent / "shared/art")]
from materials import linen  # noqa: E402
from package import ROOT, SITE, Package, all_names  # noqa: E402

DOCS = ROOT / "docs"
ORDER = ["tonearm", "parley", "airpods", "airplayfix", "wpa3fix", "passfix"]
RELEASE = """Origin: alass repo
Label: alass repo
Suite: stable
Version: 1.0
Codename: ios
Architectures: iphoneos-arm
Components: main
Description: Apps and tweaks for iOS 6
"""


# ---- packages ----

def build(name):
    """Build the public package and put the files in docs/."""
    package = Package(name)
    package.build()
    for old in (DOCS / "debs").glob(f"{package.info['id']}_*.deb"):
        old.unlink()
    shutil.copy(package.deb, DOCS / "debs")
    if package.ipa:
        shutil.copy(package.ipa, DOCS / "apps")
    return package


def index_entry(package):
    """The control file of the package, and the size and checksums of its .deb."""
    data = package.deb.read_bytes()
    entry = package.control_file() + f"Filename: debs/{package.deb.name}\nSize: {len(data)}\n"
    for field, kind in (("MD5sum", "md5"), ("SHA1", "sha1"), ("SHA256", "sha256")):
        entry += f"{field}: {hashlib.new(kind, data).hexdigest()}\n"
    return entry


def write_index(packages):
    index = "\n".join(map(index_entry, packages)).encode()
    (DOCS / "Packages").write_bytes(index)
    (DOCS / "Packages.bz2").write_bytes(bz2.compress(index))
    (DOCS / "Packages.gz").write_bytes(gzip.compress(index, mtime=0))
    (DOCS / "Release").write_text(RELEASE)


# ---- pages ----

def list_items(name, heading):
    """The items of a list in the README of a package."""
    readme = (ROOT / "packages" / name / "README.md").read_text()
    section = readme.split(f"## {heading}\n", 1)[1].split("\n## ", 1)[0]
    return re.findall(r"^- (.*)$", section, re.M)


def as_html(text):
    """Change the Markdown of one sentence to HTML. Links stay as text."""
    text = html.escape(text, quote=False)
    text = re.sub(r"\[([^]]*)\]\([^)]*\)", r"\1", text)
    text = re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", text)
    return re.sub(r"`(.+?)`", r"<code>\1</code>", text)


def group(title, rows):
    """A group of rows, as in the Settings app of iOS 6."""
    items = "".join(f"<li>{row}</li>" for row in rows)
    return f"<h2>{title}</h2>\n<ul>{items}</ul>\n" if rows else ""


def page(title, body, depth):
    template = (HERE / "page.html").read_text()
    return template.replace("{title}", title).replace("{root}", "../" * depth).replace("{body}", body)


def write_package_page(name):
    package = Package(name)
    folder = DOCS / name
    folder.mkdir(exist_ok=True)
    source = ROOT / "packages" / name
    shutil.copy(source / "icon.png", folder / "icon.png")
    screens = []
    for picture in sorted((source / "pictures").glob("*.png")):
        # iOS 6 does not know WebP, and a large PNG needs too much memory there.
        image = Image.open(picture)
        image.resize((image.width * 2 // 3, image.height * 2 // 3), Image.LANCZOS).save(folder / picture.name, optimize=True)
        screens.append(f'<img src="{picture.name}" height="370" alt="">')
    info = package.info
    body = (f'<header><img src="icon.png" width="76" height="76" alt=""><div><h1>{info["name"]}</h1>'
            f'<p>Version {info["version"]}</p></div></header>\n<ul><li>{html.escape(info["summary"])}</li></ul>\n')
    if screens:
        body += f'<div class="screens">{"".join(screens)}</div>\n'
    body += group("What it does", [as_html(item) for item in list_items(name, "What it does")])
    body += group("Good to know", [as_html(item) for item in list_items(name, "Good to know")]
                  if "## Good to know" in (source / "README.md").read_text() else [])
    address = f"https://github.com/Alastrantia/alass-repo/tree/main/packages/{name}"
    body += f'<ul><li class="link"><a href="{address}">Source and instructions</a></li></ul>\n'
    (folder / "index.html").write_text(page(info["name"], body, 1))


def write_home_page():
    packages = [Package(name).info | {"folder": name} for name in ORDER]
    rows = "".join(f'<li class="link package"><a href="{info["folder"]}/"><img src="{info["folder"]}/icon.png" width="57" '
                   f'height="57" alt=""><b>{info["name"]}</b><span>{html.escape(info["summary"])}</span></a></li>' for info in packages)
    steps = ["Open Cydia on your iPhone.", "Touch <b>Sources</b>, <b>Edit</b>, <b>Add</b>.", f"Type <code>{SITE}/</code>",
             "Open the new source and install a package."]
    body = ('<header><img src="icon.png" width="76" height="76" alt=""><div><h1>alass repo</h1>'
            f"<p>Apps and tweaks for iOS 6</p></div></header>\n<ul>{rows}</ul>\n")
    body += "<h2>Install</h2>\n<ol>" + "".join(f"<li>{step}</li>" for step in steps) + "</ol>\n"
    body += ('<p class="note">You must have a jailbroken iPhone 4, iPhone 4S or iPhone 5 with iOS 6. If Cydia shows an error about '
             'a certificate, open <a href="http://tlsroot.litten.ca">tlsroot.litten.ca</a> in Safari on the phone first.</p>\n')
    body += '<ul><li class="link"><a href="https://github.com/Alastrantia/alass-repo">Source code</a></li></ul>\n'
    (DOCS / "index.html").write_text(page("alass repo", body, 0))


def write_pages():
    # Cydia divides the size by 2 until it is 32 points or less, so 64 pixels give the best result.
    for file_name, size in (("CydiaIcon.png", 64), ("icon.png", 152)):
        Image.open(ROOT / "brand/icon.png").resize((size, size), Image.LANCZOS).save(DOCS / file_name, optimize=True)
    cloth = Image.fromarray((linen(128, "#d3d7dd", amount=.02)[..., :3].clip(0, 1) * 255).astype("uint8"))
    cloth.quantize(32).save(DOCS / "linen.png", optimize=True)
    (DOCS / ".nojekyll").touch()  # GitHub must not change the files
    write_home_page()
    for name in ORDER:
        write_package_page(name)


if __name__ == "__main__":
    assert sorted(ORDER) == all_names(), "ORDER must have all packages"
    for folder in ("debs", "apps"):
        (DOCS / folder).mkdir(parents=True, exist_ok=True)
    if "--pages" not in sys.argv:
        write_index([build(name) for name in ORDER])
    write_pages()
