"""The programs of iOS 6.1.3 for each group of phones, and the packages of this repo."""
import pytest

import apple_code
import firmware
from package import OUT, Package, all_names


@pytest.fixture(scope="session", params=firmware.ALL, ids=lambda group: group.phones)
def phone(request):
    """One group of phones with the same system. Tests skip it if the files are not here."""
    group = request.param
    folder = firmware.FOLDER / group.processor
    missing = [name for name in group.checksums if not (folder / name).exists()]
    if missing:
        pytest.skip(f"no files for {group.phones}: run tools/firmware.py")
    return Phone(group, folder)


class Phone:
    def __init__(self, group, folder):
        self.programs = {name: apple_code.program(folder / name) for name in firmware.PATHS}
        self.libraries = apple_code.SharedCache(folder / group.cache)

    def classes(self):
        """All classes of the system libraries and of the programs that load a tweak."""
        found = dict(self.libraries.classes)
        for name in ("SpringBoard", "Preferences"):
            found.update(self.programs[name].classes())
        return found


@pytest.fixture(scope="session")
def built_files():
    """The programs and libraries of all packages, by name. Build them if they are not there."""
    files = {}
    for name in all_names():
        package = Package(name)
        if not package.deb.exists():
            package.build()
        for path in package.root.rglob("*"):
            if path.is_file() and path.open("rb").read(4) == b"\xce\xfa\xed\xfe":
                files[path.name] = path
    assert files, f"nothing in {OUT}"
    return files
