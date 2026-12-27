"""Uses Parley on a real iPhone with real touches. The answers come from the stand-in for the Claude API.

The tests of this file run in this order: the first one enters the API key.
"""
import threading

import pytest

import phone as device
from claude_server import KEY
from client import wait_for

INPUT_FIELD, SEND, BACK, NEW_CHAT, TITLE = (150, 458), (300, 458), (36, 41), (296, 41), (160, 41)
SMOOTH = 50  # frames per second. The screen can show 60.


def wait_for_answer(app, seconds=30):
    wait_for(lambda: not app.json("chat")["isRunning"], seconds, "the answer does not end")


def ask(app, question):
    app.do(f"type {question}")
    app.finger.tap(*SEND)
    wait_for(lambda: app.json("chat")["messages"])
    wait_for_answer(app)


def frames_during(app, *steps):
    """Frames per second while the finger moves."""
    movement = threading.Thread(target=app.finger.do, args=steps)
    movement.start()
    frames = app.frames_per_second()
    movement.join()
    return frames


@pytest.fixture
def chat(parley):
    parley.do(f"key {KEY}")
    parley.do("new")
    return parley


def test_connect(parley, check_screen):
    check_screen(parley, "key")
    parley.do(f"type {KEY}")
    parley.finger.tap_view(parley.find("Connect"))
    wait_for(lambda: parley.screen() == "PRLChatVC", 10, "the app did not accept the key")


def test_type_and_send(chat, check_screen):
    chat.finger.tap(*INPUT_FIELD)
    chat.finger.type("make coffee")  # the last word selects the answer
    check_screen(chat, "keyboard")
    assert chat.find("Make coffee", "UITextView") or chat.find("Message", "UITextView")
    chat.finger.tap(300, 242)  # the button is above the keyboard now
    wait_for(lambda: chat.json("chat")["messages"])
    wait_for_answer(chat)
    assert chat.json("rows")[-1]["kind"] == "PRLFooterRow"
    check_screen(chat, "coffee")


def test_writing_is_smooth(chat):
    chat.do("type Write a text that is long")
    chat.finger.tap(*SEND)
    wait_for(lambda: len(chat.json("rows")) > 3)
    assert chat.frames_per_second() > SMOOTH
    wait_for_answer(chat, 60)


def test_scrolling_is_smooth(chat):
    chat.server.delay = 0
    for question in ("make coffee", "see the comet", "make coffee"):
        ask(chat, question)
    chat.do("scroll 0")
    down, up = ("swipe", 160, 400, 160, 120, .25, "wait", .3), ("swipe", 160, 120, 160, 400, .25, "wait", .3)
    assert frames_during(chat, *down * 3) > SMOOTH
    assert frames_during(chat, *up * 3) > SMOOTH
    chat.server.delay = .03


def test_touch_a_source(chat):
    ask(chat, "see the comet")
    sources = next(row for row in chat.json("rows") if row["text"] == "3 sources")
    chat.finger.tap(270, 64 + sources["top"] - chat.json("chat")["offset"] + sources["height"] / 2)
    wait_for(lambda: [row["kind"] for row in chat.json("rows")].count("PRLNoteRow") == 3)


def test_hold_opens_the_menu(chat):
    ask(chat, "make coffee")
    chat.finger.hold(120, 230)
    device.run("/var/root/finger any shot /tmp/menu.png")
    assert chat.find("Copy") or chat.count("UIActionSheet")
    chat.finger.tap(160, 455)  # Cancel


def test_select_a_model(chat, check_screen):
    chat.finger.tap(*TITLE)
    wait_for(lambda: chat.find("Done"))
    check_screen(chat, "model")
    chat.finger.swipe(80, 400, 80, 345, .3)
    chat.do("press Done")  # not a touch: the AssistiveTouch button of iOS can cover it
    wait_for(lambda: not chat.find("Done"))
    assert not chat.find("Model: Opus 5.6"), "the wheel did not change the model"
    chat.finger.tap(*TITLE)
    chat.finger.swipe(80, 345, 80, 450, .3)
    chat.do("press Done")  # not a touch: the AssistiveTouch button of iOS can cover it


def test_an_answer_continues_in_the_background(chat):
    chat.do("type Write a text that is long")
    chat.finger.tap(*SEND)
    wait_for(lambda: chat.json("chat")["isRunning"])
    device.run("/var/root/finger press home .08 wait 6")
    chat.finger.do("wait", .5)
    wait_for_answer(chat, 60)
    assert not [row for row in chat.json("rows") if row["kind"] == "PRLProblemRow"]


def test_settings(parley, check_screen):
    parley.do("list")
    parley.do("press Settings")
    wait_for(lambda: parley.screen() == "PRLSettingsVC")
    check_screen(parley, "settings")
    parley.finger.tap(*BACK)
    check_screen(parley, "chats")


def test_a_touch_while_the_screen_changes(chat):
    """The finger is on the old chat, a new chat replaces it, and then the finger goes up."""
    for seconds in (.3, .45, .55, .65):
        touch = threading.Thread(target=chat.finger.do, args=("hold", 150, 250, seconds))
        touch.start()
        chat.do("new")
        touch.join()
    assert chat.screen() == "PRLChatVC"
