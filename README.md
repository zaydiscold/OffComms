# TurnOff

Dictate without the whole call hearing it. [Try the demo](https://zaydiscold.github.io/TurnOff/).

**[Download for Mac](https://github.com/zaydiscold/TurnOff/releases/latest/download/TurnOff.dmg)** · Free · Apple Silicon and Intel · macOS 14.2 or later

TurnOff gives your call a second microphone. It goes quiet when a watched app starts recording and comes back when you’re done. Your dictation app keeps your usual mic. **If OBS uses that mic, your stream still hears you.**

## Install

**Already have OffComms?** [Upgrade first](#upgrading-from-offcomms). The two drivers share an ID.

1. Open the disk image. Drag **TurnOff** to **Applications** and **TurnOff.driver** to **Audio Drivers**. Approve the copy when macOS asks.
2. Open TurnOff and allow microphone access. If macOS hasn’t loaded the new mic, restart your Mac once.
3. In Discord, Teams or another call app, select **TurnOff** as the microphone. Keep your usual mic as the Mac default.
4. Pick the apps you dictate into. Open **Check setup** and try a private mic test. Talk, dictate, then talk again. The call meter should drop and come back.

Prefer Homebrew? Review the [cask](Casks/turnoff.rb) first. On Homebrew versions that require trust, approve only this cask.

```sh
brew tap zaydiscold/turnoff https://github.com/zaydiscold/TurnOff
brew trust --cask zaydiscold/turnoff/turnoff  # Homebrew 7
brew install --cask zaydiscold/turnoff/turnoff
```

## Upgrading from OffComms

Wait until you’re off the call. Disable **Open at login** in OffComms and quit it. The new app keeps your settings and microphone ID.

- **Manual install** — Move OffComms.app and `/Library/Audio/Plug-Ins/HAL/OffComms.driver` to Trash. Install the two TurnOff items above, then restart once. If both drivers are already present, remove only OffComms.driver.
- **Homebrew** — Run `brew update` and `brew upgrade --cask turnoff` in the original tap. If Homebrew hasn’t picked up the rename, uninstall the old cask with `brew uninstall --cask offcomms` and follow the install steps above. Skip the manual driver copy.

Open TurnOff, check the input in your call app and re-enable login if you used it. Old command-line hooks should use `turnoff` or `/Applications/TurnOff.app/Contents/Resources/turnoff`. The settings folder still uses the name OffComms so your rules and session IDs survive the update.

## Before your first call

- **Discord still shows an open mic?** The virtual mic works independently. Choose TurnOff as Discord’s input and turn on **Mute in Discord** to change the icon too. Only that option needs Accessibility.
- **Want quieter headphones?** Choose one app or all Mac audio under **Lower playback**. It starts off.
- **Dictating in a browser?** A browser rule covers every tab. A meeting in another tab can keep you muted. Shared helpers can also hide recording activity.
- **Using a studio interface?** TurnOff uses the first channel of your Mac’s default input. Check the device shown in the app.

This is a beta. The call mic adds about 120 ms of delay. Detection can miss a recording and a call app can switch microphones. Check with a friend before relying on it for anything private.

[Supported setups](docs/discovery.md) · [Privacy and removal](docs/guide.md) · [Test results](docs/verification.md) · [Build from source](CONTRIBUTING.md) · [Windows experiment](Windows/README.md)

TurnOff is MIT licensed. The virtual microphone builds on [Hex](https://github.com/anomalyco/hex). See the [driver credits](Audio/THIRD-PARTY.txt).
