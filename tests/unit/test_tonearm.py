"""The core of Tonearm without a screen: links, the answers of YouTube, audio files and the player.

The stand-in for YouTube (tests/common/youtube_server.py) gives the answers, so this needs no
internet. The program is compiled with the address sanitizer: it stops at each access to memory that
does not belong to it.
"""
import random

import numpy
import pytest

import audio
import youtube_server
from music import ALBUMS, SONGS
from package import ROOT
from programs import JSONProgram, compile_for_mac

SOURCE = "packages/tonearm/src"
SONG, ALBUM = 0, 1  # the kinds of a search
RATE = 44100


@pytest.fixture(scope="module")
def core(tmp_path_factory):
    folders = [f"{SOURCE}/{name}" for name in ("core", "youtube", "audio")]
    sources = [str(path.relative_to(ROOT)) for folder in folders for path in (ROOT / folder).glob("*.m")
               if not path.name.startswith(("TAPlayer", "TAVolume"))]  # these two need UIKit
    frameworks = [word for name in ("Foundation", "Security", "AudioToolbox", "CoreAudio", "Accelerate")
                  for word in ("-framework", name)]
    program = compile_for_mac("tonearm_core", ["tests/unit/programs/tonearm_core.m", *sources], "-fsanitize=address",
                              "-lz", *frameworks, headers=[*folders, "tests/unit/programs"])
    server = youtube_server.start()
    core = JSONProgram(program, tmp_path_factory.mktemp("tonearm"), ALASS_SERVER=str(server.server_port),
                       ALASS_CLIENTS=str(ROOT / "packages/tonearm/res/clients.plist"))
    core.server = server
    yield core
    core.stop()


@pytest.fixture
def play(core, tmp_path):
    """Play a song and do some steps. Returns the report and the sound (samples × 2 channels)."""
    def call(song, *steps):
        file = tmp_path / "sound.raw"
        report = core("play", song.id, steps, str(file))
        return report, numpy.fromfile(file, "<i2").reshape(-1, 2).astype(float)
    return call


def loudness(sound):
    return float(numpy.sqrt(numpy.mean(sound ** 2)))


# ---- texts ----

def test_clock(core):
    assert [core("clock", seconds) for seconds in (0, 7, 187, 3600, 3753, -5)] == [
        "0:00", "0:07", "3:07", "1:00:00", "1:02:33", "0:00"]
    assert [core("seconds", text) for text in ("3:07", "1:02:33", "12", "a:b", "", "1:2:3:4", "3:")] == [
        187, 3753, 0, 0, 0, 0, 0]


@pytest.mark.parametrize("link", [
    "https://www.youtube.com/watch?v=dQw4w9WgXcQ", "https://www.youtube.com/watch?app=x&v=dQw4w9WgXcQ&t=3",
    "https://youtu.be/dQw4w9WgXcQ?si=abc", "https://music.youtube.com/watch?v=dQw4w9WgXcQ&list=RD",
    "https://www.youtube.com/shorts/dQw4w9WgXcQ"])
def test_video_links(core, link):
    assert core("video", link) == "dQw4w9WgXcQ"


def test_other_texts_are_no_links(core):
    assert core("video", "never gonna give you up") is None
    assert core("video", "https://example.com/watch?v=dQw4w9WgXcQ") is None
    assert core("playlist", "https://youtube.com/playlist?list=PRLMC9KNkIncKtPzgY") == "PRLMC9KNkIncKtPzgY"
    assert core("playlist", "https://youtube.com/watch?v=dQw4w9WgXcQ") is None


# ---- YouTube ----

def test_search(core):
    song = SONGS[1]
    found = core("search", song.title, SONG)
    assert {"id": song.id, "title": song.title, "artist": song.artist, "album": song.album.title,
            "seconds": song.seconds, "number": 0} in found
    albums = core("search", "Night Bus", ALBUM)
    assert [(album["title"], album["artist"], album["year"]) for album in albums] == [
        ("Night Bus to Saturn", "Tin Robots", "2009")]
    assert core("search", "no such song", SONG) == []


def test_pages(core):
    album = ALBUMS[2]
    page = core("page", album.id)
    assert (page["title"], page["artist"], page["year"]) == (album.title, album.artist, str(album.year))
    assert [track["title"] for track in page["tracks"]] == [song.title for song in album.songs]
    assert [track["number"] for track in page["tracks"]] == list(range(1, len(album.songs) + 1))
    assert len(core("radio", SONGS[0].id)) > 10
    assert "Leave the radio on" in core("lyrics", SONGS[0].id)
    assert len(core("chart")["tracks"]) == len(ALBUMS)
    assert "harbour lights" in core("suggest", "harb")


def test_errors_have_a_text(core):
    assert core("resolve", SONGS[0].id)["length"] == len(audio.song(SONGS[0].seconds))
    assert core("resolve", "aaaaaaaaaaa")["error"]
    core("offline", True)
    assert isinstance(core("search", "harbour", SONG), str)  # the text of the error
    core("offline", False)


def test_a_new_try_helps_if_youtube_says_bot(core, play):
    answers_left = 5

    def refuse(answer):
        nonlocal answers_left
        if "playabilityStatus" not in answer or not answers_left:
            return answer
        answers_left -= 1
        return {"playabilityStatus": {"status": "LOGIN_REQUIRED", "reason": "Sign in to confirm you’re not a bot"}}
    core.server.requests.clear()
    core.server.change = refuse
    try:
        report, _ = play(SONGS[5], ["wait", 4], ["pull", 1])
    finally:
        core.server.change = None
    assert report["events"][0] == ["start", SONGS[5].id]
    assert core.server.requests.count("music/get_search_suggestions") >= 5  # a new visitor id for each try


WRONG_VALUES = [None, 0, "", "text", [], {}, [None], {"runs": None}, {"runs": [1]}, {"runs": [{"text": 5}]}]


def damage(value, chance):
    """Put a wrong value at a random place of an answer."""
    if chance.random() < .12 or not isinstance(value, (dict, list)) or not value:
        return chance.choice(WRONG_VALUES)
    if isinstance(value, dict):
        key = chance.choice(list(value))
        return {**value, key: damage(value[key], chance)}
    index = chance.randrange(len(value))
    return [*value[:index], damage(value[index], chance), *value[index + 1:]]


# YouTube can change its format at any time. Then a row can be empty, but the app must not stop.

def test_wrong_rows_do_no_damage(core):
    rows = {"song row": youtube_server.song_row(SONGS[0])["musicResponsiveListItemRenderer"],
            "queue row": youtube_server.queue_row(SONGS[0])["playlistPanelVideoRenderer"],
            "album row": youtube_server.album_row(ALBUMS[0])["musicResponsiveListItemRenderer"]}
    chance = random.Random(1)
    for name, row in rows.items():
        assert core(name, row)["title"]
        for _ in range(1500):
            core(name, damage(row, chance))


def test_wrong_answers_do_no_damage(core):
    chance = random.Random(2)
    core.server.change = lambda answer: damage(answer, chance)
    try:
        for _ in range(40):
            for command in (("page", ALBUMS[0].id), ("page", "VLchart"), ("radio", SONGS[0].id), ("chart",),
                            ("lyrics", SONGS[0].id), ("resolve", SONGS[0].id), ("suggest", "h"),
                            ("search", "harbour", SONG), ("search", "harbour", ALBUM)):
                core(*command)
    finally:
        core.server.change = None


# ---- audio files ----

def test_mp4(core, tmp_path):
    file = tmp_path / "song.m4a"
    file.write_bytes(audio.song(65))
    info = core("mp4", str(file))
    assert (info["rate"], info["channels"]) == (RATE, 2)
    assert info["seconds"] == pytest.approx(65, abs=.1)
    assert sum(info["packets"]) == int(65 * RATE / 1024)


def test_damaged_mp4(core, tmp_path):
    file = tmp_path / "song.m4a"
    file.write_bytes(audio.song(12))
    assert core("damaged mp4", str(file), 4000) >= 0


# ---- the player ----

def test_play_and_seek(play):
    song = SONGS[0]
    report, sound = play(song, ["pull", 3], ["seek", 40], ["pull", 2])
    assert report["events"][0] == ["start", song.id]
    assert report["positions"] == pytest.approx([3, 40, 42], abs=.4)
    assert loudness(sound) > 300


def test_the_next_song_starts_without_a_gap(play):
    first, second = SONGS[2], SONGS[3]
    report, sound = play(first, ["pull", 1], ["next", second.id], ["seek", first.seconds - 4], ["pull", 8])
    assert report["events"] == [["start", first.id], ["start", first.id], ["start", second.id]]  # 2: after the seek
    assert report["current"] == second.id
    blocks = sound[RATE * 2:]
    levels = [loudness(blocks[i:i + 2205]) for i in range(0, len(blocks) - 2205, 2205)]  # 50 ms each
    assert min(levels) > 40


def test_pause_is_silent_and_continues_at_the_same_place(play):
    report, sound = play(SONGS[0], ["pull", 2], ["pause"], ["pull", 1.5], ["resume"], ["pull", 1])
    positions = report["positions"]
    assert loudness(sound[int(RATE * 2.8):int(RATE * 3.3)]) < 1
    assert positions[3] == pytest.approx(2, abs=.5)
    assert positions[4] > positions[3] + .5


def test_the_end(play):
    song = SONGS[4]
    report, _ = play(song, ["pull", 1], ["seek", song.seconds - 2], ["pull", 4])
    assert report["events"] == [["start", song.id], ["start", song.id], ["finish", song.id]]


def test_a_song_that_does_not_exist(play):
    class Missing:
        id = "aaaaaaaaaaa"
    report, _ = play(Missing, ["wait", 1.5])
    assert ["fail", Missing.id] in report["events"]
