"""A stand-in for YouTube on this computer. It answers the requests of Tonearm in the format of
YouTube Music, with the invented songs of music.py. Thus the tests do not use the internet.

The test build of the app sends each request here (setting SERVER, see shared/dev/TestSettings.h).
The "Host" header tells which server the app wanted.
"""
import json
import re
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

import audio
import covers
from music import ALBUMS, LYRICS, SONGS


def runs(*parts):
    """A text of YouTube: a list of parts, and each part can have a link."""
    return {"runs": [part if isinstance(part, dict) else {"text": part} for part in parts]}


def link(text, browse_id):
    return {"text": text, "navigationEndpoint": {"browseEndpoint": {"browseId": browse_id}}}


def clock(seconds):
    return f"{seconds // 60}:{seconds % 60:02d}"


def thumbnail(album):
    return {"musicThumbnailRenderer": {"thumbnail": {"thumbnails": [{"url": album.cover + "=w60-h60"}]}}}


def column(text):
    return {"musicResponsiveListItemFlexColumnRenderer": {"text": text}}


def artist_link(song):
    return link(song.artist, "UC" + song.artist.replace(" ", ""))


def song_row(song):
    details = runs(artist_link(song), " • ", link(song.album.title, song.album.id), " • ", clock(song.seconds))
    return {"musicResponsiveListItemRenderer": {
        "playlistItemData": {"videoId": song.id}, "thumbnail": thumbnail(song.album),
        "flexColumns": [column(runs(song.title)), column(details)]}}


def album_song_row(song):
    length = {"musicResponsiveListItemFixedColumnRenderer": {"text": runs(clock(song.seconds))}}
    return {"musicResponsiveListItemRenderer": {
        "playlistItemData": {"videoId": song.id}, "index": runs(str(song.number)),
        "flexColumns": [column(runs(song.title))], "fixedColumns": [length]}}


def album_row(album):
    details = runs("Album", " • ", link(album.artist, "UC" + album.artist.replace(" ", "")), " • ", str(album.year))
    return {"musicResponsiveListItemRenderer": {
        "navigationEndpoint": {"browseEndpoint": {"browseId": album.id}}, "thumbnail": thumbnail(album),
        "flexColumns": [column(runs(album.title)), column(details)]}}


def queue_row(song):
    return {"playlistPanelVideoRenderer": {
        "videoId": song.id, "title": runs(song.title), "thumbnail": {"thumbnails": [{"url": song.album.cover}]},
        "longBylineText": runs(artist_link(song), " • ", link(song.album.title, song.album.id)),
        "lengthText": runs(clock(song.seconds))}}


def words_match(query, *texts):
    text = " ".join(texts).lower()
    return all(word in text for word in query.lower().split())


# ---- the endpoints of YouTube Music ----

def search(body):
    query = body.get("query", "")
    if body.get("params", "").startswith("EgWKAQIY"):
        rows = [album_row(album) for album in ALBUMS if words_match(query, album.title, album.artist)]
    else:
        rows = [song_row(s) for s in SONGS if words_match(query, s.title, s.artist, s.album.title)]
    return {"contents": {"musicShelfRenderer": {"contents": rows}}}


def suggestions(body):
    names = sorted({name for album in ALBUMS for name in (album.title, album.artist)})
    found = [name.lower() for name in names if body["input"].lower() in name.lower()]
    return {"contents": [{"searchSuggestionRenderer": {"suggestion": runs(name)}} for name in found[:7]]}


def browse(body):
    page = body.get("browseId", "")
    if page == "FEmusic_charts":
        title = {**runs("Popular Now"), "navigationEndpoint": {}}
        return {"musicTwoRowItemRenderer": {
            "title": title, "navigationEndpoint": {"browseEndpoint": {"browseId": "VLchart"}}}}
    if page == "VLchart":
        return {"musicPlaylistShelfRenderer": {"contents": [song_row(album.songs[1]) for album in ALBUMS]}}
    if page.startswith("MPLY"):
        return {"musicDescriptionShelfRenderer": {"description": runs(LYRICS)}}
    album = next((album for album in ALBUMS if album.id == page), None)
    if not album:
        return {}
    header = {"title": runs(album.title), "straplineTextOne": runs(album.artist), "thumbnail": thumbnail(album),
              "subtitle": runs("Album", " • ", str(album.year))}
    return {"musicResponsiveHeaderRenderer": header,
            "musicShelfRenderer": {"contents": [album_song_row(song) for song in album.songs]}}


def up_next(body):
    first = next((index for index, song in enumerate(SONGS) if song.id == body["videoId"]), 0)
    queue = [SONGS[(first + step * 7) % len(SONGS)] for step in range(20)]
    lyrics = {"tabRenderer": {"endpoint": {"browseEndpoint": {"browseId": "MPLY" + body["videoId"]}}}}
    return {"tabs": [lyrics], "contents": [queue_row(song) for song in queue]}


def player(body):
    song = next((song for song in SONGS if song.id == body["videoId"]), None)
    if not song:
        return {"playabilityStatus": {"status": "ERROR", "reason": "Video unavailable"}}
    return {"playabilityStatus": {"status": "OK"}, "streamingData": {"adaptiveFormats": [{
        "itag": 140, "mimeType": 'audio/mp4; codecs="mp4a.40.2"', "loudnessDb": -2.0,
        "url": f"https://media.googlevideo.com/audio/{song.id}", "contentLength": str(len(audio.song(song.seconds)))}]}}


ENDPOINTS = {"search": search, "music/get_search_suggestions": suggestions, "browse": browse, "next": up_next,
             "player": player}


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    disable_nagle_algorithm = True

    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        name = re.fullmatch(r"/youtubei/v1/(.*?)(\?.*)?", self.path)[1]
        self.server.requests.append(name)
        answer = {"responseContext": {"visitorData": "test"}, **ENDPOINTS[name](body)}
        if self.server.change:
            answer = self.server.change(answer)
        self.send(200, json.dumps(answer).encode(), "application/json")

    def do_GET(self):
        self.server.requests.append(self.path)
        if self.path.startswith("/audio/"):
            song = next(song for song in SONGS if song.id == self.path[7:].split("?")[0])
            self.send_part(audio.song(song.seconds))
        elif cover := re.fullmatch(r"/(MPREb_\w+)=w(\d+).*", self.path):
            title = next(album.title for album in ALBUMS if album.id == cover[1])
            self.send(200, covers.jpeg(title, int(cover[2])), "image/jpeg")
        else:
            self.send(404, b"", "text/plain")

    def send_part(self, data):
        """The app gets audio in parts, as "Range: bytes=first-last"."""
        wanted = re.fullmatch(r"bytes=(\d+)-(\d*)", self.headers.get("Range", ""))
        if not wanted:
            return self.send(200, data, "audio/mp4")
        first, last = int(wanted[1]), min(int(wanted[2] or len(data)), len(data) - 1)
        self.send(206, data[first:last + 1], "audio/mp4", {"Content-Range": f"bytes {first}-{last}/{len(data)}"})

    def send(self, status, data, kind, headers={}):
        self.send_response(status)
        for name, value in {"Content-Type": kind, "Content-Length": len(data), **headers}.items():
            self.send_header(name, str(value))
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, *_):
        pass


def start():
    """Start the server in this process. Returns it; server.server_port is its port."""
    server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    server.daemon_threads = True
    server.requests = []  # what the app asked for, for the tests
    server.change = None  # a function that changes each answer, for tests with wrong answers
    threading.Thread(target=server.serve_forever, daemon=True).start()
    return server
