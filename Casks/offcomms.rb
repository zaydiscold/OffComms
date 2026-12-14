cask "offcomms" do
  version "0.6.0"
  sha256 "4330bc5df2be62fd1fcfa0f283ea682eb2f14ffb798f890ce9cb30c874e1debe"

  url "https://github.com/zaydiscold/OffComms/releases/download/v#{version}/OffComms.dmg"
  name "OffComms"
  desc "Virtual call microphone that goes quiet while you dictate"
  homepage "https://github.com/zaydiscold/OffComms"

  depends_on macos: :sonoma

  app "OffComms.app"
  artifact "OffComms.driver", target: "/Library/Audio/Plug-Ins/HAL/OffComms.driver"
  binary "#{appdir}/OffComms.app/Contents/Resources/offcomms"

  caveats <<~EOS
    Requires macOS 14.2 or later. Restart if the OffComms input is missing.
    Choose OffComms in your call app and leave your Mac default mic unchanged.
  EOS
end
