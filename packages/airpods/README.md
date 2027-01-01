<img src="pictures/header.webp" width="100%" alt="">

# AirPods

Gives iOS 6 the features of AirPods that came years later.

<p align="center">
<img src="pictures/popup.webp" width="240" alt="The popup when AirPods connect">
<img src="pictures/settings.png" width="240" alt="The settings of the AirPods">
<img src="pictures/switcher.png" width="240" alt="The buttons in the app switcher">
</p>

## What it does

- Shows a popup with the batteries of both AirPods and the case when they connect.
- Changes the noise control: Off, Transparency, Adaptive, Noise Cancellation.
- Adds a page for noise control to the app switcher, next to the music buttons.
- Shows a short message when you change the mode with the stem.
- Shows the battery of the AirPods in the status bar, and tells you when it is low.
- Stops the music when you take out an AirPod, and continues when you put it back.
- Makes the music quieter while you speak, if your AirPods can detect this.
- Adds an app with the batteries and all settings of your AirPods. The Settings app has the same page.

## Which models

All AirPods and most Beats headphones. The tweak shows only the features that your model has.

| Model | Batteries | Noise control |
| --- | :-: | :-: |
| AirPods, AirPods 2, AirPods 3, AirPods 4 | yes | no |
| AirPods 4 with noise cancellation | yes | yes |
| AirPods Pro, AirPods Pro 2, AirPods Pro 3 | yes | yes |
| AirPods Max, AirPods Max 2 | yes | yes |
| AirPods 5, Beats with an Apple chip | yes | if the model has it |

The tests with real headphones used AirPods Pro 2. For the other models, the tests use invented messages. If your model does not work, please open an issue.

## Install

Use the alass repo in Cydia. See [INSTALL.md](../../INSTALL.md). The tweak needs iOS 6.1.3 or newer. The home screen starts again at the end.

## Use

1. Open **Settings**, **Bluetooth** and connect the AirPods as usual. This is necessary only one time.
2. The popup comes each time the AirPods connect. Touch a mode to change it.
3. To change the mode later, press the home button two times. Then swipe to the right until you see the buttons.
4. For all other settings, open the app **AirPods**.

## If the controls are missing

Other devices of the same owner can take the AirPods away. The tweak connects again three times, then the other device keeps them. To get them back, open the app **AirPods** and touch the button to connect.

To stop this, change a setting on the other iPhone, iPad or Mac. Connect the AirPods there and open their Bluetooth settings. Set **Connect to This iPhone** to **When Last Connected to This iPhone**.

If the problem stays, open an issue and add the file `/var/tmp/dev.alass.airpods.log`. It contains the connections of the last days, and the Bluetooth addresses of your devices.

## How it works

AirPods use a special Bluetooth channel for their features, and iOS 6 has no function to open it. A small part of the tweak is in the Bluetooth program of iOS (`BTServer`) and opens this channel. The other parts are in the home screen, in the Settings app and in the app **AirPods**.

The same part corrects the time stamps in the music. iOS 6 calculates them incorrectly, and AirPods become silent after a short gap in the music because of this.

The tweak uses functions of `BTServer` that have no name, only an address. It makes sure that the correct function is there before it uses an address. If your version of iOS is different, the tweak stays off.
