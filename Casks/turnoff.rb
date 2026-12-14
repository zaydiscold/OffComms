cask "turnoff" do
  version "0.7.0"
  sha256 "8b17e21a6e67e165c1af539ccd3239795fc7ddf6ffda5a3f28dfa9ca70b6d879"

  url "https://github.com/zaydiscold/TurnOff/releases/download/v#{version}/TurnOff.dmg"
  name "TurnOff"
  desc "Virtual call microphone that goes quiet while you dictate"
  homepage "https://github.com/zaydiscold/TurnOff"

  depends_on macos: :sonoma

  preflight_steps do
    if_path_exists "/Library/Audio/Plug-Ins/HAL/OffComms.driver" do
      warn "Remove OffComms.driver before installing TurnOff. See the upgrade guide on GitHub."
      run "/usr/bin/false"
    end
  end

  app "TurnOff.app"
  artifact "TurnOff.driver", target: "/Library/Audio/Plug-Ins/HAL/TurnOff.driver"
  binary "#{appdir}/TurnOff.app/Contents/Resources/turnoff"
  binary "#{appdir}/TurnOff.app/Contents/Resources/offcomms"

  uninstall quit: "wtf.zayd.offcomms"

  caveats <<~EOS
    Requires macOS 14.2 or later. Restart if the TurnOff input is missing.
    Choose TurnOff in your call app and leave your Mac default mic unchanged.
  EOS
end
