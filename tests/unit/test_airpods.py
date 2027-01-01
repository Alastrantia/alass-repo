"""The AirPods tweak without AirPods and without a phone.

The real hub (BTServer part) and the real class APPods (SpringBoard part) run on the Mac and talk to
each other. Only the Bluetooth stack is a stand-in: the test decides what the AirPods say.
"""
import ctypes
import json
import os
import plistlib
import queue
import re
import socket
import subprocess
import threading
import time

import pytest

from package import ROOT
from programs import CACHE, compile_for_mac

HUB = "packages/airpods/src/hub"
COMMON = "packages/airpods/src/common"
SPRINGBOARD = "packages/airpods/src/springboard"
SOCKET = "hub.sock"  # in the folder where the program runs
LOG = CACHE / "hub.log"
SOCKET_FLAG = f'-DHUB_SOCKET="{SOCKET}"'
ADDRESS = "00:00:00:00:20:14"  # simulated AirPods Pro 2, see productOfAddress: in APModel.m
OFF, CANCELLATION, TRANSPARENCY, ADAPTIVE = 1, 2, 3, 4
OWNER, MODE, CONVERSATION, ALLOW_OFF = 0x06, 0x0D, 0x28, 0x34
PHONE, THIS_PHONE, OTHER_DEVICE = "AABBCC000001", 1, 2  # the address in airpods_state.m, and the sources
NO_ROOM, POWER_OFF = 720, 721  # reasons why the AirPods close the channel

# What LibrePods sends (github.com/kavishdevar/librepods, commit 89356c0: AACPManager.kt and
# docs/control_commands.md). Our packets must be the same. The AirPods become silent if a byte is missing.
HELLO = bytes.fromhex("00000400010002000000000000000000")
FEATURES = bytes.fromhex("040004004d00d700000000000000")
SEND_ALL_VALUES = bytes.fromhex("040004000f00ffffffff")
SETTINGS = {  # name in APPods.h: {values: packet}
    "Microphone": {(0,): "0400040009000100000000", (1,): "0400040009000101000000", (2,): "0400040009000102000000"},
    "Owner": {(1,): "0400040009000601000000", (0,): "0400040009000600000000"},
    "Mode": {(1,): "0400040009000d01000000", (2,): "0400040009000d02000000", (3,): "0400040009000d03000000",
             (4,): "0400040009000d04000000"},
    "HoldAction": {(1, 5): "0400040009001601050000", (5, 1): "0400040009001605010000"},
    "PressSpeed": {(0,): "0400040009001700000000", (2,): "0400040009001702000000"},
    "HoldTime": {(0,): "0400040009001800000000", (2,): "0400040009001802000000"},
    "ModeCycle": {(6,): "0400040009001a06000000", (15,): "0400040009001a0f000000"},
    "OneBudCancellation": {(1,): "0400040009001b01000000", (2,): "0400040009001b02000000"},
    "ToneVolume": {(70,): "0400040009001f46500000", (100,): "0400040009001f64500000"},
    "VolumeSwipe": {(1,): "0400040009002501000000", (2,): "0400040009002502000000"},
    "PersonalVolume": {(1,): "0400040009002601000000", (2,): "0400040009002602000000"},
    "Conversation": {(1,): "0400040009002801000000", (2,): "0400040009002802000000"},
    "AdaptiveLevel": {(0,): "0400040009002e00000000", (100,): "0400040009002e64000000"},
    "CaseSounds": {(1,): "0400040009003101000000", (2,): "0400040009003102000000"},
    "AllowOff": {(1,): "0400040009003401000000", (2,): "0400040009003402000000"},
    "SleepPause": {(1,): "0400040009003501000000", (2,): "0400040009003502000000"},
}
RENAMES = {"Pods": "040004001a00010400506f6473", "Zoë": "040004001a000104005a6fc3ab"}


def setting(number, value, second=0):
    return bytes([4, 0, 4, 0, 9, 0, number, value, second, 0, 0])


def batteries(*entries):
    return bytes([4, 0, 4, 0, 4, 0, len(entries)]) + b"".join(
        bytes([part, 1, level, state, 1]) for part, level, state in entries)


def packets(name):
    """The packets of a file in tests/common/airpods/, which the tool `pods fake` also uses."""
    lines = (ROOT / "tests/common/airpods" / f"{name}.fake").read_text().splitlines()
    return [bytes.fromhex(line) for line in lines if line.startswith("04 ")]


class Stack:
    """The stand-in for the Bluetooth stack, see programs/fake_stack.c."""

    def __init__(self, library):
        self.library = library

    connect_count = property(lambda self: self.library.FakeCounter(0))
    disconnect_count = property(lambda self: self.library.FakeCounter(1))
    calls_without_lock = property(lambda self: self.library.FakeCounter(2))

    def sent(self):
        """All packets that the hub gave to the stack."""
        packets = []
        for index in range(self.library.FakeSentCount()):
            buffer = ctypes.create_string_buffer(256)
            length = self.library.FakeSent(index, buffer)
            packets.append(buffer.raw[:length])
        return packets

    def receive(self, *all_packets):
        for packet in all_packets:
            self.library.FakeReceived(packet, len(packet))

    def finish_sending(self, before, count):
        """Wait for `count` packets after the first `before` packets, and confirm each of them."""
        for number in range(before + 1, before + count + 1):
            wait_until(lambda: len(self.sent()) == number, "the hub sent nothing")
            self.library.FakeWritten()


class Pods:
    """The program with the class APPods, see programs/airpods_state.m."""

    def __init__(self, program, folder, *arguments):
        self.process = subprocess.Popen([program, *arguments], cwd=folder, stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
        self.lines, self.events, self.state = queue.Queue(), [], {}
        threading.Thread(target=self._read, daemon=True).start()
        self.wait_for(lambda: "started" in self.events)

    def _read(self):
        for line in self.process.stdout:
            self.lines.put(json.loads(line))

    def do(self, command):
        self.events.clear()
        self.process.stdin.write(command + "\n")
        self.process.stdin.flush()
        self.wait_for(lambda: "done" in self.events)

    def wait_for(self, condition, seconds=5):
        """Read the output of the program until the condition is true."""
        end = time.monotonic() + seconds
        while not condition():
            try:
                message = self.lines.get(timeout=max(end - time.monotonic(), .01))
            except queue.Empty:
                raise AssertionError(f"did not happen. Events: {self.events}, state: {self.state}") from None
            self.events.append(message["event"])
            self.state = message["state"]

    def wait_quietly(self, seconds):
        """Read all output for some time."""
        end = time.monotonic() + seconds
        while (left := end - time.monotonic()) > 0:
            try:
                message = self.lines.get(timeout=left)
            except queue.Empty:
                return
            self.events.append(message["event"])
            self.state = message["state"]

    def stop(self):
        self.process.stdin.close()
        self.process.wait(5)


def wait_until(condition, problem, seconds=5):
    end = time.monotonic() + seconds
    while not condition():
        assert time.monotonic() < end, problem
        time.sleep(.005)


@pytest.fixture(scope="module")
def pods_program():
    sources = [f"{COMMON}/{name}" for name in ("APPods.m", "APHubClient.m", "APModel.m")]
    sources += [f"{SPRINGBOARD}/{name}" for name in ("APConnection.m", "APMusic.m")]
    return compile_for_mac("airpods_state", ["tests/unit/programs/airpods_state.m", *sources], SOCKET_FLAG,
                           "-DCFAbsoluteTimeGetCurrent=TestTime", "-framework", "Foundation",
                           headers=[COMMON, SPRINGBOARD, "tests/unit/programs"])


@pytest.fixture(scope="module")
def hub(tmp_path_factory):
    """Load the hub into this process. It starts its server immediately, in the current folder."""
    path = compile_for_mac("hub", [f"{HUB}/channel.c", f"{HUB}/server.c", f"{HUB}/media_time.c",
                                   "tests/unit/programs/fake_stack.c"],
                           SOCKET_FLAG, f'-DLOG_FILE="{LOG}"', "-shared", headers=[HUB])
    folder, old_folder = tmp_path_factory.mktemp("hub"), os.getcwd()
    os.chdir(folder)
    library = ctypes.CDLL(str(path))
    wait_until((folder / SOCKET).exists, "the hub does not start")
    time.sleep(.05)
    os.chdir(old_folder)
    return Stack(library), folder


@pytest.fixture
def stack(hub):
    return hub[0]


@pytest.fixture
def pods(stack, hub, pods_program):
    client = Pods(pods_program, hub[1])
    yield client
    if stack.connect_count:
        stack.library.FakeClosed(0)  # the next test starts with a closed channel
    client.stop()
    assert stack.calls_without_lock == 0


@pytest.fixture
def connected(stack, pods):
    """APPods with an open channel."""
    connect(stack, pods)
    return pods


def connect(stack, pods):
    count = stack.connect_count
    pods.do(f"open {ADDRESS}")
    wait_until(lambda: stack.connect_count == count + 1, "the hub does not open the channel")
    stack.library.FakeConnected(0)
    pods.wait_for(lambda: pods.state["isOpen"])


# ---- the channel ----

def test_connect_and_hello(stack, pods):
    before = len(stack.sent())
    connect(stack, pods)
    assert pods.state["address"] == ADDRESS
    assert pods.state["model"] == "AirPods Pro 2"
    pods.do("hello")
    stack.finish_sending(before, 3)
    hello, features, request = stack.sent()[before:]
    assert hello == HELLO
    assert features == FEATURES
    assert request == SEND_ALL_VALUES
    stack.library.FakeClosed(721)
    pods.wait_for(lambda: "APPodsDidClose" in pods.events)
    assert pods.state["closeReason"] == 721


def setting_numbers():
    """The settings in APPods.h: name and number."""
    header = (ROOT / COMMON / "APPods.h").read_text()
    return {name: int(number, 16) for name, number in re.findall(r"APSetting(\w+) = (0x\w+)", header)}


def test_each_setting_has_the_packet_of_librepods():
    assert set(SETTINGS) == set(setting_numbers())  # for a new setting, add what LibrePods sends


@pytest.mark.parametrize("name", SETTINGS)
def test_settings_are_the_same_as_in_librepods(stack, connected, name):
    for values, packet in SETTINGS[name].items():
        before = len(stack.sent())
        connected.do(" ".join(map(str, ["set", setting_numbers()[name], *values])))
        stack.finish_sending(before, 1)
        assert stack.sent()[before].hex() == packet
        stack.receive(bytes.fromhex(packet))  # the AirPods confirm it


@pytest.mark.parametrize("name", RENAMES)
def test_a_new_name_is_the_same_as_in_librepods(stack, connected, name):
    before = len(stack.sent())
    connected.do(f"rename {name}")
    stack.finish_sending(before, 1)
    assert stack.sent()[before].hex() == RENAMES[name]


def test_the_stack_gets_one_packet_at_a_time(stack, connected):
    before = len(stack.sent())
    for value in range(1, 6):
        connected.do(f"set {0x2E} {value}")
    time.sleep(.1)
    assert len(stack.sent()) == before + 1  # the others wait for the confirmation
    stack.finish_sending(before, 5)
    assert [packet[7] for packet in stack.sent()[before:]] == [1, 2, 3, 4, 5]


def test_an_error_during_connection(stack, pods):
    stack.library.FakeSetErrors(0x6A, 0)
    pods.do(f"open {ADDRESS}")
    pods.wait_for(lambda: "APPodsDidFail" in pods.events)
    stack.library.FakeSetErrors(0, 0)
    connect(stack, pods)  # the next try works
    stack.library.FakeClosed(720)
    pods.wait_for(lambda: not pods.state["isOpen"])


def test_a_refused_connection(stack, pods):
    count = stack.connect_count
    pods.do(f"open {ADDRESS}")
    wait_until(lambda: stack.connect_count == count + 1, "the hub does not open the channel")
    pods.do(f"open {ADDRESS}")  # a second request at the same time changes nothing
    assert stack.connect_count == count + 1
    stack.library.FakeConnected(0x2D0)
    pods.wait_for(lambda: "APPodsDidFail" in pods.events)
    assert not pods.state["isOpen"]


def test_close(stack, connected):
    count = stack.disconnect_count
    connected.do("close")
    wait_until(lambda: stack.disconnect_count == count + 1, "the hub does not close the channel")


# ---- values ----

def test_batteries(stack, connected):
    stack.receive(batteries((2, 88, 2), (4, 85, 2), (8, 62, 1)))
    connected.wait_for(lambda: connected.state["left"])
    assert connected.state["right"] == [88, 1, 0]  # level, connected, charging
    assert connected.state["left"] == [85, 1, 0]
    assert connected.state["case"] == [62, 1, 1]
    assert connected.state["lowestLevel"] == 85
    # The case closes: it keeps its last level.
    stack.receive(batteries((2, 87, 2), (4, 84, 2), (8, 0, 4)))
    connected.wait_for(lambda: connected.state["right"] == [87, 1, 0])
    assert connected.state["case"] == [62, 0, 0]


def test_the_packets_of_all_models(stack, connected):
    for name in ("airpods2", "airpods4anc", "beats", "max", "onebud", "pro2", "pro3"):
        connected.events.clear()
        stack.receive(*packets(name))
        connected.wait_for(lambda: "APPodsBatteryDidChange" in connected.events)
    stack.receive(*packets("pro2"))
    connected.wait_for(lambda: connected.state["name"] == "AirPods Pro")
    assert connected.state["modelNumber"] == "A2699"
    assert connected.state["serialNumber"] == "XYZ12345"
    assert connected.state["firmware"] == "8A358"


def test_ears(stack, connected):
    stack.receive(bytes.fromhex("0400040006000000"))
    connected.wait_for(lambda: connected.state["budsInEar"] == 2)
    stack.receive(bytes.fromhex("0400040006000001"))
    connected.wait_for(lambda: connected.state["budsInEar"] == 1)
    assert connected.state["budsOutOfCase"] == 2
    stack.receive(bytes.fromhex("0400040006000202"))
    connected.wait_for(lambda: connected.state["budsOutOfCase"] == 0)


def test_the_modes_depend_on_the_model(stack, connected):
    stack.receive(setting(MODE, CANCELLATION))
    connected.wait_for(lambda: connected.state["modes"] == [OFF, TRANSPARENCY, CANCELLATION])
    stack.receive(setting(CONVERSATION, 1), setting(ALLOW_OFF, 2))
    connected.wait_for(lambda: connected.state["modes"] == [TRANSPARENCY, ADAPTIVE, CANCELLATION])


def test_short_and_unknown_packets_do_no_damage(stack, connected):
    for packet in packets("pro2"):
        stack.receive(*(packet[:length] for length in range(1, len(packet))))
    stack.receive(bytes([4, 0, 4, 0, 4, 0, 255]), bytes([4, 0, 4, 0, 0x1A, 0, 1, 200, 0, 65]), bytes(200))
    stack.receive(batteries((2, 50, 2)))
    connected.wait_for(lambda: connected.state["right"] == [50, 1, 0])


# ---- the noise mode ----

def test_the_mode_changes_immediately(stack, connected):
    stack.receive(setting(MODE, CANCELLATION))
    connected.wait_for(lambda: connected.state["mode"] == CANCELLATION)
    connected.do(f"set {MODE} {TRANSPARENCY}")
    assert connected.state["mode"] == TRANSPARENCY
    stack.library.FakeWritten()
    # The AirPods still report the old mode one time. The selection must not jump back.
    stack.receive(setting(MODE, CANCELLATION))
    connected.wait_quietly(.2)
    assert connected.state["mode"] == TRANSPARENCY
    stack.receive(setting(MODE, TRANSPARENCY))
    connected.wait_quietly(.1)
    # From now on, a report is a press on the AirPods.
    connected.events.clear()
    stack.receive(setting(MODE, ADAPTIVE))
    connected.wait_for(lambda: "APPodsModeDidChange" in connected.events)
    assert connected.state["mode"] == ADAPTIVE


def test_quick_taps_send_only_the_last_mode(stack, connected):
    stack.receive(setting(MODE, OFF))
    connected.wait_for(lambda: connected.state["mode"] == OFF)
    before = len(stack.sent())
    for mode in (TRANSPARENCY, ADAPTIVE, CANCELLATION):
        connected.do(f"set {MODE} {mode}")
    wait_until(lambda: len(stack.sent()) == before + 1, "the first change is not sent")
    stack.library.FakeWritten()
    stack.receive(setting(MODE, TRANSPARENCY))
    wait_until(lambda: len(stack.sent()) == before + 2, "the last change is not sent")
    stack.library.FakeWritten()
    stack.receive(setting(MODE, CANCELLATION))
    connected.wait_quietly(.2)
    assert [packet[7] for packet in stack.sent()[before:]] == [TRANSPARENCY, CANCELLATION]
    assert connected.state["mode"] == CANCELLATION


def test_a_refused_mode_goes_back(stack, connected):
    stack.receive(setting(MODE, TRANSPARENCY))
    connected.wait_for(lambda: connected.state["mode"] == TRANSPARENCY)
    connected.do(f"set {MODE} {CANCELLATION}")
    stack.library.FakeWritten()
    stack.receive(setting(MODE, TRANSPARENCY))  # they stay in the old mode
    connected.wait_for(lambda: connected.state["mode"] == TRANSPARENCY, seconds=5)


# ---- more than one client ----

def test_settings_and_springboard_show_the_same_values(stack, hub, connected, pods_program):
    stack.receive(*packets("pro2"))
    connected.wait_for(lambda: connected.state["left"])
    second = Pods(pods_program, hub[1])
    try:
        # A client that starts later gets the last packet of each kind.
        second.wait_for(lambda: second.state["isOpen"] and second.state["left"] == connected.state["left"])
        assert second.state["settings"] == connected.state["settings"]
        # The AirPods do not report a change, so the hub tells the other client.
        second.do(f"set {CONVERSATION} 2")
        connected.wait_for(lambda: connected.state["settings"].get(str(CONVERSATION)) == 2)
        second.do("rename Bärbels Pods")
        connected.wait_for(lambda: connected.state["name"] == "Bärbels Pods")
        for _ in range(2):
            stack.library.FakeWritten()
    finally:
        second.stop()


def test_connects_again_after_a_restart_of_the_daemon(pods_program, tmp_path):
    """A plain socket is the hub here, because the test must be able to stop it."""
    def listen():
        server = socket.socket(socket.AF_UNIX)
        old_folder = os.getcwd()
        os.chdir(tmp_path)  # the path of a socket can only have 104 characters
        server.bind(SOCKET)
        os.chdir(old_folder)
        server.listen()
        return server

    server = listen()
    client = Pods(pods_program, tmp_path)
    try:
        connection, _ = server.accept()
        connection.sendall(b"O\x08\x00" + bytes([0, 0, 0, 0, 0x20, 0x14, 0xA0, 2]))
        client.wait_for(lambda: client.state["isOpen"])
        connection.close()
        server.close()
        (tmp_path / SOCKET).unlink()
        client.wait_for(lambda: "APPodsDidClose" in client.events)
        server = listen()
        server.settimeout(5)
        server.accept()[0].close()
    finally:
        client.stop()
        server.close()


# ---- stay connected (APConnection) and control the music (APMusic) ----

@pytest.fixture
def phone(stack, hub, pods_program):
    """The tweak in "SpringBoard", 20 seconds after its start, with connected AirPods."""
    client = Pods(pods_program, hub[1], "springboard")
    client.do("later 20")
    connect_phone(stack, client)
    yield client
    stack.library.FakeClosed(0)
    client.stop()


def connect_phone(stack, client):
    """Bluetooth reports the AirPods, then the tweak opens the channel."""
    count = stack.connect_count
    client.do("bluetooth on")
    wait_until(lambda: stack.connect_count == count + 1, "the tweak does not open the channel")
    stack.library.FakeConnected(0)
    client.wait_for(lambda: client.state["isOpen"])


def disconnect_phone(stack, client, reason):
    stack.library.FakeClosed(reason)
    client.wait_for(lambda: not client.state["isOpen"])
    client.do("bluetooth off")


def sent_settings(stack, number, before=0):
    """The values that the phone sent for one setting."""
    return [packet[7] for packet in stack.sent()[before:] if packet[:7] == bytes([4, 0, 4, 0, 9, 0, number])]


def source(address, activity):
    return bytes([4, 0, 4, 0, 0x0E, 0, *reversed(bytes.fromhex(address)), activity])


def confirm_all(stack, seconds):
    """Let the stack send all waiting packets."""
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        if stack.sent():
            stack.library.FakeWritten()
        time.sleep(.02)


def test_the_popup_comes_one_time(stack, phone):
    stack.receive(*packets("pro2"))
    phone.wait_for(lambda: phone.state["popups"] == 1)
    stack.receive(*packets("pro2"))
    phone.wait_quietly(.4)
    assert phone.state["popups"] == 1


def test_the_popup_waits_for_the_screen(stack, phone):
    phone.do("screen off")
    stack.receive(*packets("pro2"))
    phone.wait_quietly(.4)
    assert phone.state["popups"] == 0
    phone.do("screen on")
    phone.wait_quietly(.6)
    phone.do("later 0")
    assert phone.state["popups"] == 1


@pytest.mark.parametrize("event", ["later 60", "bluetooth off"])
def test_no_popup_when_the_screen_turns_on_too_late(stack, phone, event):
    phone.do("screen off")
    stack.receive(*packets("pro2"))
    phone.wait_quietly(.4)
    phone.do(event)
    phone.do("screen on")
    phone.wait_quietly(.6)
    phone.do("later 0")
    assert phone.state["popups"] == 0


def test_the_phone_claims_the_airpods_when_it_plays(stack, phone):
    before = len(stack.sent())
    phone.do("play")
    confirm_all(stack, .3)
    assert 1 in sent_settings(stack, OWNER, before)


def test_the_buttons_of_the_app(stack, phone, hub):
    device = {"DeviceIdVendor": 76, "DeviceIdProduct": 0x2014, "LastSeenTime": 1}
    (hub[1] / "paired.plist").write_bytes(plistlib.dumps({ADDRESS: device}))
    phone.do("bluetooth on")
    phone.do("touch disconnect")
    phone.wait_quietly(.3)
    phone.do("later 0")
    assert phone.state["disconnectRequests"] == 1
    phone.do("bluetooth off")
    before = phone.state["connectRequests"]
    phone.do("touch connect")
    phone.wait_quietly(.3)
    phone.do("later 0")
    assert phone.state["connectRequests"] == before + 1


def test_connects_again_when_another_device_takes_the_place(stack, phone):
    """This happened on 2026-12-26: a watch connected some seconds after the music started."""
    phone.do("play")
    disconnect_phone(stack, phone, NO_ROOM)
    phone.do("pause")  # iOS pauses the music when the headphones disappear
    phone.wait_quietly(1.4)
    phone.do("later 0")
    assert phone.state["connectRequests"] == 1
    connect_phone(stack, phone)
    stack.receive(*packets("pro2"))
    phone.wait_quietly(1.5)
    phone.do("later 0")
    assert phone.state["isPlaying"]  # the song continues
    assert phone.state["popups"] == 0  # without a new popup


def test_connects_again_when_the_main_bud_goes_into_the_case(stack, phone):
    stack.receive(bytes.fromhex("0400040006000002"))
    phone.wait_for(lambda: phone.state["budsOutOfCase"] == 1)
    disconnect_phone(stack, phone, POWER_OFF)
    phone.wait_quietly(1.4)
    phone.do("later 0")
    assert phone.state["connectRequests"] == 1


def test_does_not_fight_with_another_device(stack, phone):
    """Without music, the other device can have the AirPods."""
    disconnect_phone(stack, phone, NO_ROOM)
    phone.wait_quietly(1.4)
    phone.do("later 0")
    assert phone.state["connectRequests"] == 0


def test_gives_up_after_three_times_in_one_minute(stack, phone):
    for number in range(4):
        phone.do("play")
        disconnect_phone(stack, phone, NO_ROOM)
        phone.wait_quietly(1.3)
        connect_phone(stack, phone)
    assert phone.state["connectRequests"] == 3


def test_gives_way_when_the_owner_plays_on_another_device(stack, phone):
    phone.do("play")
    stack.receive(source(PHONE, 2))
    phone.wait_for(lambda: phone.state["source"] == THIS_PHONE)
    before = len(stack.sent())
    stack.receive(source("AABBCCDDEEFF", 2))
    phone.wait_for(lambda: phone.state["source"] == OTHER_DEVICE)
    phone.do("later 0")
    assert not phone.state["isPlaying"]
    confirm_all(stack, .3)
    assert sent_settings(stack, OWNER, before)[-1] == 0  # the other device can have the AirPods


def test_the_music_pauses_without_a_bud(stack, phone):
    in_ear, one_out = bytes.fromhex("0400040006000000"), bytes.fromhex("0400040006000001")
    stack.receive(in_ear)
    phone.wait_for(lambda: phone.state["budsInEar"] == 2)
    phone.do("play")
    stack.receive(one_out)
    phone.wait_for(lambda: phone.state["budsInEar"] == 1)
    phone.do("later 0")
    assert not phone.state["isPlaying"]
    stack.receive(in_ear)
    phone.wait_for(lambda: phone.state["budsInEar"] == 2)
    phone.do("later 0")
    assert phone.state["isPlaying"]
    # If the user paused the music, it stays off.
    phone.do("pause")
    stack.receive(one_out, in_ear)
    phone.wait_quietly(.1)
    phone.do("later 0")
    assert not phone.state["isPlaying"]


def test_the_music_is_quiet_while_the_user_speaks(stack, phone):
    def speech(level):
        return bytes([4, 0, 4, 0, 0x4B, 0, 2, 0, 1, level])

    stack.receive(speech(1))
    phone.wait_quietly(.8)
    phone.do("later 0")
    assert phone.state["volume"] == pytest.approx(.15, abs=.01)
    stack.receive(speech(9))
    phone.wait_quietly(1.2)
    phone.do("later 0")
    assert phone.state["volume"] == pytest.approx(.5, abs=.01)


# ---- AirPods that switch between devices ----

class AirPods:
    """Simulated AirPods: they answer like real ones while the tweak in "SpringBoard" runs."""

    def __init__(self, stack, client):
        self.stack, self.client = stack, client
        self.refuses = self.is_silent = self.is_open = False
        self.opened = stack.connect_count  # the requests that got an answer
        self.read = len(stack.sent())  # the packets that they read

    def answer(self):
        if self.stack.connect_count > self.opened:
            self.opened = self.stack.connect_count
            self.is_open = not self.refuses
            self.stack.library.FakeConnected(0x2D0 if self.refuses else 0)
        for packet in self.stack.sent()[self.read:]:
            self.read += 1
            self.stack.library.FakeWritten()
            if packet == SEND_ALL_VALUES and not self.is_silent:
                self.stack.receive(*packets("pro2"))

    def close(self, reason):
        self.is_open = False
        self.stack.library.FakeClosed(reason)

    def run(self, seconds, until=lambda: False):
        end = time.monotonic() + seconds
        while time.monotonic() < end and not until():
            self.answer()
            self.client.wait_quietly(.02)
        return until()

    def has_controls(self):
        return self.client.state.get("isOpen") and len(self.client.state["modes"]) > 1


@pytest.fixture
def airpods(stack, hub, pods_program):
    client = Pods(pods_program, hub[1], "springboard")
    client.do("later 20")
    simulation = AirPods(stack, client)
    yield simulation
    simulation.close(0)
    client.stop()
    assert stack.calls_without_lock == 0


def test_the_controls_come_back_after_many_refused_channels(airpods):
    """While the AirPods switch between devices, they can refuse the channel for a long time."""
    airpods.refuses = True
    airpods.client.do("bluetooth on")
    airpods.run(14)
    airpods.refuses = False
    assert airpods.run(12, airpods.has_controls)


def test_the_controls_come_back_if_the_airpods_did_not_answer(airpods):
    """The channel is open, but the AirPods were busy and ignored the first packets."""
    airpods.is_silent = True
    airpods.client.do("bluetooth on")
    airpods.run(2.5)
    assert airpods.client.state["isOpen"] and not airpods.has_controls()
    airpods.is_silent = False
    assert airpods.run(12, airpods.has_controls)


def test_does_not_fight_without_end(airpods):
    """A device that always comes back wins. Else both lose the sound again and again."""
    for _ in range(8):
        airpods.client.do("bluetooth on")
        assert airpods.run(5, airpods.has_controls)
        airpods.client.do("play")
        airpods.client.do("later 40")  # they play for 40 seconds, then the other device comes
        airpods.close(NO_ROOM)
        airpods.run(1, lambda: not airpods.client.state["isOpen"])
        airpods.client.do("bluetooth off")
        airpods.client.do("pause")
        airpods.run(1.4)
    airpods.client.do("later 0")
    assert airpods.client.state["connectRequests"] <= 3


def test_a_bud_in_the_case_is_not_a_fight(airpods):
    for number in range(1, 6):
        airpods.client.do("bluetooth on")
        assert airpods.run(5, airpods.has_controls)
        airpods.stack.receive(bytes.fromhex("0400040006000002"))
        airpods.run(.1)
        airpods.client.do("later 61")
        airpods.close(POWER_OFF)
        airpods.run(1, lambda: not airpods.client.state["isOpen"])
        airpods.client.do("bluetooth off")
        airpods.run(1.4)
        airpods.client.do("later 0")
        assert airpods.client.state["connectRequests"] == number


def test_asks_again_if_the_hub_does_not_answer(pods_program, tmp_path):
    """If BTServer starts again at this moment, the request is lost."""
    old_folder = os.getcwd()
    os.chdir(tmp_path)
    server = socket.socket(socket.AF_UNIX)
    server.bind(SOCKET)
    os.chdir(old_folder)
    server.listen()
    client = Pods(pods_program, tmp_path, "springboard")
    connection, _ = server.accept()
    connection.settimeout(20)
    try:
        client.do("bluetooth on")
        received = b""
        while received.count(b"C\x06\x00") < 2:
            received += connection.recv(4096)
    finally:
        client.stop()
        connection.close()
        server.close()


def test_the_log_shows_the_other_devices(airpods):
    LOG.unlink(missing_ok=True)
    airpods.client.do("bluetooth on")
    assert airpods.run(5, airpods.has_controls)
    airpods.stack.receive(source("AABBCCDDEEFF", 2))
    airpods.run(.2)
    text = LOG.read_text()
    assert "Bluetooth: connected, product 0x2014" in text
    assert "packet 0xe: ffeeddccbbaa02" in text


def test_a_short_gap_in_the_list_of_devices_closes_nothing(airpods):
    airpods.client.do("bluetooth on")
    assert airpods.run(5, airpods.has_controls)
    before = airpods.stack.disconnect_count
    airpods.client.do("bluetooth off")
    airpods.run(.2)
    airpods.client.do("bluetooth on")
    airpods.run(2)
    assert airpods.stack.disconnect_count == before
    assert airpods.has_controls()


def test_closes_the_channel_when_the_user_disconnects(airpods):
    """An open channel holds the Bluetooth connection. Then the AirPods are not free for others."""
    airpods.client.do("bluetooth on")
    assert airpods.run(5, airpods.has_controls)
    before = airpods.stack.disconnect_count
    airpods.client.do("bluetooth off")
    assert airpods.run(4, lambda: airpods.stack.disconnect_count == before + 1)


def test_a_channel_that_opens_too_late_closes_again(airpods):
    """The stack refuses to close a channel that is not open yet."""
    airpods.client.do("bluetooth on")
    airpods.client.wait_quietly(1.3)
    assert airpods.stack.connect_count == airpods.opened + 1
    airpods.client.do("bluetooth off")
    airpods.client.wait_quietly(1.5)
    before = airpods.stack.disconnect_count
    airpods.answer()
    assert airpods.run(1, lambda: airpods.stack.disconnect_count == before + 1)


# ---- the time stamps of the music ----

class MediaClock(ctypes.Structure):
    _fields_ = [("is_running", ctypes.c_bool), ("start_time", ctypes.c_double), ("samples", ctypes.c_uint64)]


PACKET = 1024 / 44100  # seconds


def media_times(stack, intervals, start=5000.):
    """The media time of each packet, for packets that leave after these intervals (in seconds)."""
    clock, now, next_time = MediaClock(), start, stack.library.MediaClockNext
    next_time.argtypes, next_time.restype = [ctypes.POINTER(MediaClock), ctypes.c_double], ctypes.c_uint32
    times = [next_time(clock, now)]
    for interval in intervals:
        now += interval
        times.append(next_time(clock, now))
    return times


def test_media_time_counts_samples(stack):
    late_and_early = [PACKET + .002, PACKET - .002] * 500
    assert media_times(stack, late_and_early) == [1024 * number for number in range(1001)]


@pytest.mark.parametrize("gap", [.141, .951, 2.136, 60])
def test_media_time_is_correct_after_a_gap(stack, gap):
    """This happened on 2026-12-27: 0.141 s without music at the start of a song, then the AirPods were silent."""
    times = media_times(stack, [PACKET] * 100 + [gap] + [PACKET] * 100)
    assert times[101] / 44100 == pytest.approx(100 * PACKET + gap, abs=.001)
    assert [after - before for before, after in zip(times[101:], times[102:])] == [1024] * 100


def test_media_time_starts_again_after_32_bits(stack):
    times = media_times(stack, [2 ** 32 / 44100 + 1, PACKET])
    assert times[1] == pytest.approx(44100, abs=50) and times[2] == times[1] + 1024
