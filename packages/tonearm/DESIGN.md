# Tonearm design system

`tools/test.py` checks the rules marked with ✓ on the phone, on every screen it visits.

## The idea: two rooms

- **Library** (Search, Songs, Albums, Mixtapes, Settings): one sheet of silver. Words and icons are engraved, keys are the same metal.
- **Player**: black. The cover is the only light in the room.
- Between them there is one door: the dark "Now Playing" arrow, the only dark thing in the library.

## Rules

1. One real object per screen: record, meters, cassette, shelf. Everything around it stays quiet.
2. Pressed in = selected (tabs, segments). Nothing else gets a shadow inwards.
3. Amber means playing or on. It is never decoration.
4. The player shows where you are in the song and three keys. Shuffle, repeat and the order are on the back (list key), everything about the song is behind a tap on the cover. Volume belongs to the keys on the side.
5. A setting that is rarely touched goes into Settings, behind the gear in Songs.
6. Text that says nothing new is left out. Empty screens say what to do, in one sentence.
7. Everything that moves runs at 45 fps or more on the iPhone 4 ✓. Things that stand still together are baked into one picture.

## Colours

| Token | Value | For |
|---|---|---|
| silver | `#e9eaec` | rows, page |
| groove | `#c6c7c9` + white under it | lines between rows |
| ink | `#3f4144` | titles, icons |
| ink 2 | `#66696d` | second line |
| lift | white 80 %, 1 pt down | shadow of engraved text |
| black room | `#000`, text `#fff` / `#a9abb0`, shadow black 1 pt up | player |
| amber | `#f39a1b` switches, `#ffb640` on black, `#c86f00` on silver | on, playing |

Contrast: 4:1, from 14 pt on 3:1 ✓

## Type

Helvetica Neue as the system has it: 20 bar titles · 17 rows · 15 compact rows, search · 13 second line · 12 keys, times · 10 tabs ✓. Bold for names and keys, regular for second lines. The hand on the cassette label (21) is the only other face.
"Song (feat. X)" by Y is shown as "Song" by "Y feat. X". Titles that are too long walk through in the player and end in … in lists.

## Measures (points, 320 × 480)

Bars 44, tabs 49 · song rows 50 with a 50 × 49 cover at the edge · rows without a cover 44 · mixtapes 60 · keys 31 high, but they answer on 44 · touch areas at least 40 × 40 ✓ · text starts at 10, after a cover at 60 · nothing between two pixels ✓ · pictures are drawn at their size ✓

## Screens

| Screen | Object | Main action |
|---|---|---|
| Search | – | field; + adds, a tap plays |
| Songs / Artists | covers | tap plays, Shuffle on top |
| Albums | shelf | tap opens the album |
| Album | cover with reflection | Add All / Full Album |
| Mixtapes, Mixtape | cassette | tap on the cassette plays |
| Player | cover, turntable, meters (swipe) | play |
| Up Next | – | drag to reorder |
| Landscape | Cover Flow | tap turns the cover over |
