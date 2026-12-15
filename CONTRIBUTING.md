# Building TurnOff

Use a Mac with the Xcode command line tools and stable Rust. The code uses system frameworks and the Rust standard library.

```sh
Tests/offline.sh
Tests/threads.sh
Tools/package.sh --local
Tests/installer.sh
```

The local build is ad hoc signed. The tests use disposable folders and leave your Mac’s audio service alone. For a live check, open `build/Install TurnOff.app` between calls. See [verification](docs/verification.md) and [adding a recorder](AGENTS.md).

## Release builds

Install both targets with `rustup target add x86_64-apple-darwin aarch64-apple-darwin`. Set `TURNOFF_SIGN_ID` to your Developer ID Application identity. A distribution build requires Apple signing and notarization access.

```sh
Tools/package.sh
Tests/installer.sh
asc notarization submit --file build/TurnOff.zip --wait
```

Only after Apple returns Accepted, staple and verify the exact archive to publish.

```sh
xcrun stapler staple "build/Install TurnOff.app"
ditto -c -k --keepParent "build/Install TurnOff.app" build/TurnOff.zip
Tools/check-release.sh
```

Check the downloaded archive against the release digest. Keep device IDs and the session directory stable.
