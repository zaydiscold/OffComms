cask "turnoff" do
  version "1.0.0"
  sha256 "f4ccf53b36c1da7d6b012113b190076096b5dd8358cbb2fa2633467890b6b5ec"

  url "https://github.com/zaydiscold/TurnOff/releases/download/v#{version}/TurnOff.zip"
  name "TurnOff"
  desc "Mute your call mic while you dictate"
  homepage "https://github.com/zaydiscold/TurnOff"

  depends_on macos: :sonoma

  installer manual: "Install TurnOff.app"

  uninstall quit:   "wtf.zayd.turnoff",
            delete: ["/Applications/TurnOff.app", "/Library/Audio/Plug-Ins/HAL/TurnOff.driver"]

  caveats "Requires macOS 14.2 or later. Run Install TurnOff between calls."
end
