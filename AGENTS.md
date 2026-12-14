# Adding support for a dictation tool

OffComms uses a local virtual microphone. Change how dictation is detected without changing the audio driver. Leave the system input and streaming route alone. Native Discord mute and lowering system output are separate opt-in features. Never send a blind mute toggle.

1. Find the exact bundle identifier and helper process with a read-only check. Compare idle, capture, transcription, cancellation and microphone warm-up. Verify whether the same app handles calls. Do not collect speech, transcript text or local API secrets.
2. For a dedicated app that opens its mic only when recording, use **Add app** or add one entry to the existing array in `~/Library/Application Support/OffComms/apps.json`. Preserve all unrelated entries. Click **Reload**. Matching accepts a case-insensitive bundle ID and its dot-separated child IDs. To ship a built-in, also update `Store.builtin` in App/Profiles.swift. Existing user profiles are intentionally preserved.
3. For a browser page, terminal, custom editor or app with an always-open mic, call `offcomms begin` first. Wait for a successful result, hold the returned ID in this exact session, and call `offcomms end "$id"` on finish, cancel or exception. Use the executable's full path in launch services that have a limited PATH. Never end another session. Only a trusted local integration can run commands. Never expose this control over the network or evaluate scripts from profiles.
4. For a new native status source, use App/Hex.swift as the example. Keep transport bounded and local. Report recording, clear or uncertain to App/Monitor.swift. An unavailable status from an open watched app must keep the gate closed. Include the timestamp of the oldest evidence in the watchdog budget. Disable the generic app rule if it would keep the gate permanently closed.
5. Add cancellation, overlap and failure tests. Run Tests/offline.sh and the appropriate installed tests in docs/verification.md. Test the beginning and end of speech on a private call with permission. Label each integration by what actually passed. Never join a channel or send test audio to other people without permission.

## Working on the interface

Keep the review proportional to the change. Use the running Mac app to check clarity, accessibility and timing. Visual references are optional inspiration. Avoid importing an entire style, checklist or unrelated workflow. Preserve the user's original mute, chosen device and volume. Playback rules select the app to hear more quietly, independently of the dictation profiles.

## Discovery and call checks

Use App/Discovery.swift for suggestions and App/Inputs.swift for live identities. A suggestion does not prove detection. Keep calling and streaming apps out of the suggestions. Test mixed and unknown routes whenever adding a call app. For an attached recording process, use `offcomms run /path/to/recorder`. A `cli:` rule matches an exact executable identity, including a verified parent. Never match a shared interpreter to a single tool or inspect command arguments. See docs/discovery.md for limits.
