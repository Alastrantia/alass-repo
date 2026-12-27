<img src="pictures/header.webp" width="100%" alt="">

# WPA3Fix

Connects iOS 6 to Wi-Fi networks that use WPA2 and WPA3 together.

## The problem

Many new routers use the mode "WPA2 + WPA3". Old phones can use WPA2 in such a network, but iOS 6 shows "Unable to join the network". It selects WPA3, which it does not know, and stops.

## What it does

- Hides WPA3 from iOS 6 if the network has WPA2 too. Then iOS 6 uses WPA2.
- Changes nothing on your router.

## Install

You need internet on the phone to use Cydia. If the phone has no other network, copy the .deb file with a USB cable. See [INSTALL.md](../../INSTALL.md).

## Use

Open **Settings**, **Wi-Fi** and select your network. The tweak has no settings.

## Good to know

- A network that has only WPA3 does not work. Change the router to "WPA2 + WPA3" for this phone, or use a guest network.
- The test was with an iPhone 4.

## How it works

A router sends a list of numbers for its types of security: 2 is WPA2 and 8 is WPA3. The Wi-Fi program of iOS 6 (`wifid`) selects the largest number, but it knows only 1 to 4. The tweak removes the larger numbers when `wifid` reads the list.
