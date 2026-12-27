"""Uses Tonearm on a real iPhone as a person does: with touches and buttons.

First install the test app: ./build tonearm --dev --install
The tests of one group continue where the last one stopped, so run a complete file or a class.
"""
import random
import threading
import time

import pytest

import phone as device
from client import wait_for

SMOOTH = 45  # frames per second


@pytest.fixture
def finger(tonearm):
    return tonearm.finger


def wait_until_playing(app, seconds=15):
    def state():
        player = app.json("player")
        return player if player["playing"] and not player["waiting"] and player["position"] > .3 else None
    return wait_for(state, seconds, "no song plays")


def view_with(app, text, kind=""):
    return wait_for(lambda: app.find(text, kind), 6, f"not on the screen: {text}")


class TestSearch:
    def test_touch_opens_the_keyboard(self, tonearm, finger, check_screen):
        finger.tap_view(view_with(tonearm, "Search", "UIButton"))
        finger.tap_view(wait_for(lambda: next((v for v in tonearm.views() if v["class"] == "UITextField"), None)))
        wait_for(lambda: any(v["class"].startswith("UIKeyboard") for v in tonearm.views()), message="no keyboard")
        check_screen(tonearm, "search keyboard")

    def test_typing_shows_suggestions_and_results(self, tonearm, finger, check_screen):
        finger.type("night")
        wait_for(lambda: tonearm.find("night bus to saturn"), message="no suggestions")
        check_screen(tonearm, "search suggestions")
        finger.tap(*device.ENTER)
        wait_for(lambda: tonearm.count("TATrackRow") > 3, message="no results")
        time.sleep(.5)
        check_screen(tonearm, "search results")

    def test_touch_plays_a_song(self, tonearm, finger):
        finger.tap(120, 160)
        before, start = wait_until_playing(tonearm), time.monotonic()
        time.sleep(3)
        after, seconds = tonearm.json("player"), time.monotonic() - start
        assert after["level"] > 0, "no sound"
        assert (after["position"] - before["position"]) / seconds == pytest.approx(1, abs=.12)


class TestPlayer:
    @pytest.fixture(autouse=True)
    def open_player(self, tonearm):
        if tonearm.screen() != "TANowVC":
            tonearm.do("play 9")
            wait_until_playing(tonearm)
            tonearm.do("now")
            time.sleep(1)

    def test_pages_are_smooth(self, tonearm, finger, check_screen):
        rates = {}
        for page in ("cover", "turntable", "meters"):
            check_screen(tonearm, f"player {page}")
            rates[page] = tonearm.frames_per_second()
            finger.swipe(280, 200, 40, 200)
        for _ in range(2):
            finger.swipe(40, 200, 280, 200)
        assert min(rates.values()) > SMOOTH, rates

    def test_pause_and_continue(self, tonearm, finger):
        finger.tap(160, 419)
        wait_for(lambda: not tonearm.json("player")["playing"], message="does not pause")
        finger.tap(160, 419)
        wait_until_playing(tonearm)

    def test_next_and_back(self, tonearm, finger):
        index = tonearm.json("player")["index"]
        finger.tap(232, 419)
        wait_for(lambda: tonearm.json("player")["index"] == index + 1)
        wait_until_playing(tonearm)
        tonearm.do("seek 0")  # later in a song, this key goes to its start
        finger.tap(88, 419)
        wait_for(lambda: tonearm.json("player")["index"] == index)
        wait_until_playing(tonearm)

    def test_knob_moves_the_position(self, tonearm, finger):
        wait_for(lambda: tonearm.json("player")["loaded"] > .95, 25)
        player = tonearm.json("player")
        finger.swipe(9 + 302 * player["position"] / player["duration"], 387, 235, 387, .5)
        player = tonearm.json("player")
        assert player["position"] / player["duration"] == pytest.approx(.75, abs=.1)

    def test_next_song_follows_at_the_end(self, tonearm):
        player = tonearm.json("player")
        tonearm.do(f"seek {player['duration'] - 3}")
        wait_for(lambda: tonearm.json("player")["index"] == player["index"] + 1, 12, "no song follows")
        wait_until_playing(tonearm)

    def test_queue(self, tonearm, finger, check_screen):
        finger.tap(300, 41)
        wait_for(lambda: tonearm.count("TAQueueRow") > 4)
        time.sleep(.8)  # the cover turns around
        check_screen(tonearm, "queue")
        index = tonearm.json("player")["index"]
        finger.tap(120, 217)
        wait_for(lambda: tonearm.json("player")["index"] != index, message="a touch on a row does nothing")
        finger.tap(300, 41)

    def test_equalizer_changes_while_a_song_plays(self, tonearm):
        wait_until_playing(tonearm)
        for preset in (3, 0):
            tonearm.do(f"equalizer {preset}")
            time.sleep(.5)
            assert tonearm.json("player")["level"] > 0

    def test_lyrics(self, tonearm, finger, check_screen):
        finger.tap(160, 180)
        time.sleep(.6)
        finger.tap_view(view_with(tonearm, "Lyrics"))
        time.sleep(1.5)
        check_screen(tonearm, "lyrics")
        finger.tap(160, 250)


class TestVolume:
    def volume(self, app):
        return app.json("volume")["volume"]

    def test_side_buttons(self, tonearm, finger):
        start = self.volume(tonearm)
        finger.press("up")
        louder = wait_for(lambda: self.volume(tonearm) > start and self.volume(tonearm), 3, "no change")
        finger.press("down")
        wait_for(lambda: self.volume(tonearm) < louder, 3, "no change")
        assert self.volume(tonearm) == pytest.approx(start, abs=.01)


class TestLibrary:
    def tab(self, app, finger, name):
        if app.screen() == "TANowVC":
            app.do("back")
            time.sleep(.6)
        finger.tap_view(next(v for v in app.views() if v.get("label") == name and v["frame"][1] > 400))
        time.sleep(.5)

    @pytest.mark.parametrize("name", ["Songs", "Albums", "Mixtapes"])
    def test_tab(self, tonearm, finger, check_screen, name):
        self.tab(tonearm, finger, name)
        check_screen(tonearm, name.lower())

    def test_album(self, tonearm, finger, check_screen):
        self.tab(tonearm, finger, "Albums")
        finger.tap(57, 125)
        time.sleep(.6)
        check_screen(tonearm, "album")
        finger.tap(35, 41)

    def test_new_mixtape(self, tonearm, finger, check_screen):
        self.tab(tonearm, finger, "Mixtapes")
        count = tonearm.json("player")["mixtapes"]
        finger.tap(100, 85)
        time.sleep(.8)
        finger.type("summer")
        finger.tap_view(view_with(tonearm, "Save"))
        wait_for(lambda: tonearm.json("player")["mixtapes"] == count + 1, message="no new mixtape")
        time.sleep(.6)
        check_screen(tonearm, "new mixtape")

    def test_song_list_is_smooth(self, tonearm, finger):
        self.tab(tonearm, finger, "Songs")
        steps = ("swipe", 120, 380, 120, 100, .15, "wait", .4)
        scroll = threading.Thread(target=finger.do, args=steps * 3)
        scroll.start()
        time.sleep(.6)
        rate = tonearm.frames_per_second()
        scroll.join()
        assert rate > SMOOTH


class TestSystem:
    def test_plays_without_internet(self, tonearm):
        tonearm.do("offline 1")
        try:
            tonearm.do("play 1")  # song 1 is downloaded or already loaded
            tonearm.do("search xylophone")
            wait_for(lambda: tonearm.find("No connection to the internet."), message="no message")
        finally:
            tonearm.do("offline 0")

    def test_plays_in_the_background_and_when_locked(self, tonearm, finger):
        tonearm.do("play 9")
        before = wait_until_playing(tonearm)
        device.run("/var/root/finger press home .08 wait 2 press lock .08 wait 2.5 press home .08 wait 1 "
                   "any swipe 60 435 300 435 .35 wait 1")
        after = tonearm.json("player")
        assert after["playing"] and after["position"] > before["position"] + 4
        finger.do("wait", .5)

    def test_headphone_button(self, tonearm, finger):
        was_playing = tonearm.json("player")["playing"]
        for expected in (not was_playing, was_playing):
            finger.press("play")
            wait_for(lambda: tonearm.json("player")["playing"] == expected, 4, "no reaction")

    def test_cover_flow_is_smooth(self, tonearm, finger, check_screen):
        tonearm.do("flow 1")
        time.sleep(2)
        check_screen(tonearm, "cover flow")
        finger.swipe(160, 330, 160, 130, .2)
        rate = tonearm.frames_per_second()
        tonearm.do("flow 0")
        time.sleep(1)
        assert rate > SMOOTH

    @pytest.mark.parametrize("pause", [0, .15, .4])
    def test_cover_flow_follows_quick_turns(self, tonearm, pause):
        for turn in (1, 0, 1, 0):
            tonearm.do(f"flow {turn}")
            time.sleep(pause)
        time.sleep(2.5)
        assert not tonearm.json("isflow")["open"]

    def test_random_touches(self, tonearm, finger):
        numbers = random.Random(7)
        # Not at the bottom, the volume slider is there. Not at the right, AssistiveTouch is there.
        steps = []
        for _ in range(40):
            steps += ["tap", numbers.randint(5, 250), numbers.randint(25, 420), "wait", .12]
        finger.do(*steps)
        assert tonearm.is_running()
