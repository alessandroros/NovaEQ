cask "novaeq" do
  version "1.3.1"
  sha256 "53a0f99b393fa9e95e16fc549011125e01141ad0b47735e1962d66c847e2e628"

  url "https://github.com/alessandroros/NovaEQ/releases/download/v#{version}/NovaEQ-#{version}.zip"
  name "NovaEQ"
  desc "Menu bar equalizer and settings for the Arctis Nova Pro Wireless headset"
  homepage "https://github.com/alessandroros/NovaEQ"

  depends_on macos: :sonoma

  app "NovaEQ.app"

  # quit the running app before upgrading or uninstalling it
  uninstall quit: "io.github.alessandroros.novaeq"

  zap trash: [
    "~/Library/Application Support/NovaEQ",
    "~/Library/Preferences/io.github.alessandroros.novaeq.plist",
  ]

  caveats <<~EOS
    NovaEQ is not notarized by Apple. The first time you open each new version, macOS
    blocks it: go to System Settings → Privacy & Security and click "Open Anyway".
  EOS
end
