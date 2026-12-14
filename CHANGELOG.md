# Changelog

## 0.7.0 · December 14, 2026

OffComms is now TurnOff. The call mic keeps its device ID. [Remove the old driver](README.md#upgrading-from-offcomms) before installing the renamed one.

- Setup notices when the mic appears and warns about duplicate drivers or an older running copy.
- Idle input changes can reconnect automatically. During a call you can confirm a new mic before resuming.
- The session count now lets you inspect and end a stuck recording session.
- Playback restoration also runs when startup cannot open the mic.

## 0.6.0 · December 14, 2026

First public Mac beta. OffComms gives a call its own microphone, with a short delay to catch the start of dictation. It opens the physical input on demand. The app includes installed-app discovery, recording hooks, microphone checks, an optional Discord mute control, optional playback reduction and a movable indicator.

The Mac download includes the app and its audio driver for both Apple Silicon and Intel. Windows is a separate source-only experiment.
