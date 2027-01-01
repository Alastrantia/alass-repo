<img src="pictures/header.webp" width="100%" alt="">

# PassFix

Shows the barcodes of new Wallet passes in Passbook on iOS 6.

## The problem

New passes have a list of barcodes, and iOS 6 reads only one barcode with an older name. It also knows only QR, PDF417 and Aztec. Thus the barcode is missing, or iOS 6 refuses the complete pass.

## What it does

- Shows QR, PDF417 and Aztec codes of new passes.
- Draws Code 128, Code 39, EAN 13, ITF and Codabar, which iOS 6 does not know.
- Accepts passes that iOS 6 refuses because of their barcode.
- Shows the barcodes of passes that are in Passbook already.

## Install

See [INSTALL.md](../../INSTALL.md).

## Use

Open a .pkpass file in Safari or Mail and touch **Add**. The tweak has no settings.

## Good to know

- iOS 6 still checks the signature of each pass.
- If a pass has a barcode for old phones, the tweak does not change it.
- A long Code 128 barcode has very thin lines. Some scanners cannot read it from the screen.
- If the text is too long for lines, the tweak shows a PDF417 code with the same text.
- New designs, such as Poster Generic, do not work if the pass has no older design.
- The test on an iPhone used an Aztec code. For the codes with lines, there were only automatic tests.

## How it works

Passbook and its helper `passd` read the file `pass.json` in each pass. The tweak changes the result in memory to the old form. It does not change the file, thus the signature stays correct.
