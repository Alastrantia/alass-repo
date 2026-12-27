# Tests

You do not need an iPhone for most of these tests. You need a Mac with the command line tools (`xcode-select --install`) and Python 3.11 or newer.

```sh
python3 -m venv ~/.venvs/alass-repo
~/.venvs/alass-repo/bin/pip install -r tests/requirements.txt
export PYTHON=~/.venvs/alass-repo/bin/python

./test             # unit, firmware and screens, approximately one minute
./test unit        # one group
./test screens -k search   # all other arguments go to pytest
```

| Group | What it does | It needs |
| --- | --- | --- |
| `unit` | Runs parts of the packages on the Mac, with stand-ins for Bluetooth, YouTube and the Claude API. Also tries damaged files and wrong answers, and examines the documents and the Cydia source. | – |
| `firmware` | Reads Apple's programs of iOS 6.1.3 for the iPhone 4, 4S and 5. Makes sure that each function, private method and address that the packages use is there. | Apple's files. `tools/firmware.py` downloads them (1.2 GB). Without them, the tests are skipped. |
| `screens` | Runs the complete apps on the Mac in the screen size of each iPhone, uses them, and examines each screen: cut text, overlap, touch targets that are too small. | – |
| `phone` | The same apps on a real iPhone with real touches. Also measures how many frames each second the phone shows. | A jailbroken iPhone, see below. |

The screen tests save a picture of each screen in `out/pictures/`. Look at them after each change of the design.

No test uses the internet, your YouTube searches, your music or your API key. All songs, artists and covers in the tests are invented ([common/music.py](common/music.py)).

## Tests on a phone

1. Install OpenSSH on the phone with Cydia, and make a key: `tools/phone/ssh-key.sh`.
2. Connect the phone with USB and start `iproxy 2222:22`, or set `PHONE` to its address in the Wi-Fi.
3. Install the test tools and the test apps: `tools/phone/install.py` and `./build tonearm parley --dev --install`.
4. Run `./test phone`.

The test apps have their own names and their own data. They do not touch the normal apps.

## How to write a test

- Put logic into a file that does not need UIKit. Then a unit test can call it.
- A stand-in must behave like the real thing. When you find a new behaviour on a real phone, add it to the stand-in.
- Give each test a name that says what must be true: `test_a_refused_mode_goes_back`.
