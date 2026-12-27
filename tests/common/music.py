"""An invented music library for the tests of Tonearm, and for the pictures in the README files.

All artists, albums and songs are invented. The covers are drawn by covers.py.
"""
import plistlib
import zlib
from dataclasses import dataclass, field

import covers


@dataclass
class Song:
    id: str
    title: str
    artist: str
    album: "Album"
    number: int
    seconds: int


@dataclass
class Album:
    id: str
    title: str
    artist: str
    year: int
    songs: list = field(default_factory=list)

    @property
    def cover(self):
        """The address of the cover. The app adds the wanted size to it."""
        return f"https://lh3.googleusercontent.com/{self.id}"


CATALOGUE = [
    ("Harbour Lights", "The Velvet Kites", 1978, [
        "Leave the Radio On", "Harbour Lights", "Seven Lanterns", "Saltwater Telephone", "Ferry at Midnight",
        "Anchor Street", "Long Way to the Lighthouse", "Goodnight, Marina"]),
    ("Night Bus to Saturn", "Tin Robots", 2009, [
        "Ticket Machine", "Night Bus to Saturn", "Copper Heart", "Antenna Girl", "Please Mind the Rings",
        "Zero Gravity Waltz", "Last Stop, Titan"]),
    ("Paper Mountains", "Mira Falkenau", 2011, [
        "First Snow", "Paper Mountains", "A Map of Your Hands", "Cabin Letters", "The Quiet Avalanche",
        "Pine and Smoke", "Echo Lake", "Down by Morning"]),
    ("Sunday Arcade", "Kilo Blue", 1984, [
        "Insert Coin", "Neon Bicycle", "High Score", "Sunday Arcade", "Two Player Game", "Joystick Serenade",
        "Continue?"]),
    ("Orange Season", "Orchard Street Five", 1971, [
        "Orange Season", "Slow Down, Sunday", "Kitchen Dance", "Honey on the Stairs", "Big Yellow Afternoon",
        "Brother of Mine", "Keep the Change"]),
    ("Glass Garden", "Lumen Choir", 2016, [
        "Seedling", "Glass Garden", "Ivy Machine", "Rain Library", "Greenhouse Hymn", "Petal by Petal", "Moonflower"]),
    ("Desert Television", "Dakota Pines", 1996, [
        "Channel Nine", "Dust Parade", "Desert Television", "Motel Moon", "Cactus Choir", "Static and Stars",
        "Signal Lost"]),
    ("The Tide Clock", "Oskar Winterfeld", 2003, [
        "Low Water", "The Tide Clock", "Six Hours Out", "Grey Gull Blues", "Pocket Full of Shells",
        "The Keeper's Daughter", "High Water"]),
    ("Electric Meadow", "Fern & the Foxes", 2010, [
        "Bumblebee", "Electric Meadow", "Fox Weather", "Dandelion Clock", "Hello, Thunder", "Barefoot Anthem",
        "Clover (feat. Mira Falkenau)", "Fireflies on Film"]),
    ("Room 12", "Hotel Aurora", 1999, [
        "Check-In", "Lobby Music", "Room 12", "The Elevator Knows", "Do Not Disturb", "Late Checkout"]),
    ("Black Coffee Sketches", "Theo Lindqvist Trio", 1962, [
        "Blue Saucer", "Black Coffee", "Rain on Vesterbro", "Two Sugars", "Walking Home Slowly", "Closing Time"]),
    ("Polar Postcards", "Nordlicht Radio", 2012, [
        "Transmission", "Polar Postcards", "Reindeer Highway", "Six Months of Night", "Aurora, Come Back",
        "Snow on the Antenna", "Return to Sender"]),
]

LYRICS = """Leave the radio on tonight
I like the way it hums
The city turns its engines down
And counts its falling crumbs

Leave the radio on, my love
There is a song I know
About a harbour full of lights
And nowhere else to go

(Leave it on, leave it on)

The dial glows a little green
The window wears the rain
And if the signal fades away
We find it once again"""


def _make_albums():
    albums = []
    for title, artist, year, titles in CATALOGUE:
        code = title.lower().replace(" ", "")[:9]
        album = Album(f"MPREb_{code}", title, artist, year)
        for number, name in enumerate(titles, 1):
            check = zlib.crc32(f"{title}/{name}".encode())
            album.songs.append(Song(f"{check:08x}{number:03d}", name, artist, album, number, 150 + check % 140))
        albums.append(album)
    return albums


ALBUMS = _make_albums()
SONGS = [song for album in ALBUMS for song in album.songs]
MIXTAPES = [("Summer Drive 2012", [3, 11, 19, 24, 33, 38, 50, 57, 62, 70, 74]), ("Late Night Vinyl", [2, 9, 42, 71, 73, 75]),
            ("Rainy Sunday", [15, 17, 21, 39, 53, 72])]


def write_library(folder, songs=True):
    """Write the data folder of Tonearm: the library file and the covers."""
    (folder / "Documents/Covers").mkdir(parents=True, exist_ok=True)
    (folder / "Caches").mkdir(exist_ok=True)
    if not songs:
        return
    tracks = []
    for index, song in enumerate(SONGS):
        tracks.append({
            "vid": song.id, "title": song.title, "artist": song.artist, "album": song.album.title,
            "albumId": song.album.id, "cover": song.album.cover, "duration": song.seconds, "number": song.number,
            "loudness": 0.0, "lib": True, "dl": index % 3 != 0, "added": 1000.0 + index,
            "last": 5000.0 + index if index % 5 == 0 else 0.0, "plays": index % 7 if index % 5 == 0 else 0})
    playlists = [{"id": f"tape{color}", "name": name, "color": color, "tracks": [SONGS[i].id for i in numbers]}
                 for color, (name, numbers) in enumerate(MIXTAPES)]
    library = {"tracks": tracks, "playlists": playlists, "searches": ["night bus", "kilo blue", "winter songs"]}
    (folder / "Documents/Library.plist").write_bytes(plistlib.dumps(library))
    for album in ALBUMS:
        for pixels in (112, 180, 640):
            path = folder / f"Documents/Covers/{album.id}-{pixels}.jpg"
            path.write_bytes(covers.jpeg(album.title, pixels))
