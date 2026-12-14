# OffComms

Dictate without the whole call hearing it.

**[Download for Mac](https://github.com/zaydiscold/OffComms/releases/latest/download/OffComms.dmg)** · Free · Apple Silicon and Intel · macOS 14.2 or later

OffComms gives your call a second microphone. It goes quiet when a watched app starts recording and comes back when you’re done. Your dictation app keeps your usual mic. **If OBS uses that mic, your stream still hears you.**

## Install

1. Open the disk image. Drag **OffComms** to **Applications** and **OffComms.driver** to **Audio Drivers**. Approve the copy when macOS asks.
2. Open OffComms and allow microphone access. If macOS hasn’t loaded the new mic, restart your Mac once.
3. In Discord, Teams or another call app, select **OffComms** as the microphone. Keep your usual mic as the Mac default.
4. Pick the apps you dictate into. Open **Check setup** and try a private mic test. Talk, dictate, then talk again. The call meter should drop and come back.

Prefer Homebrew? Review the [cask](Casks/offcomms.rb) first. On Homebrew versions that require trust, approve only this cask.

```sh
brew tap zaydiscold/offcomms https://github.com/zaydiscold/OffComms
brew trust --cask zaydiscold/offcomms/offcomms  # Homebrew 7
brew install --cask zaydiscold/offcomms/offcomms
```

## Before your first call

- **Discord still shows an open mic?** The virtual mic works independently. Turn on **Mute in Discord** to change the icon too. Only that option needs Accessibility.
- **Want quieter headphones?** Choose one app or all Mac audio under **Lower playback**. It starts off.
- **Dictating in a browser?** A browser rule covers every tab. A meeting in another tab can keep you muted. Shared helpers can also hide recording activity.
- **Using a studio interface?** OffComms uses the first channel of your Mac’s default input. Check the device shown in the app.

This is a beta. The call mic adds about 120 ms of delay. Detection can miss a recording and a call app can switch microphones. Check with a friend before relying on it for anything private.

[Supported setups](docs/discovery.md) · [Privacy and removal](docs/guide.md) · [Test results](docs/verification.md) · [Build from source](CONTRIBUTING.md) · [Windows experiment](Windows/README.md)

OffComms is MIT licensed. The virtual microphone builds on [Hex](https://github.com/anomalyco/hex). See the [driver credits](Audio/THIRD-PARTY.txt).
