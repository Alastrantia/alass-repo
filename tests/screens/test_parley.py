"""Uses each screen of Parley on the Mac. The answers come from the stand-in for the Claude API.

The tests of this file run in this order: the first ones enter the API key and start the chats.
"""
import json
import re
import subprocess
import urllib.error
import urllib.request

import pytest
from PIL import Image, ImageDraw

from claude_server import KEY
from client import wait_for

JAVASCRIPT = "/System/Library/Frameworks/JavaScriptCore.framework/Versions/Current/Helpers/jsc"
OPEN, COPY, SHARE, PHOTO, RETRY, SETTINGS, STEPS, SOURCES = range(8)  # PRLActionKind in PRLRow.h


def ask(app, question, waits=True):
    app.do(f"type {question}")
    app.do("press Send")
    if waits:
        wait_for(lambda: not app.json("chat")["isRunning"], 15, "the answer does not end")


def kinds(app):
    return [row["kind"] for row in app.json("rows")]


def texts(app):
    return [row["text"] for row in app.json("rows")]


@pytest.fixture
def chat(parley):
    """A new, empty chat."""
    parley.do(f"key {KEY}")
    parley.do("new")
    wait_for(lambda: parley.screen() == "PRLChatVC")
    return parley


# ---- the API key ----

def test_the_app_asks_for_a_key_first(parley, check_screen):
    assert parley.screen() == "PRLKeyVC"
    check_screen(parley, "key")


def test_a_wrong_key_does_not_work(parley):
    parley.do("type sk-ant-wrong")
    parley.do("press Connect")
    wait_for(lambda: parley.find("Connect"))
    assert parley.screen() == "PRLKeyVC"


def test_type_the_key_on_a_computer(parley, check_screen):
    """Get the page as a browser does, run its JavaScript, and send the encrypted key."""
    wait_for(lambda: parley.find("Connect"))
    parley.do("press Type the Key on a Computer")
    wait_for(lambda: parley.screen() == "PRLComputerVC")
    check_screen(parley, "computer")
    shown = [view.get("text", "") for view in parley.views()]
    address = next("http://" + text for text in shown if re.fullmatch(r"[\d.]+:\d+", text))
    code = next(text for text in shown if re.fullmatch(r"[A-Z2-9]{4}-[A-Z2-9]{4}-[A-Z2-9]{4}", text))
    page = urllib.request.urlopen(address).read().decode()
    assert "{{" not in page

    script = re.search(r"<script>(.*?)</script>", page, re.S)[1]
    salt = re.search(r"code, '([0-9a-f]{32})'", script)[1]

    def send(code):
        call = f"print(encrypted({json.dumps(KEY)}, {json.dumps(code)}, '{salt}'))"
        secret = subprocess.check_output([JAVASCRIPT, "-e", script + call], text=True).strip()
        assert KEY not in secret
        return urllib.request.urlopen(address + "/key", secret.encode()).status

    with pytest.raises(urllib.error.HTTPError, match="403"):
        send("AAAA-AAAA-AAAA")
    assert send(code.lower()) == 200
    wait_for(lambda: parley.screen() == "PRLChatVC", 10, "the app did not accept the key")


# ---- a chat ----

def test_new_chat(chat, check_screen):
    check_screen(chat, "new")


def test_an_answer_with_all_kinds_of_text(chat, check_screen):
    ask(chat, "How do I make good coffee")
    assert kinds(chat) == ["PRLQuestionRow", "PRLStepsRow", "PRLTextRow", "PRLTextRow", *["PRLTextRow"] * 4, "PRLTextRow",
                           *["PRLTableRow"] * 4, "PRLTextRow", "PRLCodeRow", "PRLTextRow", "PRLFooterRow"]
    check_screen(chat, "coffee")
    end = chat.json("chat")["end"]
    chat.do(f"scroll {end / 2:.0f}")
    check_screen(chat, "coffee-table")
    chat.do(f"scroll {end:.0f}")
    check_screen(chat, "coffee-program")


def test_sources_and_steps(chat, check_screen):
    ask(chat, "Tell me about the comet")
    check_screen(chat, "comet")
    chat.do(f"action {SOURCES}")
    assert kinds(chat).count("PRLNoteRow") == 3
    check_screen(chat, "comet-sources")
    chat.do(f"action {SOURCES}")
    chat.do(f"action {STEPS}")
    assert "“comet January 2027”" in " ".join(texts(chat))
    check_screen(chat, "comet-steps")


def test_photo(chat, check_screen, tmp_path):
    photo = Image.new("RGB", (1200, 900), "#78aad2")
    ImageDraw.Draw(photo).polygon([(0, 900), (500, 300), (1200, 900)], "#466450")
    photo.save(tmp_path / "hill.jpg")
    chat.do(f"photo {tmp_path / 'hill.jpg'}")
    wait_for(lambda: chat.find("Remove Photo"))
    chat.do("type What do you see in this picture? Can I walk to the top in one day, and what must I take with me?")
    check_screen(chat, "photo-input")
    chat.do("press Send")
    wait_for(lambda: not chat.json("chat")["isRunning"])
    check_screen(chat, "photo")


def test_stop(chat):
    chat.server.delay = .02
    ask(chat, "Write a text that is long", waits=False)
    wait_for(lambda: len(texts(chat)) > 1 and texts(chat)[1])
    chat.do("press Stop")
    wait_for(lambda: not chat.json("chat")["isRunning"], 3)
    chat.server.delay = .002
    assert chat.find("Send")


def test_the_question_stays_visible_during_a_long_answer(chat):
    ask(chat, "Write a text that is long")
    wait_for(lambda: chat.json("chat")["offset"] >= 0)
    state = chat.json("chat")
    assert state["end"] > 200, "this test needs an answer that is longer than the screen"
    assert state["offset"] <= chat.json("rows")[0]["top"] + 1


def test_a_problem_and_try_again(chat, check_screen):
    ask(chat, "no money")
    assert kinds(chat)[-1] == "PRLProblemRow"
    check_screen(chat, "problem")
    count = len(chat.server.requests)
    chat.do(f"action {RETRY}")
    wait_for(lambda: len(chat.server.requests) > count and not chat.json("chat")["isRunning"])
    assert chat.json("chat")["messages"] == 2


def test_edit_and_send_again(chat):
    ask(chat, "Tell me about the comet")
    ask(chat, "Thank you")
    chat.do("menu 0")
    chat.do("choose Edit and Send Again")
    assert chat.json("chat")["messages"] == 0
    assert chat.find("Message", "UITextView")
    chat.do("press Send")
    wait_for(lambda: chat.json("chat")["messages"] == 2 and not chat.json("chat")["isRunning"])


def test_select_text(chat, check_screen):
    ask(chat, "How do I make good coffee")
    chat.do("menu 2")
    chat.do("choose Select Text")
    wait_for(lambda: chat.screen() == "PRLTextVC")
    check_screen(chat, "select-text")


def test_large_and_small_text(chat, check_screen):
    ask(chat, "How do I make good coffee")
    for size, name in ((2, "large"), (0, "small"), (1, "normal")):
        chat.do(f"size {size}")
        chat.do("open 0")
        check_screen(chat, f"text-{name}")


# ---- the other screens ----

def test_model(chat, check_screen):
    chat.do("press Model: Opus 5.6")
    wait_for(lambda: chat.find("Done"))
    check_screen(chat, "model")
    chat.do("press Done")


def test_list_of_chats(parley, check_screen):
    parley.do("list")
    wait_for(lambda: parley.count("PRLChatCell") > 3)
    check_screen(parley, "chats")
    parley.do("type comet")
    wait_for(lambda: 0 < parley.count("PRLChatCell") <= 3)
    check_screen(parley, "search")
    parley.do("type nothing has this text")
    wait_for(lambda: parley.count("PRLChatCell") == 0)
    check_screen(parley, "search-nothing")
    parley.do("type ")


def test_settings(parley, check_screen):
    parley.do("list")
    parley.do("press Settings")
    wait_for(lambda: parley.screen() == "PRLSettingsVC")
    check_screen(parley, "settings")
    parley.do("row 0,2")
    wait_for(lambda: parley.screen() == "PRLTextVC")
    parley.do("type My name is Mia.")
    check_screen(parley, "instructions")
    parley.do("back")
    wait_for(lambda: parley.find("My name is Mia."))
