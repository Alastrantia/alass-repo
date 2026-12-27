"""Uses each screen of Tonearm on the Mac. All songs come from the stand-in for YouTube."""
import time
from pathlib import Path

import pytest

from client import wait_for
from music import LYRICS, SONGS
from package import OUT

SEARCH, SONGS_TAB, ALBUMS, MIXTAPES = range(4)


def wait_until_playing(app):
    def state():
        player = app.json("player")
        return player if player["playing"] and not player["waiting"] and player["position"] > .2 else None
    return wait_for(state, 10, "no song plays")


@pytest.fixture
def player(tonearm):
    """The player screen with a song. Afterwards the library is in front again."""
    tonearm.do("play 9")
    wait_until_playing(tonearm)
    tonearm.do("now")
    wait_for(lambda: tonearm.screen() == "TANowVC")
    yield tonearm
    tonearm.do("back")
    wait_for(lambda: tonearm.screen() != "TANowVC")


# ---- the library ----

def test_songs(tonearm, check_screen):
    tonearm.do(f"tab {SONGS_TAB}")
    wait_for(lambda: tonearm.count("TATrackRow") > 4)
    check_screen(tonearm, "songs")


def test_artists(tonearm, check_screen):
    tonearm.do(f"tab {SONGS_TAB}")
    tonearm.do("press Artists")
    wait_for(lambda: tonearm.find("Dakota Pines"))
    assert tonearm.find("Fern & the Foxes"), "the name of a band must stay complete"
    check_screen(tonearm, "artists")
    tonearm.do("press Songs")


def test_albums(tonearm, check_screen):
    tonearm.do(f"tab {ALBUMS}")
    wait_for(lambda: tonearm.count("TACoverView") > 5)
    check_screen(tonearm, "albums")


def test_mixtapes(tonearm, check_screen):
    tonearm.do(f"tab {MIXTAPES}")
    wait_for(lambda: tonearm.find("Rainy Sunday"))
    check_screen(tonearm, "mixtapes")


def test_mixtape(tonearm, check_screen):
    tonearm.do(f"tab {MIXTAPES}")
    tonearm.do("row 1,0")
    wait_for(lambda: tonearm.count("TATrackRow") > 1)
    check_screen(tonearm, "mixtape")
    tonearm.do("back")


# ---- search ----

def test_search_shows_the_chart(tonearm, check_screen):
    tonearm.do(f"tab {SEARCH}")
    wait_for(lambda: tonearm.count("TATrackRow") > 4, message="the chart does not load")
    check_screen(tonearm, "search")


def test_search_finds_songs_and_albums(tonearm, check_screen):
    tonearm.do("search night")
    wait_for(lambda: tonearm.count("TATrackRow") > 3, message="no results")
    check_screen(tonearm, "search results")
    # The tab bar at the bottom has a second "Albums" button.
    albums = [view for view in tonearm.views() if view.get("label") == "Albums" and view["frame"][1] < 100]
    tonearm.touch(albums[0])
    wait_for(lambda: tonearm.find("Night Bus to Saturn") is None and tonearm.count("TATrackRow") == 0)
    check_screen(tonearm, "search albums")


def test_search_without_internet_says_why(tonearm):
    tonearm.do("offline 1")
    try:
        tonearm.do("search xylophone")
        wait_for(lambda: tonearm.find("No connection to the internet."))
    finally:
        tonearm.do("offline 0")


# ---- the player ----

def test_song_plays_at_normal_speed(player):
    before, start = player.json("player"), time.monotonic()
    time.sleep(2)
    after, seconds = player.json("player"), time.monotonic() - start
    assert after["level"] > 0, "no sound"
    assert (after["position"] - before["position"]) / seconds == pytest.approx(1, abs=.15)


@pytest.mark.parametrize("page, name", [(0, "cover"), (1, "turntable"), (2, "meters")])
def test_player_page(player, check_screen, page, name):
    player.do(f"page {page}")
    time.sleep(.6)  # the page moves in
    check_screen(player, f"player {name}", moves=True)
    player.do("page 0")


def test_queue(player, check_screen):
    player.do("queue 1")
    wait_for(lambda: player.count("TAQueueRow") > 5)
    check_screen(player, "queue", moves=True)
    player.do("queue 0")


def test_lyrics(player, check_screen):
    player.do("lyrics 1")
    first_line = LYRICS.splitlines()[0]
    wait_for(lambda: any(first_line in str(view.get("text")) for view in player.views()) or
             any(view["class"] == "UITextView" for view in player.views()), message="no lyrics")
    check_screen(player, "lyrics", moves=True)
    player.do("lyrics 0")


def test_pause_and_continue(player):
    player.do("toggle")
    wait_for(lambda: not player.json("player")["playing"])
    player.do("toggle")
    wait_until_playing(player)


def test_next_song_follows_at_the_end(player):
    state = player.json("player")
    wait_for(lambda: player.json("player")["loaded"] > .99, message="the song does not load")
    player.do(f"seek {state['duration'] - 2}")
    wait_for(lambda: player.json("player")["index"] == state["index"] + 1, 8, "no song follows")
    wait_until_playing(player)


def test_cover_flow(tonearm, check_screen):
    tonearm.do("flow 1")
    time.sleep(1.5)  # the screen turns
    check_screen(tonearm, "cover flow")
    tonearm.do("flow 0")
    wait_for(lambda: not tonearm.json("isflow")["open"])


def test_all_covers_are_there_immediately(tonearm):
    """The app makes the pictures some seconds after its start, not when you turn the phone."""
    folder = Path(tonearm.ask("folder").decode().strip('"')).parent
    albums = tonearm.json("player")["albums"]
    wait_for(lambda: len(list(folder.glob("**/Flow/*.pixels"))) == albums, 15, "the app makes no pictures")
    tonearm.do("flow 1")
    state = wait_for(lambda: (state := tonearm.json("isflow"))["open"] and state.get("covers") and state)
    assert state["ready"] == state["covers"], "a cover is not ready"
    tonearm.do("flow 0")
    wait_for(lambda: not tonearm.json("isflow")["open"])


@pytest.mark.parametrize("opens", [True, False])
def test_the_turning_cover_is_in_front(tonearm, phone, opens):
    """This was wrong until 2026-12-27: the left half of the turning side was behind the other covers."""
    tonearm.do("flow 1")
    time.sleep(1.2)
    if not opens:
        tonearm.do("turn 1")
        time.sleep(.8)
    tonearm.do("turn .1")  # ten times slower
    time.sleep(3.2 if opens else 1.2)  # the white side is half turned
    picture = tonearm.picture().convert("L")
    folder = OUT / "pictures" / tonearm.name / phone
    folder.mkdir(parents=True, exist_ok=True)
    picture.save(folder / f"cover flow turn {opens}.png")
    time.sleep(2.4 if opens else 4)
    if opens:
        tonearm.do("turn 1")
        time.sleep(.8)
    tonearm.do("flow 0")
    wait_for(lambda: not tonearm.json("isflow")["open"])
    # The page with the songs is white. Its left half has the same width as the right one, or more.
    row = [picture.getpixel((x, picture.height // 2)) > 200 for x in range(picture.width)]
    left, right = sum(row[:len(row) // 2]), sum(row[len(row) // 2:])
    assert left > 40 and right > 40, (left, right)


def test_the_title_stays_during_the_turn(tonearm):
    """The reflection of the turning cover is black, and the title is below the cover."""
    tonearm.do("flow 1")
    time.sleep(1.2)
    tonearm.do("turn .1")
    time.sleep(.8)  # the cover turns a little
    picture = tonearm.picture().convert("L")
    time.sleep(5)
    tonearm.do("turn 1")
    time.sleep(.8)
    tonearm.do("flow 0")
    wait_for(lambda: not tonearm.json("isflow")["open"])
    width, height = picture.size
    title = picture.crop((width // 2 - 100, height - 104, width // 2 + 100, height - 64))
    assert title.getextrema()[1] > 200, "no title"


@pytest.mark.parametrize("turns", ["10", "101", "1010", "10101010"])  # 1 = landscape
def test_cover_flow_follows_quick_turns(tonearm, turns):
    """This happened on 2026-12-27: the phone went back during the animation, and Cover Flow stayed."""
    for turn in turns:
        tonearm.do(f"flow {turn}")
        time.sleep(.1)
    time.sleep(1.5)
    assert tonearm.json("isflow")["open"] == (turns[-1] == "1")
    tonearm.do("flow 0")
    wait_for(lambda: not tonearm.json("isflow")["open"])


def test_library_is_complete_at_the_end(tonearm):
    assert tonearm.json("player")["songs"] == len(SONGS)
