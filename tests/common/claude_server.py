"""A stand-in for the Claude API on this computer. The tests of Parley use it in place of the internet.

It is as strict as the real API: it refuses requests with a wrong header or an unknown value, and it
notices each change in the old part of a chat. The last words of the user select the answer: see
ANSWERS. All other texts get a short answer.
"""
import hashlib
import json
import re
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

KEY = "sk-ant-test-0123456789"
MODELS = {"claude-opus-5-6": "Claude Opus 5.6", "claude-fable-5-2": "Claude Fable 5.2",
          "claude-sonnet-5-6": "Claude Sonnet 5.6", "claude-haiku-5-5": "Claude Haiku 5.5",
          "claude-opus-5-5": "Claude Opus 5.5"}
EFFORTS = ["low", "medium", "high", "xhigh", "max"]
KNOWN_FIELDS = {"messages", "model", "max_tokens", "stream", "system", "thinking", "output_config", "cache_control",
                "tools", "fallbacks", "container"}
FALLBACK_BETA, THOUGHTS_BETA = "server-side-fallback-2026-07-01", "thinking-binding-controls-2026-08-01"

COFFEE = """A moka pot makes strong coffee without a machine. You need **15 g of coffee** for a pot for three cups.

## Steps

1. Fill the lower part with *hot* water, up to the valve.
2. Put the coffee in the filter. Do not press it.
3. Use a low heat, and keep the lid open.
4. Stop when the coffee becomes light and starts to bubble.

> Hot water at the start keeps the coffee from getting bitter.

| Pot | Coffee | Water |
|---|---:|---:|
| 1 cup | 6 g | 60 ml |
| 3 cups | 15 g | 150 ml |
| 6 cups | 30 g | 300 ml |

This small program calculates the amount:

```python
def coffee(cups):
    # 5 g for each cup, and one more gram
    return 5 * cups + 1

print(coffee(3), "g")
```

Do you want a recipe for **cold** coffee too?"""

PAGES = [("https://www.example.org/comet", "A bright comet comes back in January"),
         ("https://sky.example.com/calendar", "Sky calendar for January 2027"),
         ("https://observatory.example.net/news", "News from the observatory")]


# ---- answers ----

class Refused(Exception):
    """An answer with an error status."""

    def __init__(self, status, kind, message, headers=None):
        super().__init__(message)
        self.status, self.headers = status, headers or {}
        self.body = {"type": "error", "error": {"type": kind, "message": message}}


def invalid(message):
    return Refused(400, "invalid_request_error", message)


def text(content, citations=()):
    return {"type": "text", "text": content, **({"citations": list(citations)} if citations else {})}


def thinking(summary):
    return {"type": "thinking", "thinking": summary}  # the server adds the signature


def search(number, query):
    results = [{"type": "web_search_result", "url": url, "title": title, "encrypted_content": f"secret{i}",
                "page_age": None} for i, (url, title) in enumerate(PAGES)]
    return [{"type": "server_tool_use", "id": f"srvtoolu_{number}", "name": "web_search", "input": {"query": query}},
            {"type": "web_search_tool_result", "tool_use_id": f"srvtoolu_{number}", "content": results}]


def citation(page):
    url, title = PAGES[page]
    return {"type": "web_search_result_location", "url": url, "title": title, "cited_text": "…",
            "encrypted_index": f"index{page}"}


def answer_search(server, body):
    if "tools" not in body:
        return [text("I cannot search, because the web search is off in this chat.")], "end_turn"
    return [thinking("The user asks for a date, so I must search."), *search(1, "comet January 2027"),
            text("The comet is back in January. "), text("The best night is **14 January**", [citation(0), citation(1)]),
            text(", two hours after sunset"), text(".", [citation(2)])], "end_turn"


def answer_pause(server, body):
    """Claude pauses a long search. The app sends all back, and Claude continues."""
    paused = sum(message["role"] == "assistant" for message in body["messages"][-2:])
    if len(body["messages"]) >= 2 and body["messages"][-1]["role"] == "assistant":
        assert body.get("container") == "container_1", "the container is not there"
        return [text("I found two dates.")], "end_turn"
    return [thinking(""), *search(1 + paused, "first search")], "pause_turn"


def answer_fallback(server, body):
    """A different model continues after the first one stopped."""
    assert body.get("fallbacks") == "default"
    return [thinking("A thought of the first model"), text("The start. "),
            {"type": "fallback", "from": {"model": body["model"]}, "to": {"model": "claude-opus-5-5"}},
            thinking("A thought of the second model"), text("The end.")], "end_turn"


def answer_overloaded(server, body):
    server.failures += 1
    if server.failures <= 2:
        raise Refused(529, "overloaded_error", "Overloaded")
    return [text("Now it works.")], "end_turn"


def refuse(status, kind, message, **headers):
    def answer(server, body):
        raise Refused(status, kind, message, headers)
    return answer


def answer_long(server, body):
    parts = [f"## Part {number}\n\nThis is paragraph {number} of a long text. It has **some bold words**, a bit of "
             f"`code` and enough lines to fill the screen of a small phone.\n\n- one\n- two" for number in range(1, 26)]
    return [text("\n\n".join(parts))], "end_turn"


ANSWERS = {  # the last words of the user -> the answer. Each one returns blocks and the reason for the end.
    "coffee": lambda server, body: ([thinking("The user wants to make coffee. I give the steps and a table."),
                                     text(COFFEE)], "end_turn"),
    "comet": answer_search,
    "pause": answer_pause,
    "fallback": answer_fallback,
    "refuse": lambda server, body: ([], "refusal"),
    "long": answer_long,
    "too much": lambda server, body: ([text("This text stops in the middle of a")], "max_tokens"),
    "busy": answer_overloaded,
    "always busy": refuse(529, "overloaded_error", "Overloaded"),
    "limit": refuse(429, "rate_limit_error", "Too many requests", **{"retry-after": "60"}),
    "no money": refuse(400, "invalid_request_error", "Your credit balance is too low to access the Claude API."),
    "break": lambda server, body: ([text("The connection breaks after these words"), "break"], None),
    "error later": lambda server, body: ([text("First some words"), "error"], None),
    "hang": lambda server, body: ([thinking("A long thought"), text("Some words, and then"), "hang"], None),
}


TITLES = {"coffee": "Coffee from a moka pot", "comet": "A comet in January", "photo": "A walk to the green hill"}


def answer_for(server, body):
    questions = [message for message in body["messages"] if message["role"] == "user"]
    content = questions[-1]["content"]
    parts = [{"type": "text", "text": content}] if isinstance(content, str) else content
    words = " ".join(part.get("text", "") for part in parts).lower().rstrip("?!. ")
    for ending in sorted(ANSWERS, key=len, reverse=True):
        if words.endswith(ending):
            return ANSWERS[ending](server, body)
    if words.startswith("write a title"):
        return [text(next((title for word, title in TITLES.items() if word in words), "A short title"))], "end_turn"
    if any(part["type"] == "image" for part in parts):
        return [text("I see two green hills below a blue sky. The **right hill** is lower, so it is the easier walk.\n\n"
                     "Take water with you. There are no trees, so there is no shade.")], "end_turn"
    return [thinking(""), text(f"This is answer {len(questions)}.")], "end_turn"


# ---- the checks of the real API ----

def fingerprint(body, messages):
    """What a thought belongs to: all that comes before it."""
    before = [body.get("system"), body.get("tools"), messages]
    return hashlib.sha256(json.dumps(before, sort_keys=True).encode()).hexdigest()


def check(server, headers, body):
    if headers.get("x-api-key") != KEY:
        raise Refused(401, "authentication_error", "invalid x-api-key")
    assert headers["anthropic-version"] == "2026-10-21" and headers["content-type"] == "application/json"
    betas = headers.get("anthropic-beta", "").split(",")
    if unknown := set(body) - KNOWN_FIELDS:
        raise invalid(f"{unknown}: Extra inputs are not permitted")
    if body["model"] not in MODELS:
        raise Refused(404, "not_found_error", f"model: {body['model']}")
    if ("fallbacks" in body) != (FALLBACK_BETA in betas) or ("fallbacks" in body and "haiku" in body["model"]):
        raise invalid("fallbacks: not possible here")
    if body.get("output_config", {}).get("effort", "low") not in EFFORTS:
        raise invalid("output_config.effort: unknown")
    if body.get("thinking", {}).get("type") == "disabled" and "haiku" not in body["model"]:
        raise invalid("thinking.type.disabled: not possible with this model")
    binding = body.get("thinking", {}).get("block_binding", {})
    if binding and THOUGHTS_BETA not in betas:
        raise invalid("thinking.block_binding: Extra inputs are not permitted")
    check_messages(body, binding.get("prefix_mismatch_behavior") == "drop_block")


def check_messages(body, drops_thoughts):
    if not body["messages"] or body["messages"][0]["role"] != "user":
        raise invalid("messages: the first message must be from the user")
    calls, results = set(), set()
    for index, message in enumerate(body["messages"]):
        if not message["content"]:
            raise invalid(f"messages.{index}: content is empty")
        if isinstance(message["content"], str):
            continue
        for number, block in enumerate(message["content"]):
            if private := [key for key in block if key.startswith("_")]:
                raise invalid(f"messages.{index}: {private}: Extra inputs are not permitted")
            if block["type"] == "text" and not block["text"].strip():
                raise invalid(f"messages.{index}: text content blocks must be non-empty")
            if block["type"] == "server_tool_use":
                calls.add(block["id"])
            if block["type"] == "web_search_tool_result":
                results.add(block["tool_use_id"])
                assert all(result["encrypted_content"].startswith("secret") for result in block["content"])
            if block["type"] == "thinking" and not drops_thoughts:
                before = body["messages"][:index] + [{**message, "content": message["content"][:number]}]
                if block["signature"] != fingerprint(body, before):
                    raise invalid(f"messages.{index}.content.{number}: the thinking block is bound to a different "
                                  "conversation")
    if calls != results:
        raise invalid(f"server_tool_use without a result: {calls ^ results}")


# ---- the server ----

class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    disable_nagle_algorithm = True

    def do_GET(self):
        if self.headers.get("x-api-key") != KEY:
            return self.send(Refused(401, "authentication_error", "invalid x-api-key"))
        assert self.path.startswith("/v1/models")
        data = [{"type": "model", "id": key, "display_name": name, "created_at": f"2026-{12 - i:02d}-01T00:00:00Z"}
                for i, (key, name) in enumerate({**self.server.new_models, **MODELS}.items())]
        self.send_json(200, {"data": data, "has_more": False})

    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        self.server.requests.append(body)
        try:
            check(self.server, self.headers, body)
            blocks, reason = answer_for(self.server, body)
        except Refused as error:
            return self.send(error)
        except (AssertionError, KeyError) as error:  # a mistake of the app
            self.server.mistakes.append(repr(error))
            return self.send(invalid(repr(error)))
        self.sign(body, blocks)
        if body.get("stream"):
            return self.stream(body, blocks, reason)
        self.send_json(200, {"type": "message", "role": "assistant", "model": body["model"], "content": blocks,
                             "stop_reason": reason, "usage": {"input_tokens": 200, "output_tokens": 10}})

    def sign(self, body, blocks):
        for number, block in enumerate(blocks):
            if isinstance(block, dict) and block["type"] == "thinking":
                before = [*body["messages"], {"role": "assistant", "content": blocks[:number]}]
                block["signature"] = fingerprint(body, before)

    # ---- the stream ----

    def stream(self, body, blocks, reason):
        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream; charset=utf-8")
        self.send_header("Transfer-Encoding", "chunked")
        self.end_headers()
        usage = {"input_tokens": 100, "cache_read_input_tokens": 1000, "cache_creation_input_tokens": 0}
        try:
            self.event("message_start", message={"type": "message", "role": "assistant", "model": body["model"],
                                                 "content": [], "stop_reason": None,
                                                 "usage": {**usage, "output_tokens": 1}})
            self.event("ping")
            for index, block in enumerate(blocks):
                if block == "break":
                    self.close_connection = True
                    return self.connection.shutdown(2)
                if block == "error":
                    self.event("error", error={"type": "overloaded_error", "message": "Overloaded"})
                    return self.end_stream()
                if block == "hang":
                    time.sleep(30)
                self.block(index, block)
            searches = sum(block["type"] == "web_search_tool_result" for block in blocks)
            tool_usage = {"server_tool_use": {"web_search_requests": searches}} if searches else {}
            container = {"container": {"id": "container_1"}} if searches else {}
            self.event("message_delta", delta={"stop_reason": reason, "stop_sequence": None, **container},
                       usage={**usage, "output_tokens": 500, **tool_usage})
            self.event("message_stop")
            self.end_stream()
        except OSError:
            self.close_connection = True  # the app stopped the answer

    def block(self, index, block):
        kind = block["type"]
        start = {"text": {"type": "text", "text": ""}, "thinking": {"type": "thinking", "thinking": "", "signature": ""},
                 "server_tool_use": {**block, "input": {}}}.get(kind, block)
        self.event("content_block_start", index=index, content_block=start)
        if kind == "text":
            for part in re.findall(r"\s*\S{1,12}|\s+$", block["text"]):  # pieces of words, as in the real API
                self.delta(index, "text_delta", text=part)
                time.sleep(self.server.delay)
            for citation in block.get("citations", []):
                self.delta(index, "citations_delta", citation=citation)
        elif kind == "thinking":
            time.sleep(self.server.thinking_time)
            if block["thinking"]:
                self.delta(index, "thinking_delta", thinking=block["thinking"])
            self.delta(index, "signature_delta", signature=block["signature"])
        elif kind == "server_tool_use":
            json_text = json.dumps(block["input"])
            self.delta(index, "input_json_delta", partial_json=json_text[:9])
            self.delta(index, "input_json_delta", partial_json=json_text[9:])
        self.event("content_block_stop", index=index)
        if kind == "server_tool_use":
            time.sleep(self.server.thinking_time)

    def delta(self, index, kind, **values):
        self.event("content_block_delta", index=index, delta={"type": kind, **values})

    def event(self, kind, **values):
        data = f"event: {kind}\ndata: {json.dumps({'type': kind, **values}, ensure_ascii=False)}\n\n".encode()
        self.wfile.write(b"%x\r\n%s\r\n" % (len(data), data))

    def end_stream(self):
        self.wfile.write(b"0\r\n\r\n")

    # ---- short answers ----

    def send(self, error):
        self.send_json(error.status, error.body, error.headers)

    def send_json(self, status, body, headers={}):
        data = json.dumps(body).encode()
        self.send_response(status)
        for name, value in {"Content-Type": "application/json", "Content-Length": len(data), **headers}.items():
            self.send_header(name, str(value))
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, *_):
        pass


def start(delay=0, thinking_time=0):
    """Start the server in this process. Returns it; server.server_port is its port."""
    server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    server.daemon_threads = True
    server.delay, server.thinking_time = delay, thinking_time  # seconds, for each piece of text
    server.requests = []  # what the app sent
    server.mistakes = []  # what the app did wrong
    server.failures = 0
    server.new_models = {}  # models that came after this version of the app
    threading.Thread(target=server.serve_forever, daemon=True).start()
    return server
