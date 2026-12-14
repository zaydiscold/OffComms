# OffComms for Windows

**Experimental.** This console prototype watches for a dictation app opening its mic. With explicit permission it can press a Discord or Teams mute button. It has no audio buffer. The first syllable can get through, and an unavailable button can leave the call entirely open. Use a private test call with a consenting listener.

## Try it from source

Use a Windows PC with the .NET 10 SDK or later and the .NET 10 Desktop Runtime. Open PowerShell in this directory. No administrator access, installer or driver is needed.

1. Run `dotnet run -- --list` once while idle, then again during dictation. Look for a process that appears only while dictating. Use the exact name printed, without `.exe`.
2. Replace `YourDictationApp` in `dotnet run -- --watch "YourDictationApp"`. Start and cancel a recording. Check that the console changes from Idle to Watched capture active and back. Ctrl+C stops it.
3. During a test call, run `dotnet run -- --check Discord`. Manually change the mute state and repeat. If both states aren't recognized, stop here. These first three steps are read-only.
4. To let OffComms operate the button, run `dotnet run -- --watch "YourDictationApp" --apply Discord`. Confirm both ends of a short utterance with your listener. Press Ctrl+C to finish and check the mic icon.

Valid targets are `Discord`, `DiscordCanary`, `DiscordPTB` and `ms-teams`. One target per run. Use comma-separated names for multiple dictation processes. Always-open mics, shared browsers and terminal hosts can produce false detections. There is no tab or command identification here.

## What it changes

Only `--apply` can press a button. OffComms checks a matching English desktop window, call controls, and the microphone state. It waits for confirmation after pressing. An existing mute stays in place. Overlapping recordings share a single mute. A complete idle scan releases only a confirmed mute on the original control. Stopping during recording or an incomplete scan can leave the call muted. Finish dictation and wait for Ready before Ctrl+C. A lost call window, manual changes between checks, a crash, a hanging app, or a failed read can defeat restoration. Check your mic on rejoin. No audio, keystrokes or transcripts are captured. Process names appear locally in `--list`.

Microsoft documents that [shared-mode recording volume is tied to the endpoint](https://learn.microsoft.com/en-us/windows/win32/api/endpointvolume/nn-endpointvolume-iaudioendpointvolume). OffComms uses [audio session enumeration](https://learn.microsoft.com/en-us/windows/win32/api/audiopolicy/nf-audiopolicy-iaudiosessionmanager2-getsessionenumerator) only to detect activity and treats scans containing [ambiguous cross-process sessions](https://learn.microsoft.com/en-us/windows/win32/api/audiopolicy/nf-audiopolicy-iaudiosessioncontrol2-getprocessid) as incomplete. Polling can miss sessions. Call controls use [TogglePattern](https://learn.microsoft.com/en-us/dotnet/api/system.windows.automation.togglepattern) and [InvokePattern](https://learn.microsoft.com/en-us/dotnet/api/system.windows.automation.invokepattern). The candidate UI identifiers were informed by [DictaMute](https://github.com/farhanulju/dictamute/blob/25fcc4f/src/CallApps.cs). Client updates and localization may change them.

## Verification

On December 13, 2026, the following commands ran on macOS using .NET SDK 11.0.100.

```sh
dotnet run --project Tests/PolicyTests.csproj -c Release
dotnet build -c Release -r win-x64
dotnet build -c Release -r win-arm64
```

Both Windows builds succeeded with zero warnings and errors. The portable test reported the following.

```text
PASS detection, case matching, overlap, release delay, interrupted scan and recovery
PASS existing mute and manual override
PASS session loss, stale controls, failed writes, cancellation and shutdown
PASS ambiguous capture, interrupted exit and changes to preexisting mute
PASS rapid recordings after successful and failed call lookup
PASS transient unknown state on restore
```

The tests use simulated controls. Live Windows sessions, button identity, restore behavior, and audio heard by a listener remain unverified. No binaries were signed or distributed. Before any public release, retest on Windows with both clients, multiple microphones, different dictation apps, disconnects, sudden exits, disabled permissions, and an independent listener.
