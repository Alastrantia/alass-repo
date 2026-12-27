<img src="pictures/header.webp" width="100%" alt="">

# AirPlayFix

Plays music from iOS 6 on new AirPlay speakers, such as the HomePod.

## The problem

New speakers show in the list of iOS 6, but no music comes. iOS 6 tells the speaker that its AirPlay version is 160.10. The software 27 of the HomePod refuses this old number, although it still knows the old protocol.

## What it does

- Tells the speaker a newer version number.
- Changes nothing on the speaker and nothing in your network.

## Install

Use the alass repo in Cydia. See [INSTALL.md](../../INSTALL.md).

## Use

Play a song and touch the AirPlay button. Then select the speaker. The tweak has no settings.

## Good to know

- The test was with an iPhone 4 and a HomePod mini with software 27.2.1.
- Some devices ask for a permission. For example, a Mac plays only music from the persons that you select in its AirPlay settings.

## How it works

The tweak changes one text in the memory of `mediaserverd`, the program that plays all sound in iOS. It does not change the file. HomePods refuse version 200.10 and accept 250.10, so the tweak uses 380.20.
