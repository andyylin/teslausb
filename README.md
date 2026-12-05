# teslausb

> [!NOTE]
> This is a public fork of [`marcone/teslausb`](https://github.com/marcone/teslausb).
>
> This default branch tracks upstream. It adds the features and fixes below. Details live in the linked docs, not only in commit messages.
>
> 1. **SavedClips window.** `ARCHIVE_SAVEDCLIPS_LAST_MINUTES` archives only the latest **N minutes** of clip files in each `SavedClips` event. New installs default to three minutes. Set it to `0`, or leave it unset on an existing install, to archive the whole event. A bad value is ignored and the full event is archived. Clips dropped by the window are marked archived so the next pass does not send them again.
> 2. **Oldest clip first.** The rclone move uses one checker, checks the list before the first send, and sends in name order. `SavedClips` paths start with the event time, so name order is oldest first. A newer clip cannot jump the queue.
> 3. **Garage return.** After a drive, the Wi-Fi chip often never rejoins the saved network, so a copy never starts and the car can sleep. `teslausb-garage-watch.service` reads park over Bluetooth, forces that network back, and holds the car with the existing five-minute poke until the copy starts. If the network is still down after 10 minutes, it lets the car sleep. Recording and copying still cannot run at the same time. See [`doc/GarageReturnSync.md`](doc/GarageReturnSync.md).
> 4. **Lock chime rotation.** [`rotate-lockchime.sh`](rotate-lockchime.sh) replaces `LockChime.wav` from a directory of WAV files and avoids playing the same file twice in a row when it has a choice. See [`doc/LockChimeRotation.md`](doc/LockChimeRotation.md).
>
> Example:
>
> ```bash
> export ARCHIVE_SAVEDCLIPS_LAST_MINUTES=3
> ```
>
> See also: [`doc/OneStepSetup.md`](doc/OneStepSetup.md) and `teslausb_setup_variables.conf.sample`.

## Intro

Raspberry Pi and other [SBCs](## "Single Board Computers") can emulate a USB drive, so can act as a drive for your Tesla to write dashcam footage to. Because the SBC has full access to the emulated drive, it can:

- automatically copy the recordings to an archive server when the saved network is reachable. This fork also starts that copy after a return to park if the Wi-Fi chip did not rejoin on its own. See the note above.
- hold both dashcam recordings and music files
- automatically repair filesystem corruption produced by the Tesla's current failure to properly dismount the USB drives before cutting power to the USB ports
- serve up a web UI to view or download the recordings
- retain more than one hour of RecentClips (assuming large enough storage)

This video (not mine) has a nice overview of teslausb and how to install it:

[![teslausb intro and installation](http://img.youtube.com/vi/ETs6r1vKTO8/0.jpg)](http://www.youtube.com/watch?v=ETs6r1vKTO8 "teslausb intro and installation")

If you are interested in having more detailed information about how TeslaUsb works, have a look into the [wiki](https://github.com/marcone/teslausb/wiki).

## Prerequisites

### Assumptions

- You park in range of your wireless network.
- Your wireless network is configured with WPA2 PSK access.

### Hardware

Required:

- [A Raspberry Pi or other SBC that supports USB OTG](https://github.com/marcone/teslausb/wiki/Hardware).
- A Micro SD card, at least 64 GB in size, and an adapter (if necessary) to connect the card to your computer.
- Cable(s) to connect the SBC to the Tesla (USB A/Micro B cable for the Pi Zero, USB A/C cable for the Pi 4 and 5, other SBCs vary)

Optional:

- A case and/or cooler for the SBC. For the Raspberry Pi 4 I like the ["armor case"](https://www.amazon.com/s?k=Raspberry+Pi+4+Armor+Case) (available with or without fans), which appears to do a good job of protecting the Pi while keeping it cool.
- USB Splitter if you don't want to lose a front USB port. [The Onvian Splitter](https://www.amazon.com/gp/product/B01KX4TKH6) has been reported working by multiple people on reddit. Some SBCs require separate power and data connection, so may require a splitter or a USB hub to connect to the car.

## Installing

To install teslausb on a Raspberry Pi, it is recommended to use the [prebuilt image](https://github.com/marcone/teslausb/releases) and [one step setup instructions](doc/OneStepSetup.md). That image still pulls scripts from `marcone/teslausb` unless the config sets `REPO=andyylin` and `BRANCH=main-dev`. Without those two lines, a later setup wipes the fork features. For other SBCs, start [here](https://github.com/marcone/teslausb/wiki/Installation)

## Contributing

You're welcome to contribute to this repo by submitting pull requests and creating issues.
For pull requests, please split complex changes into multiple pull requests when feasible, and follow the existing code style.

## Meta

This repo contains steps and scripts originally from [this thread on Reddit](https://www.reddit.com/r/teslamotors/comments/9m9gyk/build_a_smart_usb_drive_for_your_tesla_dash_cam/)

Many people in that thread suggested that the scripts be hosted on GitHub but the author didn't seem interested in making that happen, so GitHub user "cimryan" hosted the scripts on GitHub with the Reddit user's permission.
