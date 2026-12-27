"""Write a Debian package (.deb) that dpkg on iOS 6 can read. No phone and no dpkg are necessary."""
import io
import tarfile
import time
from pathlib import Path


def _tar(add_files):
    """Return a .tar.gz as bytes. All files in it belong to root."""
    data = io.BytesIO()
    with tarfile.open(fileobj=data, mode="w:gz", format=tarfile.GNU_FORMAT, compresslevel=9) as tar:
        add_files(tar)
    return data.getvalue()


def _entry(name, mode, size=0, kind=tarfile.REGTYPE):
    info = tarfile.TarInfo(name)
    info.mode, info.size, info.type = mode, size, kind
    info.uname, info.gname = "root", "wheel"
    # SpringBoard keeps the old icon after an update if the date of the file is the same.
    info.mtime = int(time.time())
    return info


def _add_folder(tar, folder):
    for path in sorted(folder.rglob("*")):
        name = "./" + path.relative_to(folder).as_posix()
        if path.name == ".DS_Store":
            continue
        if path.is_dir():
            tar.addfile(_entry(name + "/", 0o755, kind=tarfile.DIRTYPE))
        else:
            content = path.read_bytes()
            mode = 0o755 if path.stat().st_mode & 0o100 else 0o644
            tar.addfile(_entry(name, mode, len(content)), io.BytesIO(content))


def _add_control(tar, control, scripts):
    for name, text in {"control": control, **scripts}.items():
        content = text.encode()
        tar.addfile(_entry("./" + name, 0o644 if name == "control" else 0o755, len(content)), io.BytesIO(content))


def _ar(members):
    """Return an `ar` archive. A .deb is an `ar` archive with three members in a fixed order."""
    out = b"!<arch>\n"
    for name, content in members:
        out += f"{name:<16}{0:<12}{0:<6}{0:<6}{'100644':<8}{len(content):<10}`\n".encode() + content
        out += b"\n" * (len(content) % 2)  # each member starts at an even position
    return out


def write(path: Path, root: Path, control: str, scripts: dict):
    """Make the package `path` from the files below `root`.

    `control` is the text of the control file. `scripts` maps names such as "postinst" to shell scripts.
    """
    path.write_bytes(
        _ar([
            ("debian-binary", b"2.0\n"),
            ("control.tar.gz", _tar(lambda tar: _add_control(tar, control, scripts))),
            ("data.tar.gz", _tar(lambda tar: _add_folder(tar, root))),
        ])
    )
