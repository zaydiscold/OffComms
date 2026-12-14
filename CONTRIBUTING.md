# Building TurnOff

Use macOS with Xcode command line tools and stable Rust. The build uses system frameworks and the Rust standard library.

```sh
./Tests/offline.sh
./Audio/build-driver.sh
./build-app.sh
```

The default build is ad hoc signed for your Mac. Rebuilding can cause macOS to ask for access again. For local testing with a stable identity, set `TURNOFF_SIGN_ID` to its full name. To install a development driver, quit the app, disconnect from calls and run `./install-driver.sh`. It asks for administrator access and refuses to overwrite a different driver. Restart if macOS has not loaded it, then open the app in the build directory. Use one copy at a time.

For integration work, read [the detection rules](AGENTS.md). Include an offline regression test and say which app versions, devices and call scenarios you actually tested. Keep recordings, access tokens and identifying logs out of issues and patches.

## Universal distribution builds

Install the Intel and Apple Silicon Rust targets with `rustup target add x86_64-apple-darwin aarch64-apple-darwin` and install uv. Set `TURNOFF_SIGN_ID` to a Developer ID Application identity, then run `Tools/package.sh`. The script builds universal binaries, creates the Finder layout with dmgbuild and verifies the signed files inside the image.

Use your own Apple credentials to submit the image with `asc notarization submit --file build/TurnOff.dmg --wait`. After acceptance, run `xcrun stapler staple build/TurnOff.dmg` and `Tools/check-release.sh`. Verify the downloaded bytes against the resulting checksum before announcing a release. Update the Homebrew cask with the final hash and run `Tools/check-release.sh --check-cask`. Keep the published bundle IDs, device IDs, factory UUID, session directory and Windows control mutex stable across updates.
