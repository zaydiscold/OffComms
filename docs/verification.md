# Verification for 0.7.0

Checked on an Apple Silicon Mac on December 14, 2026. The universal build contains Intel code as well. Intel hardware, the oldest supported OS and live Windows calls remain untested.

## Reproduce

- Run `Tests/offline.sh` for the gate reference model, sample conversion, detector failures, app discovery, command ancestry, overlapping sessions, mute ownership and playback restoration. The suite passed, including 15,000 variable-size gate cycles.
- Run `Tests/threads.sh` for a separate ThreadSanitizer pass. Concurrent driver transfers, timestamps and 20,000 reconnects passed. The installed signed driver also passed the isolated harness below. This loads the binary in a test process. It does not test the system audio service.
- Run `Tools/check-release.sh` with the release build directory present. The signed image and application passed Gatekeeper with a stapled notarization ticket. The two folders in the mounted image resolved to Applications and the system HAL directory. Strict signature checks passed on the app and driver.
- See [Windows](../Windows/README.md) for the command-line experiment. Six simulated test groups and both Windows cross-builds passed. Windows has no delayed audio gate.

```sh
mkdir -p build
xcrun clang -std=c11 -O2 -Wall -Wextra -Werror -framework CoreAudio -framework CoreFoundation Tests/Driver.c -o build/release-driver-test
build/release-driver-test /Library/Audio/Plug-Ins/HAL/TurnOff.driver/Contents/MacOS/TurnOffDriver
```

## Additional release checks

The 0.7.0 disk image was downloaded without signing into GitHub. Its SHA-256 matched the signed checksum, its stapled ticket validated, and Gatekeeper accepted it as Notarized Developer ID. The previous OffComms latest-download URL returned identical bytes. A Homebrew 7 cask dry run and fetch passed. A full Homebrew install and upgrade from 0.6.0 remain untested.

Release tag [v0.7.0](https://github.com/zaydiscold/TurnOff/releases/tag/v0.7.0) points to source commit `7c6a8a13553ce6addb6593c13122af811df03828`. The published TurnOff.dmg SHA-256 is `8b17e21a6e67e165c1af539ccd3239795fc7ddf6ffda5a3f28dfa9ca70b6d879`.

The standalone demand test links simulated Core Audio devices to the production bridge. With no readers it started zero devices. Across 25 reconnects with one or two readers, the physical input and sink started once per session and stopped after the last reader left. Startup errors, a lost device query and an input switch released both devices. Real client timing still needs a separate check.

## Installed checks for 0.7.0

On December 14, the signed driver loaded after one Core Audio restart on Apple silicon. The system default stayed on the built-in input. In `Tests/live.sh`, the virtual mic passed a 440 Hz tone, produced a peak of zero over 24,064 frames while muted, then passed the tone again. It also returned silence before startup and after shutdown.

`Tests/active.sh` detected a separate reader, silenced 24,064 frames, then restored the signal. `Tests/integration.sh` passed overlapping sessions, manual mute, invalid configuration, recovery and shutdown. `Tests/command-input.sh` detected a live command and cleared it on exit. These tests exercise local routing with a synthetic source. No remote listener was involved.

## Live testing

Disconnect from calls and stop streaming first. With the driver loaded and TurnOff quit, `Tests/live.sh`, `Tests/active.sh` and `Tests/integration.sh` exercise the virtual input with synthetic tones. Never run them while someone is listening. `Tests/command-input.sh` starts a separate virtual mic reader and discards all buffers.

With TurnOff running, Hex idle and optional playback reduction off, `Tests/observe.sh --hooks` checks for signal, silence and recovery using the virtual mic. This measures settled windows and cannot prove the beginning or end of speech was private. A previous build passed two such windows with zero nonzero samples over 82,432 muted frames. The new version opens the physical input on demand, so it needs its own live checks.

For a real call, ask a consenting listener to verify first and last words, quick taps, cancellation, overlapping recordings, leave and rejoin, manually muted entry, audio device fallback, and sleep and wake. Check OBS separately. Do not claim receiver verification based on a local test. Live Discord restoration and Teams calls remain unverified.

## Check the download

Download TurnOff.dmg, SHA256SUMS and SHA256SUMS.sig into the same directory. On a Mac, run the following commands there. The first verifies the installer bytes and the next two check the Apple ticket and Gatekeeper assessment.

```sh
shasum -a 256 -c SHA256SUMS
xcrun stapler validate TurnOff.dmg
spctl --assess --type open --context context:primary-signature -vv TurnOff.dmg
```

To check the detached SSH signature against a trusted checkout, use the [release signer](release-signers) from that checkout.

```sh
ssh-keygen -Y verify -f docs/release-signers -n turnoff -I 21329260+zaydiscold@users.noreply.github.com -s SHA256SUMS.sig < SHA256SUMS
```
