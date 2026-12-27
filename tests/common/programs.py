"""Compiles parts of the packages for the Mac, so that the tests can call them without a phone."""
import fcntl
import hashlib
import json
import os
import subprocess
from pathlib import Path

from package import ROOT

CACHE = Path.home() / "Library/Caches/alass-repo/unit"


def compile_for_mac(name, sources, *flags, headers=()):
    """Compile `sources` (paths in the repo) to one file and return its path. Do nothing if it is new.

    `flags` select the kind of the file: with "-shared" it is a library for ctypes, else a program.
    """
    files = [ROOT / source for source in sources]
    inputs = files + [path for folder in {*headers, *(file.parent for file in files)}
                      for path in (ROOT / folder).glob("*.h")]
    command = ["clang", "-g", "-O1", "-Wall", "-Wno-deprecated-declarations", "-DALASS_DEV", "-fobjc-arc",
               f"-I{ROOT / 'shared'}", *(f"-I{ROOT / folder}" for folder in headers), *files, *flags]
    key = hashlib.sha256(repr(command).encode()).hexdigest()[:8]  # a change of the flags compiles again
    output = CACHE / f"{name}-{key}"
    CACHE.mkdir(parents=True, exist_ok=True)
    with (CACHE / f"{name}.lock").open("w") as lock:  # two test processes can ask for the same file
        fcntl.flock(lock, fcntl.LOCK_EX)
        if not output.exists() or output.stat().st_mtime < max(path.stat().st_mtime for path in inputs):
            result = subprocess.run([*command, "-o", output], stderr=subprocess.PIPE, text=True)
            assert result.returncode == 0, f"{name} does not compile:\n{result.stderr}"
    return output


class JSONProgram:
    """A program that reads a JSON list from each line of its input and answers with a line of JSON."""

    def __init__(self, program, home, **environment):
        self.program, self.home, self.log = program, home, home / "log.txt"
        self.environment = {**os.environ, "ALASS_HOME": str(home), **environment}
        self.process = None

    def start(self):
        self.process = subprocess.Popen([self.program], env=self.environment, stdin=subprocess.PIPE,
                                        stdout=subprocess.PIPE, stderr=self.log.open("w"), text=True)

    def __call__(self, *command):
        if not self.process or self.process.poll() is not None:  # also after a crash in an earlier test
            self.start()
        self.process.stdin.write(json.dumps(command) + "\n")
        self.process.stdin.flush()
        line = self.process.stdout.readline()
        if not line:
            self.process.wait(5)
            raise AssertionError(f"the program stopped at {command}:\n{self.log.read_text()[-3000:]}")
        return json.loads(line)[0]

    def stop(self):
        if self.process:
            self.process.kill()
            self.process.wait(5)
