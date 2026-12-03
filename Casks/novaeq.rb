cask "novaeq" do
  version "1.1.0"
  sha256 "cc5b98fced4d46ec77075b862467a1d60a8a26f9b7f9ebd6cfb166aafd37266b"

  url "https://github.com/alessandroros/NovaEQ/releases/download/v#{version}/NovaEQ-#{version}.zip"
  name "NovaEQ"
  desc "Menu bar equalizer and settings for the Arctis Nova Pro Wireless headset"
  homepage "https://github.com/alessandroros/NovaEQ"

  depends_on macos: :sonoma

  app "NovaEQ.app"

  zap trash: [
    "~/Library/Application Support/NovaEQ",
    "~/Library/Preferences/io.github.alessandroros.novaeq.plist",
  ]

  caveats <<~EOS
    NovaEQ is not notarized by Apple. The first time you open it, macOS will block it:
    go to System Settings → Privacy & Security and click "Open Anyway".
  EOS
end
