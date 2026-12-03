cask "novaeq" do
  version "1.3.0"
  sha256 "69ebc691f78c57237b94b2f76a4f1049b4be1ea113ed499ae02ee77c1b8faad7"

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
