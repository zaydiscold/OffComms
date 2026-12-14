# What OffComms changes

The driver adds a virtual input and a hidden playback device. The app opens the first channel of your default microphone when it detects a reader on the virtual input. It checks periodically, so allow the mic to connect before speaking. If the source changes, check the new device and press Start. OffComms never changes your system input. A call that falls back to another mic bypasses the gate.

The app processes samples in memory. It does not save recordings or transcripts. It checks local app metadata, microphone use, device identifiers, executable names and parent processes. The Hex integration reads its local configuration and requests recording status over loopback. OffComms does not send audio or browsing history to a service. External links open in your browser.

## Optional controls

- **Mute now** silences only the virtual mic. Another active recording or hook keeps it silent after you release manual mute.
- **Mute in Discord** needs one supported English desktop client and Accessibility. Drag the app into the macOS permissions list and turn on its switch. OffComms tries to restore only a mute it set. A replaced window, revoked access, crash or concurrent manual action can leave the state uncertain. Check Discord when warned. Other call apps use the virtual mic only.
- **Lower playback** can reduce a single app or all Mac audio. Half of 60% is 30%. A manual volume change takes priority. Per-app playback uses a Core Audio process tap and can require system audio access. It may be unavailable with multi-device or unsupported hardware. It does not fall back to changing the entire Mac.
- **Customize** lets you move, resize and fade the indicator. Done makes it click-through again.
- **Check setup** includes the optional login item. OffComms can stay in the menu bar when you close its window.

## Hooks

The command lives in `/Applications/OffComms.app/Contents/Resources/offcomms`. Homebrew also links it onto your PATH. For a recorder that runs in the foreground, use `offcomms run /path/to/recorder`. The recorder waits for a local mute acknowledgement. Do not wrap an entire interactive shell, or a program that immediately detaches from its recorder.

Integrations can instead call `offcomms begin` and save the returned ID. Wait for success before recording and run `offcomms end "$id"` on every exit and cancellation. Sessions overlap. A crashed integration can leave one behind. Use `offcomms list` and end only the ID you own, after recording has stopped. If the call uses a different input, a successful hook cannot silence it.

## Update or remove

Switch the call back to your usual microphone before quitting. Turn off launch at login. For a manual install, replace both items from a newer signed download or move both to Trash to remove them. The driver lives at `/Library/Audio/Plug-Ins/HAL/OffComms.driver`. Restart your Mac to load or unload the driver. For Homebrew, use `brew upgrade --cask offcomms` or `brew uninstall --cask offcomms`. Settings and session IDs live in `~/Library/Application Support/OffComms`. Optional preferences are stored in the `wtf.zayd.offcomms` defaults domain.
