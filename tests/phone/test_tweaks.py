"""The tweaks on a real iPhone: each program of iOS that a tweak changes must start and stay alive.

`./build wpa3fix airplayfix airpods --install` installs them.
"""
import time

import pytest

import phone

# The program, the package that changes it, and a text in the system log when the tweak works.
SERVICES = [
    ("wifid", "dev.alass.wpa3fix", "WPA3Fix: loaded"),
    ("mediaserverd", "dev.alass.airplayfix", "AirPlay/160.10 is now AirPlay/380.20 (result 0)"),
    ("BTServer", "dev.alass.airpods", "airpods: ready"),
]


def is_installed(package):
    return f"{package}\n".encode() in phone.run("ls /var/lib/dpkg/info | sed -n 's/\\.list$//p'")


@pytest.mark.parametrize("program, package, log_text", SERVICES)
def test_the_service_starts_and_stays_alive(program, package, log_text):
    if not is_installed(package):
        pytest.skip(f"{package} is not installed")
    crashes = phone.crash_reports(program)
    phone.run(f"killall {program}; sleep 1; launchctl start com.apple.{program} 2>/dev/null; true")
    time.sleep(12)  # iOS waits up to 10 seconds before it starts a program again
    log = phone.run("/var/root/phonelog 2").decode(errors="replace")
    assert phone.crash_reports(program) == crashes, f"{program} crashed"
    assert log_text in log
    assert phone.run(f"ps ax | grep -c '[/]{program}'").strip() != b"0"
