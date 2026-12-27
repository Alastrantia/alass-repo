"""Parley without a screen: Markdown, the exchange with the API, and the files of the chats.

The stand-in for the Claude API (tests/common/claude_server.py) gives the answers. It refuses all that
the real API refuses, so these tests also show that the requests are correct.
"""
import base64

import pytest

import claude_server
from claude_server import KEY
from package import ROOT
from programs import JSONProgram, compile_for_mac

SOURCE = "packages/parley/src"
NOTHING = {"error": "", "refused": False, "finished": True, "done": True}


@pytest.fixture(scope="module")
def program():
    folders = [f"{SOURCE}/{name}" for name in ("core", "api", "data", "text")]
    sources = [str(path.relative_to(ROOT)) for folder in folders for path in (ROOT / folder).glob("*.m")
               if path.name != "PRLTextLayout.m"]  # this one needs the fonts of iOS
    return compile_for_mac("parley_core", ["tests/unit/programs/parley_core.m", *sources, "shared/net/HTTPSRequest.m",
                                           "tests/unit/programs/no_tls.c"],
                           "-fsanitize=address,undefined", "-framework", "Foundation", "-framework", "Security",
                           headers=[*folders, "shared/net"])


@pytest.fixture
def server():
    server = claude_server.start()
    yield server
    server.shutdown()
    assert not server.mistakes


@pytest.fixture
def app(program, server, tmp_path):
    """Parley with a correct key and no chats."""
    app = JSONProgram(program, tmp_path, ALASS_SERVER=str(server.server_port))
    app.server = server
    app("key", KEY)
    yield app
    app.stop()


@pytest.fixture(scope="module")
def markdown(program, tmp_path_factory):
    app = JSONProgram(program, tmp_path_factory.mktemp("markdown"))
    yield app
    app.stop()


# ---- Markdown: blocks ----

def test_the_blocks_of_an_answer(markdown):
    kinds = [block["kind"] for block in markdown("blocks", claude_server.COFFEE)]
    assert kinds == ["text", "heading", "item", "item", "item", "item", "text", "table", "text", "code", "text"]


def test_a_list_in_a_list(markdown):
    blocks = markdown("blocks", "1. one\n   - inner\n     more\n   - next\n2. two\n\n   still two\n\nafter")
    assert [(block.get("marker"), block.get("level", 0), block["text"]) for block in blocks] == [
        ("1.", 1, "one"), ("•", 2, "inner\nmore"), ("•", 2, "next"), ("2.", 1, "two"), (None, 1, "still two"),
        (None, 0, "after")]


def test_code_keeps_its_spaces_and_marks(markdown):
    code = "def f():\n    return **x**  # not bold\n\n- not a list"
    blocks = markdown("blocks", f"Look:\n```python\n{code}\n```\nDone")
    assert blocks[1] == {"kind": "code", "language": "python", "text": code}
    assert [block["text"] for block in blocks[::2]] == ["Look:", "Done"]


def test_code_without_an_end_is_code(markdown):
    assert markdown("blocks", "```\na\nb")[0]["text"] == "a\nb"


def test_code_in_a_list_loses_only_the_indent_of_the_list(markdown):
    blocks = markdown("blocks", "1. Type this:\n\n   ```sh\n   if x\n     y\n   ```\n2. Next")
    assert (blocks[1]["text"], blocks[1]["level"]) == ("if x\n  y", 1)


def test_a_table_has_the_same_cells_in_each_row(markdown):
    table, = markdown("blocks", "| a | b |\n|---|:-:|\n| 1 |\n| 2 | x \\| y | too many |")
    assert table["rows"] == [["a", "b"], ["1", ""], ["2", "x | y"]]


def test_a_quote_can_contain_other_blocks(markdown):
    blocks = markdown("blocks", "> # Title\n> text\n>\n> - item\n\nafter")
    assert [(block["kind"], block.get("quote", False)) for block in blocks] == [
        ("heading", True), ("text", True), ("item", True), ("text", False)]


@pytest.mark.parametrize("line", ["---", "***", "* * *", "___"])
def test_a_rule(markdown, line):
    assert markdown("blocks", f"a\n\n{line}\n\nb")[1] == {"kind": "rule"}


@pytest.mark.parametrize("line", ["-5 degrees", "2026 was good", "1.5 litres", "#hashtag", "*italic* start", "a - b"])
def test_these_lines_are_normal_text(markdown, line):
    assert markdown("blocks", line) == [{"kind": "text", "text": line}]


# ---- Markdown: the text in a block ----

@pytest.mark.parametrize("text, runs", [
    ("a **b** c", [["a "], ["b", "bold"], [" c"]]),
    ("*a **b** c*", [["a ", "italic"], ["b", "bold", "italic"], [" c", "italic"]]),
    ("**a *b***", [["a ", "bold"], ["b", "bold", "italic"]]),
    ("***a***", [["a", "bold", "italic"]]),
    ("~~old~~ new", [["old", "strike"], [" new"]]),
    ("`a*b*` and ``c`d``", [["a*b*", "code"], [" and "], ["c`d", "code"]]),
    ("**use `a**b`**", [["use ", "bold"], ["a**b", "bold", "code"]]),
    ("[a *b*](https://x.org/a_(b))", [["a ", "https://x.org/a_(b)"], ["b", "italic", "https://x.org/a_(b)"]]),
    ("See https://x.org/a_b_c.", [["See "], ["https://x.org/a_b_c", "https://x.org/a_b_c"], ["."]]),
    ("(https://x.org)", [["("], ["https://x.org", "https://x.org"], [")"]]),
    ("R&amp;D &lt;b&gt;<br>x", [["R&D <b>\nx"]]),
    ("Good\ue0001\ue001\ue00012\ue001.", [["Good"], ["1", "source"], ["12", "source"], ["."]]),
])
def test_styles(markdown, text, runs):
    assert markdown("runs", text) == runs


@pytest.mark.parametrize("text", ["2 * 3 * 4", "snake_case_name", "a ** b", "5 ~ 6 ~ 7", "[1] and [x]", "a & b < c",
                                  "`", "**", "*", "[", "[a](b", "\\", "a ` b", "****", "~5 € or ~6 €"])
def test_marks_that_are_only_text(markdown, text):
    assert markdown("runs", text) == [[text]]


def test_a_backslash_removes_the_meaning_of_a_mark(markdown):
    assert markdown("runs", r"\*a\* \[b\]") == [["*a* [b]"]]


@pytest.mark.parametrize("text, runs", [("a **bo", [["a "], ["bo", "bold"]]), ("a **", [["a "]]),
                                        ("use `cod", [["use "], ["cod", "code"]])])
def test_text_that_still_arrives_has_its_style_immediately(markdown, text, runs):
    assert markdown("runs", text, True) == runs


@pytest.mark.parametrize("text, texts", [
    ("a\n\n##", ["a"]), ("a\n\n## ", ["a"]), ("a\n\n``", ["a"]), ("a\n\n-", ["a"]), ("a\n\n**", ["a"]), ("##", []),
    ("a\n\n| x | y", ["a"]), ("a\n\n| x | y |\n", ["a"]), ("a\n\n| x | y |\n|--", ["a"]), ("a - b", ["a - b"])])
def test_the_start_of_a_mark_is_not_visible(markdown, text, texts):
    assert [block["text"] for block in markdown("blocks", text, True)] == texts


def test_each_start_of_an_answer_is_possible(markdown):
    """The text arrives in small pieces. No piece may stop the program."""
    for end in range(len(claude_server.COFFEE)):
        part = claude_server.COFFEE[:end]
        markdown("blocks", part, True)
        markdown("runs", part, True)


def test_plain_text_for_the_clipboard(markdown):
    text = "# Title\n\nSome **bold** text\ue0001\ue001.\n\n- a\n  - b\n\n| x | y |\n|--|--|\n| 1 | 2 |"
    assert markdown("plain", text) == "Title\n\nSome bold text.\n\n• a\n  • b\n\nx\ty\n1\t2"


# ---- the exchange with the API ----

def test_an_answer_arrives(app):
    answer = app("ask", "How do I make coffee?")
    assert answer.items() >= {**NOTHING, "text": claude_server.COFFEE, "model": "claude-opus-5-6"}.items()
    assert answer["steps"][0]["text"].startswith("The user wants to make coffee")


def test_the_request_has_all_settings(app):
    app("settings", {"model": "claude-fable-5-2", "effort": "xhigh", "instructions": "I am a teacher."})
    app("new")
    app("ask", "Hello")
    body = app.server.requests[-1]
    assert (body["model"], body["output_config"], body["fallbacks"]) == ("claude-fable-5-2", {"effort": "xhigh"}, "default")
    assert "I am a teacher." in body["system"] and "Today is" in body["system"]
    assert body["tools"][0]["name"] == "web_search"


def test_haiku_gets_no_fallback(app):
    app("settings", {"model": "claude-haiku-5-5", "search": False})
    app("new")
    assert app("ask", "Hello")["error"] == ""
    assert not {"fallbacks", "tools"} & set(app.server.requests[-1])


def test_the_old_part_of_a_chat_never_changes(app):
    """Claude refuses its own thoughts if something before them changed. The stand-in does the same."""
    chat = app("new")
    app("ask", "When does the comet come?")
    app("ask", "How do I make coffee?")
    app("settings", {"instructions": "New instructions", "search": False, "effort": "max"})  # only for new chats
    app("open", chat)  # from the file
    app("change model", "claude-sonnet-5-6")
    assert app("ask", "Thank you")["text"] == "This is answer 3."
    assert app("ask", "Bye")["error"] == ""


def test_a_changed_chat_continues_without_the_old_thoughts(app):
    app("ask", "Hello")
    app("change first question", "Something else")
    assert app("ask", "Are you there?").items() >= {**NOTHING, "text": "This is answer 2."}.items()
    assert app("ask", "And now?")["error"] == ""
    assert len(app.server.requests) == 4  # only one was refused


def test_a_search_shows_its_words_and_sources(app):
    answer = app("ask", "When can I see the comet?")
    assert [(step["kind"], step["text"], step["pages"]) for step in answer["steps"][1:]] == [
        ("search", "comet January 2027", 3)]
    assert len(answer["sources"]) == 3
    assert "**14 January**\ue0001\ue001\ue0002\ue001, two hours after sunset.\ue0003\ue001" in answer["text"]


def test_a_long_search_continues_after_a_pause(app):
    answer = app("ask", "Please pause")
    assert (answer["text"], len(answer["steps"])) == ("I found two dates.", 2)
    assert app("ask", "Thank you")["error"] == ""


def test_a_different_model_can_continue(app):
    answer = app("ask", "Test the fallback")
    assert (answer["text"], answer["model"]) == ("The start. \n\nThe end.", "claude-opus-5-5")
    # The API does not want the thought of the first model back.
    app("ask", "Thank you")
    kinds = [block["type"] for block in app.server.requests[-1]["messages"][1]["content"]]
    assert kinds == ["text", "fallback", "thinking", "text"]


def test_a_photo(app, tmp_path):
    (tmp_path / "photo.jpg").write_bytes(b"\xff\xd8 not a real photo")
    app("new")
    assert app("photo", str(tmp_path / "photo.jpg"), "")["text"].startswith("I see two green hills")
    source = app.server.requests[-1]["messages"][0]["content"][0]["source"]
    assert base64.b64decode(source["data"]) == b"\xff\xd8 not a real photo"


# ---- stop and problems ----

def test_stop_keeps_the_text_and_the_chat_continues(app):
    app.server.delay = .01
    answer = app("ask", "How do I make coffee?", "Fill the lower part")
    assert answer["finished"] and answer["text"].endswith("Fill the lower part")
    assert app("ask", "Thank you")["text"] == "This is answer 2."


def test_stop_during_a_search_leaves_a_correct_chat(app):
    app.server.delay = .01
    app("ask", "When can I see the comet?", "The comet is")
    assert app("ask", "Thank you")["error"] == ""


def test_a_busy_server_gets_a_second_try(app):
    assert app("ask", "Are you busy?")["text"] == "Now it works."
    assert len(app.server.requests) == 3


@pytest.mark.parametrize("question, words", [
    ("limit", "limit of your API account"), ("no money", "no credit"), ("too much", "maximum length"),
    ("break", "connection was lost"), ("error later", "too much to do")])
def test_the_user_gets_a_clear_text(app, question, words):
    assert words in app("ask", question)["error"]
    assert app("ask", "Hello again")["error"] == ""  # the chat still works


def test_the_text_before_a_problem_stays(app):
    assert app("ask", "break")["text"] == "The connection breaks after these words"


def test_a_refused_question_is_not_sent_again(app):
    answer = app("ask", "Please refuse")
    assert answer["refused"] and "cannot help" in answer["error"]
    app("ask", "Hello")
    assert len(app.server.requests[-1]["messages"]) == 1


def test_a_wrong_key(app):
    app("key", "sk-ant-wrong")
    assert "key is not correct" in app("ask", "Hello")["error"]
    assert "Copy it again" in app("check key", "sk-ant-wrong")
    assert app("check key", KEY) == ""


def test_offline(app):
    app("offline", True)
    assert "no connection" in app("check key", KEY)


# ---- chats ----

def test_the_list_of_chats(app):
    app("ask", "How do I make coffee?")
    assert app("title") == "Coffee from a moka pot"
    app("new")
    app("ask", "Hello\nworld")
    newest, oldest = app("chats")
    assert (newest["preview"], oldest["title"]) == ("Hello world", "Coffee from a moka pot")
    assert app("find", "FILTER") == [oldest["id"]]  # a word of the answer
    app("remove")
    assert [chat["id"] for chat in app("chats")] == [oldest["id"]]


def test_a_chat_is_the_same_after_a_restart(app):
    chat = app("new")
    text = app("ask", "When can I see the comet?")["text"]
    app.stop()
    assert app("open", chat) == ["When can I see the comet?", text]


# ---- models and money ----

def test_new_models_appear_without_an_update(app):
    assert app("models") == ["Opus 5.6", "Fable 5.2", "Sonnet 5.6", "Haiku 5.5"]
    app.server.new_models = {"claude-opus-6": "Claude Opus 6", "claude-story-1": "Claude Story 1"}
    app("check key", KEY)
    assert app("models") == ["Opus 6", "Fable 5.2", "Sonnet 5.6", "Haiku 5.5"]
    assert app("name of", "claude-opus-5-5") == "Opus 5.5"  # of an old chat


@pytest.mark.parametrize("model, usage, dollars", [
    ("claude-opus-5-6", {"input_tokens": 1_000_000, "output_tokens": 1_000_000}, 24),
    ("claude-fable-5-2", {"cache_read_input_tokens": 1_000_000, "cache_creation_input_tokens": 100_000}, 1.2),
    ("claude-haiku-5-5", {"input_tokens": 100_000, "output_tokens": 10_000}, .015),
    ("claude-haiku-5-5", {"input_tokens": 200_000, "output_tokens": 10_000}, .125),  # a long prompt costs more
    ("claude-sonnet-5-6", {"server_tool_use": {"web_search_requests": 3}}, .03)])
def test_the_cost_is_correct(app, model, usage, dollars):
    assert app("cost of", model, usage) == pytest.approx(dollars)


def test_the_cost_of_an_answer(app):
    answer = app("ask", "When can I see the comet?")
    expected = (100 * 4 + 1000 * .2 + 500 * 20) / 1e6 + .01
    assert answer["cost"] == pytest.approx(expected)
    assert app("cost") == pytest.approx(expected)
