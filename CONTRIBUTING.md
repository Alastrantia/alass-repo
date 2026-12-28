# Work on the alass repo

## Folders

| Folder | Contents |
|---|---|
| `packages/` | One folder for each app or tweak. `package.toml` tells the build tool what to do. |
| `shared/` | Code that more than one package uses. |
| `tools/` | The build tool, and small programs for the phone. |
| `tests/` | All tests. |
| `brand/` | The icons, and the programs that make the pictures for the documents. |
| `docs/` | The website and the Cydia source. `tools/source.py` writes this folder. |

## Build

You must have a Mac with the Xcode Command Line Tools and `ldid` (`brew install ldid`). Xcode is not necessary.

```sh
./build                      # build all packages
./build airpods              # build one package
./build airpods --install    # build it, then install it on the phone
```

The first build downloads the iOS 9.3 SDK. The results are in `out/`.

## Test

```sh
./test                       # all tests that do not use a phone
./test unit                  # one group: unit, firmware or screens
```

See [tests/README.md](tests/README.md).

## Release

1. Increase `version` in the `package.toml` of each package that you changed.
2. Run `./test`.
3. Run `tools/source.py`. It builds all packages and writes `docs/`.
4. Commit and push. After some minutes, Cydia shows the update.

## Pictures

- `brand/record.py` records the screen of a phone with the test apps. `brand/pictures.py` puts the pictures into the drawn phone.
- `brand/readme.py` makes the pictures with the icons for all README files: Cover Flow for the first one, the wallpaper for the packages.
- `brand/icons.py` draws the icons. The two pictures in `brand/renders/` come from Blender: see `brand/scenes.py`.

To add a package, also add it to `ICONS` in `brand/readme.py` and to the picture and the list in `README.md`, and to `ORDER` in `tools/source.py`.

## Rules for code

- The code must run on an iPhone 4. This phone has one slow processor and 512 MB of memory. Do not do slow work on the main thread.
- Give each file one job. Make a new file only if a file has two jobs.
- Give each function one job. Make a new function only if it makes the code easier to read.
- Use full words for names. Short names are permitted for loop counters and coordinates.
- Write one statement on each line. `clang-format` does this for you (`.clang-format`).
- Write a comment only if the code cannot tell the reader the reason. Do not repeat the code in words.
- Never compile Thumb code. The build tool does a check for this.

## Rules for text

All comments and documents use ASD-STE100 Simplified Technical English:

- Write short sentences. Use a maximum of 20 words for an instruction and 25 words for a description.
- Write one instruction in each sentence. Start it with the verb.
- Use the active voice and the present tense.
- Use one word for one meaning. Use simple words.
- Do not use more than three nouns together.
- Do not use idioms, jokes or decoration.
