# Finding your recorder

Open **Add app** and select only apps you dictate into. The picker reads bundle metadata from standard Applications folders and running apps. A listing means the app is a candidate. It does not establish that a particular version opens its microphone only while dictating.

- **Hex** uses Fn as an early signal plus recording state from its local API. If Hex is running but its status cannot be read, the call stays silent. Other Fn shortcuts can also briefly silence the call.
- **Wispr Flow, ChatGPT and Claude** have default microphone activity rules. Speech mode, calls and microphone warm-up can also activate them.
- **superwhisper, Raycast, Hermes, Grok, editors and other recorders** can be selected when installed. Test start, cancellation, transcription and return to idle. If the app keeps its mic open, leave its rule off and use a [recording hook](guide.md#hooks) when available.
- **Browsers** including Chrome, Brave, Firefox and Aside can host calls and dictation in the same process. A rule covers the browser across tabs. Some browsers use a shared process such as WebKit, so capture may be missed entirely. Prefer a separate calling app or a hook for the specific recording.
- **Terminal, Ghostty, iTerm and command-line tools** can be selected separately. A terminal rule applies across its tabs. OffComms checks the executable and up to eleven ancestors of mic processes without an app identifier. It recognizes common native installations of Claude Code, Grok, Codex, Hermes and OpenCode. Detached recorders, shared interpreters, tmux and unrelated helpers can break this association. It never reads terminal text or treats the spacebar alone as dictation.

**Check setup** looks for active Discord, Teams, Zoom, Slack and Webex inputs. Unknown inputs and other microphones take priority over a reassuring status. A named input check cannot verify what the other end hears. For other clients, check their microphone meter directly.
