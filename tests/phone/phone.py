"""A real iPhone as a test device: SSH, and touches on the screen with tools/phone/finger.m."""
import plistlib
import re
import subprocess

from package import ROOT

SSH = ROOT / "tools/phone/ssh.sh"
PREFERENCES = "/var/mobile/Library/Preferences"
CRASH_REPORTS = "/var/mobile/Library/Logs/CrashReporter"

# The English keyboard of iOS 6 on a screen with 480 points: the middle of each key.
ROWS = [("qwertyuiop", 16, 295), ("asdfghjkl", 32, 349), ("zxcvbnm", 64, 403)]
KEYS = {letter: (x + index * 32, y) for letters, x, y in ROWS for index, letter in enumerate(letters)}
KEYS[" "] = (160, 457)
ENTER = (278, 457)


def run(command, data=None, seconds=40):
    """Run a command on the phone. Returns what it prints."""
    result = subprocess.run([SSH, command], input=data, capture_output=True, timeout=seconds)
    assert result.returncode == 0, f"{command}: {result.stderr.decode().strip()}"
    return result.stdout


def is_connected():
    try:
        return run("echo ok", seconds=10) == b"ok\n"
    except (AssertionError, subprocess.TimeoutExpired):
        return False


def crash_reports(name):
    return set(re.findall(rf"{name}_\S+", run(f"ls {CRASH_REPORTS}").decode()))


def write_preferences(app_id, values):
    path = f"{PREFERENCES}/{app_id}.plist"
    run(f"cat > {path}; chown mobile:mobile {path}", plistlib.dumps(values))


class Finger:
    """Touches one app. The tool on the phone stops if a different app is in front."""

    def __init__(self, app_id):
        self.app_id = app_id

    def do(self, *steps):
        words = " ".join(str(round(step) if isinstance(step, float) and step > 5 else step) for step in steps)
        return run(f"/var/root/finger open {self.app_id} {words}")

    def tap(self, x, y):
        self.do("tap", x, y, "wait", .3)

    def tap_view(self, view):
        x, y, width, height = view["visible"]
        self.tap(x + width / 2, y + height / 2)

    def hold(self, x, y, seconds=.9):
        self.do("hold", x, y, seconds, "wait", .5)

    def swipe(self, x1, y1, x2, y2, seconds=.25):
        self.do("swipe", x1, y1, x2, y2, seconds, "wait", .3)

    def press(self, button):
        """home, up, down, lock, or play (the button of the headphones)"""
        self.do("press", button, .05, "wait", .4)

    def type(self, text):
        self.do(*(part for letter in text for part in ("tap", *KEYS[letter])), "wait", .4)

    def quit(self):
        run(f"/var/root/finger quit {self.app_id}")
