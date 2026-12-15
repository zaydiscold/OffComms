# Checking TurnOff

## Download

Open the ZIP. Before installing, you can verify the installer in Terminal from the folder where you extracted it.

```sh
codesign --verify --strict --verbose=2 "Install TurnOff.app"
xcrun stapler validate "Install TurnOff.app"
spctl --assess --type execute -vv "Install TurnOff.app"
```

## Local checks

- `Tests/offline.sh` covers app detection, command identity, hooks, the audio gate, the on-demand mic, playback and Discord mute ownership.
- `Tests/threads.sh` exercises concurrent driver transfers, timestamps and reconnects under ThreadSanitizer.
- `Tests/installer.sh` tests a staged installation, validated payload, failure handling and rollback without touching system audio.
- `Tools/check-release.sh` inspects the distributed archive, signing identities, architectures and Gatekeeper results.

## Audio checks

Disconnect from calls and stop streaming first. With TurnOff quit, `Tests/live.sh`, `Tests/active.sh` and `Tests/integration.sh` use synthetic tones on the installed virtual input. `Tests/command-input.sh` opens the virtual mic and discards its buffers.

With TurnOff running, Hex idle and playback reduction off, `Tests/observe.sh --hooks` checks for signal, silence and recovery using a local recorder. It counts frames without saving speech.

A local meter cannot establish what a caller heard. With a consenting listener, check the first and last words, cancellation, overlapping recordings, leave and rejoin, manual mute, device fallback and sleep. Test streaming separately. App detection can vary across versions. Windows is a [source-only experiment](../Windows/README.md).
