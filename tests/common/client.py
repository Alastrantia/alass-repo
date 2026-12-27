"""Talks to the test server inside an app (shared/dev/TestServer.h), on the Mac or on a phone."""
import io
import json
import socket
import time

from PIL import Image


class App:
    def __init__(self, port):
        self.port = port

    def ask(self, command, seconds=15):
        """Send one command and return the answer as bytes."""
        with socket.create_connection(("127.0.0.1", self.port), 5) as connection:
            connection.settimeout(seconds)
            connection.sendall(command.encode())
            parts = []
            while part := connection.recv(65536):
                parts.append(part)
        return b"".join(parts)

    def do(self, command):
        """Send a command that must succeed."""
        answer = self.ask(command).decode()
        assert answer == "ok", f"{command}: {answer}"

    def json(self, command):
        return json.loads(self.ask(command))

    def screen(self):
        return self.ask("screen").decode()

    def views(self):
        return self.json("tree")

    def picture(self):
        return Image.open(io.BytesIO(self.ask("shot"))).convert("RGB")

    def frames_per_second(self):
        return float(self.ask("frames"))

    def find(self, text, kind=""):
        """The visible view with this text or label. A view in front comes first."""
        for view in reversed(self.views()):
            if text in (view.get("text"), view.get("label")) and kind in view["class"]:
                return view
        return None

    def touch(self, view):
        """Touch the middle of a view from views() or find()."""
        x, y, width, height = view["visible"]
        self.do(f"touch {x + width / 2},{y + height / 2}")

    def count(self, kind):
        return sum(view["class"] == kind for view in self.views())

    def is_running(self):
        try:
            return bool(self.ask("state"))
        except OSError:
            return False


def wait_for(condition, seconds=10, message="", every=.1):
    """Ask again and again until the condition is true. Returns its value."""
    end = time.monotonic() + seconds
    while True:
        value = condition()
        if value:
            return value
        assert time.monotonic() < end, message or f"nothing after {seconds} s"
        time.sleep(every)
